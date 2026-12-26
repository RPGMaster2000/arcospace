extends Node

# RESPONSIBILITY: Choose a legal move, using Starship Duel's priorities.
# DOES NOT: Spend resources, apply real effects or advance turns.
# EXTEND: Score simulated copies here; never sample live combat RNG or mutate a hand.
# Review card_effect_contract.gd coverage without treating a missing heuristic as a strategy defect.
const Traps = preload("res://scripts/combat/traps.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Modifier = preload("res://scripts/combat_modifier.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const FailureTactics = preload("res://scripts/combat/systems_failure_tactics.gd")
const Rules = preload("res://scripts/match_rules.gd")
@export var attack_below_hull: int = 15
@export var build_from_hull: int = 40
var rng := RandomNumberGenerator.new()
var tactical_weights: Dictionary = {}
var tactical_variation: float = 0.25
var planning_proficiency: float = 0.0
var hull_capacity: int = 35

#region Move selection


# Prefer safe immediate wins, then configured tactical scores or fallback priorities; discard if nothing is affordable.
func choose(cards: Array, actor: Dictionary, enemy: Dictionary, context: Dictionary = {}) -> Dictionary:
	enemy = Traps.public_ship(enemy)
	var locked_slot := Traps.occupied(actor)
	var held: Array[int] = []
	var affordable: Array[int] = []
	for slot in range(cards.size()):
		var card: Resource = cards[slot]
		if slot == locked_slot: continue
		if card != null:
			held.append(slot)
			if slot != context.get("locked_slot", -1) and Modifier.can_play_in_context(card, actor, context) \
				and (not card.effects.has("hand_tactic") or context.get("hand_options", {}).has(slot)):
				var trap: Dictionary = card.effects.get("trap", {})
				if trap.has("strike"):
					var offline: bool = context.get("kind") == 3 and context.get("active", false)
					var estimate := Traps.value(trap, actor, enemy, offline)
					if estimate < 1.0 + 0.30 * Persistent.cost(card, actor): continue
				affordable.append(slot)
	if locked_slot >= 0 and affordable.is_empty() and (held.is_empty() or
		Traps.value(actor[Traps.KEY], actor, enemy, context.get("kind") == 3 and context.get("active", false)) < 3.0):
		return {"slot": locked_slot, "discard": true}
	if held.is_empty():
		return {}
	if affordable.is_empty():
		return {"slot": FailureTactics.discard(held, cards, actor, enemy, _pick), "discard": true}
	# Modifier forecasts inform the early survival and victory gates.
	var forecasts: Dictionary = {}
	var kind: int = context.get("kind",0)
	for slot in affordable:
		var relevant: bool = (
			Modifier.storm_applies(cards[slot],context)
			or (kind == 3 and context.get("active",false))
			or (kind == 4 and context.get("miss_rate",30) > 0 and Modifier.is_combat(cards[slot].effects))
		)
		if relevant:
			forecasts[slot] = Forecast.predict(cards[slot],actor,enemy,context)
	# Simulate on copies: decision-making never mutates live game state.
	for slot in affordable:
		var simulated: Dictionary = actor.duplicate(true)
		var target: Dictionary = enemy.duplicate(true)
		Effects.play(cards[slot], simulated, target, null, true)
		var wins: bool = simulated.hull > 0 and Rules.wins(simulated, target)
		if forecasts.has(slot): wins = forecasts[slot].guaranteed_win
		if wins:
			return _play_move(slot, context)
	# Avoid fatal self damage when choosing a non-winning move.
	var safe: Array[int] = []
	for slot in affordable:
		var safe_actor: Dictionary = actor.duplicate(true)
		var safe_target: Dictionary = enemy.duplicate(true)
		Effects.play(cards[slot], safe_actor, safe_target, null, true)
		var survives: bool = safe_actor.hull > 0
		if forecasts.has(slot):
			# Incomplete enumeration cannot prove safety; retain old policy unless a fatal witness exists.
			if forecasts[slot].complete:
				survives = not forecasts[slot].possible_self_destruction
			else:
				survives = survives and not forecasts[slot].possible_self_destruction
		if survives:
			safe.append(slot)
	if safe.is_empty():
		return {"slot": _pick(affordable), "discard": true}
	affordable = safe
	if Rules.systems_failure_triggered(actor):
		if context.get("hand_options", {}).is_empty():
			return FailureTactics.choose(affordable, held, cards, actor, enemy, _tactical_pick, _pick)
		var move := FailureTactics.choose(affordable, held, cards, actor, enemy,
			func(options, hand, own, other): return _tactical_pick(options, hand, own, other, context), _pick)
		if not move.is_empty(): move.selected = context.get("hand_options", {}).get(move.slot, {}).get("selected", -1)
		return move
	var production_pressure: bool = not Rules.offline_systems(enemy).is_empty()
	var persistent_choices: bool = actor.has(Persistent.ACTIVE) or enemy.has(Persistent.ACTIVE)
	for slot in affordable:
		persistent_choices = persistent_choices or cards[slot].effects.has("hand_tactic") or cards[slot].effects.has("trap") or Persistent.includes(cards[slot].effects, "persistent") or Persistent.includes(cards[slot].effects, "retaliation")
		var categories: Array[String] = (
			preload("res://scripts/cards/card_preferences.gd").categories(cards[slot])
		)
		production_pressure = (
			production_pressure
			or ("disruption" in categories and "production" in categories)
			or cards[slot].effects.has("random_sabotage")
			or cards[slot].effects.has("sabotage")
		)
	if not tactical_weights.is_empty() or production_pressure or persistent_choices or planning_proficiency > 0.0:
		# Unprofiled opponents keep the basic policy with safety gates only.
		var ranked := forecasts if not tactical_weights.is_empty() else {}
		var best := _tactical_pick(affordable, cards, actor, enemy, context, ranked)
		var choice: Resource = cards[best]
		if choice.effects.has("trap"):
			var estimate := Traps.value(choice.effects.trap, actor, enemy, kind == 3 and context.get("active", false))
			if estimate < 1.0 + 0.30 * Persistent.cost(choice, actor):
				return {"slot": best, "discard": true}
		return _play_move(best, context)
	var attacks: Array[int] = []
	var repairs: Array[int] = []
	var upgrades: Array[int] = []
	for slot in affordable:
		var effects: Dictionary = cards[slot].effects
		if effects.get("damage", 0) > 0:
			attacks.append(slot)
		if effects.get("hull", 0) > 0:
			repairs.append(slot)
		if effects.has("production_other"):
			upgrades.append(slot)
		for key in Rules.PRODUCTION:
			if effects.get(key, 0) > 0:
				upgrades.append(slot)
				break
	if enemy.hull <= attack_below_hull and not attacks.is_empty():
		return {"slot": _pick(attacks), "discard": false}
	if actor.hull >= build_from_hull and not repairs.is_empty():
		return {"slot": _pick(repairs), "discard": false}
	if not upgrades.is_empty():
		return {"slot": _pick(upgrades), "discard": false}
	return {"slot": _pick(affordable), "discard": false}


#endregion

#region Scoring and tie breaks


func _play_move(slot: int, context: Dictionary) -> Dictionary:
	var move := {"slot": slot, "discard": false}
	var selected: int = context.get("hand_options", {}).get(slot, {}).get("selected", -1)
	if selected >= 0: move.selected = selected
	return move


# Uses only public combat state and conservative effect simulation, never the player's hand.
func _tactical_pick(slots: Array[int], cards: Array, actor: Dictionary, enemy: Dictionary,
		context: Dictionary = {}, forecasts: Dictionary = {}) -> int:
	var best: int = slots[0]
	var best_score: float = -INF
	for slot in slots:
		var score: float = 0.0
		# Average deterministic hypothetical targets; never roll live combat RNG for a preview.
		var targets: Array[int] = [-1]
		# The survival gate has already resolved active modifiers. Only reuse
		# a certain result. The preview's branches are not probability samples.
		var forecast: Dictionary = forecasts.get(slot, {})
		var certain: bool = not forecast.is_empty() and forecast.complete and forecast.outcomes.size() == 1
		if not certain and _has_random_sabotage(cards[slot].effects):
			targets = [0, 1, 2]
		for target_index in targets:
			var card: Resource = cards[slot]
			var next_actor: Dictionary
			var next_enemy: Dictionary
			if certain:
				next_actor = forecast.outcomes[0].actor
				next_enemy = forecast.outcomes[0].target
			else:
				next_actor = actor.duplicate(true)
				next_enemy = enemy.duplicate(true)
				Effects.play(card, next_actor, next_enemy, null, true, {}, target_index, null, "",
					context.get("kind", 0) == 3 and context.get("active", false))
			var future := 0.0
			if Persistent.includes(card.effects, "persistent"):
				var next_effects := additional_effect_value(actor, next_actor, next_enemy, cards, slot)
				var inflicted := additional_effect_value(enemy, next_enemy, next_actor, [], -1)
				if context.get("kind", 0) == 4 and Modifier.is_combat(card.effects):
					inflicted *= 1.0 - float(context.get("miss_rate", 30)) / 100.0
				future = next_effects + inflicted
			if card.effects.has("trap"):
				future = Traps.value(card.effects.trap, actor, enemy, context.get("kind") == 3 and context.get("active", false)) - 1.0
			var hand_value: float = context.get("hand_options", {}).get(slot, {}).get("value", 0.0)
			if card.effects.get("hand_tactic", {}).get("kind", "") in ["jam", "scramble"] and context.get("kind") == 4:
				hand_value *= 1.0 - float(context.get("miss_rate", 30)) / 100.0
			var position: float = _position_score(card, actor, enemy, next_actor, next_enemy)
			if card.effects.has("hand_tactic") and card.play_again and context.get("tactical_extra_used", false):
				position -= float(tactical_weights.get("play_again", 1.0))
			if planning_proficiency > 0.0 and target_index == -1:
				future += planning_proficiency * _follow_up(actor, enemy, next_actor, next_enemy, cards, slot, context)
			score += (position + future + hand_value) / targets.size()
		score += rng.randf_range(-tactical_variation, tactical_variation) * maxf(1.0, absf(score))
		if score > best_score:
			best_score = score
			best = slot
	return best


func _follow_up(actor: Dictionary, enemy: Dictionary, next_actor: Dictionary, next_enemy: Dictionary,
		cards: Array, used_slot: int, context: Dictionary) -> float:
	# Value improved access to known attacks. The opposing action and new draws are uncertain.
	var before := actor.duplicate(true)
	var after := next_actor.duplicate(true)
	var immediate: bool = cards[used_slot].play_again
	if not immediate:
		for i in Rules.RESOURCES.size():
			before[Rules.RESOURCES[i]] += before[Rules.PRODUCTION[i]]
			after[Rules.RESOURCES[i]] += after[Rules.PRODUCTION[i]]
	var best := 0.0
	var checked := 0
	for slot in cards.size():
		var card: Resource = cards[slot]
		if card == null or slot == used_slot or slot == Traps.occupied(actor) or slot == context.get("locked_slot", -1):
			continue
		if card.allocation_category != "offense" or card.effects.has("hand_tactic") or not Modifier.can_play_in_context(card, after, context):
			continue
		var damage := _known_attack_value(card, after, next_enemy, context)
		var baseline := _known_attack_value(card, before, enemy, context) if Modifier.can_play_in_context(card, before, context) else 0.0
		best = maxf(best, damage - baseline)
		checked += 1
		if checked == 3:
			break
	return minf(16.0, best) * (0.65 if immediate else 0.35)


func _known_attack_value(card: Resource, actor: Dictionary, enemy: Dictionary, context: Dictionary) -> float:
	var own := actor.duplicate(true)
	var target := enemy.duplicate(true)
	Effects.play(card, own, target, null, true, {}, -1, null, "",
		context.get("kind") == 3 and context.get("active", false))
	return 0.0 if own.hull <= 0 else enemy.hull - target.hull + (enemy.shields - target.shields) * 0.55


func additional_effect_value(before: Dictionary, after: Dictionary, opponent: Dictionary, cards: Array, used_slot: int) -> float:
	var added := 0.0
	for id in after.get(Persistent.ACTIVE, {}):
		var next := Persistent.get_effect(after, id)
		var previous := Persistent.get_effect(before, id)
		if previous == next: continue
		added += maxf(0.0, _effect_value(next, after, opponent, cards, used_slot)
			- _effect_value(previous, after, opponent, cards, used_slot))
	return added


func _effect_value(effect: Dictionary, holder: Dictionary, opponent: Dictionary, cards: Array, used_slot: int) -> float:
	if effect.is_empty(): return 0.0
	var amount: float = effect.amount
	var uses: int = effect.uses
	var kind: String = effect.kind
	if kind in Persistent.NEXT_ACTION:
		var qualifying := 0
		for slot in cards.size():
			var held: Resource = cards[slot]
			if slot == used_slot or held == null: continue
			var useful: bool = (Persistent.eligible_discount(held, effect) if kind == "discount"
				else _has_operation(held.effects, "shields" if kind == "shield_bonus" else "damage"))
			var income: String = Rules.PRODUCTION[Rules.RESOURCES.find(held.family)]
			if useful and held.cost <= int(holder[held.family]) + int(holder[income]) + (amount if kind == "discount" else 0):
				qualifying += 1
		var availability := minf(1.0, 0.04 + qualifying * 0.52)
		var magnitude := amount
		if kind == "penetration": magnitude = amount * 0.10 if opponent.shields > 0 else 0.0
		var weight: float = {
			"attack_bonus": tactical_weights.get("damage", 1.0),
			"penetration": tactical_weights.get("damage", 1.0),
			"shield_bonus": tactical_weights.get("shields", 0.4),
			"discount": tactical_weights.get("resources", 0.3)
		}[kind]
		return magnitude * weight * availability * mini(uses, maxi(1, qualifying)) * (0.75 + 0.125 * int(effect.turn_ends))
	match kind:
		"hull_guard": return amount * (0.8 if holder.shields < 5 else 0.35)
		"production_guard":
			# Public vulnerability justifies a guard without assuming hidden sabotage.
			return amount * (1.3 if Rules.offline_systems(holder).size() == 1 else 0.18)
		"tax": return amount * 0.65
		"repair_block": return minf(6.0, maxi(0, holder.hull_capacity - holder.hull) * 0.30)
		"shield_suppression": return amount * (0.60 if holder.shields < 5 else 0.30)
		"production_jam": return minf(holder[effect.stat], amount) * uses * 0.7
		"production_boost", "scheduled_gain": return amount * uses * float(tactical_weights.get("resources", 0.3)) * 0.8
		"scheduled_shields": return amount * uses * float(tactical_weights.get("shields", 0.4)) * 0.75
		"scheduled_damage": return amount * uses * (0.8 if opponent.shields < 5 else 0.55) * float(tactical_weights.get("damage", 1.0))
	return 0.0


static func _has_operation(effects: Dictionary, key: String) -> bool:
	if int(effects.get(key, 0)) > 0: return true
	var conditional: Dictionary = effects.get("conditional", {})
	return not conditional.is_empty() and (_has_operation(conditional.get("then", {}), key)
		or _has_operation(conditional.get("else", {}), key))


static func expected_random_gain(effects: Dictionary) -> float:
	# Random resource gains are absent from conservative simulation; value their expectation.
	var random_value: float = (
		float(effects.get("random_gain", 0)) + float(effects.get("random_gain_other", 0))
	)
	if effects.has("random_gain_range_other"):
		random_value += (
			(
				float(effects.random_gain_range_other.min)
				+ float(effects.random_gain_range_other.max)
			)
			/ 2.0
		)
	return random_value


func _shield_delta(before: int, after: int) -> float:
	# Keep full value up to half a hull of protection, including when a
	# single card crosses the threshold. Never discount sacrifices or losses.
	var gained := after - before
	var surplus := clampf(after - float(hull_capacity) * 0.5, 0.0, maxi(0, gained))
	return gained - 0.75 * surplus


func _position_score(
	card: Resource,
	actor: Dictionary,
	enemy: Dictionary,
	next_actor: Dictionary,
	next_enemy: Dictionary
) -> float:
	var score: float = 0.0
	score += (enemy.hull - next_enemy.hull) * float(tactical_weights.get("damage", 1.0))
	var healed: int = mini(hull_capacity, next_actor.hull) - mini(hull_capacity, actor.hull)
	score += (
		healed
		* float(tactical_weights.get("hull", 1.0))
		* (2.0 if actor.hull < hull_capacity / 2 else 1.0)
	)
	score += _shield_delta(actor.shields, next_actor.shields) * float(tactical_weights.get("shields", 0.4))
	score += ((enemy.shields - next_enemy.shields) * float(tactical_weights.get("disruption", 0.4)))
	for index in range(Rules.RESOURCES.size()):
		var resource: String = Rules.RESOURCES[index]
		var production: String = Rules.PRODUCTION[index]
		var saturation := clampf((float(actor[resource]) - 16.0) / 32.0, 0.0, 1.0) * planning_proficiency
		score += (next_actor[resource] - actor[resource]) * float(tactical_weights.get("resources", 0.3)) * (1.0 - 0.8 * saturation)
		score += (
			(enemy[resource] - next_enemy[resource])
			* float(tactical_weights.get("disruption", 0.4))
		)
		score += (
			(next_actor[production] - actor[production])
			* float(tactical_weights.get("production", 4.0)) * (1.0 - 0.65 * saturation)
		)
		score += (
			(enemy[production] - next_enemy[production])
			* float(tactical_weights.get("disruption", 0.4))
			* 2.0
		)
	score += expected_random_gain(card.effects) * float(tactical_weights.get("resources", 0.3))
	score += float(tactical_weights.get("play_again", 1.0)) if card.play_again else 0.0
	var newly_offline: int = (
		Rules.offline_systems(next_enemy).size() - Rules.offline_systems(enemy).size()
	)
	# Crossing the threshold is the objective; extra shutdowns during failure
	# retain ordinary production-denial value without another activation bonus.
	if not Rules.systems_failure_triggered(enemy):
		score += newly_offline * 12.0
		if Rules.systems_failure_triggered(next_enemy):
			score += 68.0
	if Rules.systems_failure_triggered(enemy):
		var urgency: float = 1.0 / maxi(1, int(enemy.get("systems_failure_remaining", 1)))
		for key in Rules.RESOURCES:
			score += (enemy[key] - next_enemy[key]) * (0.5 + urgency)
	return score


static func _has_random_sabotage(effects: Dictionary) -> bool:
	if effects.has("random_sabotage"):
		return true
	var condition: Dictionary = effects.get("conditional", {})
	return (
		(
			_has_random_sabotage(condition.get("then", {}))
			or _has_random_sabotage(condition.get("else", {}))
		)
		if not condition.is_empty()
		else false
	)


func _pick(slots: Array[int]) -> int:
	return slots[rng.randi_range(0, slots.size() - 1)]

#endregion
