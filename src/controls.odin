// Touch controls: joystick, Shot button, Super button, Back button.
// Direct port of controls.lua (layout, press animation, aim handling).
package main

import rl "vendor:raylib"
import "core:math"

Joy :: struct {
	id:           int,
	cx, cy:       f32, // base center
	sx, sy:       f32, // current knob position
	r, sr:        f32, // joystick / knob radius
}

Atk :: struct {
	id:        int,
	x, y, r:   f32,
	hold:      bool,
	press:     f32, // 0..1 press animation
}

Back_Btn :: struct {
	x, y, w, h: f32,
}

Ability_Btn :: struct {
	id:        int,
	x, y, r:   f32,
	press:     f32,
	triggered: bool,
}

joy: Joy
atk: Atk
back_btn: Back_Btn
ability: Ability_Btn

aim_dx: f32 = 0
aim_dy: f32 = -1
ability_available: bool
space_hold: bool // keyboard: holding Space == holding Shot

controls_scale :: proc() -> f32 {
	return screen_scale(600)
}

controls_place :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := controls_scale()

	joy.r = 55 * scale
	joy.sr = 22 * scale
	atk.r = 60 * scale
	ability.r = 48 * scale
	back_btn.w = 160 * scale
	back_btn.h = 60 * scale

	margin := 60 * scale
	joy.cx = margin
	joy.cy = h - margin
	if joy.id == NO_ID {
		joy.sx, joy.sy = joy.cx, joy.cy
	}
	atk.x = w - margin - 20*scale
	atk.y = h - margin
	ability.x = atk.x - 80*scale
	ability.y = atk.y
	back_btn.x = (w - back_btn.w) / 2
	back_btn.y = 25 * scale
}

controls_load :: proc() {
	controls_place()
}

controls_resize :: proc() {
	// Font is fetched at draw time from the size cache, nothing to recreate.
	controls_place()
}

controls_update :: proc(dt: f32) {
	target := f32(0)
	if atk.hold || space_hold {
		target = 1
	}
	atk.press = atk.press + (target - atk.press) * math.min(dt*12, 1)
	ability.press = ability.press * 0.9
}

controls_get_move :: proc() -> (f32, f32) {
	dx, dy := f32(0), f32(0)
	if joy.id != NO_ID {
		jdx := joy.sx - joy.cx
		jdy := joy.sy - joy.cy
		l := math.sqrt(jdx*jdx + jdy*jdy)
		if l > 0 {
			dx, dy = jdx/l, jdy/l
			aim_dx, aim_dy = dx, dy
		}
	} else {
		// Keyboard fallback (desktop convenience — not in the original)
		kx, ky := f32(0), f32(0)
		if rl.IsKeyDown(.D) || rl.IsKeyDown(.RIGHT) {
			kx += 1
		}
		if rl.IsKeyDown(.A) || rl.IsKeyDown(.LEFT) {
			kx -= 1
		}
		if rl.IsKeyDown(.S) || rl.IsKeyDown(.DOWN) {
			ky += 1
		}
		if rl.IsKeyDown(.W) || rl.IsKeyDown(.UP) {
			ky -= 1
		}
		if kx != 0 || ky != 0 {
			l := math.sqrt(kx*kx + ky*ky)
			dx, dy = kx/l, ky/l
			aim_dx, aim_dy = dx, dy
		}
	}
	if dx != 0 || dy != 0 {
		l := math.sqrt(dx*dx + dy*dy)
		if l > 0 {
			dx, dy = dx/l, dy/l
			aim_dx, aim_dy = dx, dy
		}
	}
	return dx, dy
}

controls_is_aiming :: proc() -> bool {
	return atk.hold || space_hold
}

controls_get_aim :: proc() -> (f32, f32) {
	return aim_dx, aim_dy
}

controls_get_ability_trigger :: proc() -> bool {
	if ability.triggered {
		ability.triggered = false
		return true
	}
	return false
}

controls_set_ability_available :: proc(v: bool) {
	ability_available = v
}

// Keyboard: E press (mirrors touching the Super button)
controls_press_ability :: proc() {
	if ability_available {
		ability.id = KEY_ABILITY_ID
		ability.press = 1
		ability.triggered = true
	}
}

controls_release_ability :: proc() {
	if ability.id == KEY_ABILITY_ID {
		ability.id = NO_ID
	}
}

controls_touch_pressed :: proc(id: int, x, y: f32) {
	// Back button
	if x >= back_btn.x && x <= back_btn.x+back_btn.w && y >= back_btn.y && y <= back_btn.y+back_btn.h {
		play_button_sound()
		state = .Lobby
		return
	}
	// Joystick region
	dx := x - joy.cx
	dy := y - joy.cy
	if dx*dx+dy*dy <= joy.r*joy.r {
		joy.id = id
		joy.sx, joy.sy = x, y
		return
	}
	// Shot button
	ax := x - atk.x
	ay := y - atk.y
	if ax*ax+ay*ay <= atk.r*atk.r {
		atk.id = id
		atk.hold = true
		return
	}
	// Super ability button (only when available)
	if ability_available {
		abx := x - ability.x
		aby := y - ability.y
		if abx*abx+aby*aby <= ability.r*ability.r {
			ability.id = id
			ability.press = 1
			ability.triggered = true
		}
	}
}

controls_touch_moved :: proc(id: int, x, y: f32) {
	if joy.id == id {
		dx := x - joy.cx
		dy := y - joy.cy
		l := math.sqrt(dx*dx + dy*dy)
		if l > joy.r {
			dx = dx / l * joy.r
			dy = dy / l * joy.r
		}
		joy.sx, joy.sy = joy.cx + dx, joy.cy + dy
	}
}

controls_touch_released :: proc(id: int) -> (shot: bool, dx, dy: f32) {
	if joy.id == id {
		joy.sx, joy.sy = joy.cx, joy.cy
		joy.id = NO_ID
	}
	if atk.id == id {
		atk.hold = false
		atk.id = NO_ID
		dx, dy = aim_dx, aim_dy
		return true, dx, dy
	}
	if ability.id == id {
		ability.id = NO_ID
	}
	return false, aim_dx, aim_dy
}

controls_draw :: proc() {
	scale := controls_scale()
	font_size := int(math.round(math.max(18, 28*scale)))
	font := get_font(font_size)
	fs := f32(font_size)

	// Joystick
	fill_circle(joy.cx, joy.cy, joy.r, rgba(0, 0, 0, 0.25))
	ring_outline(joy.cx, joy.cy, joy.r, 2.8*scale, rl.BLACK)
	fill_circle(joy.sx, joy.sy, joy.sr, rl.BLACK)

	// Shot button with press animation
	press := atk.press
	r := atk.r * (1 - press*0.12)
	text_scale := 1 - press*0.18
	text_alpha := 1 - press*0.45
	fill_circle(atk.x, atk.y, r, rgba(0.55-press*0.2, 0.20, 0.85-press*0.3, 1))
	ring_outline(atk.x, atk.y, r, 3.8*scale, rl.BLACK)
	// Original: translate(atk) + scale(textScale), text box (-r, -16*scale, 2r)
	draw_spaced_text("Shot",
		atk.x - atk.r*text_scale, atk.y - 16*scale*text_scale,
		atk.r*2*text_scale, .Center, font, fs*text_scale, text_alpha)

	// Super ability button
	if ability_available {
		ab_press := ability.press
		ab_r := ability.r * (1 - ab_press*0.12)
		fill_circle(ability.x, ability.y, ab_r, rgba(0.8, 0.2, 0.9, 1))
		ring_outline(ability.x, ability.y, ab_r, 3.8*scale, rl.BLACK)
		// Original uses printf with box (ability.x - abR/2, abR*2) — kept as is.
		draw_text_aligned("Super", ability.x - ab_r/2, ability.y - 16*scale, ab_r*2,
			.Center, font, fs, rl.WHITE)
	}

	// Back button
	draw_button(back_btn.x, back_btn.y, back_btn.w, back_btn.h,
		14*scale, 3.8*scale, 4*scale, 5*scale,
		rgba(0.35, 0.15, 0.75, 1), rgba(0, 0, 0, 0.5))
	draw_spaced_text("Back", back_btn.x, back_btn.y + 16*scale, back_btn.w,
		.Center, font, fs, 1)
}
