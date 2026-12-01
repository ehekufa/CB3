// Settings: sound-effects toggle. Direct port of settings.lua.
package main

import rl "vendor:raylib"
import "core:math"

settings_btn_back: rl.Rectangle
settings_btn_sfx: rl.Rectangle

toggle_sfx :: proc() {
	save_data.sfx_on = !save_data.sfx_on
}

settings_load :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := screen_scale(600)

	settings_btn_back = rl.Rectangle{(w - 140*scale) / 2, h - 80*scale, 140*scale, 55*scale}
	settings_btn_sfx = rl.Rectangle{(w - 220*scale) / 2, h/2 - 30*scale, 220*scale, 75*scale}
}

settings_resize :: proc() {
	settings_load() // original: settings.resize = settings.load
}

settings_draw :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := screen_scale(600)

	rl.DrawRectangleRec(rl.Rectangle{0, 0, w, h}, rgba(0.05, 0.02, 0.15, 1))

	title_size := int(math.round(math.max(32, 48*scale)))
	btn_size := int(math.round(math.max(20, 28*scale)))
	f_title := get_font(title_size)
	f_btn := get_font(btn_size)

	draw_spaced_text("SETTINGS", 0, 80*scale, w, .Center, f_title, f32(title_size))

	// Sound toggle
	sfx_text := "SOUNDS: OFF"
	sfx_color := rgba(0.5, 0.5, 0.5, 1)
	if save_data.sfx_on {
		sfx_text = "SOUNDS: ON"
		sfx_color = rgba(0.35, 0.15, 0.75, 1)
	}
	fill_rounded(settings_btn_sfx.x+5*scale, settings_btn_sfx.y+6*scale, settings_btn_sfx.width, settings_btn_sfx.height, 16*scale, rgba(0.1, 0.0, 0.2, 0.5))
	fill_rounded(settings_btn_sfx.x, settings_btn_sfx.y, settings_btn_sfx.width, settings_btn_sfx.height, 16*scale, sfx_color)
	outline_rounded(settings_btn_sfx.x, settings_btn_sfx.y, settings_btn_sfx.width, settings_btn_sfx.height, 16*scale, 3.4*scale, rl.BLACK)
	draw_spaced_text(sfx_text, settings_btn_sfx.x, settings_btn_sfx.y+22*scale, settings_btn_sfx.width, .Center, f_btn, f32(btn_size))

	// Back
	fill_rounded(settings_btn_back.x+4*scale, settings_btn_back.y+5*scale, settings_btn_back.width, settings_btn_back.height, 14*scale, rgba(0.1, 0.0, 0.2, 0.5))
	fill_rounded(settings_btn_back.x, settings_btn_back.y, settings_btn_back.width, settings_btn_back.height, 14*scale, rgba(0.35, 0.15, 0.75, 1))
	outline_rounded(settings_btn_back.x, settings_btn_back.y, settings_btn_back.width, settings_btn_back.height, 14*scale, 3.4*scale, rl.BLACK)
	draw_spaced_text("BACK", settings_btn_back.x, settings_btn_back.y+14*scale, settings_btn_back.width, .Center, f_btn, f32(btn_size))
}

settings_touch_pressed :: proc(x, y: f32) {
	if hit_rect(settings_btn_back, x, y) {
		play_button_sound()
		state = .Lobby
		return
	}
	if hit_rect(settings_btn_sfx, x, y) {
		play_button_sound() // plays with the OLD state (as in the original)
		toggle_sfx()
		save_save()
		return
	}
}
