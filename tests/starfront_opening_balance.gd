extends "res://tests/six_ship_gameplay_simulation.gd"
## Strategic route probes: earlier space encounters assume victory and 15% Hull
## attrition; assaults assume victory. The boss uses the existing combat AI diagnostic, with the
## actual prepared deck/stats/modifier and exclusive mothership advantage.
const Expedition = preload("res://scripts/expedition_state.gd")
const Result = preload("res://scripts/combat/battle_result.gd")
const SECTOR_SEEDS = [1, 2, 5, 7, 9, 12, 16, 19, 23, 26, 31, 35, 38, 42, 67, 85]
const POLICIES = ["rush", "defensive", "liberation", "mixed"]

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args.size() > 2 or (args.size() == 2 and args[1] != "--threats"):
		push_error("Arguments: output JSONL path, optional --threats")
		quit(2)
		return
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	if output == null:
		push_error("Cannot write opening balance report")
		quit(2)
		return
	if args.size() == 2:
		for seed_value in SECTOR_SEEDS: output.store_line(JSON.stringify(threat_windows(seed_value)))
		output.close()
		quit()
		return
	var ships := [1, 2, 3, 0, 4, 5]
	for ship_index in ships:
		var seeds: Array = SECTOR_SEEDS if ship_index in [1, 2, 3] else [5, 19, 35, 67]
		for seed_value in seeds:
			var state := Expedition.new()
			state.start(ship_index, Config, seed_value, {}, Expedition.SkillProgress.GRID)
			var opening = state.preview_battle_setup(0)
			var fighter := diagnose(state, opening, seed_value * 37 + ship_index, false)
			output.store_line(JSON.stringify({"kind": "fighter", "seed": seed_value, "ship": state.ship().ship_name,
				"enemy": opening.enemy_profile.ship_name, "outcome": fighter.outcome, "hull": fighter.remaining_hull, "rounds": fighter.rounds}))
			for policy in POLICIES:
				var row := probe(ship_index, seed_value, policy)
				output.store_line(JSON.stringify(row))
				output.flush()
		print("Opening routes complete: ", Ships.PLAYERS[ship_index].ship_name)
	output.close()
	quit()

func threat_windows(seed_value: int) -> Dictionary:
	var state := Expedition.new()
	state.start(0, Config, seed_value, {}, Expedition.SkillProgress.GRID)
	var fleet = state.defense
	var fighter_eta := INF
	var missile_eta := INF
	var fighter_launch := INF
	for unit in fleet.units:
		if unit.mothership or not fleet.available(unit): continue
		fighter_eta = minf(fighter_eta, fleet.Routes.length(fleet._unit_path(unit)) / fleet._speed(unit))
	for key in fleet.invasion.planets:
		var post: Dictionary = fleet.invasion.planets[key]
		var origin: Vector3 = fleet.anchors[int(key)]
		origin += (fleet.home - origin).normalized() * 1.6
		missile_eta = minf(missile_eta, post.missile + fleet.Routes.length(fleet.navigation_path(origin, fleet.home)) / fleet.missiles.speed(fleet.tuning, fleet.invasion))
		fighter_launch = minf(fighter_launch, post.fighter)
	var integrity: Array = []
	for span in [15.0, 15.0, 15.0, 15.0]:
		state._advance_strategy(span, fleet.start, fleet.start, true, false)
		integrity.append(fleet.integrity)
	return {"seed": seed_value, "fighter_eta": fighter_eta, "missile_eta": missile_eta,
		"fighter_launch": fighter_launch, "integrity_15_30_45_60": integrity}

func probe(ship_index: int, seed_value: int, policy: String) -> Dictionary:
	var state := Expedition.new()
	state.start(ship_index, Config, seed_value, {}, Expedition.SkillProgress.GRID)
	var fleet = state.defense
	var clock := {"seconds": 0.0}
	state.defense_advanced.connect(func(event): clock.seconds += float(event.get("elapsed", 0.0)))
	var row := {"kind": "route", "seed": seed_value, "ship": state.ship().ship_name, "policy": policy, "layout": state.system_variation.get("archetype", ""),
		"battles": 0, "missiles": 0, "liberations": 0, "pois": 0, "repairs": 0, "upgrades": 0, "status": "route_limit"}
	for step in 90:
		if state.run_ended or fleet.failed():
			row.status = "home_lost"
			break
		settle_choices(state, row)
		if fleet.missiles.pending >= 0:
			if state.resolve_missile(fleet.missiles.pending, "direct"): row.missiles += 1
			continue
		if fleet.contact >= 0:
			var index: int = fleet.contact
			var setup = state.prepare_battle(index)
			if setup == null:
				row.status = "invalid_contact"
				break
			if fleet.unit_for(index).mothership:
				row.status = "boss_ready"
				row.start = setup.player_state.snapshot()
				row.advantage = setup.environment.get("mothership_advantage", "")
				row.modifier = setup.modifier
				row.enemy_start = setup.enemy_state.snapshot()
				var fight := diagnose(state, setup, seed_value * 37 + ship_index, false)
				row.boss_outcome = fight.outcome
				row.boss_rounds = fight.rounds
				var emp := diagnose(state, setup, seed_value * 37 + ship_index, true)
				row.emp_outcome = emp.outcome
				row.emp_rounds = emp.rounds
				break
			var result := contact_result(state, setup, index, row)
			if result == null: break
			if not state.record_battle(result):
				row.status = "invalid_result"
				break
			row.battles += 1
			state.active_battle = -1
			continue
		var player := fleet.point(state.navigation.position) as Vector3
		var index: int = choose_destination(state, row, player, float(clock.seconds))
		if not state.can_visit(index):
			row.status = "invalid_destination"
			break
		var destination: Vector3 = fleet.intercept_point(index, player) if not fleet.unit_for(index).is_empty() or fleet.missiles.active.has(index) else fleet.anchors[index]
		state.begin_travel(index)
		var path: PackedVector3Array = fleet.player_path(player, destination, index)
		for segment in range(1, path.size()):
			var at := path[segment]
			var event: Dictionary = state._advance_strategy(maxf(0.001, player.distance_to(at) * fleet.tuning.seconds_per_distance), player, at, false)
			player = event.position
			state.navigation.checkpoint_position(fleet.wire(player))
			if fleet.contact >= 0 or fleet.missiles.pending >= 0 or state.run_ended or event.get("target_lost", false): break
		if state.run_ended or fleet.contact >= 0 or fleet.missiles.pending >= 0: continue
		if fleet.anchors.has(index) and not fleet.missiles.active.has(index) and fleet.unit_for(index).is_empty() and player.distance_to(destination) < 0.1:
			state.arrive_destination(index)
			if state.can_assault(index):
				var won := assault_result(state, index)
				state.active_battle = index
				if state.record_planetary_result(index, won) and won: row.liberations += 1
			else:
				var choice := useful_approach(state, index)
				if choice >= 0 and state.resolve_approach(index, choice): row.pois += 1
		else: state.cancel_travel()
	row.merge({"seconds": clock.seconds, "integrity": fleet.integrity, "hull": state.hull, "capacity": state.hull_capacity(),
		"salvage": state.salvage, "skill_points": state.skills.earned, "skills_purchased": state.skills.purchased.size(),
		"occupied": fleet.invasion.planets.size(), "mothership_advancing": fleet.mothership_advancing})
	return row

# Historical strategic-only assumptions. The depth audit overrides both hooks.
func contact_result(state: Resource, _setup: RefCounted, index: int, _row: Dictionary) -> RefCounted:
	var result := Result.new()
	result.encounter_index = index
	result.system_number = state.system_number
	result.winner = "player"
	result.player_hull = maxi(1, state.hull - roundi(0.15 * state.hull_capacity()))
	result.battles_won = state.battles_won + 1
	return result

func assault_result(state: Resource, _index: int) -> bool:
	state.planetary_start_values()
	return true

func diagnose(state: Resource, setup: RefCounted, seed_value: int, emp: bool) -> Dictionary:
	return play_match(state.ship(), setup.enemy_profile, setup.modifier, seed_value,
		{"weights": {}, "allocation": "balanced", "emp": emp, "emp_bonus": setup.emp_requirement_bonus,
		"battle_setup": setup, "route_study": true, "use_setup_enemy_deck": true,
		"attack_advantage": setup.environment.get("mothership_advantage", "")})

func choose_destination(state: Resource, row: Dictionary, player: Vector3, elapsed: float) -> int:
	var fleet = state.defense
	var winner: int = fleet.mothership_index()
	var best := INF
	if row.policy == "liberation" and row.liberations < 2:
		for key in fleet.invasion.planets:
			var index := int(key)
			if fleet.invasion.planets[key].liberated: continue
			var cost: float = fleet.Routes.length(fleet.navigation_path(player, fleet.anchors[index]))
			if cost < best: best = cost; winner = index
		return winner
	if (row.policy == "defensive" and row.battles + row.missiles < 4 and elapsed < 36.0) or (row.policy == "mixed" and row.battles + row.missiles < 1):
		for unit in fleet.units:
			if unit.mothership or not fleet.available(unit): continue
			var cost: float = fleet._travel_distance(player, fleet.intercept_point(unit.encounter, player))
			if cost < best: best = cost; winner = unit.encounter
		for index in fleet.missiles.active:
			var cost: float = fleet._travel_distance(player, fleet.intercept_point(index, player)) * 0.65
			if cost < best: best = cost; winner = index
		if winner != fleet.mothership_index(): return winner
	if row.policy == "mixed" and row.pois == 0:
		for index in fleet.anchors:
			if index < 0 or not state.can_visit(index) or not state.planetary_post(index).is_empty() or useful_approach(state, index) < 0: continue
			var cost: float = fleet._travel_distance(player, fleet.anchors[index])
			if cost < best: best = cost; winner = index
	return winner

func useful_approach(state: Resource, index: int) -> int:
	var choices: Array = state.poi_approaches(index)
	var selected := -1
	var best := -INF
	for slot in choices.size():
		if not state.locked_reason(choices[slot]).is_empty(): continue
		var reward: Dictionary = choices[slot].get_meta("strategic_reward", {})
		var score := float(reward.get("salvage", 0)) * 0.25 + float(reward.get("hull", 0)) * 0.7
		if reward.has("production"): score += 12.0
		if reward.has("next_battle"): score += 8.0
		if reward.has("mothership"): score += 14.0
		score -= float(choices[slot].get_meta("strategic_seconds", 0.0))
		if score > best: selected = slot; best = score
	return selected

func settle_choices(state: Resource, row: Dictionary) -> void:
	for attempt in 8:
		if state.pending_choice == "upgrade" and not state.upgrade_candidates().is_empty():
			if state.choose_upgrade(state.upgrade_candidates().front().identity_key()): row.upgrades += 1
		elif state.pending_choice == "battle_reward": state.choose_battle_reward(false)
		elif state.pending_choice == "card" and not state.card_offers.is_empty(): state.choose_card(0)
		elif state.pending_choice in ["card_batch", "replace"]: state.decline_over_limit_reward()
		else: break
	if not state.pending_choice.is_empty(): return
	state.field_repairs_open = true
	var repair: int = state.field_repair_limit()
	if repair > 0 and state.field_repair(repair, state.service_revision): row.repairs += repair
	var nodes: Dictionary = state.SkillGraph.nodes()
	for point_index in state.skills.unspent:
		for id in nodes:
			var node: Dictionary = nodes[id]
			if node.effect not in ["stat", "production_choice"] or not state.skills.accessible(node, nodes): continue
			if state.purchase_skill(id, "reactor" if node.effect == "production_choice" else ""): break
	for entitlement in state.skills.upgrades:
		var cards: Array = state.upgrade_candidates()
		if cards.is_empty(): break
		var attack = cards.filter(func(card): return card.effects.has("damage"))
		if state.spend_card_upgrade((attack.front() if not attack.is_empty() else cards.front()).identity_key()): row.upgrades += 1
