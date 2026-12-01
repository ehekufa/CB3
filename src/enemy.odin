// Enemy cube: wander/chase/attack/retreat/dodge AI, shooting.
// Direct port of enemy.lua.
package main

import rl "vendor:raylib"
import "core:math"

ENEMY_SIZE :: 55
ENEMY_SPEED :: 140
ENEMY_SIGHT :: 650
ENEMY_SHOOT_RANGE :: 450
ENEMY_KEEP_DIST :: 150
ENEMY_MAX_HP :: 10
ENEMY_RESPAWN :: 2
ENEMY_SHOOT_CD :: 1.2
ENEMY_BULLET_SPEED :: 220
DODGE_CHANCE :: 0.3
DODGE_COOLDOWN :: 0.8
MAX_DODGE_TIME :: 0.5
DANGER_THRESHOLD :: 200

Enemy_State :: enum { Wander, Chase, Attack, Retreat, Dodge }

Enemy :: struct {
	x, y:          f32,
	hp, hit:       f32,
	angle:         f32,
	state:         Enemy_State,
	wander_t:      f32,
	wander_dx:     f32,
	wander_dy:     f32,
	shoot_t:       f32,
	strafe_dir:    f32,
	dodge_cooldown: f32,
	is_dodging:    bool,
	dodge_time:    f32,
	dodge_dir_x:   f32,
	dodge_dir_y:   f32,
	dodge_speed:   f32,
}

enemy_e: Enemy
enemy_present: bool
enemy_timer: f32
enemy_bullets: [dynamic]Bullet

enemy_load :: proc() {
	game_ensure_textures() // enemy uses player.png (nearest filter), shared texture
}

enemy_reset :: proc() {
	enemy_present = false
	enemy_timer = 0
	clear(&enemy_bullets)
}

enemy_spawn_bullet :: proc(x, y, dx, dy: f32) {
	append(&enemy_bullets, Bullet{x, y, dx*ENEMY_BULLET_SPEED, dy*ENEMY_BULLET_SPEED, dx, dy, 3})
}

enemy_spawn :: proc(px, py: f32) {
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	min_r := math.min(w, h) * 0.30
	max_r := math.min(w, h) * 0.45
	a := randf() * math.PI * 2
	dist := min_r + randf()*(max_r-min_r)
	strafe := f32(-1)
	if randf() > 0.5 {
		strafe = 1
	}
	enemy_e = Enemy{
		x = px + math.cos(a)*dist,
		y = py + math.sin(a)*dist,
		hp = ENEMY_MAX_HP,
		hit = 0,
		angle = 0,
		state = .Wander,
		wander_t = 0,
		wander_dx = 0,
		wander_dy = 0,
		shoot_t = ENEMY_SHOOT_CD * 0.5,
		strafe_dir = strafe,
		dodge_cooldown = 0,
		is_dodging = false,
		dodge_time = 0,
		dodge_dir_x = 0,
		dodge_dir_y = 0,
		dodge_speed = 300,
	}
	enemy_present = true
}

// player_bullets is passed in the original; here it is the package-global
// game_bullets (the same object) so ordered_remove updates the real length.
enemy_update :: proc(dt, px, py: f32) -> bool {
	// Enemy bullets update
	for i := len(enemy_bullets) - 1; i >= 0; i -= 1 {
		b := &enemy_bullets[i]
		b.x += b.vx * dt
		b.y += b.vy * dt
		b.life -= dt
		if b.life <= 0 {
			ordered_remove(&enemy_bullets, i)
		}
	}

	if !enemy_present {
		enemy_timer += dt
		if enemy_timer >= ENEMY_RESPAWN {
			enemy_timer = 0
			enemy_spawn(px, py)
		}
		return false
	}

	e := &enemy_e
	e_x, e_y := e.x, e.y
	dx := px - e_x
	dy := py - e_y
	dist := math.sqrt(dx*dx + dy*dy) + 0.0001
	nx, ny := dx/dist, dy/dist

	// Dodge timers
	if e.dodge_cooldown > 0 {
		e.dodge_cooldown -= dt
	}
	if e.is_dodging {
		e.dodge_time -= dt
		if e.dodge_time <= 0 {
			e.is_dodging = false
			e.dodge_cooldown = DODGE_COOLDOWN
		}
	}
	// Dodge decision
	if !e.is_dodging && e.dodge_cooldown <= 0 {
		closest_i := -1
		closest_dist_sq := f32(DANGER_THRESHOLD * DANGER_THRESHOLD)
		for i in 0..<len(game_bullets) {
			b := game_bullets[i]
			bx := b.x - e_x
			by := b.y - e_y
			dist_sq := bx*bx + by*by
			if dist_sq < closest_dist_sq {
				// (original: dir fields are always present, so the else
				//  branch — bullet without direction — never runs)
				if b.dir_x*bx + b.dir_y*by > 0 {
					closest_dist_sq = dist_sq
					closest_i = i
				}
			}
		}
		if closest_i >= 0 {
			b := game_bullets[closest_i]
			bx := b.x - e_x
			by := b.y - e_y
			dist_factor := 1 - math.sqrt(closest_dist_sq)/f32(DANGER_THRESHOLD)
			dodge_chance := math.min(0.9, DODGE_CHANCE*(1+dist_factor*0.5))
			if randf() < dodge_chance {
				cross := b.vx*by - b.vy*bx
				if cross > 0 {
					e.dodge_dir_x = b.vy
					e.dodge_dir_y = -b.vx
				} else {
					e.dodge_dir_x = -b.vy
					e.dodge_dir_y = b.vx
				}
				d_len := math.sqrt(e.dodge_dir_x*e.dodge_dir_x + e.dodge_dir_y*e.dodge_dir_y) + 0.0001
				e.dodge_dir_x /= d_len
				e.dodge_dir_y /= d_len
				e.is_dodging = true
				e.dodge_time = MAX_DODGE_TIME
				e.dodge_cooldown = DODGE_COOLDOWN
				if randf() > 0.5 {
					e.strafe_dir = 1
				} else {
					e.strafe_dir = -1
				}
			}
		}
	}

	if e.is_dodging {
		e.state = .Dodge
		e.x += e.dodge_dir_x * e.dodge_speed * dt
		e.y += e.dodge_dir_y * e.dodge_speed * dt
	} else {
		// State selection
		if dist < ENEMY_SIGHT {
			if dist < ENEMY_KEEP_DIST {
				e.state = .Retreat
			} else if dist < ENEMY_SHOOT_RANGE {
				e.state = .Attack
			} else {
				e.state = .Chase
			}
		} else {
			e.state = .Wander
		}

		switch e.state {
		case .Chase:
			e.x += nx * ENEMY_SPEED * dt
			e.y += ny * ENEMY_SPEED * dt
		case .Retreat:
			e.x -= nx * ENEMY_SPEED * dt
			e.y -= ny * ENEMY_SPEED * dt
		case .Attack:
			s_dx := -ny * e.strafe_dir
			s_dy := nx * e.strafe_dir
			e.x += s_dx * ENEMY_SPEED * 0.4 * dt
			e.y += s_dy * ENEMY_SPEED * 0.4 * dt
			e.shoot_t -= dt
			if e.shoot_t <= 0 {
				e.shoot_t = ENEMY_SHOOT_CD
				spread := (randf() - 0.5) * 0.2
				angle := math.atan2(dy, dx) + spread
				enemy_spawn_bullet(e.x, e.y, math.cos(angle), math.sin(angle))
				if randf() > 0.7 {
					e.strafe_dir = -e.strafe_dir
				}
			}
		case .Wander:
			e.wander_t -= dt
			if e.wander_t <= 0 {
				e.wander_t = 1.5 + randf()*2.5
				a := randf() * math.PI * 2
				e.wander_dx = math.cos(a)
				e.wander_dy = math.sin(a)
			}
			e.x += e.wander_dx * ENEMY_SPEED * 0.25 * dt
			e.y += e.wander_dy * ENEMY_SPEED * 0.25 * dt
		case .Dodge:
			break
		}
	}

	// Stay in bounds
	w := f32(rl.GetScreenWidth())
	h := f32(rl.GetScreenHeight())
	margin := f32(50)
	e.x = math.max(margin, math.min(w-margin, e.x))
	e.y = math.max(margin, math.min(h-margin, e.y))

	e.angle = math.atan2(dy, dx) + math.PI/2
	e.hit = math.max(0, e.hit - dt*3)

	// Player bullets vs enemy
	e_hp := e.hp
	for i := len(game_bullets) - 1; i >= 0; i -= 1 {
		b := &game_bullets[i]
		bx := b.x - e.x
		by := b.y - e.y
		if bx*bx+by*by <= (ENEMY_SIZE*0.55)*(ENEMY_SIZE*0.55) {
			e_hp -= 1
			e.hit = 1
			ordered_remove(&game_bullets, i)
			if e_hp <= 0 {
				enemy_present = false
				return true
			}
		}
	}
	e.hp = e_hp
	return false
}

enemy_draw_bullets :: proc() {
	for b in enemy_bullets {
		fill_circle(b.x, b.y, 8, rgba(1, 0.2, 0.2, 1))
	}
}

enemy_draw :: proc() {
	if !enemy_present {
		return
	}
	e := &enemy_e
	// Shadow
	draw_cube_sprite(tex_player, e.x+6, e.y+8, e.angle, rgba(0, 0, 0, 0.4))
	// Enemy uses player.png tinted with red hit-flash (LÖVE setDefaultFilter nearest)
	t := e.hit
	draw_cube_sprite(tex_player, e.x, e.y, e.angle, rgba(1, 1-t*0.8, 1-t*0.8, 1))
}
