extends RefCounted
## Active effects are value records keyed by mechanical kind on the affected ship.
## Source card IDs are stable across upgrades. All changes happen on combat snapshots.

const ACTIVE = "active_effects"
const HISTORY = "combat_history"
const RESOURCES = ["materials", "energy", "crew"]
const PRODUCTION = ["synthesizer", "reactor", "quarters"]
const HOSTILE = ["repair_block", "shield_suppression", "production_jam", "tax"]
const KINDS = ["tax", "attack_bonus", "penetration", "shield_bonus", "discount", "hull_guard",
	"production_guard", "repair_block", "shield_suppression", "production_boost", "production_jam",
	"scheduled_damage", "scheduled_gain", "scheduled_shields"]
const NEXT_ACTION = ["attack_bonus", "penetration", "shield_bonus", "discount"]
const OPPONENT_TURN = ["hull_guard", "production_guard"]
const CYCLES = ["production_boost", "production_jam", "scheduled_damage", "scheduled_gain", "scheduled_shields"]
const MAX_USES := 4
const MAX_FUTURE_TURNS := 3
const MAX_MAGNITUDE := 12


static func apply(spec: Dictionary, source: String, label: String, actor: Dictionary, target: Dictionary,
		observer: RefCounted = null) -> String:
	var kind: String = spec.kind
	var hostile := kind in HOSTILE
	var holder: Dictionary = target if hostile else actor
	var effect_id: String = kind
	if kind in ["production_boost", "production_jam"]:
		effect_id += ":" + spec.stat
	var effect: Dictionary = spec.duplicate()
	effect.id = effect_id
	effect.source = source
	effect.name = label
	effect.source_is_holder = not hostile
	effect.uses = int(spec.get("uses", 1))
	effect.turn_ends = 0 if kind in CYCLES else (int(spec.get("turns", 1)) + 1 if kind in NEXT_ACTION else 1)
	effect.used = false
	var active: Dictionary = holder.get(ACTIVE, {})
	var current: Dictionary = active.get(effect_id, {})
	var role := "target" if hostile else "actor"
	# One instance per mechanical slot. Weaker cards cannot extend a stronger one.
	if not current.is_empty():
		var declined: bool = effect.amount < current.amount
		if effect.amount == current.amount:
			declined = effect.uses < current.uses or effect.turn_ends < current.turn_ends \
				or (_qualification(effect) != _qualification(current) and effect.uses == current.uses)
			effect.used = current.used
		if declined:
			if observer != null:
				observer.persistent("effect_applied", role, effect_id, current, current, int(spec.amount), "declined")
			return "declined"
	active[effect_id] = effect
	holder[ACTIVE] = active
	var outcome := "created" if current.is_empty() else "replaced"
	if observer != null: observer.persistent("effect_applied", role, effect_id, current, effect, int(spec.amount), outcome)
	return outcome


static func _qualification(effect: Dictionary) -> Array:
	return [effect.get("family", ""), effect.get("category", "")]


static func get_effect(ship: Dictionary, id: String) -> Dictionary:
	return ship.get(ACTIVE, {}).get(id, {})


static func remove_effect(ship: Dictionary, id: String) -> void:
	var effects: Dictionary = ship.get(ACTIVE, {})
	effects.erase(id)
	if effects.is_empty(): ship.erase(ACTIVE)


static func spend(ship: Dictionary, id: String, observer: RefCounted = null, role := "actor") -> int:
	var effect := get_effect(ship, id)
	if effect.is_empty(): return 0
	var prior := effect.duplicate() if observer != null else {}
	effect.used = true
	effect.uses -= 1
	var amount: int = effect.amount
	if effect.uses == 0: remove_effect(ship, id)
	if observer != null: observer.persistent("effect_spent", role, id, prior, get_effect(ship, id), amount)
	return amount


static func eligible_discount(card: Resource, effect: Dictionary) -> bool:
	return (not effect.is_empty() and (not effect.has("family") or effect.family == card.family)
		and (not effect.has("category") or effect.category == card.allocation_category))


static func cost(card: Resource, actor: Dictionary) -> int:
	var discount := get_effect(actor, "discount")
	var taxed: int = card.cost + int(get_effect(actor, "tax").get("amount", 0))
	# Preserve a positive minimum on Play Again to protect resource conversion chains.
	var minimum := int(card.play_again and card.cost > 0)
	var reduced := maxi(minimum, taxed - int(discount.amount)) if eligible_discount(card, discount) else taxed
	if card.effects.has("trap"):
		reduced = maxi(0, reduced - preload("res://scripts/combat/skill_passives.gd").available(actor, "rapid_deployment"))
	return reduced


static func consume_price(card: Resource, actor: Dictionary, observer: RefCounted = null) -> void:
	var taxed: int = card.cost + int(get_effect(actor, "tax").get("amount", 0))
	if eligible_discount(card, get_effect(actor, "discount")) and taxed > int(card.play_again and card.cost > 0):
		spend(actor, "discount", observer)
	spend(actor, "tax", observer)


static func turn_end(actor: Dictionary, target: Dictionary, observer: RefCounted = null) -> Array[Dictionary]:
	var expired: Array[Dictionary] = []
	for holder in [actor, target]:
		var opposing: bool = is_same(holder, target)
		var active: Dictionary = holder.get(ACTIVE, {})
		for id in active.keys():
			var effect: Dictionary = active[id]
			if effect.turn_ends <= 0 or opposing != (effect.kind in OPPONENT_TURN): continue
			effect.turn_ends -= 1
			if effect.turn_ends == 0:
				expired.append(effect)
				remove_effect(holder, id)
				if observer != null:
					observer.persistent("effect_expired", "target" if opposing else "actor", id, effect, {}, 0)
	var history: Dictionary = target.get(HISTORY, {})
	if not history.is_empty():
		history.previous_incoming = history.incoming
		history.incoming = {}
	return expired


static func income_delta(ship: Dictionary, stat: String, observer: RefCounted = null) -> int:
	return spend(ship, "production_boost:" + stat, observer) - spend(ship, "production_jam:" + stat, observer)


static func uses_history(cards: Array) -> bool:
	return cards.any(func(card): return card != null and includes(card.effects, "retaliation"))


static func includes(effects: Dictionary, key: String) -> bool:
	if effects.has(key): return true
	var conditional: Dictionary = effects.get("conditional", {})
	return not conditional.is_empty() and (includes(conditional.get("then", {}), key)
		or includes(conditional.get("else", {}), key))


static func history() -> Dictionary:
	return {"incoming": {}, "previous_incoming": {}, "last_discard": false}


static func record_action(ship: Dictionary, discard: bool) -> void:
	if ship.has(HISTORY): ship[HISTORY].last_discard = discard


static func record_hit(ship: Dictionary, raw: int, shields: int, hull: int, prevented: int) -> void:
	if not ship.has(HISTORY) or raw <= 0: return
	var incoming: Dictionary = ship[HISTORY].incoming
	for amount in [["raw", raw], ["shields", shields], ["hull", hull], ["prevented", prevented]]:
		if amount[1] > 0: incoming[amount[0]] = int(incoming.get(amount[0], 0)) + int(amount[1])


static func retaliation(ship: Dictionary, cap: int) -> int:
	return mini(cap, int(ship.get(HISTORY, {}).get("previous_incoming", {}).get("hull", 0)))


static func describe(spec: Dictionary) -> String:
	var amount: int = spec.get("amount", 0)
	var uses: int = spec.get("uses", 1)
	var next: String = "Next %d" % uses if uses > 1 else "Next"
	match spec.get("kind", ""):
		"attack_bonus": return "%s damaging %s: +%d damage" % [next, "cards" if uses > 1 else "card", amount]
		"penetration": return "%s eligible damaging %s: +%d%% Shield penetration" % [next, "cards" if uses > 1 else "card", amount]
		"shield_bonus": return "%s Shield %s: +%d Shields each" % [next, "restorations" if uses > 1 else "restoration", amount] if uses > 1 else "Next Shield restoration: +%d Shields" % amount
		"tax": return "Enemy’s next play costs +%d (next turn)" % amount
		"discount":
			var qualifier := str(spec.get("family", spec.get("category", ""))).capitalize()
			if not qualifier.is_empty(): qualifier += " "
			return "%s %s%s cost %d less" % [next, qualifier, "cards" if uses > 1 else "card", amount] if uses > 1 else "Next %scard costs %d less" % [qualifier, amount]
		"hull_guard": return "Next enemy turn: prevent up to %d Hull damage from the first hit" % amount
		"production_guard": return "Next enemy turn: prevent up to %d production loss from the first sabotage card" % amount
		"repair_block": return "Block the enemy’s first Hull repair next turn"
		"shield_suppression": return "Enemy’s first Shield restoration next turn gains up to %d fewer Shields" % amount
		"production_boost", "production_jam":
			var jam: bool = spec.kind == "production_jam"
			var duration := "next turn" if uses == 1 else "for the next %d turns" % uses
			return "%s %s output %+d %s" % ["Enemy" if jam else "Your", str(spec.stat).capitalize(), -amount if jam else amount, duration]
		"scheduled_damage", "scheduled_gain", "scheduled_shields":
			var tick: String = {"scheduled_damage": "Deal %d damage", "scheduled_gain": "Gain %d " + str(spec.get("stat", "")).capitalize(), "scheduled_shields": "Gain %d Shields"}[spec.kind]
			return (tick % amount) + (" after income on your next %d turns" % uses if uses > 1 else " after income on your next turn")
	return ""


static func describe_card(spec: Dictionary, compact := false) -> String:
	var line := describe(spec)
	if spec.get("kind", "") in NEXT_ACTION:
		var turns: int = spec.get("turns", 1)
		match turns:
			0: line += " (through this turn)"
			1: line += " (through your next turn)" if compact else " until the end of your next turn"
			_: line += " (through your next %d turns)" % turns
	return line


static func readout(ship: Dictionary, side: String, current_actor: String) -> PackedStringArray:
	var lines := PackedStringArray()
	var player := side == "player"
	for effect in ship.get(ACTIVE, {}).values():
		var marker := "Buff" if effect.source_is_holder else "Debuff"
		var holder := "You" if player else "Enemy"
		var details := describe(effect)
		var expiry := "Ends this turn" if side == current_actor and effect.turn_ends == 1 else (
			"Through your next turn" if player else "Through the enemy’s next turn")
		if effect.kind == "repair_block":
			details = "First Hull repair blocked · " + expiry
		elif effect.kind == "tax":
			details = "Next played card costs +%d · %s" % [effect.amount, expiry]
		elif effect.kind == "shield_suppression":
			details = "First Shield restoration reduced by up to %d · %s" % [effect.amount, expiry]
		elif effect.kind in NEXT_ACTION:
			var turns_left: int = effect.turn_ends
			if side == current_actor: turns_left -= 1
			if turns_left > 1:
				expiry = "Through your next %d turns" % turns_left if player else "Through the enemy’s next %d turns" % turns_left
			details += " · " + expiry
		elif effect.kind in OPPONENT_TURN:
			var end := "Ends this turn" if side != current_actor else (
				"Through the enemy’s next turn" if player else "Through your next turn")
			details = details.trim_prefix("Next enemy turn: ") + " · " + end
		lines.append("%s · %s · %s\n%s" % [effect.name, holder, marker, details])
	return lines
