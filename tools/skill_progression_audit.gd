extends "res://tests/six_ship_gameplay_simulation.gd"
## Matched resolver matches against fixed enemy profiles and a separate reward-cadence trace.
const Expedition = preload("res://scripts/expedition_state.gd")
const AuditPolicies = preload("res://tests/combat_balance_audit.gd").POLICIES
const Catalog = Expedition.SkillGraph.Catalog
const POWER_CORE := "universal/U14"
const BUILDS := {
	"baseline": {"nodes": 0, "system": 1, "preset": 0},
	"early": {"nodes": 4, "system": 1, "preset": 1},
	"specialized": {"nodes": 13, "system": 1, "preset": 2},
	"universal": {"nodes": 13, "system": 1, "preset": 0},
	"cross": {"nodes": 20, "system": 3, "preset": 3},
	"minimal": {"nodes": 9, "system": 3, "preset": 2},
	"late": {"nodes": 43, "system": 8, "preset": 4},
}


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var output: String = args[0] if not args.is_empty() else "user://skill_progression_audit.json"
	var runs: int = maxi(1, int(args[1])) if args.size() > 1 else 4
	var encounters := [Ships.ENEMIES[0], Ships.ENEMIES[2], Config.progression.mandatory_boss_profile()]
	var records: Array[Dictionary] = []
	for ship_index in Ships.PLAYERS.size():
		for build in BUILDS:
			var plan: Dictionary = BUILDS[build]
			var expedition := _build(ship_index, build, plan)
			var policy: String = ["balanced", "aggressive", "defensive", "economic", "defensive", "aggressive"][ship_index]
			var data: Dictionary = AuditPolicies[policy].duplicate(true)
			data.trap_study = true
			data.tactical_study = true
			data.skill_study = true
			data.loot = {"owned": expedition.owned_cards().size(), "equipped": expedition.player_pool().size()}
			data.rarity_policy = {"chance": 0.06, "locked": 4, "enemy_chance": 0.04}
			for base in encounters:
				var enemy: Resource = Config.progression.developed_enemy(Config.progression.scaled_enemy(base, plan.system), plan.system)
				data.battle_setup = expedition.prepare_battle(-1, enemy)
				data.cards = {}
				for sample in runs:
					data.emp = sample % 4 == 3
					var seed_value := 6100 + sample
					var kind: int = [0, 3, 6, 4][sample % 4]
					var record := play_match(expedition.ship(), enemy, kind, seed_value, data)
					record.build = build
					record.system = plan.system
					record.nodes = expedition.skills.purchased.size()
					record.disciplines = expedition.skills.disciplines.duplicate()
					record.bonuses = expedition.skill_bonuses()
					record.owned = data.loot.owned
					record.equipped = data.loot.equipped
					records.append(record)
				records.append({"build": build, "player": expedition.ship().ship_name, "enemy": enemy.ship_name, "cards": data.cards})
		print("Completed progression balance samples for " + Ships.PLAYERS[ship_index].ship_name)
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write " + output)
		quit(1)
		return
	file.store_string(JSON.stringify({"cadence": _cadence(), "matches": records}))
	file.close()
	quit()


func _build(ship_index: int, build: String, plan: Dictionary) -> Resource:
	var rules := Config.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	rules.log_rolls = false
	var expedition := Expedition.new()
	expedition.start(ship_index, rules, 69501 + ship_index, {}, Expedition.SkillProgress.GRID)
	expedition.system_number = plan.system
	expedition.grant_skill_points(plan.nodes)
	var graph := Expedition.SkillGraph.nodes()
	var preferred_region: String = "universal" if build == "universal" else expedition.starting_discipline()
	for index in plan.nodes:
		var opportunities: int = expedition.skills.pending_disciplines
		if plan.preset >= 3 and opportunities > 0:
			var candidates: Array = Expedition.SkillProgress.SHIP_DISCIPLINES.filter(func(id): return id not in expedition.skills.disciplines)
			if not candidates.is_empty():
				preferred_region = candidates[0]
				expedition.unlock_discipline(preferred_region)
		var available: Array = graph.values().filter(func(node): return expedition.skills.accessible(node, graph))
		var preferred: Array = available.filter(func(node): return node.region == preferred_region)
		if preferred.is_empty():
			preferred = available
		if preferred.is_empty():
			break
		var choice: Dictionary = preferred[0] if build in ["baseline", "early", "cross", "late"] else preferred[-1]
		expedition.purchase_skill(choice.id, "reactor" if choice.id == POWER_CORE else "")
	var placed := 0
	for tier in [2, 1, 3]:
		for card in expedition.player_pool():
			if card.tier == tier and placed < plan.nodes:
				placed += int(expedition.spend_card_upgrade(card.identity_key()))
	return expedition


func _cadence() -> Dictionary:
	var paths := {"minimal": ["standard", "standard", "boss"],
		"thorough": ["standard", "standard", "discovery", "elite", "discovery",
			"chasedown", "exceptional", "elite", "emp", "boss"]}
	var reward := {"standard": Config.standard_upgrades, "elite": Config.elite_upgrades,
		"boss": Config.boss_upgrades, "chasedown": Config.chasedown_upgrades, "emp": 0,
		"discovery": Config.ordinary_discovery_sp, "exceptional": Config.exceptional_discovery_sp}
	var result := {}
	for path in paths:
		var legacy := 0
		var modern := 0
		var trace := []
		for system in range(1, 9):
			for event in paths[path]:
				modern += int(reward[event])
				if event not in ["discovery", "exceptional"]:
					legacy += int(reward[event])
				trace.append({"system": system, "event": event, "legacy": legacy, "sp": modern})
			modern += Config.system_completion_sp
			trace.append({"system": system, "event": "system_complete", "legacy": legacy, "sp": modern})
		result[path] = trace
	return result
