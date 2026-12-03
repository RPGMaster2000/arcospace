extends "res://tests/persistent_balance_audit.gd"
## Match the Phase 3 study's opponents, seeds, weather and builds. In both sets
## the opponent retains its merged Phase 3 pool, including the faction trap.
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	var count := int(args[1]) if args.size() > 1 else 10
	var first := int(args[2]) if args.size() > 2 else 0
	var stop := int(args[3]) if args.size() > 3 else Ships.PLAYERS.size()
	for i in range(first, stop):
		for enabled in [false, true]:
			var player: Resource = Ships.PLAYERS[i].duplicate()
			if not enabled:
				var prior: Array[Resource] = []
				prior.assign(player.starting_cards.map(
					func(card): return Cards.TACTICAL_STARTER_LEGACY.get(card.identity_key(), card)))
				player.starting_cards = prior
			for opponent in [Config.enemy_ships[0], Ships.ENEMIES.back(), Config.progression.mandatory_boss_profile()]:
				var enemy: Resource = opponent.duplicate()
				var pool: Array = enemy.starting_cards if not enemy.starting_cards.is_empty() else Cards.BASE_CARDS
				enemy.starting_cards = Cards.enemy_trap_pool(pool, enemy)
				for kind in [0, 3, 4]:
					for seed_value in range(1, count + 1):
						var options := {"weights": WEIGHTS[i], "allocation": "balanced", "emp": true,
							"expedition_pool": true, "cards": {}, "trap_study": true, "tactical_study": true}
						var match_result := play_match(player, enemy, kind, seed_value, options)
						match_result.tactical_decks = enabled
						output.store_line(JSON.stringify(match_result))
			output.flush()
	output.close()
	quit()
