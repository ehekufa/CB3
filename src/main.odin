#+feature global-context
// Cubic Battle — main state machine, save/load and input dispatch.
// Direct port of main.lua (LÖVE) with touch events synthesized from raylib
// polling + mouse, plus a small keyboard layer for desktop play.
package main

import rl "vendor:raylib"
import "core:c"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:strconv"

// ---------------------------------------------------------------------------
// State machine
// ---------------------------------------------------------------------------

Game_State :: enum { Lobby, Game, Shop, Credits, Settings }

state: Game_State = .Lobby
last_state: Game_State
has_last_state: bool

state_str :: proc(s: Game_State) -> string {
	switch s {
	case .Lobby:    return "lobby"
	case .Game:     return "game"
	case .Shop:     return "shop"
	case .Credits:  return "credits"
	case .Settings: return "settings"
	}
	return "?"
}

// ---------------------------------------------------------------------------
// Save file: 4 lines — coins; owned skins CSV; equipped skin; sfx 1/0
// ---------------------------------------------------------------------------

Save_Data :: struct {
	coins:         int,
	owned_skins:   [dynamic]string,
	equipped_skin: string,
	sfx_on:        bool,
}

save_data: Save_Data
save_path: string = "data.txt"

save_save :: proc() {
	owned_str, _ := strings.join(save_data.owned_skins[:], ",")
	sfx_int := 0
	if save_data.sfx_on {
		sfx_int = 1
	}
	content := fmt.tprintf("%d\n%s\n%s\n%d", save_data.coins, owned_str, save_data.equipped_skin, sfx_int)
	err := os.write_entire_file(save_path, content)
	if err != nil {
		fmt.println(fmt.tprintf("Ошибка сохранения: %v", err))
	} else {
		fmt.println(fmt.tprintf("Сохранено: coins=%d, equipped=%s", save_data.coins, save_data.equipped_skin))
	}
}

load_save :: proc() {
	data, err := os.read_entire_file(save_path, context.allocator)
	if err != nil {
		fmt.println("Нет файла сохранения, используем значения по умолчанию")
		save_data.coins = 0
		clear(&save_data.owned_skins)
		save_data.equipped_skin = "NONE"
		save_data.sfx_on = true
		return
	}
	text := string(data)
	// Split into lines keeping empty ones (the Lua gmatch skipped them, which
	// corrupted parsing when the owned-skins list was empty — fixed here so
	// the sound flag round-trips correctly).
	lines: [dynamic]string
	defer delete(lines)
	start := 0
	for i := 0; i <= len(text); i += 1 {
		if i == len(text) || text[i] == '\n' {
			line := text[start:i]
			if len(line) > 0 && line[len(line)-1] == '\r' {
				line = line[:len(line)-1]
			}
			append(&lines, line)
			start = i + 1
		}
	}
	coins := 0
	if len(lines) > 0 {
		if v, ok := strconv.parse_int(lines[0]); ok {
			coins = v
		}
	}
	owned_str := ""
	if len(lines) > 1 {
		owned_str = lines[1]
	}
	equipped := "NONE"
	if len(lines) > 2 && lines[2] != "" {
		equipped = lines[2]
	}
	sfx := true
	if len(lines) > 3 {
		sfx = lines[3] == "1"
	}
	clear(&save_data.owned_skins)
	if owned_str != "" {
		parts, _ := strings.split(owned_str, ",")
		for name in parts {
			append(&save_data.owned_skins, name)
		}
	}
	save_data.coins = coins
	save_data.equipped_skin = equipped
	save_data.sfx_on = sfx
	fmt.println(fmt.tprintf("Загружено: coins=%d, owned=%s, equipped=%s", coins, owned_str, equipped))
}

// ---------------------------------------------------------------------------
// Sounds
// ---------------------------------------------------------------------------

click_sound: rl.Sound
click_sound_loaded: bool

play_button_sound :: proc() {
	if !save_data.sfx_on || !click_sound_loaded {
		return
	}
	rl.PlaySound(click_sound)
}

// ---------------------------------------------------------------------------
// State load dispatch (love.update's lastState check)
// ---------------------------------------------------------------------------

do_state_load :: proc() {
	if has_last_state && last_state == state {
		return
	}
	fmt.println(fmt.tprintf("Переход в состояние: %s", state_str(state)))
	switch state {
	case .Lobby:
		lobby_load()
	case .Game:
		game_load()
	case .Shop:
		shop_load()
	case .Credits:
		credits_load()
	case .Settings:
		settings_load()
	}
	last_state = state
	has_last_state = true
}

// Window resize → every module re-layouts (love.resize)
on_resize :: proc() {
	unload_all_fonts()
	lobby_resize()
	game_resize()
	shop_resize()
	credits_resize()
	settings_resize()
	controls_resize()
}

// ---------------------------------------------------------------------------
// Touch/mouse input: raylib is polling-based, LÖVE is event-based.
// We diff touch frames and mouse edges into press/move/release events.
// ---------------------------------------------------------------------------

Touch_Kind :: enum { Press, Move, Release }

MOUSE_TOUCH_ID :: -1000 // distinct from joy/atk/ability "no id" (-1)
KEY_ABILITY_ID :: -1001
NO_ID :: -1

Touch_Point :: struct { id: int, x, y: f32 }
MAX_TOUCH :: 8

prev_touches: [MAX_TOUCH]Touch_Point
prev_touch_count: int
last_mouse_x, last_mouse_y: f32
last_tap: f64

on_touch :: proc(kind: Touch_Kind, id: int, x, y: f32) {
	// love.touchpressed debounce (0.05 s)
	if kind == .Press {
		now := rl.GetTime()
		if now-last_tap < 0.05 {
			return
		}
		last_tap = now
	}
	// main.lua: in game state controls sees the event first, then dispatch —
	// which for the game state reaches controls again (kept as in the original)
	if state == .Game {
		switch kind {
		case .Press:
			controls_touch_pressed(id, x, y)
		case .Move:
			controls_touch_moved(id, x, y)
		case .Release:
			shot, dx, dy := controls_touch_released(id)
			if shot {
				game_spawn_player_bullet(dx, dy)
			}
		}
	}
	// dispatch to the CURRENT state (it may have just changed, e.g. Back)
	switch state {
	case .Lobby:
		if kind == .Press {
			lobby_touch_pressed(x, y)
		}
	case .Game:
		switch kind {
		case .Press:
			controls_touch_pressed(id, x, y)
		case .Move:
			controls_touch_moved(id, x, y)
		case .Release:
			shot, dx, dy := controls_touch_released(id)
			if shot {
				game_spawn_bullet(cube.x, cube.y, dx, dy)
			}
		}
	case .Shop:
		if kind == .Press {
			shop_touch_pressed(x, y, save_data.coins)
		}
	case .Credits:
		if kind == .Press {
			credits_touch_pressed(x, y)
		}
	case .Settings:
		if kind == .Press {
			settings_touch_pressed(x, y)
		}
	}
}

poll_input :: proc() {
	// --- real touch points (multi-touch) ---
	cur: [MAX_TOUCH]Touch_Point
	cur_count := 0
	n := int(rl.GetTouchPointCount())
	if n > MAX_TOUCH {
		n = MAX_TOUCH
	}
	for i in 0..<n {
		p := rl.GetTouchPosition(c.int(i))
		cur[cur_count] = Touch_Point{int(rl.GetTouchPointId(c.int(i))), p[0], p[1]}
		cur_count += 1
	}
	for i in 0..<cur_count {
		c := cur[i]
		found := false
		for j in 0..<prev_touch_count {
			if prev_touches[j].id == c.id {
				found = true
				pt := prev_touches[j]
				if pt.x != c.x || pt.y != c.y {
					on_touch(.Move, c.id, c.x, c.y)
				}
				break
			}
		}
		if !found {
			on_touch(.Press, c.id, c.x, c.y)
		}
	}
	for j in 0..<prev_touch_count {
		pt := prev_touches[j]
		found := false
		for i in 0..<cur_count {
			if cur[i].id == pt.id {
				found = true
				break
			}
		}
		if !found {
			on_touch(.Release, pt.id, pt.x, pt.y)
		}
	}
	prev_touch_count = cur_count
	for i in 0..<cur_count {
		prev_touches[i] = cur[i]
	}

	// --- mouse acts as one touch pointer ---
	mp := rl.GetMousePosition()
	mx, my := mp[0], mp[1]
	if rl.IsMouseButtonPressed(.LEFT) {
		on_touch(.Press, MOUSE_TOUCH_ID, mx, my)
	}
	if rl.IsMouseButtonDown(.LEFT) && (mx != last_mouse_x || my != last_mouse_y) {
		on_touch(.Move, MOUSE_TOUCH_ID, mx, my)
	}
	if rl.IsMouseButtonReleased(.LEFT) {
		on_touch(.Release, MOUSE_TOUCH_ID, mx, my)
	}
	last_mouse_x, last_mouse_y = mx, my

	// --- keyboard (desktop convenience; original is touch-only) ---
	if rl.IsKeyPressed(.F11) {
		rl.ToggleFullscreen()
	}
	// ESC behaves like the Back button
	if rl.IsKeyPressed(.ESCAPE) && state != .Lobby {
		play_button_sound()
		state = .Lobby
	}
	if state == .Game {
		down := rl.IsKeyDown(.SPACE)
		if down {
			space_hold = true
		}
		if !down && space_hold {
			// release = fire (mirrors releasing the Shot button)
			space_hold = false
			game_spawn_player_bullet(aim_dx, aim_dy)
		}
		if rl.IsKeyPressed(.E) {
			controls_press_ability()
		}
		if rl.IsKeyReleased(.E) {
			controls_release_ability()
		}
	}
}

// ---------------------------------------------------------------------------
// Package init (runs before main)
// ---------------------------------------------------------------------------

@(init)
init_game :: proc() {
	init_font_codepoints()
	fonts = make(map[int]rl.Font)
	save_data.owned_skins = make([dynamic]string)
	save_data.equipped_skin = "NONE"
	save_data.sfx_on = true
	game_bullets = make([dynamic]Bullet)
	enemy_bullets = make([dynamic]Bullet)

	joy.id = NO_ID
	atk.id = NO_ID
	ability.id = NO_ID
	aim_dx = 0
	aim_dy = -1

	lobby_btns = [4]Lobby_Btn{
		{label = "Play",     target = .Game},
		{label = "Shop",     target = .Shop},
		{label = "Settings", target = .Settings},
		{label = "Credits",  target = .Credits},
	}

	SHOP_SKINS = [2]Skin{
		{"AZUM CUBE",   500},
		{"NASTYA CUBE", 350},
	}
}

// ---------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------

main :: proc() {
	when ODIN_PLATFORM_SUBTARGET == .Android {
		// NativeActivity starts with an unusable cwd (the package directory
		// is read-only), so the save file lives in the app's internal
		// storage. The path must match android:package in AndroidManifest.xml.
		save_path = "/data/data/org.cubicbattle/files/data.txt"
	}

	for a in os.args[1:] {
		if a == "--smoke" {
			code := run_smoke()
			os.exit(code)
		}
	}

	when ODIN_PLATFORM_SUBTARGET != .Android {
		// Headless environment: no display server — report and exit gracefully.
		// (On Android there is no X11/Wayland; the NativeActivity surface is
		// provided by the system instead.)
		display := os.get_env("DISPLAY", context.allocator)
		wayland := os.get_env("WAYLAND_DISPLAY", context.allocator)
		if display == "" && wayland == "" {
			fmt.println("Cubic Battle: нет дисплея (DISPLAY/WAYLAND_DISPLAY не заданы) — окно не будет открыто.")
			fmt.println("Проверить игровую логику без графики: ./build/cubic-battle --smoke")
			return
		}
	}

	rl.SetConfigFlags({.VSYNC_HINT, .MSAA_4X_HINT, .WINDOW_RESIZABLE})
	rl.InitWindow(1280, 720, "Cubic Battle")
	if !rl.IsWindowReady() {
		fmt.println("Cubic Battle: не удалось создать окно.")
		return
	}
	rl.SetExitKey(.KEY_NULL) // ESC is the Back button, not quit
	// vary star field / spawn angles per run (rand() default seed is fixed)
	rl.SetRandomSeed(c.uint(u32(rl.GetTime() * 1_000_000_000)))

	rl.InitAudioDevice()
	if rl.IsAudioDeviceReady() {
		click_sound = rl.LoadSound("assets/cartoon-button-click-sound.mp3")
		if click_sound.frameCount > 0 {
			click_sound_loaded = true
			rl.SetSoundVolume(click_sound, 0.5)
		}
	}

	load_save()
	controls_load()

	for !rl.WindowShouldClose() {
		dt := rl.GetFrameTime()
		if dt > 0.05 { // love.update clamp
			dt = 0.05
		}
		if rl.IsWindowResized() {
			on_resize()
		}
		poll_input()
		do_state_load()
		switch state {
		case .Lobby:
			lobby_update(dt)
		case .Game:
			controls_update(dt) // love.update calls this here...
			game_update(dt)     // ...and game.update calls it again — kept
		case .Shop, .Credits, .Settings:
		}
		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		switch state {
		case .Lobby:
			lobby_draw()
		case .Game:
			game_draw()       // ends with controls_draw()
			controls_draw()   // drawn twice, exactly like the original
		case .Shop:
			shop_draw(save_data.coins)
		case .Credits:
			credits_draw()
		case .Settings:
			settings_draw()
		}
		rl.EndDrawing()
	}

	// cleanup
	if click_sound_loaded {
		rl.UnloadSound(click_sound)
	}
	if rl.IsAudioDeviceReady() {
		rl.CloseAudioDevice()
	}
	game_unload_textures()
	unload_all_fonts()
	rl.CloseWindow()
}
