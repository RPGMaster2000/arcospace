extends RefCounted
## Hand effects run at the shared action boundary. The observer only receives
## the single card awarded by a scan, never the opposing hand itself.
const FILTERS = ["", "offense", "defense", "systems", "materials", "energy", "crew", "repair"]
const KINDS = ["seek", "replace", "scan", "jam", "scramble"]
const Persistent = preload("res://scripts/combat/persistent_effects.gd")


static func describe(spec: Dictionary) -> String:
	var filter: String = spec.get("filter", "").capitalize()
	var kind: String = spec.kind
	match kind:
		"seek":
			var article := "an" if filter in ["Offense", "Energy"] else "a"
			return "Refill with %s %s card if available" % [article, filter]
		"replace": return "Replace a chosen hand card" if filter.is_empty() else "Replace a chosen card with a %s card" % filter
		"scan": return "Reveal an enemy card for up to 2 enemy turns"
		"jam": return "Jam one enemy card for the enemy’s next turn"
		"scramble": return "Force one enemy card to be replaced"
	return ""


static func candidates(hand: Node, slot: int, filter: String) -> Array[int]:
	var result: Array[int] = []
	for index in hand.cards.size():
		if index != slot and hand.targetable(index) and hand.can_draw_filtered(index, filter, true):
			result.append(index)
	return result


static func legal(card: Resource, slot: int, discard: bool, action: Dictionary) -> bool:
	if action.is_empty(): return discard or not card.effects.has("hand_tactic")
	var hand: Node = action.hand
	if slot < 0 or slot >= hand.cards.size(): return false
	var spec: Dictionary = card.effects.get("hand_tactic", {})
	if not spec.is_empty() and hand.cards[slot] != card: return false
	# Disarming and discarding a jammed card are both legal.
	if hand.occupied_trap_slot.is_valid() and int(hand.occupied_trap_slot.call()) == slot: return discard
	if discard: return true
	if hand.locked_slot == slot: return false
	if spec.get("kind") == "replace":
		return action.get("selected", -1) in candidates(hand, slot, spec.get("filter", ""))
	return true


static func apply(spec: Dictionary, action: Dictionary, result: Dictionary) -> void:
	var hand: Node = action.hand
	var opposing: Node = action.opposing
	var filter: String = spec.get("filter", "")
	match spec.kind:
		"seek":
			hand.next_draw_filter = filter
			result.kind = "seek"
		"replace":
			var selected: int = action.selected
			var before: Resource = hand.cards[selected]
			if hand.force_replace(selected, filter):
				result.merge({"kind": "replace", "slot": selected, "before": before, "after": hand.cards[selected]})
			else:
				result.kind = "empty"
		"scan":
			var selected := _pick_slot(hand.rng, opposing, opposing.revealed_slot)
			if selected >= 0:
				opposing.revealed_slot = selected
				result.kind = "scan"
			if opposing.revealed_card() != null or selected >= 0:
				opposing.reveal_turns = 2
		"jam", "scramble":
			if spec.kind == "jam" and opposing.locked_slot != -1: return
			var precise: bool = opposing.revealed_card() != null
			var selected: int = opposing.revealed_slot if precise else _pick_slot(hand.rng, opposing, -1)
			if selected < 0: return
			if spec.kind == "jam":
				opposing.locked_slot = selected
				result.merge({"kind": "jam", "targeted": precise})
			elif opposing.force_replace(selected, ""):
				result.merge({"kind": "scramble", "slot": selected, "targeted": precise})
			else:
				result.kind = "empty"


static func _pick_slot(rng: RandomNumberGenerator, hand: Node, skip: int) -> int:
	var possible: Array[int] = []
	for index in hand.cards.size():
		if index != skip and hand.targetable(index): possible.append(index)
	if possible.is_empty(): return -1
	return possible[rng.randi_range(0, possible.size() - 1)] if possible.size() > 1 else possible[0]


## This is an estimate based on own cards and public reserves. New draws remain unknown.
static func ai_options(hand: Node, opposing: Node, actor: Dictionary, target: Dictionary, context: Dictionary) -> Dictionary:
	var options := {}
	var scanned: Resource = opposing.revealed_card()
	for slot in hand.cards.size():
		var card: Resource = hand.cards[slot]
		if card == null or not card.effects.has("hand_tactic"): continue
		var spec: Dictionary = card.effects.hand_tactic
		var filter: String = spec.get("filter", "")
		var selected := -1
		var value := 0.0
		var danger: bool = actor.hull <= actor.hull_capacity * 0.5
		match spec.kind:
			"replace":
				var worst := INF
				for index in candidates(hand, slot, filter):
					var held: Resource = hand.cards[index]
					var quality := float(held.effects.get("damage", 0)) * (0.25 if danger else 0.55)
					quality += float(held.effects.get("hull", 0)) * (0.65 if danger else 0.18)
					quality += 2.0 if held.tier > 1 else 0.0
					quality += 1.0 if Persistent.cost(held, actor) <= int(actor[held.family]) else -2.0
					if quality < worst:
						worst = quality
						selected = index
				value = clampf(2.5 - worst, 0.0, 5.0)
			"seek":
				if hand.can_draw_filtered(slot, filter):
					value = 4.0 if (danger and filter in ["defense", "repair"]) or (target.hull < 18 and filter == "offense") else 2.0
			"scan": value = 2.6 if scanned == null else 0.6
			"jam", "scramble":
				value = 2.3 if spec.kind == "jam" else 1.4
				if scanned != null:
					value = 2.0 + minf(6.0, scanned.effects.get("damage", 0) * 0.4)
					if Persistent.cost(scanned, target) > int(target[scanned.family]): value *= 0.45
		var action := {"hand": hand, "opposing": opposing, "selected": selected}
		if legal(card, slot, false, action):
			options[slot] = {"selected": selected, "value": value}
	if options.is_empty() and hand.locked_slot == -1 and not hand.tactical_extra_used:
		return context
	var result := context.duplicate()
	result.hand_options = options
	result.locked_slot = hand.locked_slot
	result.tactical_extra_used = hand.tactical_extra_used
	return result
