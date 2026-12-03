extends "res://tests/six_ship_gameplay_simulation.gd"
## Paired pre-Phase 2A and Phase 2A starter pools, using the same seeds and policies.

const MATCH_MODIFIERS = [0, 2, 3, 4, 6, 7]
const WEIGHTS = [
	{"damage":1.4,"resources":0.55}, {"damage":2.1,"play_again":1.8},
	{"hull":2.0,"shields":0.85}, {"resources":0.85,"production":5.0},
	{"shields":1.2,"resources":0.50}, {"disruption":0.95,"damage":1.25}
]


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 3:
		push_error("Provide output JSONL path, optional seed count and optional ship index")
		quit(2)
		return
	var count := int(args[1]) if args.size() > 1 else 12
	var selected := int(args[2]) if args.size() > 2 else -1
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null or count < 1 or selected < -1 or selected >= Ships.PLAYERS.size():
		quit(2)
		return
	var enemies: Array = []
	for rank in range(2):
		for enemy in Config.enemy_ships + Ships.ENEMIES:
			if enemy.enemy_rank == rank:
				enemies.append(enemy)
				break
	enemies.append(Config.progression.mandatory_boss_profile())
	assert(enemies.size() == 3)
	var match_count := 0
	var effect_ids := Cards.PERSISTENT_STARTER_CARDS.map(func(card): return card.identity_key())
	for index in Ships.PLAYERS.size():
		if selected >= 0 and index != selected: continue
		var ship: Resource = Ships.PLAYERS[index].duplicate()
		var phase_two_pool: Array[Resource] = []
		phase_two_pool.assign(ship.starting_cards.map(func(item):
			var prior: Resource = Cards.TACTICAL_STARTER_LEGACY.get(item.identity_key(), item)
			return Cards.TRAP_STARTER_LEGACY.get(prior.identity_key(), prior)))
		ship.starting_cards = phase_two_pool
		var legacy: Resource = ship.duplicate()
		var old_pool: Array[Resource] = []
		old_pool.assign(ship.starting_cards.map(
			func(item): return Cards.PERSISTENT_STARTER_LEGACY.get(item.identity_key(), item)))
		legacy.starting_cards = old_pool
		assert(legacy.starting_cards != ship.starting_cards)
		for build in ["phase1", "phase2a"]:
			var metrics := {}
			var options := {"weights":WEIGHTS[index],"allocation":"balanced","emp":false,
				"expedition_pool":true,"cards":metrics,"track_effects":true,"starter_effect_ids":effect_ids}
			for enemy in enemies:
				for kind in MATCH_MODIFIERS:
					for seed_value in range(1, count + 1):
						var result := play_match(legacy if build == "phase1" else ship, enemy, kind, seed_value, options)
						result.type = "match"
						result.build = build
						file.store_line(JSON.stringify(result))
						match_count += 1
			file.store_line(JSON.stringify({"type":"cards","build":build,"ship":ship.ship_name,"cards":metrics}))
			file.flush()
			print("%s %s: %d cumulative battles" % [ship.ship_name, build, match_count])
	file.store_line(JSON.stringify({"type":"complete","matches":match_count,"modifiers":MATCH_MODIFIERS,
		"seed_count":count,"source_revision":source_revision()}))
	file.close()
	quit()
