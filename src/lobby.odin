// Lobby: starfield background, title, Play/Shop/Settings/Credits buttons.
package main

import rl "vendor:raylib"
import "core:c"
import "core:math"

Star :: struct {
	x, y:    f32,
	size:    f32,
	alpha:   f32,
	speed:   f32,
}

Lobby_Btn :: struct {
	x, y, w, h: f32,
	label:      string,
	target:     Game_State,
}

lobby_btns: [4]Lobby_Btn
lobby_stars: [100]Star

lobby_scale :: proc() -> f32 {
	return screen_scale(1000) // desktop: isMobile = false in the original
}

lobby_place :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := lobby_scale()
	gap := 20 * scale
	btn_w := 220 * scale
	btn_h := 75 * scale
	for i in 0..<4 {
		lobby_btns[i].w = btn_w
		lobby_btns[i].h = btn_h
	}
	lobby_btns[0].x = w/2 - btn_w - gap/2 // Play
	lobby_btns[0].y = h/2 + 80*scale
	lobby_btns[1].x = w/2 + gap/2 // Shop
	lobby_btns[1].y = h/2 + 80*scale
	lobby_btns[2].x = w/2 - btn_w - gap/2 // Settings
	lobby_btns[2].y = h/2 + 80*scale + btn_h + gap
	lobby_btns[3].x = w/2 + gap/2 // Credits
	lobby_btns[3].y = h/2 + 80*scale + btn_h + gap
}

lobby_generate_stars :: proc() {
	// GetRandomValue(min, max) crashes if min > max — clamp for headless (w=h=0)
	ww := int(rl.GetScreenWidth())
	if ww < 1 {
		ww = 1
	}
	hh := int(rl.GetScreenHeight())
	if hh < 1 {
		hh = 1
	}
	for i in 0..<100 {
		lobby_stars[i] = Star{
			x = f32(rl.GetRandomValue(1, c.int(ww))),
			y = f32(rl.GetRandomValue(1, c.int(hh))),
			size = f32(rl.GetRandomValue(1, 3)),
			alpha = f32(rl.GetRandomValue(50, 100)) / 100,
			speed = 40 + f32(rl.GetRandomValue(1, 80)),
		}
	}
}

lobby_load :: proc() {
	lobby_generate_stars()
	lobby_place()
}

lobby_resize :: proc() {
	lobby_generate_stars()
	lobby_place()
}

lobby_update :: proc(dt: f32) {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	for i in 0..<100 {
		s := &lobby_stars[i]
		s.x += s.speed * dt
		s.y += s.speed * dt
		if s.x > w || s.y > h {
			if randf() > 0.5 {
				s.x = f32(rl.GetRandomValue(-50, 0))
				s.y = f32(rl.GetRandomValue(0, c.int(h)))
			} else {
				s.x = f32(rl.GetRandomValue(0, c.int(w)))
				s.y = f32(rl.GetRandomValue(-50, 0))
			}
		}
	}
}

lobby_draw :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())

	// LÖVE mesh gradient, corners: TL c1, TR c2, BR c3, BL c4
	// DrawRectangleGradientEx takes counter-clockwise order: TL, BL, BR, TR
	rl.DrawRectangleGradientEx(
		rl.Rectangle{0, 0, w, h},
		rgba(0.02, 0.00, 0.10, 1),
		rgba(0.05, 0.10, 0.35, 1),
		rgba(0.10, 0.15, 0.45, 1),
		rgba(0.00, 0.05, 0.25, 1),
	)

	for i in 0..<100 {
		s := lobby_stars[i]
		rl.DrawRectangleRec(rl.Rectangle{s.x, s.y, s.size, s.size}, rgba(1, 1, 1, s.alpha))
	}

	scale := lobby_scale()
	title_size := int(math.round(math.max(36, 72*scale)))
	sub_size := int(math.round(math.max(18, 26*scale)))
	btn_size := int(math.round(math.max(22, 34*scale)))

	draw_spaced_text("Cubic Battle", 0, h/2 - 180*scale, w, .Center, get_font(title_size), f32(title_size))
	draw_spaced_text("Touch & Dodge", 0, h/2 - 80*scale, w, .Center, get_font(sub_size), f32(sub_size))

	for i in 0..<4 {
		b := lobby_btns[i]
		draw_button(b.x, b.y, b.w, b.h, 16*scale, 3.8*scale, 5*scale, 6*scale,
			rgba(0.35, 0.15, 0.75, 1), rgba(0.1, 0, 0.2, 0.5))
		draw_spaced_text(b.label, b.x, b.y + 22*scale, b.w, .Center, get_font(btn_size), f32(btn_size))
	}
}

lobby_touch_pressed :: proc(x, y: f32) {
	for i in 0..<4 {
		b := lobby_btns[i]
		if hit_rect(rl.Rectangle{b.x, b.y, b.w, b.h}, x, y) {
			play_button_sound()
			state = b.target
			return
		}
	}
}
