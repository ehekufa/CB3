// Headless smoke test: ./cubic-battle --smoke
// Covers save/load roundtrip, shop logic, settings toggle, state loads,
// shooting, enemy kill + reward, player death, abilities (AZUM/NASTYA/NONE).
package main

import "core:fmt"
import "core:os"

smoke_fails: int

smoke_check :: proc(cond: bool, msg: string) {
	if cond {
		fmt.println(fmt.tprintf("  ok   %s", msg))
	} else {
		smoke_fails += 1
		fmt.println(fmt.tprintf("  FAIL %s", msg))
	}
}

smoke_reload_game :: proc() {
	// Force a real load transition: Lobby → Game
	state = .Lobby
	do_state_load()
	state = .Game
	do_state_load()
}

run_smoke :: proc() -> int {
	fmt.println("== Cubic Battle smoke test (headless) ==")
	smoke_fails = 0
	save_path = "smoke_data.txt"
	_ = os.remove(save_path)

	// --- T1: save/load roundtrip ---
	fmt.println("T1: save/load roundtrip")
	load_save()
	smoke_check(save_data.coins == 0, "default coins == 0")
	smoke_check(len(save_data.owned_skins) == 0, "default owned empty")
	smoke_check(save_data.equipped_skin == "NONE", "default equipped NONE")
	smoke_check(save_data.sfx_on == true, "default sfx on")

	save_data.coins = 123
	clear(&save_data.owned_skins)
	append(&save_data.owned_skins, "AZUM CUBE")
	append(&save_data.owned_skins, "NASTYA CUBE")
	save_data.equipped_skin = "NASTYA CUBE"
	save_data.sfx_on = false
	save_save()
	// wipe memory, then reload from file
	save_data.coins = 0
	clear(&save_data.owned_skins)
	save_data.equipped_skin = "NONE"
	save_data.sfx_on = true
	load_save()
	smoke_check(save_data.coins == 123, "coins roundtrip 123")
	smoke_check(len(save_data.owned_skins) == 2, "owned list has 2 entries")
	smoke_check(save_data.owned_skins[0] == "AZUM CUBE" && save_data.owned_skins[1] == "NASTYA CUBE",
		"owned entries match")
	smoke_check(save_data.equipped_skin == "NASTYA CUBE", "equipped roundtrip")
	smoke_check(save_data.sfx_on == false, "sfx off roundtrip (empty-line parse fix)")

	// --- T2: shop buy / equip / unequip / insufficient funds ---
	fmt.println("T2: shop logic")
	save_data.coins = 1000
	clear(&save_data.owned_skins)
	save_data.equipped_skin = "NONE"
	shop_load()
	smoke_check(shop_index == 0, "skin index reset on load")

	c, ch := shop_primary_action()
	shop_finish_action(c, ch)
	smoke_check(ch && save_data.coins == 500 && len(save_data.owned_skins) == 1 &&
		save_data.owned_skins[0] == "AZUM CUBE" && save_data.equipped_skin == "NONE",
		"buy AZUM CUBE: 1000 -> 500")

	c, ch = shop_primary_action()
	shop_finish_action(c, ch)
	smoke_check(ch && save_data.equipped_skin == "AZUM CUBE" && save_data.coins == 500,
		"equip AZUM CUBE")

	c, ch = shop_primary_action()
	shop_finish_action(c, ch)
	smoke_check(ch && save_data.equipped_skin == "NONE", "unequip")

	shop_index = 1 // NASTYA CUBE (350)
	save_data.coins = 100
	c, ch = shop_primary_action()
	shop_finish_action(c, ch)
	smoke_check(!ch && c == 100 && len(save_data.owned_skins) == 1,
		"insufficient funds: no purchase")

	shop_index = 1
	shop_next_skin()
	smoke_check(shop_index == 0, "next skin wraps")
	shop_index = 0
	shop_prev_skin()
	smoke_check(shop_index == 1, "prev skin wraps")

	// --- T3: settings sfx toggle + persistence ---
	fmt.println("T3: settings sfx toggle")
	// sfx currently off (from T1)
	toggle_sfx()
	smoke_check(save_data.sfx_on == true, "toggle flips off -> on")
	save_save()
	save_data.sfx_on = false
	load_save()
	smoke_check(save_data.sfx_on == true, "sfx persisted in file")

	// --- T4: every state load runs ---
	fmt.println("T4: state load transitions")
	states := [5]Game_State{.Lobby, .Game, .Shop, .Credits, .Settings}
	for s in states {
		state = s
		do_state_load()
		smoke_check(has_last_state && last_state == s, fmt.tprintf("load %s", state_str(s)))
	}

	// --- T5: shooting ---
	fmt.println("T5: shooting")
	state = .Game
	do_state_load()
	game_spawn_player_bullet(1, 0)
	smoke_check(len(game_bullets) == 1, "player bullet spawned")
	bx0 := game_bullets[0].x
	game_update(1.0 / 60)
	smoke_check(len(game_bullets) == 1 && game_bullets[0].x > bx0, "bullet moved forward")

	// --- T6: enemy spawn, kill, reward ---
	fmt.println("T6: enemy spawn / kill / reward")
	smoke_reload_game() // fresh game state
	smoke_check(!enemy_present, "no enemy after load")
	enemy_timer = ENEMY_RESPAWN
	game_update(1.0 / 60)
	smoke_check(enemy_present, "enemy spawned")
	game_update(1.0 / 60) // settles position (headless clamp -> (50,50))
	smoke_check(enemy_present, "enemy still alive")
	enemy_e.hp = 1
	// stationary player bullet exactly on the enemy (dir (1,0): dot == 0 -> no dodge)
	append(&game_bullets, Bullet{enemy_e.x, enemy_e.y, 0, 0, 1, 0, 3})
	coins_before := save_data.coins
	game_update(1.0 / 60)
	smoke_check(state == .Lobby, "state -> lobby after kill")
	smoke_check(save_data.coins == coins_before + 10, "coins +10 reward")
	smoke_check(!enemy_present, "enemy removed")
	saved_coins := save_data.coins
	save_data.coins = -1
	load_save()
	smoke_check(save_data.coins == saved_coins, "reward persisted to file")

	// --- T7: player death ---
	fmt.println("T7: player death")
	smoke_reload_game()
	cube.hp = 1
	append(&enemy_bullets, Bullet{cube.x, cube.y, 0, 0, 1, 0, 3})
	game_update(1.0 / 60)
	smoke_check(state == .Lobby, "state -> lobby after death")
	smoke_check(game_dead == true, "dead flag set")
	smoke_check(cube.hp == 0, "hp == 0")

	// --- T8: abilities ---
	fmt.println("T8: abilities")
	// AZUM CUBE: one-shot resurrection
	save_data.equipped_skin = "AZUM CUBE"
	smoke_reload_game()
	smoke_check(ability_available == true, "AZUM ability available on load")
	cube.hp = 1
	controls_press_ability()
	game_update(1.0 / 60)
	smoke_check(cube.hp == 5, "AZUM resurrects to 5 HP")
	smoke_check(resurrection_used == true, "resurrection consumed")
	smoke_check(ability_available == false, "AZUM ability hidden after use")

	// NASTYA CUBE: shield
	save_data.equipped_skin = "NASTYA CUBE"
	smoke_reload_game()
	smoke_check(ability_available == true, "NASTYA ability available on load")
	controls_press_ability()
	game_update(1.0 / 60)
	smoke_check(shield_active == true, "shield activated")
	smoke_check(shield_timer > 2.9 && shield_timer <= 3.0, "shield timer ~3s")
	smoke_check(shield_cooldown > 14.0 && shield_cooldown <= 15.0, "cooldown ~15s")
	smoke_check(ability_available == false, "ability hidden during shield")
	hp0 := cube.hp
	game_on_hit_player(1)
	smoke_check(cube.hp == hp0, "shield absorbs damage")
	shield_active = false
	shield_cooldown = 0
	game_update(1.0 / 60)
	smoke_check(ability_available == true, "available again after cooldown ends")

	// NONE: no ability
	save_data.equipped_skin = "NONE"
	smoke_reload_game()
	smoke_check(ability_available == false, "NONE has no ability")
	controls_press_ability()
	smoke_check(ability.triggered == false, "press ignored when unavailable")

	// --- cleanup ---
	fmt.println("== result ==")
	if smoke_fails == 0 {
		fmt.println("SMOKE OK")
	} else {
		fmt.println(fmtbuf("SMOKE FAILED: %d", smoke_fails))
	}
	_ = os.remove(save_path)
	return smoke_fails
}
