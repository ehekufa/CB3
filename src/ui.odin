package main

import rl "vendor:raylib"
import "core:c"
import "core:math"
import "core:fmt"

// ---------------------------------------------------------------------------
// Text alignment (mirrors love.graphics.printf alignment)
// ---------------------------------------------------------------------------

Align :: enum { Left, Center, Right }

// ---------------------------------------------------------------------------
// String -> cstring without per-frame allocation (rotating static buffers)
// ---------------------------------------------------------------------------

cstr_buf: [4][1024]u8
cstr_idx: int

zstr :: proc(s: string) -> cstring {
	buf := &cstr_buf[cstr_idx & 3]
	cstr_idx += 1
	n := len(s)
	if n > 1023 {
		n = 1023
	}
	copy(buf[:n], s[:n])
	buf[n] = 0
	return cstring(&buf[0])
}

// fmt into a rotating static buffer (no per-frame allocation)
fbuf: [4][256]u8
fidx: int

fmtbuf :: proc(format: string, args: ..any) -> string {
	buf := &fbuf[fidx & 3]
	fidx += 1
	s := fmt.bprintf(buf[:], format, ..args)
	return s
}

// ---------------------------------------------------------------------------
// Colors: LÖVE uses 0..1 floats, raylib uses u8
// ---------------------------------------------------------------------------

rgba :: proc(r, g, b, a: f32) -> rl.Color {
	return rl.Color{
		u8(math.round(math.clamp(r, 0, 1) * 255)),
		u8(math.round(math.clamp(g, 0, 1) * 255)),
		u8(math.round(math.clamp(b, 0, 1) * 255)),
		u8(math.round(math.clamp(a, 0, 1) * 255)),
	}
}

// ---------------------------------------------------------------------------
// Fonts: lazy cache keyed by pixel size (LÖVE creates a font per size too)
// ---------------------------------------------------------------------------

fonts: map[int]rl.Font
font_codepoints: [97]rune // ASCII 32..126 + en dash + em dash

init_font_codepoints :: proc() {
	for i := 0; i < 95; i += 1 {
		font_codepoints[i] = rune(32 + i)
	}
	font_codepoints[95] = 0x2013 // –
	font_codepoints[96] = 0x2014 // —
}

get_font :: proc(size: int) -> rl.Font {
	if f, ok := fonts[size]; ok {
		return f
	}
	// Headless (smoke test): no GL context, return an empty font stub.
	if !rl.IsWindowReady() {
		return rl.Font{}
	}
	f := rl.LoadFontEx(zstr("assets/Fredoka-Bold.ttf"), c.int(size), &font_codepoints[0], c.int(len(font_codepoints)))
	if f.baseSize > 0 {
		rl.SetTextureFilter(f.texture, .BILINEAR)
	}
	fonts[size] = f
	return f
}

// Unload every cached font (called on window resize, before reloading).
unload_all_fonts :: proc() {
	for _, f in fonts {
		if f.baseSize > 0 {
			rl.UnloadFont(f)
		}
	}
	clear(&fonts)
}

// ---------------------------------------------------------------------------
// Text drawing
// ---------------------------------------------------------------------------

measure_text :: proc(font: rl.Font, text: string, size: f32) -> f32 {
	return rl.MeasureTextEx(font, zstr(text), size, 0).x
}

draw_text :: proc(text: string, x, y: f32, font: rl.Font, size: f32, color: rl.Color) {
	rl.DrawTextEx(font, zstr(text), rl.Vector2{x, y}, size, 0, color)
}

// love.graphics.printf equivalent (no shadow)
draw_text_aligned :: proc(text: string, x, y, limit: f32, align: Align, font: rl.Font, size: f32, color: rl.Color) {
	tw := measure_text(font, text, size)
	start := x
	switch align {
	case .Center:
		start = x + (limit - tw) / 2
	case .Right:
		start = x + (limit - tw)
	case .Left:
		start = x
	}
	draw_text(text, start, y, font, size, color)
}

// lobby/shop drawSpacedText: white text with dark shadow
draw_spaced_text :: proc(text: string, x, y, w: f32, align: Align, font: rl.Font, size: f32, alpha := f32(1)) {
	tw := measure_text(font, text, size)
	start := x
	switch align {
	case .Center:
		start = x + (w - tw) / 2
	case .Right:
		start = x + (w - tw)
	case .Left:
		start = x
	}
	ct := zstr(text)
	rl.DrawTextEx(font, ct, rl.Vector2{start + 2, y + 2}, size, 0, rgba(0, 0, 0, alpha * 0.8))
	rl.DrawTextEx(font, ct, rl.Vector2{start, y}, size, 0, rgba(1, 1, 1, alpha))
}

// ---------------------------------------------------------------------------
// Rounded rectangles (LÖVE rectangle rx/ry -> raylib roundness 0..1)
// raylib radius = roundness * min(w,h) / 2  =>  roundness = 2*rx / min(w,h)
// ---------------------------------------------------------------------------

roundness_of :: proc(rx, w, h: f32) -> f32 {
	m := math.min(w, h)
	if m <= 0 {
		return 0
	}
	return math.clamp(2*rx/m, 0, 1)
}

fill_rounded :: proc(x, y, w, h, rx: f32, color: rl.Color) {
	rl.DrawRectangleRounded(rl.Rectangle{x, y, w, h}, roundness_of(rx, w, h), 16, color)
}

outline_rounded :: proc(x, y, w, h, rx, thick: f32, color: rl.Color) {
	rl.DrawRectangleRoundedLinesEx(rl.Rectangle{x, y, w, h}, roundness_of(rx, w, h), 16, thick, color)
}

// Thick circle outline (LÖVE circle "line" with setLineWidth)
ring_outline :: proc(x, y, r, thick: f32, color: rl.Color) {
	rl.DrawRing(rl.Vector2{x, y}, r - thick/2, r + thick/2, 0, 360, 64, color)
}

fill_circle :: proc(x, y, r: f32, color: rl.Color) {
	rl.DrawCircleV(rl.Vector2{x, y}, r, color)
}

// ---------------------------------------------------------------------------
// Screen scale (mirrors getScale() in lobby.lua / shop.lua / controls.lua)
// Desktop build: isMobile is always false in this port.
// ---------------------------------------------------------------------------

screen_scale :: proc(base: f32) -> f32 {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	return math.min(w, h) / base
}

// ---------------------------------------------------------------------------
// Button: shadow + fill + black outline (lobby/shop/settings style)
// ---------------------------------------------------------------------------

draw_button :: proc(x, y, w, h, rx, thick, shx, shy: f32, fill: rl.Color, shadow: rl.Color) {
	fill_rounded(x+shx, y+shy, w, h, rx, shadow)
	fill_rounded(x, y, w, h, rx, fill)
	outline_rounded(x, y, w, h, rx, thick, rl.BLACK)
}

// ---------------------------------------------------------------------------
// Hit test (love rectangle containment) and random helpers
// ---------------------------------------------------------------------------

hit_rect :: proc(r: rl.Rectangle, x, y: f32) -> bool {
	return x >= r.x && x <= r.x + r.width && y >= r.y && y <= r.y + r.height
}

// random float in [0, 1) — love.math.random()
randf :: proc() -> f32 {
	return f32(rl.GetRandomValue(0, 1000000)) / 1000000.0
}
