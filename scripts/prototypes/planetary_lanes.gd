extends Node
## Isolated experiment. Three local combat snapshots, one shared wallet per side.
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Hand = preload("res://scripts/cards/card_hand.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Tactics = preload("res://scripts/combat/hand_tactics.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Rules = preload("res://scripts/match_rules.gd")
const AI = preload("res://scripts/enemy_ai.gd")
const GLOBAL_KEYS = Ship.RESOURCES + Ship.PRODUCTION
const GLOBAL_EFFECTS = ["tax", "discount", "production_guard", "production_boost", "production_jam", "scheduled_gain"]
const NAMES = ["North pass", "Central ridge", "South pass"]
const CAPACITY = 36
const BASE_FIREPOWER = 6.0
const INFILTRATION_MULTIPLIER = 0.75
var lanes: Array[Dictionary] = []
var shared: Dictionary = {}
var hands: Dictionary = {}
var pending := {"player": [], "enemy": []}
var rng := RandomNumberGenerator.new()
var ai: Node
var round_number := 1
var current_actor := "player"
var outcome := ""
var last_order := ""
var last_round := ""
var last_volley: Array[Dictionary] = []

func configure(player_profile: Resource, enemy_profile: Resource, pool: Array = [], seed_value: int = 0) -> void:
	if seed_value == 0: rng.randomize()
	else: rng.seed = seed_value
	for side in ["player", "enemy"]:
		var profile: Resource = player_profile if side == "player" else enemy_profile
		var ship := Ship.new()
		ship.configure_profile(profile)
		var values: Dictionary = ship.snapshot()
		shared[side] = {}
		for key in GLOBAL_KEYS:
			shared[side][key] = values[key]
		var hand := Hand.new()
		add_child(hand)
		hand.card_pool.assign(pool if side == "player" and not pool.is_empty() else profile.starting_cards)
		hand.signature_card = profile.signature_card
		hand.rng.seed = rng.randi()
		hand.occupied_trap_slot = trap_slot.bind(side)
		hands[side] = hand
	for i in range(3):
		lanes.append({"progress": 0.0, "status": "", "player": _formation(), "enemy": _formation()})
	hands.player.deal_player_opening()
	hands.enemy.deal(6)
	ai = AI.new()
	add_child(ai)
	ai.rng.seed = rng.randi()
	ai.tactical_weights = enemy_profile.tactical_weights.duplicate()
	ai.tactical_variation = enemy_profile.tactical_variation
	begin_turn("player")

static func _formation() -> Dictionary:
	return {"hull": CAPACITY, "hull_capacity": CAPACITY, "shields": 8, Persistent.HISTORY: Persistent.history()}

static func other(side: String) -> String:
	return "enemy" if side == "player" else "player"

func secured_count() -> int:
	return lanes.filter(func(lane): return lane.status == "secured").size()

func lost_count() -> int:
	return lanes.filter(func(lane): return lane.status == "lost").size()

func active_lane(i: int) -> bool:
	return i >= 0 and i < lanes.size() and lanes[i].status.is_empty() and lanes[i].player.hull > 0

func trap_lane(side: String) -> int:
	for i in lanes.size():
		if lanes[i][side].has(Traps.KEY): return i
	return -1

func trap_slot(side: String) -> int:
	var i := trap_lane(side)
	return -1 if i < 0 else Traps.occupied(lanes[i][side])

func target_lane(side: String, slot: int, selected: int) -> int:
	return trap_lane(side) if slot == trap_slot(side) and slot >= 0 else selected

static func _global_effect(id: String) -> bool:
	return id.get_slice(":", 0) in GLOBAL_EFFECTS

func snapshot(side: String, i: int, include_shared_effects := true) -> Dictionary:
	var result: Dictionary = lanes[i][side].duplicate(true)
	for key in GLOBAL_KEYS: result[key] = shared[side][key]
	if include_shared_effects:
		var active: Dictionary = result.get(Persistent.ACTIVE, {})
		active.merge(shared[side].get(Persistent.ACTIVE, {}).duplicate(true), true)
		if not active.is_empty(): result[Persistent.ACTIVE] = active
	return result

func commit(side: String, i: int, values: Dictionary, include_shared_effects := true) -> void:
	for key in GLOBAL_KEYS:
		shared[side][key] = values[key]
		values.erase(key)
	var local_effects := {}
	var global_effects := {}
	for id in values.get(Persistent.ACTIVE, {}):
		if _global_effect(id): global_effects[id] = values[Persistent.ACTIVE][id]
		else: local_effects[id] = values[Persistent.ACTIVE][id]
	if include_shared_effects:
		shared[side].erase(Persistent.ACTIVE)
		if not global_effects.is_empty(): shared[side][Persistent.ACTIVE] = global_effects
	values.erase(Persistent.ACTIVE)
	if not local_effects.is_empty(): values[Persistent.ACTIVE] = local_effects
	values.hull = maxi(0, values.hull)
	values.shields = maxi(0, values.shields)
	lanes[i][side] = values

func _action(side: String, slot: int, card: Resource, selected := -1) -> Dictionary:
	var hand: Node = hands[side]
	# Prototype shortcut: pick the first eligible replacement if no slot was supplied.
	var spec: Dictionary = card.effects.get("hand_tactic", {})
	if spec.get("kind") == "replace" and selected < 0:
		var choices := Tactics.candidates(hand, slot, spec.get("filter", ""))
		if not choices.is_empty(): selected = choices[0]
	return {"hand": hand, "opposing": hands[other(side)], "selected": selected}

func can_use(side: String, slot: int, selected_lane: int, discard: bool, replacement := -1) -> bool:
	if not outcome.is_empty() or current_actor != side or slot < 0 or slot >= hands[side].cards.size(): return false
	var i := target_lane(side, slot, selected_lane)
	if not active_lane(i) or lanes[i][side].hull <= 0: return false
	var card: Resource = hands[side].cards[slot]
	if card == null: return false
	var actor := snapshot(side, i)
	if not discard:
		if card.effects.has("trap") and (trap_lane(side) >= 0 or lanes[i][other(side)].hull <= 0): return false
		if not Effects.can_pay(card, actor): return false
		if card.effects.has("hand_tactic") and lanes[i][other(side)].hull <= 0: return false
	return Execution.can_play(card, discard, actor) and Tactics.legal(card, slot, discard, _action(side, slot, card, replacement))

func play(side: String, slot: int, selected_lane: int, discard: bool, replacement := -1) -> Dictionary:
	if not can_use(side, slot, selected_lane, discard, replacement): return {}
	var i := target_lane(side, slot, selected_lane)
	var opponent := other(side)
	var actor := snapshot(side, i)
	var target := snapshot(opponent, i)
	var previous_trap := Traps.occupied(target)
	var card: Resource = hands[side].cards[slot]
	var result = Execution.resolve(card, discard, actor, target, null, rng, "", false, slot,
		round_number, _action(side, slot, card, replacement))
	if result == null: return {}
	commit(side, i, actor)
	commit(opponent, i, target)
	if not result.armed:
		hands[side].cards[slot] = null
		pending[side].append(slot)
	if previous_trap >= 0 and Traps.occupied(lanes[i][opponent]) < 0:
		hands[opponent].replace_card(previous_trap)
	last_order = "%s %s %s · %s" % ["You" if side == "player" else "Hostile command",
		"discarded" if discard else ("armed" if result.armed else "played"),
		"a hidden trap" if side == "enemy" and (result.armed or result.disarmed) else card.card_name, NAMES[i]]
	_settle_lanes()
	return {"extra": result.extra_action and outcome.is_empty(), "lane": i, "card": card.card_name,
		"paid": result.paid, "armed": result.armed, "disarmed": result.disarmed,
		"trap": result.hull_damage.get("trap", {}).duplicate(true), "tactic": result.tactic.duplicate(true),
		"report": result.hull_damage.duplicate(true)}

func _clear_trap(i: int, side: String) -> void:
	var local: Dictionary = lanes[i][side]
	var slot := Traps.occupied(local)
	if slot < 0: return
	local.erase(Traps.KEY)
	hands[side].replace_card(slot)

func _settle_lanes() -> void:
	for i in lanes.size():
		var lane := lanes[i]
		if lane.status.is_empty():
			if lane.player.hull <= 0: lane.status = "lost"
			elif lane.progress >= 100.0: lane.status = "secured"
		if not lane.status.is_empty() or lane.enemy.hull <= 0:
			_clear_trap(i, "player")
			_clear_trap(i, "enemy")
	if secured_count() >= 2: outcome = "VICTORY"
	elif lost_count() >= 2: outcome = "DEFEAT"

func begin_turn(side: String) -> void:
	current_actor = side
	for hand in hands.values(): hand.current_round = round_number
	Rules.income(shared[side])
	# Only global scheduled gains are stored here. Local ticks run once per live front.
	Effects.scheduled(shared[side], shared[other(side)], false, {})
	for i in lanes.size():
		if not active_lane(i) or lanes[i][side].hull <= 0: continue
		var actor := snapshot(side, i, false)
		var target := snapshot(other(side), i, false)
		Effects.scheduled(actor, target, false, {"actor": 0, "target": 0})
		commit(side, i, actor, false)
		commit(other(side), i, target, false)
	_settle_lanes()

func finish_turn(defer_player_start := false) -> void:
	if not outcome.is_empty(): return
	var side := current_actor
	Persistent.turn_end(shared[side], shared[other(side)])
	for lane in lanes:
		Persistent.turn_end(lane[side], lane[other(side)])
	hands[side].end_tactical_turn()
	# Match ordinary battle: replacements arrive at the outgoing turn boundary.
	hands[side].current_round = round_number + int(side == "enemy")
	for slot in pending[side]:
		hands[side].replace_card(slot)
	pending[side].clear()
	if side == "player":
		begin_turn("enemy")
	else:
		autonomous_round()
		round_number += 1
		if outcome.is_empty() and not defer_player_start: begin_turn("player")

static func firepower(formation: Dictionary) -> float:
	if formation.hull <= 0: return 0.0
	return BASE_FIREPOWER * (0.25 + 0.75 * clampf(float(formation.hull) / formation.hull_capacity, 0.0, 1.0))

func _damage(formation: Dictionary, damage: int) -> void:
	var blocked := mini(formation.shields, damage)
	formation.shields -= blocked
	var actual := mini(formation.hull, damage - blocked)
	formation.hull -= actual
	Persistent.record_hit(formation, damage, blocked, actual, 0)

func autonomous_round() -> void:
	last_volley.clear()
	var multiplier := INFILTRATION_MULTIPLIER if secured_count() > 0 else 1.0
	var notes := PackedStringArray()
	for i in lanes.size():
		if not active_lane(i): continue
		var lane := lanes[i]
		var entry := {"lane": i, "before": lane.duplicate(true), "allied_fire": 0, "hostile_fire": 0}
		# Simultaneous generic fire, without card-triggered reactions.
		if lane.enemy.hull > 0:
			var p := roundi(firepower(lane.player) * rng.randf_range(0.85, 1.15))
			var e := roundi(firepower(lane.enemy) * multiplier * rng.randf_range(0.85, 1.15))
			entry.allied_fire = p
			entry.hostile_fire = e
			_damage(lane.enemy, p)
			_damage(lane.player, e)
		if lane.player.hull > 0:
			var resistance := clampf(float(lane.enemy.hull) / lane.enemy.hull_capacity, 0.0, 1.0)
			var advance := 20.0 if lane.enemy.hull <= 0 else lerpf(15.0, 3.0, resistance)
			lane.progress = minf(100.0, lane.progress + advance)
			notes.append("%s +%d%%" % [NAMES[i], roundi(advance)])
		else: notes.append(NAMES[i] + " lost")
		entry.after = lane.duplicate(true)
		last_volley.append(entry)
	_settle_lanes()
	last_round = " · ".join(notes)
	if secured_count() > 0: last_round += " · Infiltration: hostile firepower −25%"

func enemy_move() -> Dictionary:
	var candidates: Array[int] = []
	for i in lanes.size():
		if active_lane(i) and lanes[i].enemy.hull > 0: candidates.append(i)
	if candidates.is_empty(): return {}
	# Prioritize stopping the furthest-advanced or weakest landing force.
	candidates.sort_custom(func(a, b):
		return lanes[a].progress + (CAPACITY - lanes[a].player.hull) * 1.4 > lanes[b].progress + (CAPACITY - lanes[b].player.hull) * 1.4)
	for i in candidates:
		var actor := snapshot("enemy", i)
		var target := snapshot("player", i)
		var cards: Array = hands.enemy.cards.duplicate()
		if trap_lane("enemy") >= 0 and trap_lane("enemy") != i:
			for slot in cards.size():
				if slot == trap_slot("enemy") or (cards[slot] != null and cards[slot].effects.has("trap")): cards[slot] = null
		var context := Tactics.ai_options(hands.enemy, hands.player, actor, Traps.public_ship(target), {})
		var move: Dictionary = ai.choose(cards, actor, target, context)
		if not move.is_empty() and can_use("enemy", move.slot, i, move.discard, move.get("selected", -1)):
			move.lane = i
			return move
		for slot in cards.size():
			if can_use("enemy", slot, i, true): return {"slot": slot, "lane": i, "discard": true}
	return {}
