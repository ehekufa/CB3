// Credits screen. Direct port of credits.lua.
package main

import rl "vendor:raylib"
import "core:math"

credits_btn_back: rl.Rectangle

credits_load :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := screen_scale(600)
	credits_btn_back = rl.Rectangle{(w - 220*scale) / 2, h - 120*scale, 220*scale, 65*scale}
}

credits_resize :: proc() {
	credits_load() // original: credits.resize = credits.load
}

credits_draw :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := screen_scale(600)

	rl.DrawRectangleRec(rl.Rectangle{0, 0, w, h}, rgba(0.05, 0.02, 0.15, 1))

	title_size := int(math.round(math.max(36, 56*scale)))
	text_size := int(math.round(math.max(20, 32*scale)))
	btn_size := int(math.round(math.max(22, 34*scale)))
	f_title := get_font(title_size)
	f_text := get_font(text_size)
	f_btn := get_font(btn_size)

	y := 80 * scale
	draw_spaced_text("CREDITS", 0, y, w, .Center, f_title, f32(title_size))
	y += 80 * scale
	draw_spaced_text("Developers:", 0, y, w, .Center, f_text, f32(text_size))
	y += 55 * scale
	draw_spaced_text("Dima Saraev – Creator (10 years)", 0, y, w, .Center, f_text, f32(text_size))
	y += 50 * scale
	draw_spaced_text("Dima Gustenyov – Owner (11 years)", 0, y, w, .Center, f_text, f32(text_size))

	// Back
	fill_rounded(credits_btn_back.x+4*scale, credits_btn_back.y+5*scale, credits_btn_back.width, credits_btn_back.height, 14*scale, rgba(0.1, 0.0, 0.2, 0.5))
	fill_rounded(credits_btn_back.x, credits_btn_back.y, credits_btn_back.width, credits_btn_back.height, 14*scale, rgba(0.35, 0.15, 0.75, 1))
	outline_rounded(credits_btn_back.x, credits_btn_back.y, credits_btn_back.width, credits_btn_back.height, 14*scale, 3.8*scale, rl.BLACK)
	draw_spaced_text("Back", credits_btn_back.x, credits_btn_back.y+18*scale, credits_btn_back.width, .Center, f_btn, f32(btn_size))
}

credits_touch_pressed :: proc(x, y: f32) {
	if hit_rect(credits_btn_back, x, y) {
		play_button_sound()
		state = .Lobby
	}
}
