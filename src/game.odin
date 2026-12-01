// Game screen: player cube, bullets, camera, HP bars, abilities.
// Direct port of game.lua.
package main

import rl "vendor:raylib"
import "core:math"
// no direct fmt usage

Bullet :: struct {
	x, y:      f32,
	vx, vy:    f32,
	dir_x:     f32,
	dir_y:     f32,
	life:      f32,
}

PLAYER_SIZE :: 55
PLAYER_HP_MAX :: 5
BULLET_SPEED :: 340 * 1.15
BULLET_LIFE :: 3

SHIELD_DURATION :: 3.0
SHIELD_COOLDOWN :: 15.0

Cube :: struct {
	x, y:      f32,
	speed:     f32,
	angle:     f32,
	hp:        f32,
	hit:       f32,
}

cube: Cube
game_dead: bool
game_bullets: [dynamic]Bullet
cam_x, cam_y: f32
equipped_skin: string
resurrection_used: bool
shield_active: bool
shield_timer, shield_cooldown: f32

tex_grass, tex_player, tex_azum, tex_nastya: rl.Texture2D

game_ensure_textures :: proc() {
	if !rl.IsWindowReady() {
		return // headless: no GL context
	}
	if tex_grass.id == 0 {
		tex_grass = rl.LoadTexture("assets/grass.png")
		rl.SetTextureFilter(tex_grass, .BILINEAR) // LÖVE default filter is linear
	}
	if tex_player.id == 0 {
		tex_player = rl.LoadTexture("assets/player.png")
		rl.SetTextureFilter(tex_player, .POINT) // setDefaultFilter nearest in love.load
	}
	if tex_azum.id == 0 {
		tex_azum = rl.LoadTexture("assets/azum.png")
		rl.SetTextureFilter(tex_azum, .POINT)
	}
	if tex_nastya.id == 0 {
		tex_nastya = rl.LoadTexture("assets/nastya.png")
		rl.SetTextureFilter(tex_nastya, .POINT)
	}
}

game_unload_textures :: proc() {
	if tex_grass.id != 0 {
		rl.UnloadTexture(tex_grass)
		tex_grass = rl.Texture2D{}
	}
	if tex_player.id != 0 {
		rl.UnloadTexture(tex_player)
		tex_player = rl.Texture2D{}
	}
	if tex_azum.id != 0 {
		rl.UnloadTexture(tex_azum)
		tex_azum = rl.Texture2D{}
	}
	if tex_nastya.id != 0 {
		rl.UnloadTexture(tex_nastya)
		tex_nastya = rl.Texture2D{}
	}
}

game_resize :: proc() {
	controls_resize()
}

game_load :: proc() {
	equipped_skin = save_data.equipped_skin
	resurrection_used = false
	shield_active = false
	shield_timer = 0
	shield_cooldown = 0
	cube = Cube{x = 0, y = 0, speed = 260, angle = 0, hp = PLAYER_HP_MAX, hit = 0}
	game_dead = false
	clear(&game_bullets)
	cam_x = -f32(rl.GetScreenWidth()) / 2
	cam_y = -f32(rl.GetScreenHeight()) / 2
	game_ensure_textures()

	if equipped_skin == "AZUM CUBE" {
		controls_set_ability_available(!resurrection_used)
	} else if equipped_skin == "NASTYA CUBE" {
		controls_set_ability_available(shield_cooldown <= 0 && !shield_active)
	} else {
		controls_set_ability_available(false)
	}

	controls_load()
	enemy_load()
	enemy_reset()
}

game_on_hit_player :: proc(dmg: f32) {
	if game_dead {
		return
	}
	if shield_active {
		return
	}
	cube.hp -= dmg
	cube.hit = 1
	if cube.hp <= 0 {
		cube.hp = 0
		game_dead = true
		state = .Lobby
	}
}

game_spawn_bullet :: proc(x, y, dx, dy: f32) {
	append(&game_bullets, Bullet{x, y, dx*BULLET_SPEED, dy*BULLET_SPEED, dx, dy, BULLET_LIFE})
}

game_spawn_player_bullet :: proc(dx, dy: f32) {
	if game_dead {
		return
	}
	game_spawn_bullet(cube.x, cube.y, dx, dy)
}

game_update :: proc(dt: f32) {
	if game_dead {
		return
	}
	controls_update(dt) // original calls it here too (main.lua also calls it)

	// Shield timers
	if shield_active {
		shield_timer -= dt
		if shield_timer <= 0 {
			shield_active = false
			shield_cooldown = SHIELD_COOLDOWN
		}
	}
	if shield_cooldown > 0 {
		shield_cooldown -= dt
		if shield_cooldown < 0 {
			shield_cooldown = 0
		}
	}
	if equipped_skin == "NASTYA CUBE" {
		controls_set_ability_available(shield_cooldown <= 0 && !shield_active)
	}

	// Ability trigger (consumes the press)
	if controls_get_ability_trigger() {
		if equipped_skin == "AZUM CUBE" && !resurrection_used && cube.hp <= 1 {
			cube.hp = 5
			resurrection_used = true
			cube.hit = 0
			controls_set_ability_available(false)
		} else if equipped_skin == "NASTYA CUBE" && !shield_active && shield_cooldown <= 0 {
			shield_active = true
			shield_timer = SHIELD_DURATION
			shield_cooldown = SHIELD_COOLDOWN
			controls_set_ability_available(false)
		}
	}

	// Movement + aim (movement direction = aim)
	dx, dy := controls_get_move()
	cube.x += dx * cube.speed * dt
	cube.y += dy * cube.speed * dt
	if dx != 0 || dy != 0 {
		cube.angle = math.atan2(dy, dx) + math.PI/2
	}
	cube.hit = math.max(0, cube.hit - dt*3)

	// Camera lerp
	target_x := cube.x - f32(rl.GetScreenWidth())/2
	target_y := cube.y - f32(rl.GetScreenHeight())/2
	k := 1 - math.exp(-dt*7.3)
	cam_x += (target_x - cam_x) * k
	cam_y += (target_y - cam_y) * k

	// Player bullets
	for i := len(game_bullets) - 1; i >= 0; i -= 1 {
		b := &game_bullets[i]
		b.x += b.vx * dt
		b.y += b.vy * dt
		b.life -= dt
		if b.life <= 0 {
			ordered_remove(&game_bullets, i)
		}
	}

	// Enemy AI + enemy-vs-player-bullets
	if enemy_update(dt, cube.x, cube.y) {
		// kill → reward
		save_data.coins += 10
		save_save()
		state = .Lobby
		return
	}

	// Enemy bullets vs player
	for i := len(enemy_bullets) - 1; i >= 0; i -= 1 {
		b := &enemy_bullets[i]
		bx := b.x - cube.x
		by := b.y - cube.y
		if bx*bx+by*by <= (PLAYER_SIZE*0.5)*(PLAYER_SIZE*0.5) {
			game_on_hit_player(1)
			ordered_remove(&enemy_bullets, i)
			if game_dead {
				return
			}
		}
	}
}

// ---------------------------------------------------------------------------

draw_cube_sprite :: proc(tex: rl.Texture2D, x, y, angle: f32, tint: rl.Color) {
	if tex.id == 0 {
		return
	}
	size := f32(PLAYER_SIZE)
	src := rl.Rectangle{0, 0, f32(tex.width), f32(tex.height)}
	dst := rl.Rectangle{x - size/2, y - size/2, size, size}
	origin := rl.Vector2{size/2, size/2}
	rl.DrawTexturePro(tex, src, dst, origin, angle*rl.RAD2DEG, tint)
}

draw_hp_bar :: proc(x, y, w, h, hp, max_hp: f32, color: rl.Color) {
	hp_v := hp
	if hp_v < 0 {
		hp_v = 0
	}
	fill_rounded(x-2, y-2, w+4, h+4, 6, rgba(0, 0, 0, 0.5))
	fill_rounded(x, y, w, h, 4, rgba(0.15, 0.15, 0.15, 1))
	fill_rounded(x, y, w*(hp_v/max_hp), h, 4, color)
	outline_rounded(x, y, w, h, 4, 2, rl.BLACK)
}

game_draw :: proc() {
	// World pass (love.graphics.translate(-cam.x, -cam.y))
	rl.BeginMode2D(rl.Camera2D{offset = {0, 0}, target = {cam_x, cam_y}, rotation = 0, zoom = 1})

	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	tw := f32(tex_grass.width)
	th := f32(tex_grass.height)
	if tw > 0 && th > 0 {
		sx := math.floor(cam_x / tw) * tw
		sy := math.floor(cam_y / th) * th
		x := sx
		for x <= sx+w+tw {
			y := sy
			for y <= sy+h+th {
				rl.DrawTextureV(tex_grass, rl.Vector2{x, y}, rl.WHITE)
				y += th
			}
			x += tw
		}
	}

	// Player bullets
	for b in game_bullets {
		fill_circle(b.x, b.y, 8, rl.BLACK)
	}
	enemy_draw_bullets()

	// Aim line
	if controls_is_aiming() {
		ax, ay := controls_get_aim()
		rl.DrawLineEx(rl.Vector2{cube.x, cube.y},
			rl.Vector2{cube.x + ax*180, cube.y + ay*180}, 16, rgba(0, 0, 0, 0.55))
	}

	enemy_draw()

	img := tex_player
	if equipped_skin == "AZUM CUBE" {
		img = tex_azum
	} else if equipped_skin == "NASTYA CUBE" {
		img = tex_nastya
	}
	// Shadow (offset, same rotation)
	draw_cube_sprite(img, cube.x+6, cube.y+8, cube.angle, rgba(0, 0, 0, 0.4))
	// Player
	t := cube.hit
	draw_cube_sprite(img, cube.x, cube.y, cube.angle, rgba(1, 1-t*0.6, 1-t*0.6, 1))

	// Shield circle
	if shield_active {
		fill_circle(cube.x, cube.y, PLAYER_SIZE*0.8, rgba(0.2, 0.8, 1, 0.3))
		ring_outline(cube.x, cube.y, PLAYER_SIZE*0.8, 4, rgba(0.2, 0.8, 1, 0.6))
	}
	rl.EndMode2D()

	// HUD (screen space)
	font := get_font(18)
	bar_w, bar_h := f32(200), f32(18)
	px, py := f32(20), f32(20)
	draw_hp_bar(px, py, bar_w, bar_h, cube.hp, PLAYER_HP_MAX, rgba(0.3, 0.85, 0.35, 1))
	draw_text_aligned(fmtbuf("HP %d / %d", int(math.max(0, cube.hp)), PLAYER_HP_MAX),
		px, py+22, bar_w, .Left, font, 18, rl.WHITE)

	if equipped_skin == "NASTYA CUBE" {
		if shield_active {
			draw_text_aligned(fmtbuf("SHIELD: %ds", int(math.ceil(shield_timer))),
				px, py+44, 200, .Left, font, 18, rgba(0.2, 0.8, 1, 0.8))
		} else if shield_cooldown > 0 {
			draw_text_aligned(fmtbuf("SHIELD CD: %ds", int(math.ceil(shield_cooldown))),
				px, py+44, 200, .Left, font, 18, rgba(0.8, 0.8, 0.8, 0.8))
		} else {
			draw_text_aligned("SHIELD READY",
				px, py+44, 200, .Left, font, 18, rgba(0.2, 0.8, 1, 0.8))
		}
	}

	if enemy_present {
		epx := w - bar_w - 20
		draw_hp_bar(epx, py, bar_w, bar_h, enemy_e.hp, 10, rgba(0.9, 0.2, 0.2, 1))
		draw_text_aligned(fmtbuf("ENEMY %d / %d", int(math.max(0, enemy_e.hp)), 10),
			epx, py+22, bar_w, .Right, font, 18, rl.WHITE)
	}

	controls_draw() // original: main.lua also draws controls after game.draw
}

// Touch dispatch (main.lua routes to controls again through game.*)
game_touch_pressed :: proc(id: int, x, y: f32) {
	controls_touch_pressed(id, x, y)
}

game_touch_moved :: proc(id: int, x, y: f32) {
	controls_touch_moved(id, x, y)
}

game_touch_released :: proc(id: int, x, y: f32) {
	shot, dx, dy := controls_touch_released(id)
	if shot {
		game_spawn_bullet(cube.x, cube.y, dx, dy)
	}
}
