extends "res://tests/starfront_opening_balance.gd"
## Offline paired audit. The player policy stays independent of enemy_ai.gd.
const Lanes = preload("res://scripts/prototypes/planetary_lanes.gd")
const Vanguard = preload("res://ships/enemy/marauder_vanguard.tres")
const STYLES = {
	"mixed": "balanced", "attack": "offense", "defend": "defense",
	"supply": "systems", "trap": "balanced",
}
const FRONTS = ["pass", "focus", "pair", "spread", "support"]
const STAGES = ["opening", "raider", "fortress", "elite", "boss"]
var output: FileAccess
var style := "mixed"
var rows := 0


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or args[1] not in ["space", "ground", "route", "growth", "liberation"] or int(args[2]) < 1 or int(args[3]) < 1:
		printerr("Expected output.jsonl space|ground|route|growth|liberation first_seed count")
		quit(2)
		return
	output = FileAccess.open(args[0], FileAccess.WRITE)
	if output == null:
		quit(2)
		return
	for sample in range(int(args[2]), int(args[2]) + int(args[3])):
		for ship_index in Ships.PLAYERS.size():
			var state := Expedition.new()
			state.start(ship_index, Config, sample, {}, Expedition.SkillProgress.GRID)
			if args[1] == "space":
				for stage in STAGES:
					if stage == "elite": _upgrades(state)
					var setup = state.preview_battle_setup(0)
					match stage:
						"raider":
							setup = state.preview_battle_setup(-1, Ships.ENEMIES[3])
							setup.modifier = 2
						"fortress": setup = state.preview_battle_setup(-1, Ships.ENEMIES[1])
						"elite": setup = state.preview_battle_setup(-1, Vanguard)
						"boss": setup = state.preview_battle_setup(state.defense.mothership_index())
					_space(state, setup, sample, stage)
			elif args[1] == "growth":
				# Hold opponents fixed while changing only the three player upgrades.
				for level in 2:
					if level: _upgrades(state)
					_space(state, state.preview_battle_setup(-1, Ships.ENEMIES[1]), sample, "fortress")
					_space(state, state.preview_battle_setup(-1, Vanguard), sample, "elite")
			elif args[1] == "ground":
				for level in 2:
					if level: _upgrades(state)
					for policy in FRONTS:
						var row := _assault(state, state.preview_battle_setup(0).player_state.snapshot(), sample, policy)
						row.level = level
						_write(row)
			elif args[1] == "liberation":
				_write(probe(ship_index, sample, "liberation"))
			else:
				for route in ["rush", "mixed", "defensive"]:
					_write(probe(ship_index, sample, route))
		output.flush()
		print("Completed seed ", sample, " rows ", rows)
	output.close()
	quit()


func _space(state: Resource, setup: RefCounted, sample: int, stage: String) -> void:
	for policy in STYLES:
		style = policy
		var row := _fight(state, setup, sample, false)
		row.stage = stage
		row.policy = style
		_write(row)


func _write(data: Dictionary) -> void:
	output.store_line(JSON.stringify(data))
	rows += 1


func _upgrades(state: Resource) -> void:
	# Controlled loadout, separate from actual earned upgrades in the route probe.
	for role in ["offense", "defense", "systems"]:
		state.start_upgrade_event(1)
		var choices: Array = state.upgrade_candidates()
		var matching := choices.filter(func(card): return card.allocation_category == role)
		var pick: Resource = choices.front() if matching.is_empty() else matching.front()
		var ok: bool = state.choose_upgrade(pick.identity_key())
		assert(ok)


func _fight(state: Resource, setup: RefCounted, sample: int, emp: bool) -> Dictionary:
	var audit := {"weights": {}, "allocation": STYLES[style], "emp": emp,
		"emp_bonus": setup.emp_requirement_bonus, "battle_setup": setup, "route_study": true,
		"use_setup_enemy_deck": true, "attack_advantage": setup.environment.get("mothership_advantage", ""),
		"tactical_study": true, "trap_study": true, "cards": {}, "enemy_cards": {}, "pilot": _pilot}
	var row := play_match(state.ship(), setup.enemy_profile, setup.modifier, sample, audit)
	row.cards = audit.cards
	row.enemy_cards = audit.enemy_cards
	row.upgrades = setup.player_cards.filter(func(c): return c.upgrade_level > 0).size()
	return row


func _pilot(cards: Array, actor: Dictionary, target: Dictionary, context: Dictionary) -> Dictionary:
	var best := -INF
	var choice := {}
	var fallback := {}
	var locked := Execution.Traps.occupied(actor)
	var offline: bool = context.get("kind") == 3 and context.get("active", false)
	for slot in cards.size():
		var card: Resource = cards[slot]
		if card == null or slot == locked: continue
		if fallback.is_empty(): fallback = {"slot": slot, "discard": true}
		if slot == context.get("locked_slot", -1) or not Execution.can_play(card, false, actor, context): continue
		var option: Dictionary = context.get("hand_options", {}).get(slot, {})
		if card.effects.has("hand_tactic") and option.is_empty(): continue
		var a := actor.duplicate(true)
		var b := target.duplicate(true)
		Execution.Effects.play(card, a, b, null, true, {}, -1, null, "", offline)
		if a.hull <= 0: continue
		var strike: float = target.hull - b.hull + 0.65 * (target.shields - b.shields)
		var guard: float = a.hull - actor.hull + 0.55 * (a.shields - actor.shields)
		var income := 0.0
		for i in 3:
			var key: String = Rules.RESOURCES[i]
			var rate: String = Rules.PRODUCTION[i]
			income += (a[key] - actor[key]) * 0.23 + (a[rate] - actor[rate]) * 3.2
			strike += (target[key] - b[key]) * 0.24 + (target[rate] - b[rate]) * 2.6
		var score := strike * (2.5 if style == "attack" else 1.0)
		score += guard * (2.3 if style == "defend" else 1.0)
		score += income * (2.2 if style == "supply" else 1.0)
		score += float(option.get("value", 0.0)) + (2.5 if card.play_again else 0.0)
		# Credit two ticks at most. Do not equate delayed damage with a finisher.
		var scheduled: Dictionary = card.effects.get("persistent", {})
		var benefit := float(scheduled.get("amount", 0)) * mini(2, scheduled.get("uses", 1))
		match scheduled.get("kind", ""):
			"scheduled_damage": score += benefit
			"scheduled_shields": score += benefit * 0.55
			"scheduled_gain", "production_boost": score += benefit * 0.23
		if card.effects.has("trap"):
			score += Execution.Traps.value(card.effects.trap, actor, target, offline) * (3.0 if style == "trap" else 0.75)
		if b.hull <= 0: score += 1000.0
		if score > best:
			best = score
			choice = {"slot": slot, "discard": false, "selected": option.get("selected", -1)}
	if not choice.is_empty(): return choice
	if fallback.is_empty() and locked >= 0: return {"slot": locked, "discard": true}
	return fallback


func _assault(state: Resource, values: Dictionary, sample: int, policy: String, deck := -1, planet := -1) -> Dictionary:
	var model := Lanes.new()
	var enemy: Resource = Ships.ENEMIES[(sample - 1) % Ships.ENEMIES.size() if deck < 0 else deck]
	model.configure(state.ship(), enemy, state.player_pool(), sample, values, state.acquired_draw_weights(),
		planet >= 0 and state.opening_relief_active(), planet >= 0 and state.command_collapse(planet))
	var row := {"player": state.ship().ship_name, "enemy": enemy.ship_name, "policy": policy, "seed": sample,
		"orders": [0, 0], "discards": [0, 0], "hits": [0, 0], "volley": [0, 0], "transfers": [0, 0],
		"lanes": [0, 0, 0], "wasted": 0, "cards": [{}, {}], "rounds": 0}
	style = "defend" if policy == "support" else "mixed"
	while model.outcome.is_empty() and model.round_number <= ROUND_LIMIT:
		var side := model.current_actor
		var p := int(side == "enemy")
		row.rounds = model.round_number
		for action in 8:
			var move := model.enemy_move() if p else _order(model, policy, row.lanes)
			if move.is_empty(): break
			var lane: int = model.target_lane(side, move.slot, move.lane, move.discard)
			var before := model.snapshot(side, lane)
			var card: Resource = model.hands[side].cards[move.slot]
			var played := model.play(side, move.slot, move.lane, move.discard, move.get("selected", -1))
			assert(not played.is_empty(), "Illegal ground decision")
			if move.discard:
				row.discards[p] += 1
			else:
				row.orders[p] += 1
				_count_card(row.cards[p], card, "played")
				if not p and not played.global: row.lanes[lane] += 1
				row.hits[p] += int(played.report.get("target", 0))
				if p and not played.global:
					var after: Dictionary = played.impact.enemy
					if card.effects.keys() in [["hull"], ["shields"]] and before.hull == after.hull and before.shields == after.shields:
						row.wasted += 1
			_transfers(model, row)
			if not played.extra: break
		if not model.outcome.is_empty(): break
		model.finish_turn(true)
		_transfers(model, row)
		if p:
			for volley in model.last_volley:
				row.volley[0] += volley.before.enemy.hull - volley.after.enemy.hull
				row.volley[1] += volley.before.player.hull - volley.after.player.hull
			if model.outcome.is_empty():
				model.begin_turn("player")
				_transfers(model, row)
	row.outcome = model.outcome if not model.outcome.is_empty() else "round_limit"
	row.health = model.lanes.map(func(l): return l.player.hull)
	row.posts = model.lanes.map(func(l): return l.conquered)
	row.lost = model.lost_count()
	row.secured = model.secured_count()
	model.free()
	return row


func _transfers(model: Node, row: Dictionary) -> void:
	for gift in model.reinforcements:
		row.transfers[int(gift.side == "enemy")] += gift.hull + gift.shields


func _order(model: Node, policy: String, visits: Array) -> Dictionary:
	if policy == "pass": return {}
	var lane := -1
	var priority := -INF
	for i in 3:
		if not model.active_lane(i): continue
		var score := 0.0
		match policy:
			"focus": score = -float(i)
			"pair": score = -float(visits[i]) - (100 if i == 2 else 0)
			"spread": score = -float(visits[i])
			"support": score = -float(model.lanes[i].player.hull) + 2.0 * model.lanes[i].conquered
		if score > priority:
			priority = score
			lane = i
	if lane < 0: return {}
	var cards: Array = model.hands.player.cards.duplicate()
	for i in cards.size():
		if not model.can_use("player", i, lane, false): cards[i] = null
	var actor: Dictionary = model.snapshot("player", lane)
	var target := Execution.Traps.public_ship(model.snapshot("enemy", lane))
	var context := Execution.Tactics.ai_options(model.hands.player, model.hands.enemy, actor, target, {})
	var move := _pilot(cards, actor, target, context)
	if move.is_empty():
		for i in cards.size():
			if model.can_use("player", i, lane, true): return {"lane": lane, "slot": i, "discard": true}
	else: move.lane = lane
	return move


func diagnose(state: Resource, setup: RefCounted, sample: int, emp: bool) -> Dictionary:
	style = "mixed"
	return _fight(state, setup, sample, emp)


func choose_destination(state: Resource, row: Dictionary, player: Vector3, elapsed: float) -> int:
	if row.policy != "liberation":
		return super.choose_destination(state, row, player, elapsed)
	# A failed assault can lock a planet. Never wait there for a free retry.
	var fleet = state.defense
	var destination: int = fleet.mothership_index()
	var nearest := INF
	for key in fleet.invasion.planets:
		var index := int(key)
		if not fleet.invasion.can_assault(index) or not state.can_visit(index): continue
		var distance: float = fleet.Routes.length(fleet.navigation_path(player, fleet.anchors[index]))
		if distance < nearest:
			nearest = distance
			destination = index
	return destination


func contact_result(state: Resource, setup: RefCounted, index: int, row: Dictionary) -> RefCounted:
	var battle := diagnose(state, setup, row.seed * 101 + row.battles, false)
	if not row.has("contacts"): row.contacts = []
	row.contacts.append([battle.enemy, battle.outcome, battle.rounds, battle.remaining_hull])
	if not battle.outcome.begins_with("win_"):
		row.status = battle.outcome
		return null
	var result := Result.new()
	result.encounter_index = index
	result.system_number = state.system_number
	result.winner = "player"
	result.player_hull = battle.remaining_hull
	result.battles_won = state.battles_won + 1
	result.earned_tactical = result.player_hull > setup.player_state.hull
	result.earned_strategic = battle.production.reduce(_sum) > battle.enemy_production.reduce(_sum)
	result.allied_support = setup.environment.get("friendly_support", {}).get("source") == "allied_fleet"
	if result.allied_support:
		result.tactical_resources /= 2
		result.strategic_shields /= 2
	return result


func _sum(first: int, second: int) -> int:
	return first + second


func assault_result(state: Resource, index: int) -> bool:
	var post: Dictionary = state.planetary_post(index)
	var battle := _assault(state, state.planetary_start_values(), int(post.seed), "pair", int(post.deck))
	return battle.outcome == "VICTORY"
