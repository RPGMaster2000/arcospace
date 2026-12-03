extends "res://tests/persistent_balance_audit.gd"
## Paired old and new traps with identical pools, opponent profiles and seeds.
const OLD_COSTS := [5, 3, 7, 5, 5, 4, 3, 5, 4, 5, 4, 4]
const MODIFIERS := [0, 3, 4, 6]


func trap_pool(pool: Array, legacy: bool, level: int) -> Array[Resource]:
	var result: Array[Resource] = []
	for base in pool:
		if not base.effects.has("trap"):
			result.append(base)
			continue
		var card: Resource = base.with_upgrade(level)
		if legacy:
			var kind: String = card.effects.trap.kind
			card.effects = {"trap": {"kind": kind, "amount": Execution.Traps.PREVIOUS_AMOUNTS[kind] + 2 * level}}
			card.cost = OLD_COSTS[Cards.TRAP_CARDS.find(base)]
		result.append(card)
	return result


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(2)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	var count := int(args[1]) if args.size() > 1 else 16
	var selected := int(args[2]) if args.size() > 2 else -1
	var seed_offset := int(args[3]) if args.size() > 3 else 0
	var elite: Resource
	for profile in Config.enemy_ships + Ships.ENEMIES:
		if profile.enemy_rank == 1:
			elite = profile
			break
	assert(elite != null)
	for i in Ships.PLAYERS.size():
		if selected >= 0 and selected != i: continue
		for legacy in [true, false]:
			for level in [0, 2]:
				var player: Resource = Ships.PLAYERS[i].duplicate()
				player.starting_cards = trap_pool(player.starting_cards, legacy, level)
				for opponent in [Config.enemy_ships[0], elite, Config.progression.mandatory_boss_profile()]:
					var enemy: Resource = opponent.duplicate()
					var pool: Array = enemy.starting_cards if not enemy.starting_cards.is_empty() else Cards.BASE_CARDS
					enemy.starting_cards = trap_pool(Cards.enemy_trap_pool(pool, enemy), legacy, level)
					for kind in MODIFIERS:
						for seed_value in range(seed_offset + 1, seed_offset + count + 1):
							var options := {"weights": WEIGHTS[i], "allocation": "balanced", "emp": true,
								"expedition_pool": true, "cards": {}, "trap_study": true}
							var match_result := play_match(player, enemy, kind, seed_value, options)
							match_result.build = "baseline" if legacy else "candidate"
							match_result.trap_level = level
							output.store_line(JSON.stringify(match_result))
				output.flush()
			print("%s %s complete" % [Ships.PLAYERS[i].ship_name, "baseline" if legacy else "candidate"])
	output.close()
	quit()
