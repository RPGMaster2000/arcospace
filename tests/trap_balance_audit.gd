extends "res://tests/persistent_balance_audit.gd"
## Same ships, opponents, environments and seeds, with either starter revision.
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	var count := int(args[1]) if args.size() > 1 else 12
	for i in Ships.PLAYERS.size():
		for enabled in [false, true]:
			var player: Resource = Ships.PLAYERS[i].duplicate()
			var previous: Array[Resource] = []
			previous.assign(player.starting_cards.map(
				func(card): return Cards.TACTICAL_STARTER_LEGACY.get(card.identity_key(), card)))
			player.starting_cards = previous
			if not enabled:
				var historical: Array[Resource] = []
				historical.assign(player.starting_cards.map(
					func(card): return Cards.TRAP_STARTER_LEGACY.get(card.identity_key(), card)))
				player.starting_cards = historical
			assert(player.starting_cards.filter(func(c): return c.effects.has("trap")).size() == (2 if enabled else 0))
			for opponent in [Config.enemy_ships[0], Ships.ENEMIES.back(), Config.progression.mandatory_boss_profile()]:
				var enemy: Resource = opponent.duplicate()
				var pool: Array = enemy.starting_cards if not enemy.starting_cards.is_empty() else Cards.BASE_CARDS
				var enemy_pool: Array[Resource] = []
				enemy_pool.assign(Cards.enemy_trap_pool(pool, enemy) if enabled else pool)
				enemy.starting_cards = enemy_pool
				for kind in [0, 3, 4]:
					for seed_value in range(1, count + 1):
						var options := {"weights": WEIGHTS[i], "allocation": "balanced", "emp": true,
							"expedition_pool": true, "cards": {}, "trap_study": enabled}
						var match_result := play_match(player, enemy, kind, seed_value, options)
						match_result.trap_decks = enabled
						output.store_line(JSON.stringify(match_result))
			output.flush()
	output.close()
	quit()
