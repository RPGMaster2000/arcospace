extends RefCounted
## Only the player's hand, visible state and current public forecast enter this scorer.
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Rules = Execution.Rules
# Strike, guard, production, trap, extra action, preferred allocation, ground formation.
const PROFILES = {
	"burn": [2.6, 0.6, 0.45, 0.5, 3, "offense", "focus"],
	"emp": [0.65, 2.3, 0.9, 1.4, 2, "defense", "pair"],
	"guard": [1.0, 2.0, 1.0, 1.6, 2, "defense", "support"],
	"engine": [1.0, 0.9, 2.1, 0.7, 2, "systems", "spread"],
	"combo": [1.2, 1.0, 1.1, 1.2, 7, "balanced", "pair"],
	"adaptive": [1.4, 1.1, 1.0, 1.0, 3, "offense", "pair"],
	"beginner": [1.0, 1.0, 0.6, 0.3, 1, "balanced", "spread"],
}
var tactic: String
var weights: Array
var rng := RandomNumberGenerator.new()

func _init(name: String, sample: int) -> void:
	tactic = name
	weights = PROFILES[name]
	rng.seed = sample ^ 919

func allocate(actor: Dictionary, target: Dictionary, context: Dictionary) -> String:
	if tactic == "adaptive":
		if target.hull + target.shields <= 12: return "offense"
		if actor.hull + actor.shields < 18: return "defense"
		if actor.energy + actor.materials + actor.crew < 12: return "systems"
	if tactic in ["guard", "emp"] and context.get("kind") == 3 and context.get("active", false):
		return "offense"
	return weights[5]

func emp(actor: Dictionary, target: Dictionary) -> bool:
	if tactic == "emp": return true
	if tactic == "beginner": return actor.hull < 7
	if tactic == "burn": return actor.hull < 10 or target.shields > 15
	return target.hull + target.shields > 6 or actor.hull <= 15 or tactic == "guard"

func preference(card: Resource) -> float:
	var value := 4.0 if card.allocation_category == weights[5] else 0.0
	if tactic == "combo" and (card.play_again or card.effects.has("hand_tactic")): value += 7
	if tactic == "emp" and card.effects.has("shields"): value += 3
	if tactic == "guard" and card.effects.has("hull"): value += 3
	if tactic == "beginner": return card.cost
	return value + card.tier + (1.5 if card.signature_ship >= 0 else 0.0)

func choose(cards: Array, actor: Dictionary, target: Dictionary, context: Dictionary) -> Dictionary:
	var best := -INF
	var choice := {}
	var fallback := {}
	var worst := INF
	var locked := Execution.Traps.occupied(actor)
	var offline: bool = context.get("kind") == 3 and context.get("active", false)
	for slot in cards.size():
		var card: Resource = cards[slot]
		if card == null or slot == locked: continue
		var price := Execution.Persistent.cost(card, actor)
		var affinity := preference(card)
		var keep := affinity - maxf(0, price - actor[card.family]) * 0.45
		if tactic == "beginner": keep = slot
		if keep < worst:
			worst = keep
			fallback = {"slot":slot, "discard":true}
		if slot == context.get("locked_slot", -1) or not Execution.can_play(card, false, actor, context): continue
		var option: Dictionary = context.get("hand_options", {}).get(slot, {})
		if card.effects.has("hand_tactic") and option.is_empty(): continue
		var a := actor.duplicate(true)
		var b := target.duplicate(true)
		Execution.Effects.play(card, a, b, null, true, {}, -1, null, "", offline)
		if a.hull <= 0: continue
		var strike: float = target.hull - b.hull + 0.7 * (target.shields - b.shields)
		var guard: float = a.hull - actor.hull + 0.65 * (a.shields - actor.shields)
		var supply := 0.0
		for i in 3:
			var key: String = Rules.RESOURCES[i]
			var rate: String = Rules.PRODUCTION[i]
			supply += (a[key] - actor[key]) * 0.23 + (a[rate] - actor[rate]) * 3.2
			strike += (target[key] - b[key]) * 0.24 + (target[rate] - b[rate]) * 2.6
		var score: float = strike * weights[0] + guard * weights[1] + supply * weights[2] + affinity * 0.23
		var effect: Dictionary = card.effects.get("persistent", {})
		var ticks := float(effect.get("amount", 0)) * mini(2, effect.get("uses", 1))
		match effect.get("kind", ""):
			"scheduled_damage": score += ticks * weights[0]
			"scheduled_shields": score += ticks * 0.6 * weights[1]
			"scheduled_gain", "production_boost": score += ticks * 0.23 * weights[2]
		if card.effects.has("trap"):
			score += Execution.Traps.value(card.effects.trap, actor, target, offline) * weights[3]
		score += float(option.get("value", 0)) + (weights[4] if card.play_again else 0)
		if tactic != "beginner" and Execution.Modifier.storm_applies(card, context): score *= 1.65
		if tactic == "adaptive":
			if actor.hull + actor.shields < 18: score += guard
			if target.shields < 6: score += strike
		if tactic in ["combo","engine"] and actor[card.family] - price < 3:
			score -= 4
		if tactic == "combo" and card.play_again:
			for next in cards:
				if next != null and next != card and Execution.can_play(next, false, a, context):
					score += 3
					break
		if tactic == "beginner": score = score * 0.45 + rng.randf_range(-6, 6)
		elif b.hull <= 0: score += 1000
		if score > best:
			best = score
			choice = {"slot":slot, "discard":false, "selected":option.get("selected", -1)}
	if not choice.is_empty() and (best > 0 or tactic == "burn"): return choice
	return fallback
