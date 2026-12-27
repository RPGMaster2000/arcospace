extends RefCounted
## Optional battle marker for settled player turns after a prototype action.
## The expedition entry checkpoint still owns bonuses, rewards and environment.
const Contract = preload("res://scripts/cards/card_effect_contract.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const Guided = preload("res://scripts/tutorial/guided_battle.gd")
const SPECIAL = preload("res://cards/enemy/iron_counterbattery.tres")
const STATS = Ship.ATTRIBUTES + ["hull_capacity"]
const COUNTERS = ["turn_number", "last_turret_round", "player_hull_damage_taken", "charge_hull", "beam"]
const DRIVE = ["charge", "disabled_turns"]
const WEATHER = ["next_round", "ends_round", "miss_rate", "ion_factor"]
const SIDES = ["player", "enemy"]
const EFFECT_FIELDS = ["id", "kind", "source", "name", "source_is_holder", "amount", "uses",
	"turn_ends", "turns", "used", "stat", "family", "category"]


static func _values(source: Object, keys: Array) -> Dictionary:
	var result := {}
	for key in keys:
		result[key] = source.get(key)
	return result


static func capture(board: Node) -> Dictionary:
	var result := {
		"ships": board._both_states(), "counters": _values(board, COUNTERS.slice(0, 3)),
		"drive": _values(board.ftl, DRIVE), "weather": _values(board.modifier, WEATHER),
		"weather_active": board.modifier.active, "offline_started": board.ftl.disabled_turn_started,
		"failure": board.systems_failure.remaining.duplicate(),
		"failure_skip": board.systems_failure.skip_activation_end.duplicate(),
		"used": board.progression_actions.overdrive_used, "hands": {},
		"rng": [str(board.enemy_ai.rng.state), str(board.modifier.rng.state),
			str(board.ftl.rng.state), str(board.progression_actions.rng.state)],
	}
	result.counters.merge(_values(board.progression_actions, ["charge_hull", "beam"]))
	if not board.major_overdrive.linked_resource.is_empty():
		result.major_overdrive = board.major_overdrive.snapshot()
	for side in SIDES:
		var hand: Node = board.hand if side == "player" else board.enemy_hand
		result.hands[side] = {
			"cards": hand.cards.map(func(card): return "" if card == null else card.identity_key()),
			"pending": board.pending_card_draws[side].duplicate(),
			"rng": str(hand.rng.state), "last": hand.last_replaced_identity,
			"allocation": hand.allocation_mode,
		}
		if hand.reveal_turns > 0 or hand.locked_slot >= 0 or hand.tactical_extra_used:
			result.hands[side].tactics = {"revealed": hand.revealed_slot,
				"turns": hand.reveal_turns, "locked": hand.locked_slot, "extra_used": hand.tactical_extra_used}
	return result


static func restore(board: Node, data: Dictionary) -> void:
	for key in COUNTERS.slice(0, 3): board.set(key, int(data.counters[key]))
	for key in ["charge_hull", "beam"]: board.progression_actions.set(key, int(data.counters[key]))
	board.progression_actions.overdrive_used = data.used
	if data.has("major_overdrive") and data.major_overdrive.link == board.major_overdrive.linked_resource:
		board.major_overdrive.restore(data.major_overdrive)
	for key in DRIVE: board.ftl.set(key, int(data.drive[key]))
	for key in WEATHER: board.modifier.set(key, float(data.weather[key]) if key == "ion_factor" else int(data.weather[key]))
	board.ftl.disabled_turn_started = data.offline_started
	board.modifier.active = data.weather_active
	board.enemy_ai.rng.state = int(data.rng[0])
	board.modifier.rng.state = int(data.rng[1])
	board.ftl.rng.state = int(data.rng[2])
	board.progression_actions.rng.state = int(data.rng[3])
	for side in SIDES:
		board.apply_ship_snapshot(side, _normalized_ship(data.ships[side]))
		board.systems_failure.remaining[side] = int(data.failure[side])
		board.systems_failure.skip_activation_end[side] = data.failure_skip[side]
		var hand: Node = board.hand if side == "player" else board.enemy_hand
		var saved: Dictionary = data.hands[side]
		var cards := {}
		for card in hand.card_pool: cards[card.identity_key()] = card
		if board.battle_setup != null and board.battle_setup.guided:
			# These resources can be in a settled opening hand without belonging
			# to the campaign deck or ordinary replacement pool.
			var temporary: Array = Guided.PLAYER_HAND + Guided.PLAYER_REFILLS if side == "player" else Guided.ENEMY_HAND
			for card in temporary:
				if not cards.has(card.identity_key()): cards[card.identity_key()] = card
		hand.cards.assign(saved.cards.map(func(id): return cards.get(id)))
		var trap: Dictionary = data.ships[side].get("armed_trap", {})
		if not trap.is_empty():
			for base in Cards.TRAP_CARDS + [Cards.REACTIVE_BASTION]:
				if base.identity_key() == trap.card:
					hand.cards[int(trap.slot)] = base.with_upgrade(int(trap.level))
					break
		hand.reset_tactics()
		var tactics: Dictionary = saved.get("tactics", {})
		hand.reveal_turns = int(tactics.get("turns", 0))
		hand.revealed_slot = int(tactics.get("revealed", -1))
		hand.locked_slot = int(tactics.get("locked", -1))
		hand.tactical_extra_used = tactics.get("extra_used", false)
		if hand.revealed_slot >= 0 and not hand.targetable(hand.revealed_slot): hand.forget_slot(hand.revealed_slot)
		if hand.locked_slot >= 0 and not hand.targetable(hand.locked_slot): hand.forget_slot(hand.locked_slot)
		hand.current_round = board.turn_number
		hand.last_replaced_identity = saved.last
		hand.rng.state = int(saved.rng)
		hand.select_allocation(saved.allocation)
		board.pending_card_draws[side] = saved.pending.map(func(slot): return int(slot))


static func _number(value: Variant, minimum: int = 0, maximum: int = 1000000000) -> bool:
	return (value is int or value is float) and value == floor(value) and value >= minimum and value <= maximum


static func _numbers(value: Variant, keys: Array) -> bool:
	if not value is Dictionary: return false
	for key in keys:
		if not _number(value.get(key)): return false
	return true


static func _seed(value: Variant) -> bool:
	return value is String and value.is_valid_int()


# JSON stores all numbers as floats. Restore the exact integral combat record.
static func _normalized_ship(saved: Dictionary) -> Dictionary:
	var ship := saved.duplicate(true)
	var passive_amounts: Dictionary = ship.get("skill_passives", {})
	for id in passive_amounts:
		passive_amounts[id] = int(passive_amounts[id])
	for effect in ship.get(Persistent.ACTIVE, {}).values():
		for key in ["amount", "uses", "turn_ends", "turns"]:
			if effect.has(key): effect[key] = int(effect[key])
	if ship.has("armed_trap"):
		for field in ["slot", "round", "amount", "level"]: ship.armed_trap[field] = int(ship.armed_trap[field])
		var trap: Dictionary = ship.armed_trap
		if trap.has("strike"):
			trap.strike = int(trap.strike)
		else:
			# Historical settled battles retain the occupied slot and paid cost.
			# Upgrade the validated armed record to the current card at that level.
			for base in Cards.TRAP_CARDS + [Cards.REACTIVE_BASTION]:
				if base.identity_key() == trap.card:
					trap.merge(base.with_upgrade(trap.level).effects.trap, true)
					break
	var history: Dictionary = ship.get(Persistent.HISTORY, {})
	if not history.is_empty():
		for period in ["incoming", "previous_incoming"]:
			var hits: Dictionary = history[period]
			for key in hits: hits[key] = int(hits[key])
	return ship


static func _valid_effects(ship: Dictionary, identities: Dictionary) -> bool:
	var ledger: Variant = ship.get(Persistent.ACTIVE, {})
	if not ledger is Dictionary or ledger.size() > Persistent.KINDS.size() + 4: return false
	for id in ledger:
		var effect: Variant = ledger[id]
		if not effect is Dictionary or not id is String: return false
		if effect.keys().any(func(key): return key not in EFFECT_FIELDS): return false
		if effect.get("id") != id or not identities.has(effect.get("source")): return false
		if not effect.get("name") is String or effect.name.is_empty() or effect.name.length() > 100: return false
		if not effect.get("used") is bool or not effect.get("source_is_holder") is bool: return false
		if not _number(effect.get("uses"), 1, Persistent.MAX_USES) or not _number(effect.get("turn_ends"), 0, Persistent.MAX_FUTURE_TURNS + 1): return false
		if not _number(effect.get("amount"), 1, 60): return false
		var kind: Variant = effect.get("kind")
		if kind not in Persistent.KINDS: return false
		var system_slot: bool = kind in ["production_boost", "production_jam"]
		var expected: String = kind + (":" + str(effect.get("stat", "")) if system_slot else "")
		if id != expected: return false
		var hostile: bool = kind in Persistent.HOSTILE
		if effect.source_is_holder == hostile: return false
		var spec := {"kind":kind,"amount":int(effect.amount)}
		for field in ["stat", "family", "category"]:
			if effect.has(field): spec[field] = effect[field]
		if kind in Persistent.CYCLES or kind in Persistent.NEXT_ACTION:
			spec.uses = int(effect.uses)
		elif effect.uses != 1:
			return false
		if effect.has("turns"):
			if not _number(effect.turns, 0, Persistent.MAX_FUTURE_TURNS): return false
			spec.turns = int(effect.turns)
		var max_ends: int = 0 if kind in Persistent.CYCLES else (
			int(spec.get("turns", 1)) + 1 if kind in Persistent.NEXT_ACTION else 1)
		if effect.turn_ends > max_ends or (max_ends > 0 and effect.turn_ends == 0): return false
		if not Contract.effects({"persistent": spec}).is_empty(): return false
	var history: Variant = ship.get(Persistent.HISTORY, {})
	if not history is Dictionary: return false
	if history.is_empty(): return true
	if history.size() != 3 or not history.get("last_discard") is bool: return false
	for key in ["incoming", "previous_incoming"]:
		var hits: Variant = history.get(key)
		if not hits is Dictionary: return false
		for stat in hits:
			if stat not in ["raw", "shields", "hull", "prevented"] or not _number(hits[stat], 0): return false
	return true


static func valid(data: Variant) -> bool:
	if not data is Dictionary or not _numbers(data.get("counters"), COUNTERS): return false
	if data.has("major_overdrive") and not preload("res://scripts/combat/resource_overdrive.gd").valid(data.major_overdrive): return false
	if data.counters.turn_number < 1 or data.counters.beam > 3: return false
	if data.counters.beam in [1, 2] and data.counters.charge_hull < 1: return false
	if not _numbers(data.get("drive"), DRIVE) or not _numbers(data.get("weather"), WEATHER): return false
	for key in ["used", "weather_active", "offline_started"]:
		if not data.get(key) is bool: return false
	if not data.get("rng") is Array or data.rng.size() != 4 or not data.rng.all(_seed): return false
	for key in ["ships", "hands", "failure", "failure_skip"]:
		if not data.get(key) is Dictionary: return false
	var identities := {}
	for card in Cards.CARDS + [SPECIAL]: identities[card.identity_key()] = true
	for side in SIDES:
		if not _numbers(data.ships.get(side), STATS) or not _valid_effects(data.ships[side], identities): return false
		if not preload("res://scripts/combat/skill_passives.gd").valid_state(data.ships[side]): return false
		if data.ships[side].hull <= 0 or data.ships[side].hull_capacity < 1: return false
		if not _number(data.failure.get(side), -1) or not data.failure_skip.get(side) is bool: return false
		var hand: Variant = data.hands.get(side)
		if not hand is Dictionary or not _seed(hand.get("rng")) or not hand.get("last") is String: return false
		if hand.get("allocation") not in ["balanced", "offense", "defense", "systems"]: return false
		if not hand.get("cards") is Array or hand.cards.size() != 6: return false
		if not hand.get("pending") is Array or hand.pending.size() > 6: return false
		for slot in hand.pending:
			if not _number(slot, 0, 5): return false
		if data.ships[side].has("armed_trap"):
			if not _valid_trap(data.ships[side].armed_trap, hand, int(data.counters.turn_number)): return false
		if not _valid_tactics(hand, data.ships[side].get("armed_trap", {}).get("slot", -1)): return false
		for id in hand.cards:
			if not id is String or (id != "" and not identities.has(id)): return false
	return true


static func _valid_trap(value: Variant, hand: Dictionary, round_number: int) -> bool:
	if not value is Dictionary or value.size() != (8 if value.has("strike") else 7): return false
	if not _number(value.get("slot"), 0, 5) or not _number(value.get("round"), 1, round_number): return false
	if not _number(value.get("level"), 0, 2) or not _number(value.get("amount"), 1, 60): return false
	if int(value.slot) in hand.pending or value.get("card") != hand.cards[int(value.slot)]: return false
	for base in Cards.TRAP_CARDS + [Cards.REACTIVE_BASTION]:
		if base.identity_key() != value.card: continue
		var card: Resource = base.with_upgrade(int(value.level))
		var spec: Dictionary = card.effects.trap
		if value.get("kind") != spec.kind or value.get("name") != card.card_name: return false
		if not value.has("strike"):
			if base in Cards.SHIP_EXCLUSIVE_CARDS: return false
			return value.amount == preload("res://scripts/combat/traps.gd").PREVIOUS_AMOUNTS[spec.kind] + 2 * int(value.level)
		return value.amount == spec.amount and _number(value.strike, 1, 60) and value.strike == spec.strike
	return false


static func _valid_tactics(hand: Dictionary, armed_slot: int) -> bool:
	var value: Variant = hand.get("tactics", {})
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if value.size() != 4 or not value.get("extra_used") is bool: return false
	if not _number(value.get("turns"), 0, 2): return false
	for field in ["locked", "revealed"]:
		if not _number(value.get(field), -1, 5): return false
		var slot: int = value[field]
		if slot >= 0 and (slot == armed_slot or slot in hand.pending or hand.cards[slot] == ""): return false
	if (value.turns == 0) != (value.revealed == -1): return false
	return true
