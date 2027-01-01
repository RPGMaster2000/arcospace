extends "res://tools/combat_depth.gd"
## System 1 only. No session, save manager or developer launch.
const Pilot = preload("res://tools/strategy/pilot.gd")
const Economy = preload("res://tools/strategy/economy.gd")
const ROUTES = ["rush","home","liberate","explore","mixed"]
const HULL_ARMS = {"B":36, "C":40, "E":32}
const BUDGET_ARMS = {"D":"counter", "F":"invest", "G":"counter", "H":"repair"}
var driver: RefCounted
var shop: RefCounted

class StudyState extends "res://scripts/expedition_state.gd":
	var hull_profile: Resource

	func ship() -> Resource:
		return hull_profile if hull_profile != null else super.ship()

	func starting_discipline() -> String:
		return "titania" if hull_profile != null else super.starting_discipline()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 5 or args[1] not in ["A","B","C","D","E","F","G","H"]:
		printerr("output.jsonl A|B|C|D|E|F|G|H first_seed count max_rows")
		quit(2)
		return
	output = FileAccess.open(args[0], FileAccess.WRITE)
	if output == null:
		quit(2)
		return
	for sample in range(int(args[2]), int(args[2]) + int(args[3])):
		for t in Pilot.PROFILES.size():
			# One route and budget per tactic per map, every pair once in each block of 25.
			var r := (sample + t) % 5
			var spend: String = Economy.ORDERS.keys()[(floori(sample / 5.0) + 2 * t) % 5]
			for index in Ships.PLAYERS.size():
				if args[1] in ["C","E"] and index != Ships.TITANIA_INDEX: continue
				if args[1] in BUDGET_ARMS and spend != BUDGET_ARMS[args[1]]: continue
				_write(expedition(index, sample, args[1], Pilot.PROFILES.keys()[t], ROUTES[r], spend))
				if rows == int(args[4]):
					output.close()
					quit()
					return
		output.flush()
		print("Completed ", sample, " rows ", rows)
	output.close()
	quit()

func fresh(index: int, sample: int, arm: String) -> Resource:
	var s := StudyState.new()
	var experimental := index == Ships.TITANIA_INDEX and arm in HULL_ARMS
	var source: Resource = Ships.TITANIA_HULL if experimental else Ships.PLAYERS[index]
	if experimental:
		s.hull_profile = source.duplicate(false)
		s.hull_profile.hull_capacity = HULL_ARMS[arm]
	s.start(index, Config, sample, {}, Expedition.SkillProgress.GRID)
	assert(s.developer_test.is_empty() and s.opening_relief_active() and s.system_number == 1)
	assert(s.ship().signature_card == source.signature_card and s.player_pool() == source.starting_cards)
	assert(s.hull == (HULL_ARMS[arm] if experimental else source.hull_capacity))
	assert(s.starting_discipline() in s.skills.disciplines)
	var setup = s.preview_battle_setup(0)
	assert(setup.player_state.hull == s.hull and setup.player_cards == source.starting_cards)
	assert(setup.player_state.hull_capacity == s.hull)
	for key in Rules.RESOURCES + Rules.PRODUCTION + ["shields"]:
		assert(setup.player_state.get(key) == source.get(key))
	for key in Rules.RESOURCES + Rules.PRODUCTION + ["shields","ftl_turns","ftl_resistance"]:
		assert(s.ship().get(key) == source.get(key))
	for card in Cards.TITANIA_HULL_TEST_CARDS:
		assert((card in setup.player_cards) == experimental)
	assert(not experimental or setup.player_state.synthesizer == 3)
	return s

func expedition(index: int, sample: int, arm: String, tactic: String, route: String, spend: String) -> Dictionary:
	seed(sample)
	var s := fresh(index, sample, arm)
	var f = s.defense
	driver = Pilot.new(tactic, sample)
	var row := {"arm":arm,"seed":sample,"ship":s.ship().ship_name,"tactic":tactic,"route":route,"policy":spend,
		"start":s.hull,"signature":s.ship().signature_card.card_name,"layout":s.system_variation.get("archetype",""),
		"deck":s.player_pool().map(func(card): return card.identity_key()).hash(),
		"opponents":f.units.map(func(unit): return s.enemy_profile(s.encounters[unit.encounter]).ship_name),
		"status":"step_limit","seconds":0.0,"travel":0.0,"detour":0.0,"stops":0,"last_stop":-1,
		"battles":0,"boss":false,"cleanup":0,"missiles":0,"arrivals":0,"waves":0,"shots":0,"kills":0,
		"ground":[],"pois":0,"discoveries":{},"contacts":[],"cards":{},"rounds":0,"shields":0,
		"reserves":[0,0,0],"payments":[0,0,0],"charge":0,"disruptions":0,"emp":0,"sacrifice":0}
	shop = Economy.new(spend, driver, row)
	s.defense_advanced.connect(func(event):
		row.seconds += event.get("elapsed",0.0)
		row.arrivals += event.get("arrivals",0)
		row.waves += event.get("spawned",[]).size()
		for shot in event.get("missile_shots",[]):
			row.shots += 1
			row.kills += int(shot.destroyed))
	for step in 120:
		if f.failed() or s.run_ended:
			row.status = "home_lost"
			break
		shop.settle(s)
		if s.can_jump():
			row.status = "ftl"
			break
		if f.missiles.pending >= 0:
			var response := "direct"
			if s.production_upgrades.get("reactor",0) > 0: response = "precision"
			if s.modifier_value("emp_pulse_charge") > 0 and tactic != "emp": response = "emp"
			var ok: bool = s.resolve_missile(f.missiles.pending, response)
			assert(ok)
			row.missiles += 1
			continue
		if f.contact >= 0:
			if not contact(s, row, f.contact): break
			continue
		shop.field(s)
		var player: Vector3 = f.point(s.navigation.position)
		# D pays for the same countermeasure strategy but holds portable items in reserve.
		if arm != "D": shop.deploy(s, player)
		var goal := destination(s, row, player)
		if goal == -1:
			row.status = "no_target"
			break
		var before: float = row.seconds
		var arrived := travel(s, goal, player)
		row.travel += row.seconds - before
		if goal == s.SERVICE_INDEX: row.detour += row.seconds - before
		if not arrived: continue
		if goal == s.SERVICE_INDEX:
			shop.dock(s)
		elif s.can_assault(goal):
			var post: Dictionary = s.planetary_post(goal)
			var ground := _assault(s, s.planetary_start_values(), int(post.seed), driver.weights[6], int(post.deck), goal)
			row.ground.append([ground.outcome,ground.rounds,ground.secured,ground.lost,ground.orders[0],ground.discards[0]])
			if ground.outcome == "round_limit":
				row.status = "ground_limit"
				break
			s.active_battle = goal
			var ok: bool = s.record_planetary_result(goal, ground.outcome == "VICTORY")
			assert(ok)
		elif s.can_visit(goal) and s.encounters[goal].kind == "poi":
			var slot: int = shop.approach(s, goal)
			if slot < 0: continue
			var item: Resource = s.poi_approaches(goal)[slot]
			var ok: bool = s.resolve_approach(goal,slot)
			assert(ok)
			if s.run_ended: continue
			if item.salvage_cost > 0: shop.paid("discovery",item.salvage_cost)
			for key in item.get_meta("strategic_reward"): shop.count(row.discoveries,key)
			row.pois += 1
	row.merge({"integrity":f.integrity,"hull":s.hull,"capacity":s.hull_capacity(),"salvage":s.salvage,
		"points":s.skills.earned,"unspent":s.skills.unspent,"unused":{"turret":s.turret_inventory,
		"decoy":s.decoys,"ion":s.pulse_count("ion"),"disruption":s.pulse_count("disruption"),
		"shield":s.arsenal.shields,"upgrade":s.skills.upgrades}})
	return row

func destination(s: Resource, row: Dictionary, player: Vector3) -> int:
	var f = s.defense
	var boss: int = f.mothership_index()
	var active: bool = s.can_visit(boss)
	var urgent: bool = f.integrity < 40 or row.seconds > 65
	var targets := {}
	for unit in f.units:
		if unit.mothership or not f.available(unit): continue
		var weight: float = player.distance_to(unit.position)
		if row.route == "home": weight = 0.4 * weight + unit.position.distance_to(f.home)
		targets[unit.encounter] = weight
	for id in f.missiles.active:
		targets[id] = player.distance_to(f.missiles.position(f.missiles.active[id], f.home)) * (0.45 if row.route == "home" else 0.85)
	var nearest := -1
	for id in targets:
		if nearest < 0 or targets[id] < targets[nearest]: nearest = id
	if not urgent and shop.visit(s) and (row.route != "rush" or row.boss or s.hull < s.hull_capacity() * 0.7):
		return s.SERVICE_INDEX
	if not urgent and not row.boss:
		var mixed: bool = row.route == "mixed"
		var side := -1
		var best := INF
		if row.route in ["liberate","explore","mixed"]:
			for id in f.anchors:
				if id < 0 or not s.can_visit(id) or s.objective_locked(id): continue
				var cost := player.distance_to(f.anchors[id])
				if not s.planetary_post(id).is_empty():
					if not f.invasion.can_assault(id) or row.ground.size() >= (1 if mixed else 2) or row.route == "explore": continue
				elif row.route == "liberate" or row.pois >= (1 if mixed else 3) or s.encounters[id].kind != "poi" or shop.approach(s,id) < 0: continue
				if cost < best:
					best = cost
					side = id
			if side >= 0 and (not mixed or nearest < 0 or best < targets[nearest] * 1.25): return side
		if row.route == "home" and nearest >= 0 and row.battles + row.missiles < 4: return nearest
		if mixed and nearest >= 0 and targets[nearest] < 12: return nearest
	return boss if active else nearest

func travel(s: Resource, goal: int, player: Vector3) -> bool:
	var f = s.defense
	assert(s.can_navigate() and s.can_visit(goal))
	var at: Vector3 = s.navigation_destination(goal, player, f.anchors.get(goal, player))
	s.begin_travel(goal)
	var path: PackedVector3Array = f.player_path(player, at, goal)
	for segment in range(1,path.size()):
		var end := path[segment]
		for part in s.travel_speed_profile(player.distance_to(end)):
			var event: Dictionary = s._advance_strategy(maxf(0.001, part.x * f.tuning.seconds_per_distance / part.y),
				player, player.move_toward(end, part.x), false)
			player = event.position
			s.navigation.checkpoint_position(f.wire(player))
			if f.contact >= 0 or f.missiles.pending >= 0 or s.run_ended or f.complete or event.target_lost: return false
	if f.anchors.has(goal) and player.distance_to(at) < 0.1:
		s.arrive_destination(goal)
		return true
	s.cancel_travel()
	return false

func _pilot(cards: Array, actor: Dictionary, target: Dictionary, context: Dictionary) -> Dictionary:
	return driver.choose(cards, actor, target, context)

func contact(s: Resource, row: Dictionary, index: int) -> bool:
	var f = s.defense
	if not s.contact_countermeasures(index).is_empty():
		f.contact_response = 0 if row.tactic in ["emp","guard","adaptive"] else 1
	if s.arsenal.shields > 0: shop.count(row.uses,"shield",s.arsenal.shields)
	var setup = s.prepare_battle(index)
	assert(setup.player_profile == s.ship() and setup.player_cards == s.player_pool())
	assert(setup.player_state.hull_capacity == s.hull_capacity())
	var battle_seed: int = row.seed * 101 + index
	var audit := {"weights":{}, "emp":false, "emp_policy":driver.emp,"allocate":driver.allocate,
		"emp_bonus":setup.emp_requirement_bonus,"battle_setup":setup,"route_study":true,
		"permanent_capacity":s.hull_capacity(),"support":setup.environment.get("friendly_support",{}),
		"use_setup_enemy_deck":true,"attack_advantage":setup.environment.get("mothership_advantage",""),
		"tactical_study":true,"cards":{},"enemy_cards":{},"pilot":_pilot}
	var battle := play_match(s.ship(), setup.enemy_profile, setup.modifier, battle_seed, audit)
	var boss: bool = f.unit_for(index).mothership
	row.contacts.append([index,battle.enemy,battle.outcome,battle.rounds,battle.remaining_hull,boss,setup.modifier])
	row.cleanup += int(s.command_collapse(index))
	row.battles += 1
	row.rounds += battle.rounds
	row.shields += battle.final_shields[0]
	row.charge += battle.charge
	row.disruptions += battle.emp_disruptions
	for i in 3:
		row.reserves[i] += battle.reserves[i]
		row.payments[i] += battle.flows[0].spent[i]
	shop.count(row.uses,"support",battle.support_hits)
	for item in audit.cards.values():
		var stats: Array = row.cards.get(item.name,[0,0,0,0])
		for i in 4: stats[i] += item.get(["drawn","played","discarded","upgraded"][i],0)
		row.cards[item.name] = stats
		row.sacrifice += item.get("sacrifice",0)
	if battle.outcome.ends_with("_limit"):
		row.status = battle.outcome
		return false
	var result := Result.new()
	result.encounter_index = index
	result.system_number = s.system_number
	result.escaped_by_ftl = battle.outcome == "emp_escape"
	var won: bool = result.escaped_by_ftl or battle.outcome.begins_with("win_")
	result.winner = "player" if won else ("draw" if battle.outcome.begins_with("draw") else "enemy")
	result.player_hull = battle.remaining_hull
	result.battles_won = s.battles_won + int(won)
	result.earned_tactical = won and result.player_hull > setup.player_state.hull
	result.earned_strategic = won and battle.production.reduce(_sum) > battle.enemy_production.reduce(_sum)
	var ok: bool = s.record_battle(result)
	assert(ok)
	s.active_battle = -1
	row.emp += int(result.escaped_by_ftl)
	if not won: row.status = battle.outcome
	elif boss: row.boss = true
	return won
