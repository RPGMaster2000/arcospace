extends "res://tools/skill_progression_audit.gd"
## Paired treatment study. Every row uses legal builds, identical draw and
## environment seeds, and the same combat and Overdrive resolver as the board.
const EnemyDevelopment = Expedition.EnemyDevelopment
const PLANS := [
	["starter", 0, 1, 0], ["early", 4, 1, 1], ["minimal", 10, 2, 2],
	["cross", 20, 3, 3], ["minimal", 20, 4, 2], ["late", 40, 5, 4],
	["late", 60, 7, 4], ["late", 96, 9, 4],
]
const TREATMENTS := ["baseline", "statistics", "upgrades", "decks", "doctrines", "tactics", "passives", "overdrive"]


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else "user://enemy_development_audit.json"
	var runs: int = maxi(1, int(args[1])) if args.size() > 1 else 2
	var included: Array = TREATMENTS if args.size() < 3 else Array(args[2].split(","))
	var rosters := [[], [], []]
	for ship in Config.enemy_ships + Ships.ENEMIES + Expedition.Doctrines.Catalog.ships(Config) + [Config.progression.mandatory_boss_profile()]:
		if not ship in rosters[ship.enemy_rank]: rosters[ship.enemy_rank].append(ship)
	var records: Array[Dictionary] = []
	for ship_index in Ships.PLAYERS.size():
		for i in PLANS.size():
			var plan: Array = PLANS[i]
			var expedition := _build(ship_index, plan[0], {"nodes": plan[1], "system": plan[2], "preset": plan[3]})
			for rank in rosters.size():
				var pool: Array = rosters[rank]
				for sample in runs:
					var seed_value := 75551 + sample + rank * 103 + i * 1301
					var base: Resource = pool[(ship_index * 3 + i + sample) % pool.size()]
					var kind: int = [0, 3, 5, 6, 4, 1][(sample + i + rank) % 6]
					var faction := EnemyDevelopment.Doctrines.faction_for(base, "")
					var doctrine: String = EnemyDevelopment.Doctrines.select(seed_value).get(faction, "")
					for treatment in TREATMENTS.size():
						if TREATMENTS[treatment] not in included: continue
						var policies := ["balanced", "aggressive", "defensive", "economic", "defensive", "aggressive"]
						var data: Dictionary = AuditPolicies[policies[ship_index]].duplicate(true)
						data.trap_study = true
						data.tactical_study = true
						data.skill_study = true
						data.track_effects = true
						data.enemy_development = true
						data.cards = {}
						data.enemy_cards = {}
						data.emp = sample % 2 == 1
						var enemy: Resource
						var developed := {}
						if treatment == 0:
							enemy = Config.progression.developed_enemy(Config.progression.scaled_enemy(base, plan[2]), plan[2])
							data.battle_setup = expedition.prepare_battle(-1, enemy)
							data.battle_setup.enemy_cards = Expedition.Deck.Cards.enemy_trap_pool(
								Expedition.Deck.enemy_pool(enemy, plan[2], true), enemy)
							data.use_setup_enemy_deck = true
						else:
							developed = EnemyDevelopment.develop(base, plan[2], rank, faction, doctrine, seed_value, true, mini(6, treatment))
							enemy = EnemyDevelopment.battle_profile(base, developed)
							data.battle_setup = expedition.prepare_battle(-1, enemy)
							data.battle_setup.enemy_cards = EnemyDevelopment.battle_cards(developed)
							data.battle_setup.enemy_draw_rates = Vector2(developed.tier_two, developed.tier_three)
							data.battle_setup.enemy_state.skill_passives = developed.passives
							if treatment == 7 and plan[2] > 1:
								var stats: Dictionary = data.battle_setup.player_state.snapshot()
								var best := 0
								for j in Rules.PRODUCTION.size():
									if stats[Rules.PRODUCTION[j]] > stats[Rules.PRODUCTION[best]]: best = j
								data.overdrive_link = Rules.RESOURCES[best]
						var record := play_match(expedition.ship(), enemy, kind, seed_value, data)
						record.treatment = TREATMENTS[treatment]
						record.system = plan[2]
						record.build = plan[0]
						record.nodes = expedition.skills.purchased.size()
						record.disciplines = expedition.skills.disciplines.duplicate()
						record.bonuses = expedition.skill_bonuses()
						record.faction = faction
						record.doctrine = doctrine
						record.profile = base.resource_path
						record.plan = i
						record.link = data.get("overdrive_link", "")
						records.append(record)
		print("Completed paired enemy development trials for " + Ships.PLAYERS[ship_index].ship_name)
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write " + output)
		quit(1)
		return
	file.store_string(JSON.stringify({"treatments": TREATMENTS, "matches": records, "trials_per_rank": runs}))
	quit()
