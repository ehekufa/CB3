// Shop: skin list with buy/equip/unequip. Direct port of shop.lua.
package main

import rl "vendor:raylib"
import "core:math"
import "core:fmt"

Skin :: struct {
	name:  string,
	price: int,
}

SHOP_SKINS: [2]Skin
shop_index: int // 0-based (original: currentSkinIndex 1-based)

shop_btn_back, shop_btn_main, shop_btn_left, shop_btn_right: rl.Rectangle

shop_scale :: proc() -> f32 {
	return screen_scale(1000) // desktop: isMobile = false
}

shop_owned :: proc(name: string) -> bool {
	for n in save_data.owned_skins {
		if n == name {
			return true
		}
	}
	return false
}

shop_load :: proc() {
	// owned/equipped live directly in save_data (the original copied them
	// from saveData and back — same observable behaviour here)
	shop_index = 0
	shop_resize()
}

shop_resize :: proc() {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := shop_scale()

	shop_btn_back = rl.Rectangle{(w - 140*scale) / 2, 30, 140*scale, 55*scale}
	shop_btn_main = rl.Rectangle{(w - 220*scale) / 2, h/2 + 120*scale, 220*scale, 75*scale}
	shop_btn_left = rl.Rectangle{w/2 - 180*scale, h/2 + 10*scale, 60*scale, 60*scale}
	shop_btn_right = rl.Rectangle{w/2 + 120*scale, h/2 + 10*scale, 60*scale, 60*scale}
}

shop_next_skin :: proc() {
	shop_index += 1
	if shop_index > len(SHOP_SKINS)-1 {
		shop_index = 0
	}
}

shop_prev_skin :: proc() {
	shop_index -= 1
	if shop_index < 0 {
		shop_index = len(SHOP_SKINS) - 1
	}
}

// Core button logic (main button of the shop), no hit-testing.
shop_primary_action :: proc() -> (new_coins: int, changed: bool) {
	skin := SHOP_SKINS[shop_index]
	is_owned := shop_owned(skin.name)
	is_equipped := save_data.equipped_skin == skin.name
	new_coins = save_data.coins
	changed = false

	if !is_owned {
		if new_coins >= skin.price {
			new_coins -= skin.price
			append(&save_data.owned_skins, skin.name)
			changed = true
			fmt.println(fmt.tprintf("Куплен скин %s", skin.name))
		} else {
			fmt.println("Не хватает монет!")
		}
	} else if !is_equipped {
		save_data.equipped_skin = skin.name
		changed = true
		fmt.println(fmt.tprintf("Надет скин %s", skin.name))
	} else {
		save_data.equipped_skin = "NONE"
		changed = true
		fmt.println(fmt.tprintf("Снят скин %s", skin.name))
	}
	return
}

// main.lua dispatch: save on change, then sync coins (possibly a second save)
shop_finish_action :: proc(new_coins: int, changed: bool) {
	if changed {
		save_save()
	}
	if new_coins != save_data.coins {
		save_data.coins = new_coins
		save_save()
	}
}

shop_touch_pressed :: proc(x, y: f32, coins: int) -> (new_coins: int, changed: bool) {
	// Back
	if hit_rect(shop_btn_back, x, y) {
		play_button_sound()
		state = .Lobby
		return coins, false
	}
	// Left arrow
	if hit_rect(shop_btn_left, x, y) {
		play_button_sound()
		shop_prev_skin()
		return coins, false
	}
	// Right arrow
	if hit_rect(shop_btn_right, x, y) {
		play_button_sound()
		shop_next_skin()
		return coins, false
	}
	// Main button
	if hit_rect(shop_btn_main, x, y) {
		play_button_sound()
		new_coins, changed := shop_primary_action()
		shop_finish_action(new_coins, changed)
		return new_coins, changed
	}
	// Miss: original still copies shop state back into saveData (a no-op here)
	return coins, false
}

shop_draw :: proc(coins: int) {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	scale := shop_scale()

	rl.DrawRectangleRec(rl.Rectangle{0, 0, w, h}, rgba(0.05, 0.02, 0.15, 1))

	title_size := int(math.round(math.max(32, 48*scale)))
	btn_size := int(math.round(math.max(20, 28*scale)))
	f_title := get_font(title_size)
	f_btn := get_font(btn_size)
	sz_title := f32(title_size)
	sz_btn := f32(btn_size)

	draw_spaced_text("SHOP", 0, 100*scale, w, .Center, f_title, sz_title)
	draw_spaced_text(fmtbuf("COINS: %d", coins), 0, 170*scale, w, .Center, f_btn, sz_btn)

	skin := SHOP_SKINS[shop_index]
	is_owned := shop_owned(skin.name)
	is_equipped := save_data.equipped_skin == skin.name

	info_y := h/2 - 60*scale
	draw_spaced_text(skin.name, 0, info_y, w, .Center, f_btn, sz_btn)
	if is_owned {
		if is_equipped {
			draw_spaced_text("EQUIPPED", 0, info_y+50*scale, w, .Center, f_btn, sz_btn)
		} else {
			draw_spaced_text("OWNED", 0, info_y+50*scale, w, .Center, f_btn, sz_btn)
		}
	} else {
		draw_spaced_text(fmtbuf("PRICE: %d COINS", skin.price), 0, info_y+50*scale, w, .Center, f_btn, sz_btn)
	}

	// Main button
	btn_text := "BUY"
	btn_color := rgba(0.35, 0.15, 0.75, 1)
	if is_owned {
		if !is_equipped {
			btn_text = "EQUIP"
			btn_color = rgba(0.35, 0.15, 0.75, 1)
		} else {
			btn_text = "UNEQUIP"
			btn_color = rgba(0.8, 0.2, 0.2, 1)
		}
	}
	fill_rounded(shop_btn_main.x+5*scale, shop_btn_main.y+6*scale, shop_btn_main.width, shop_btn_main.height, 16*scale, rgba(0.1, 0.0, 0.2, 0.5))
	fill_rounded(shop_btn_main.x, shop_btn_main.y, shop_btn_main.width, shop_btn_main.height, 16*scale, btn_color)
	outline_rounded(shop_btn_main.x, shop_btn_main.y, shop_btn_main.width, shop_btn_main.height, 16*scale, 3.4*scale, rl.BLACK)
	draw_spaced_text(btn_text, shop_btn_main.x, shop_btn_main.y+20*scale, shop_btn_main.width, .Center, f_btn, sz_btn)

	// Arrows (outline width is absolute 3 in the original)
	fill_rounded(shop_btn_left.x, shop_btn_left.y, shop_btn_left.width, shop_btn_left.height, 10*scale, rgba(0.35, 0.15, 0.75, 1))
	outline_rounded(shop_btn_left.x, shop_btn_left.y, shop_btn_left.width, shop_btn_left.height, 10*scale, 3, rl.BLACK)
	draw_spaced_text("<", shop_btn_left.x, shop_btn_left.y+12*scale, shop_btn_left.width, .Center, f_btn, sz_btn)

	fill_rounded(shop_btn_right.x, shop_btn_right.y, shop_btn_right.width, shop_btn_right.height, 10*scale, rgba(0.35, 0.15, 0.75, 1))
	outline_rounded(shop_btn_right.x, shop_btn_right.y, shop_btn_right.width, shop_btn_right.height, 10*scale, 3, rl.BLACK)
	draw_spaced_text(">", shop_btn_right.x, shop_btn_right.y+12*scale, shop_btn_right.width, .Center, f_btn, sz_btn)

	// Back
	fill_rounded(shop_btn_back.x+4*scale, shop_btn_back.y+5*scale, shop_btn_back.width, shop_btn_back.height, 14*scale, rgba(0.1, 0.0, 0.2, 0.5))
	fill_rounded(shop_btn_back.x, shop_btn_back.y, shop_btn_back.width, shop_btn_back.height, 14*scale, rgba(0.35, 0.15, 0.75, 1))
	outline_rounded(shop_btn_back.x, shop_btn_back.y, shop_btn_back.width, shop_btn_back.height, 14*scale, 3.4*scale, rl.BLACK)
	draw_spaced_text("BACK", shop_btn_back.x, shop_btn_back.y+14*scale, shop_btn_back.width, .Center, f_btn, sz_btn)
}
