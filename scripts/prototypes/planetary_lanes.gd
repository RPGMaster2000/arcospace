extends Node
## Isolated experiment. Three local combat snapshots, one shared wallet per side.
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Hand = preload("res://scripts/cards/card_hand.gd")
const Allocation = preload("res://resources/power_allocation.tres")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Tactics = preload("res://scripts/combat/hand_tactics.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Rules = preload("res://scripts/match_rules.gd")
const AI = preload("res://scripts/enemy_ai.gd")
const Checkpoints = preload("res://scripts/prototypes/planetary_checkpoints.gd")
const LANES_TO_WIN := 2
const GroundCards = preload("res://scripts/prototypes/planetary_cards.gd")
const Skills = preload("res://scripts/combat/skill_passives.gd")
const GLOBAL_KEYS = Ship.RESOURCES + Ship.PRODUCTION
const GLOBAL_EFFECTS = ["tax", "discount", "production_guard", "production_boost", "production_jam", "scheduled_gain"]
const NAMES = ["North", "Central", "South"]
const CAPACITY = 36
const BASE_FIREPOWER = 6.0
const ARMOR_REINFORCEMENT_CAPACITY := 8
const REINFORCEMENT_HEALTH_FRACTION := 0.50
const REINFORCEMENT_ARMOR_FRACTION := 0.50
const GLOBAL_CARD_KEYS = GLOBAL_KEYS + ["production_other", "swap_resource", "random_gain",
	"random_gain_other", "random_gain_range_other", "enemy_production", "drain", "steal",
	"sabotage", "random_sabotage", "play_again", "extra_action", "hand_tactic"]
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
var turn_impact: Array[Dictionary] = []
var reinforcements: Array[Dictionary] = []

func configure(player_profile: Resource, enemy_profile: Resource, pool: Array = [], seed_value: int = 0, player_values: Dictionary = {}, weights: Dictionary = {}, opening_relief := false, command_collapse := false) -> void:
	if seed_value == 0: rng.randomize()
	else: rng.seed = seed_value
	for side in ["player", "enemy"]:
		var profile: Resource = player_profile if side == "player" else enemy_profile
		var ship := Ship.new()
		ship.configure_profile(profile)
		var values: Dictionary = ship.snapshot()
		shared[side] = {}
		for key in GLOBAL_KEYS:
			shared[side][key] = player_values.get(key, values[key]) if side == "player" else values[key]
		if side == "player":
			for key in [Skills.EFFECTS, Skills.USED]:
				if player_values.has(key): shared[side][key] = player_values[key].duplicate(true)
		var hand := Hand.new()
		add_child(hand)
		hand.card_pool.assign(GroundCards.battle_pool(pool if side == "player" else [], profile.starting_cards))
		var signature := GroundCards.assault_equivalent(profile.signature_card)
		hand.signature_card = signature if GroundCards.eligible(profile.signature_card) and GroundCards.eligible(signature) else null
		if side == "player": hand.identity_weights = weights.duplicate()
		hand.rng.seed = rng.randi()
		hand.occupied_trap_slot = trap_slot.bind(side)
		hands[side] = hand
	for i in range(3):
		lanes.append({"conquered": 0, "status": "", "player": _formation(),
			"checkpoints": Checkpoints.deploy(i, opening_relief, command_collapse), "traps": {}})
	# Orbital Shields belong to the supporting ship, never its ground formations.
	hands.player.deal_player_opening()
	# Enable the existing future-draw allocation after the unchanged opening.
	hands.player.configure_player_allocation(Allocation.matching_draw_weight)
	# Allocation must not also introduce the separate ordinary-battle repeat preference.
	hands.player.anti_repeat_enabled = false
	hands.enemy.deal(6)
	ai = AI.new()
	add_child(ai)
	ai.rng.seed = rng.randi()
	ai.tactical_weights = enemy_profile.tactical_weights.duplicate()
	ai.tactical_variation = enemy_profile.tactical_variation
	begin_turn("player")

func select_allocation(mode: String) -> bool:
	if current_actor != "player" or not outcome.is_empty() or not hands.has("player"): return false
	return hands.player.select_allocation(mode)


static func _formation() -> Dictionary:
	return {"hull": CAPACITY, "hull_capacity": CAPACITY, "shields": 8, Persistent.HISTORY: Persistent.history()}

static func other(side: String) -> String:
	return "enemy" if side == "player" else "player"

func secured_count() -> int:
	return lanes.filter(func(lane): return lane.status == "secured").size()

# Two secured roads lock in victory, but the third remains playable.
func can_claim_victory() -> bool:
	return outcome.is_empty() and secured_count() >= LANES_TO_WIN


func claim_victory() -> bool:
	if not can_claim_victory() or current_actor != "player": return false
	outcome = "VICTORY"
	return true


func lost_count() -> int:
	return lanes.filter(func(lane): return lane.status == "lost").size()

func active_lane(i: int) -> bool:
	return i >= 0 and i < lanes.size() and lanes[i].status.is_empty() and lanes[i].player.hull > 0

static func checkpoint_state(lane: Dictionary, index: int) -> String:
	if index < lane.conquered: return "conquered"
	if index == lane.conquered and lane.status.is_empty(): return "active"
	return "upcoming"

func _checkpoint_index(i: int) -> int:
	return mini(lanes[i].conquered, Checkpoints.COUNT - 1)

func local_values(side: String, i: int) -> Dictionary:
	var lane := lanes[i]
	return lane.player if side == "player" else lane.checkpoints[_checkpoint_index(i)]

func _local_snapshot(side: String, i: int) -> Dictionary:
	var result := local_values(side, i).duplicate(true)
	var trap: Dictionary = lanes[i].traps.get(side, {})
	if not trap.is_empty(): result[Traps.KEY] = trap.duplicate(true)
	return result

func lane_view(i: int) -> Dictionary:
	return {"conquered": lanes[i].conquered, "status": lanes[i].status,
		"player": _local_snapshot("player", i), "enemy": _local_snapshot("enemy", i)}

func lane_views() -> Array[Dictionary]:
	var views: Array[Dictionary] = []
	for i in lanes.size(): views.append(lane_view(i))
	return views

func trap_lane(side: String) -> int:
	for i in lanes.size():
		if lanes[i].traps.has(side): return i
	return -1

func trap_slot(side: String) -> int:
	var i := trap_lane(side)
	return -1 if i < 0 else int(lanes[i].traps[side].slot)

static func has_local_effects(effects: Dictionary) -> bool:
	for key in effects:
		if key == "conditional":
			var condition: Dictionary = effects[key]
			if condition.get("attribute", "hull") not in GLOBAL_KEYS: return true
			if condition.has("compare_attribute") and condition.compare_attribute not in GLOBAL_KEYS: return true
			if condition.has("fraction_of") and condition.fraction_of not in GLOBAL_KEYS: return true
			if has_local_effects(condition.get("then", {})) or has_local_effects(condition.get("else", {})): return true
		elif key == "persistent":
			if effects[key].get("kind", "") not in GLOBAL_EFFECTS: return true
		elif key not in GLOBAL_CARD_KEYS:
			return true # Unknown effects remain lane-specific.
	return false


func is_global_order(side: String, slot: int, discard: bool) -> bool:
	var card: Resource = hands[side].cards[slot]
	return card != null and slot != trap_slot(side) and (discard or not has_local_effects(card.effects))


func target_lane(side: String, slot: int, selected: int, discard := false) -> int:
	if slot == trap_slot(side) and slot >= 0: return trap_lane(side)
	if not is_global_order(side, slot, discard): return selected
	# Global economic/discard orders can still provoke an opposing trap.
	var opposing_trap := trap_lane(other(side))
	if active_lane(opposing_trap): return opposing_trap
	for i in lanes.size():
		if active_lane(i) and local_values("enemy", i).hull > 0: return i
	return -1

static func _global_effect(id: String) -> bool:
	return id.get_slice(":", 0) in GLOBAL_EFFECTS

func snapshot(side: String, i: int, include_shared_effects := true) -> Dictionary:
	var result := _local_snapshot(side, i)
	for key in GLOBAL_KEYS: result[key] = shared[side][key]
	for key in [Skills.EFFECTS, Skills.USED]:
		if shared[side].has(key): result[key] = shared[side][key].duplicate(true)
	if include_shared_effects:
		var active: Dictionary = result.get(Persistent.ACTIVE, {})
		active.merge(shared[side].get(Persistent.ACTIVE, {}).duplicate(true), true)
		if not active.is_empty(): result[Persistent.ACTIVE] = active
	return result

func commit(side: String, i: int, values: Dictionary, include_shared_effects := true) -> void:
	for key in GLOBAL_KEYS:
		shared[side][key] = values[key]
		values.erase(key)
	for key in [Skills.EFFECTS, Skills.USED]:
		if values.has(key):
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
	if values.has(Traps.KEY):
		lanes[i].traps[side] = values[Traps.KEY]
	else:
		lanes[i].traps.erase(side)
	values.erase(Traps.KEY)
	if side == "player":
		lanes[i].player = values
	else:
		values.hull = mini(values.hull, values.hull_capacity)
		values.shields = mini(values.shields, values.armor_capacity)
		lanes[i].checkpoints[_checkpoint_index(i)] = values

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
	var i := target_lane(side, slot, selected_lane, discard)
	if not active_lane(i) or local_values("enemy", i).hull <= 0: return false
	var card: Resource = hands[side].cards[slot]
	if not GroundCards.eligible(card): return false
	var actor := snapshot(side, i)
	if not discard:
		if not Effects.can_pay(card, actor): return false
	return Execution.can_play(card, discard, actor) and Tactics.legal(card, slot, discard, _action(side, slot, card, replacement))

func play(side: String, slot: int, selected_lane: int, discard: bool, replacement := -1) -> Dictionary:
	if not can_use(side, slot, selected_lane, discard, replacement): return {}
	var global_order := is_global_order(side, slot, discard)
	var i := target_lane(side, slot, selected_lane, discard)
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
	if previous_trap >= 0 and not lanes[i].traps.has(opponent):
		hands[opponent].replace_card(previous_trap)
	last_order = "%s %s %s · %s" % ["You" if side == "player" else "Hostile command",
		"discarded" if discard else ("armed" if result.armed else "played"),
		"a hidden trap" if side == "enemy" and (result.armed or result.disarmed) else GroundCards.title(card.card_name), "ORBITAL" if global_order else NAMES[i]]
	var impact := lane_view(i)
	_settle_lanes()
	# As in space combat, an extra action receives its draw immediately,
	# without a turn boundary, income, or another autonomous exchange.
	if result.extra_action and outcome.is_empty(): _refill_pending(side)
	return {"extra": result.extra_action and outcome.is_empty(), "lane": i, "card": card.card_name,
		"paid": result.paid, "armed": result.armed, "disarmed": result.disarmed,
		"trap": result.hull_damage.get("trap", {}).duplicate(true), "tactic": result.tactic.duplicate(true),
		"report": result.hull_damage.duplicate(true), "impact": impact, "global": global_order}

func _clear_trap(i: int, side: String) -> void:
	var traps: Dictionary = lanes[i].traps
	if not traps.has(side): return
	var slot := int(traps[side].slot)
	traps.erase(side)
	hands[side].replace_card(slot)

func _settle_lanes() -> void:
	reinforcements.clear()
	var closed: Array[Dictionary] = []
	for i in lanes.size():
		var lane := lanes[i]
		if not lane.status.is_empty(): continue
		var checkpoint := local_values("enemy", i)
		if checkpoint.hull <= 0:
			checkpoint.shields = 0
			checkpoint.erase(Persistent.ACTIVE)
			lane.conquered += 1
		# A simultaneous final kill conquers the installation, but losing the
		# formation still takes precedence when classifying this lane.
		if lane.player.hull <= 0: lane.status = "lost"
		elif lane.conquered == Checkpoints.COUNT: lane.status = "secured"
		if not lane.status.is_empty():
			var side := "player" if lane.status == "secured" else "enemy"
			var survivor: Dictionary = lane.player if side == "player" else checkpoint
			if survivor.hull > 0:
				closed.append({"lane": i, "side": side, "hull": floori(survivor.hull * REINFORCEMENT_HEALTH_FRACTION),
					"shields": floori(survivor.shields * REINFORCEMENT_ARMOR_FRACTION)})
			_clear_trap(i, "player")
			_clear_trap(i, "enemy")
	var secured := secured_count()
	var lost := lost_count()
	if secured >= LANES_TO_WIN and secured + lost == lanes.size(): outcome = "VICTORY"
	elif lost >= LANES_TO_WIN: outcome = "DEFEAT"
	if not outcome.is_empty(): return
	for source in closed: _redistribute(source)


func _redistribute(source: Dictionary) -> void:
	var recipients: Array[int] = []
	for i in lanes.size():
		if active_lane(i) and local_values(source.side, i).hull > 0: recipients.append(i)
	if recipients.is_empty(): return
	for position in recipients.size():
		var i := recipients[position]
		var formation := local_values(source.side, i)
		var entry := {"from": source.lane, "lane": i, "side": source.side, "hull": 0, "shields": 0}
		for key in ["hull", "shields"]:
			var capacity: int = formation.hull_capacity if key == "hull" else formation.get("armor_capacity", ARMOR_REINFORCEMENT_CAPACITY)
			var share: int = int(source[key]) / recipients.size() + int(position < int(source[key]) % recipients.size())
			var gain := mini(share, maxi(0, capacity - int(formation[key])))
			formation[key] += gain
			entry[key] = gain
		if entry.hull > 0 or entry.shields > 0: reinforcements.append(entry)

func begin_turn(side: String) -> void:
	if not outcome.is_empty(): return
	current_actor = side
	for hand in hands.values(): hand.current_round = round_number
	Rules.income(shared[side])
	# Only global scheduled gains are stored here. Local ticks run once per live front.
	Effects.scheduled(shared[side], shared[other(side)], false, {})
	for i in lanes.size():
		if not active_lane(i) or local_values("enemy", i).hull <= 0: continue
		var actor := snapshot(side, i, false)
		var target := snapshot(other(side), i, false)
		Effects.scheduled(actor, target, false, {"actor": 0, "target": 0})
		commit(side, i, actor, false)
		commit(other(side), i, target, false)
	turn_impact = lane_views()
	_settle_lanes()

func finish_turn(defer_player_start := false) -> void:
	if not outcome.is_empty() or current_actor.is_empty(): return
	var side := current_actor
	Persistent.turn_end(shared[side], shared[other(side)])
	for i in lanes.size():
		if active_lane(i):
			Persistent.turn_end(local_values(side, i), local_values(other(side), i))
	hands[side].end_tactical_turn()
	# Match ordinary battle: replacements arrive at the outgoing turn boundary.
	hands[side].current_round = round_number + int(side == "enemy")
	# A temporarily ineligible draw must not permanently consume a hand slot.
	# Retry empty slots at subsequent outgoing boundaries, preserving draw rules.
	var hand: Node = hands[side]
	for slot in hand.cards.size():
		if hand.cards[slot] == null and not pending[side].has(slot):
			pending[side].append(slot)
	_refill_pending(side)
	if side == "player":
		begin_turn("enemy")
	else:
		autonomous_round()
		round_number += 1
		current_actor = ""
		if outcome.is_empty() and not defer_player_start: begin_turn("player")

func _refill_pending(side: String) -> void:
	var hand: Node = hands[side]
	var unfilled: Array = []
	for slot in pending[side]:
		if hand.cards[slot] == null:
			hand.replace_card(slot)
			if hand.cards[slot] == null: unfilled.append(slot)
	pending[side] = unfilled

static func firepower(formation: Dictionary) -> float:
	if formation.hull <= 0: return 0.0
	return float(formation.get("firepower", BASE_FIREPOWER)) * (0.25 + 0.75 * clampf(float(formation.hull) / formation.hull_capacity, 0.0, 1.0))

func _damage(formation: Dictionary, damage: int) -> void:
	var blocked := mini(formation.shields, damage)
	formation.shields -= blocked
	var actual := mini(formation.hull, damage - blocked)
	formation.hull -= actual
	Persistent.record_hit(formation, damage, blocked, actual, 0)

func autonomous_round() -> void:
	if not outcome.is_empty(): return
	last_volley.clear()
	for i in lanes.size():
		if not active_lane(i): continue
		var allied := local_values("player", i)
		var checkpoint := local_values("enemy", i)
		if checkpoint.hull <= 0: continue
		var before := lane_view(i)
		# Simultaneous generic fire, without card-triggered reactions.
		var p := roundi(firepower(allied) * rng.randf_range(0.85, 1.15))
		var e := roundi(firepower(checkpoint) * rng.randf_range(0.85, 1.15))
		_damage(checkpoint, p)
		_damage(allied, e)
		last_volley.append({"lane": i, "before": before, "after": lane_view(i),
			"allied_fire": p, "hostile_fire": e})
	_settle_lanes()
	# Separate the post-volley redistribution from per-lane impact reports.
	for volley in last_volley:
		var settled := lane_view(volley.lane)
		for entry in reinforcements:
			if entry.lane != volley.lane: continue
			for key in ["hull", "shields"]: settled[entry.side][key] -= entry[key]
		volley.settled = settled
	var notes := PackedStringArray()
	for i in lanes.size():
		notes.append("%s %d/%d%s" % [NAMES[i], lanes[i].conquered, Checkpoints.COUNT,
			" " + lanes[i].status if not lanes[i].status.is_empty() else ""])
	last_round = " · ".join(notes)


# Checkpoint limits and simultaneous fire matter more here than ship capacity
# or the space-only Systems Failure clock. Score one legal order on copies.
func _order_value(i: int, slot: int, actor: Dictionary, target: Dictionary, options: Dictionary) -> float:
	var card: Resource = hands.enemy.cards[slot]
	var post := actor.duplicate(true)
	var unit := target.duplicate(true)
	if not Effects.play(card, post, unit, null, true): return -INF
	if post.hull <= 0 and unit.hull > 0: return -INF
	if unit.hull <= 0:
		# A simultaneous knockout also costs the attacking formation its lane.
		return INF if lost_count() > 0 else 100.0 + lanes[i].conquered
	post.hull = mini(post.hull, post.hull_capacity)
	post.shields = mini(post.shields, post.armor_capacity)
	var weights: Dictionary = ai.tactical_weights
	var pressure: float = target.hull - unit.hull + (target.shields - unit.shields) * 0.65
	var support: float = post.hull - actor.hull + (post.shields - actor.shields) * 0.75
	var score := pressure * float(weights.get("damage", 1.0))
	score += support * float(weights.get("hull", 1.0))
	# Compare the expected volley, never roll the live multiplier. Saving a
	# late objective buys time even if a different post could absorb more.
	if actor.hull + actor.shields <= roundi(firepower(target)) and post.hull + post.shields > roundi(firepower(unit)):
		score += 3.0 + lanes[i].conquered * 2.0
	# At full value early, declining to one third as the battle advances.
	var horizon := clampf(4.0 - round_number * 0.25, 1.0, 3.0)
	var resources := float(weights.get("resources", 0.3))
	score += AI.expected_random_gain(card.effects) * resources
	for j in Ship.RESOURCES.size():
		var wallet: String = Ship.RESOURCES[j]
		var rate: String = Ship.PRODUCTION[j]
		var reserve: float = post[wallet] - actor[wallet]
		var denial: float = target[wallet] - unit[wallet]
		score += (post[rate] - actor[rate]) * float(weights.get("production", 4.0)) * horizon / 3.0
		denial += (target[rate] - unit[rate]) * horizon
		score += reserve * resources
		score += denial * float(weights.get("disruption", 0.4))
	if card.effects.has("trap"):
		score += Traps.value(card.effects.trap, actor, target, false) - 1.0
	if Persistent.includes(card.effects, "persistent"):
		score += ai.additional_effect_value(actor, post, unit, hands.enemy.cards, slot)
		score += ai.additional_effect_value(target, unit, post, [], -1)
	if card.play_again and not (card.effects.has("hand_tactic") and hands.enemy.tactical_extra_used):
		score += float(weights.get("play_again", 1.0))
	return score + float(options.get("value", 0.0))


func enemy_move() -> Dictionary:
	if not outcome.is_empty() or current_actor != "enemy": return {}
	var best := {}
	var fallback := {}
	var best_score := 0.0
	var first := true
	# One variation per card, shared by every lane. At most 6 x 3 previews.
	var variation := {}
	for i in lanes.size():
		if not active_lane(i) or local_values("enemy", i).hull <= 0: continue
		var actor := snapshot("enemy", i)
		var target := Traps.public_ship(snapshot("player", i))
		var context := Tactics.ai_options(hands.enemy, hands.player, actor, target, {})
		for slot in hands.enemy.cards.size():
			var card: Resource = hands.enemy.cards[slot]
			if card == null: continue
			if first and can_use("enemy", slot, i, true):
				if fallback.is_empty() or fallback.slot == trap_slot("enemy"):
					fallback = {"slot": slot, "lane": i, "discard": true}
			if not first and is_global_order("enemy", slot, false): continue
			var options: Dictionary = context.get("hand_options", {}).get(slot, {})
			var selected: int = options.get("selected", -1)
			if not can_use("enemy", slot, i, false, selected): continue
			var value := _order_value(i, slot, actor, target, options)
			if value <= 0.0: continue
			if value == INF: return {"slot": slot, "lane": i, "discard": false, "selected": selected}
			if not variation.has(slot):
				variation[slot] = ai.rng.randf_range(1.0 - ai.tactical_variation, 1.0 + ai.tactical_variation)
			value *= variation[slot]
			if value > best_score:
				best_score = value
				best = {"slot": slot, "lane": i, "discard": false, "selected": selected}
		first = false
	return fallback if best.is_empty() else best
