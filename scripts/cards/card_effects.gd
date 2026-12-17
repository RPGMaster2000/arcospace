extends RefCounted

# RESPONSIBILITY: Pay for and apply a card to two state dictionaries.
# DOES NOT: Draw cards, grant turn income, choose AI moves or update the UI.
const Traps = preload("res://scripts/combat/traps.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Skills = preload("res://scripts/combat/skill_passives.gd")
const RESOURCES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION

# Optional forecast_draws replays explicit choices at the SAME draw sites; live calls leave it null.
# Independent combat RNG; simulation mode never samples this generator.
static var combat_rng: RandomNumberGenerator = _new_rng()

#region Effect resolution


static func can_pay(card: Resource, actor: Dictionary) -> bool:
	if card == null or (card.effects.has("trap") and actor.has(Traps.KEY)) or actor.get(card.family, 0) < Persistent.cost(card, actor):
		return false
	var effects: Dictionary = card.effects
	return (int(actor.shields) >= int(effects.get("shield_sacrifice", 0))
		and (not effects.has("hull_sacrifice") or int(actor.hull) > int(effects.hull_sacrifice)))


# Mutate the supplied state dictionaries; Board writes them back, while EnemyAI passes copies.
# EXTEND: Add the key to card_effect_contract.gd and its executable consumer coverage first.
# See docs/card_effect_contract.md; this resolver remains authoritative for ordering and RNG.
static func play(
	card: Resource,
	actor: Dictionary,
	enemy: Dictionary,
	generator: RandomNumberGenerator = null,
	simulate: bool = false,
	damage_report: Dictionary = {},
	simulation_production_target: int = -1,
	forecast_draws: RefCounted = null,
	attack_advantage: String = "",
	shields_offline: bool = false,
	card_landed: bool = true,
	presentation: RefCounted = null
) -> bool:
	damage_report.clear()
	damage_report.merge({"actor": 0, "target": 0})
	if not can_pay(card, actor):
		return false
	var paid := Persistent.cost(card, actor)
	actor[card.family] -= paid
	if presentation != null:
		presentation.record("payment", "actor", card.family, actor[card.family] + paid, actor[card.family], -paid)
		if not card_landed:
			presentation.record("miss", "target", "", 0, 0, 0, {"cause": "nebula"})
	Persistent.consume_price(card, actor, presentation)
	Persistent.record_action(actor, false)
	var action := {"card": card, "landed": card_landed, "shields_offline": shields_offline, "grants": []}
	if presentation != null:
		action.presentation = presentation
		action.capture_delivery = true
	var sacrifice: int = card.effects.get("shield_sacrifice", 0)
	actor.shields -= sacrifice
	if presentation != null and sacrifice != 0:
		presentation.record("shield_sacrifice", "actor", "shields", actor.shields + sacrifice, actor.shields, -sacrifice)
	if sacrifice > 0:
		Skills.gain(actor, "discharge_recovery", "crew", presentation)
	_apply_effects(
		card.effects,
		card.family,
		actor,
		enemy,
		generator,
		simulate,
		damage_report,
		simulation_production_target,
		forecast_draws,
		attack_advantage,
		action
	)
	var legacy_hit := Traps.after_card(enemy, damage_report, action) if enemy.has(Traps.KEY) else 0
	resolve_trap_reaction(actor, enemy, damage_report, legacy_hit, action)
	if card_landed and card.allocation_category == "systems":
		Skills.gain(actor, "industrial_reserve", "materials", presentation)
	if action.get("reduced_production", false) and enemy.hull > 0:
		var shock := Skills.take(actor, "system_shock", presentation)
		if shock > 0:
			_opposing_hit(enemy, shock, 0.0, damage_report,
				{"shields_offline": shields_offline, "allow_traps": false, "presentation": presentation if action.get("capture_delivery", false) else null,
					"capture_delivery": action.get("capture_delivery", false), "hit_cause": "system_shock"})
	if card.effects.has("hand_tactic"):
		damage_report.hand_tactic = card.effects.hand_tactic
	if not action.grants.is_empty():
		damage_report.persistent_events = []
		for spec in action.grants:
			damage_report.persistent_events.append(Persistent.apply(spec, card.identity_key(), card.card_name, actor, enemy, presentation))
	return true


# Ordered resolution: ordinary keys first, then the selected conditional branch. No nested payment.
static func _apply_effects(
	effects: Dictionary,
	family: String,
	actor: Dictionary,
	enemy: Dictionary,
	generator: RandomNumberGenerator,
	simulate: bool,
	damage_report: Dictionary,
	simulation_production_target: int,
	forecast_draws: RefCounted = null,
	attack_advantage: String = "",
	action: Dictionary = {}
) -> void:
	var presentation: RefCounted = action.get("presentation")
	var starting_production: Array = PRODUCTION.map(func(key): return actor[key])
	for key in ["hull", "shields"] + RESOURCES + PRODUCTION:
		var amount: int = int(effects.get(key, 0))
		if key == "hull" and amount > 0:
			if not action.has("repair_blocked"):
				action.repair_blocked = Persistent.spend(actor, "repair_block", presentation) > 0
			if action.repair_blocked:
				amount = 0
			elif int(actor.hull) < int(actor.get("hull_capacity", actor.hull)):
				var bonus := Skills.repair(actor, "repair_efficiency", amount)
				# Consume on a qualifying repair even if the card already fills the Hull.
				Skills.take(actor, "repair_efficiency", presentation)
				amount += bonus
		elif key == "shields" and amount > 0 and not action.get("shields_offline", false):
			amount = _shield_restoration(amount, actor, action)
		actor[key] += amount
		if presentation != null and effects.has(key):
			var kind := "repair" if key == "hull" else ("shield_restore" if key == "shields" else (
				"resource" if key in RESOURCES else "production"))
			# Signed reserve and shield effects are clamped later in this group.
			var current: int = actor[key] if key == "hull" else maxi(0, actor[key])
			var prior: int = actor[key] - amount
			var capacity: int = actor.get("hull_capacity", current)
			if key == "hull" and amount > 0 and current > capacity:
				var repaired := maxi(prior, capacity)
				if repaired > prior: presentation.record("repair", "actor", key, prior, repaired, int(effects[key]))
				presentation.record("plating", "actor", key, repaired, current, int(effects[key]), {"capacity": capacity})
			else:
				presentation.record(kind, "actor", key, prior, current, int(effects[key]))
	# TUNE in each .tres: production_other.type maps production to its matching resource.
	var upgrade: Dictionary = effects.get("production_other", {})
	var production: String = upgrade.get("type", "")
	var index: int = PRODUCTION.find(production)
	if index >= 0 and RESOURCES[index] != family:
		actor[production] += int(upgrade.get("production", 0))
		actor[RESOURCES[index]] += int(upgrade.get("resource", 0))
		if action.get("capture_delivery", false):
			for key in [production, RESOURCES[index]]:
				var added: int = int(upgrade.get("production" if key == production else "resource", 0))
				presentation.record("production" if key == production else "resource",
					"actor", key, actor[key] - added, maxi(0, actor[key]), added)
	for key in PRODUCTION:
		actor[key] = maxi(0, actor[key])
		var adjustment: Dictionary = effects.get("enemy_production", {})
		_change_enemy_production(enemy, key, int(adjustment.get(key, 0)), action, damage_report)
	for slot in PRODUCTION.size():
		if int(actor[PRODUCTION[slot]]) > int(starting_production[slot]):
			Skills.gain(actor, "production_dividend", "materials", presentation)
			break
	for key in RESOURCES + ["shields"]:
		actor[key] = maxi(0, actor[key])
	# Exchanges use both reserves from the same snapshot, after payment; never the cost family.
	var swapped: String = str(effects.get("swap_resource", ""))
	if swapped in RESOURCES and swapped != family:
		var reserves: Array = [actor[swapped], enemy[swapped]]
		actor[swapped] = reserves[1]
		enemy[swapped] = reserves[0]
		if action.get("capture_delivery", false):
			presentation.record("swap", "target", swapped, reserves[1], reserves[0], 0,
				{"recipient_before": reserves[0], "recipient_after": reserves[1]})
	# Random bonuses are ignored for conservative AI win checks: no assumed lucky gain.
	if not simulate:
		var random_source = forecast_draws if forecast_draws != null else (combat_rng if generator == null else generator)
		for key in ["random_gain", "random_gain_other", "random_gain_range_other"]:
			if not effects.has(key):
				continue
			var choices: Array = RESOURCES.duplicate()
			if key != "random_gain":
				choices.erase(family)
			var resource: String = choices[random_source.randi_range(0, choices.size() - 1)]
			var amount: int = 0
			if key == "random_gain_range_other":
				var bounds: Dictionary = effects[key]
				amount = random_source.randi_range(
					int(bounds.get("min", 0)), int(bounds.get("max", 0))
				)
			else:
				amount = int(effects[key])
			actor[resource] += amount
			if presentation != null:
				presentation.record("resource", "actor", resource, actor[resource] - amount, actor[resource], amount, {"cause": "random_gain"})
	if effects.get("swap_shields", false):
		var previous: int = actor.shields
		actor.shields = enemy.shields
		enemy.shields = previous
		if action.get("capture_delivery", false):
			presentation.record("swap", "target", "shields", actor.shields, enemy.shields, 0,
				{"recipient_before": previous, "recipient_after": actor.shields})
	var backlash: int = 0
	var field_before: int = enemy.shields
	var collapse: Dictionary = effects.get("shield_collapse", {})
	if not collapse.is_empty():
		if enemy.shields >= int(collapse.get("threshold", 10)):
			# AI assumes the harmful outcome, without sampling combat RNG.
			var source = forecast_draws if forecast_draws != null else (combat_rng if generator == null else generator)
			if simulate or source.randf() < float(collapse.get("chance", 0.5)):
				backlash = int(collapse.get("self_damage", 10))
		enemy.shields = 0
	# Strict threshold checked at resolution; exactly the threshold never qualifies.
	if effects.has("shield_collapse_below") and enemy.shields < int(effects.shield_collapse_below):
		enemy.shields = 0
	# Shield breaking happens before regular damage (Breach Charge).
	enemy.shields = maxi(0, enemy.shields - int(effects.get("break_shields", 0)))
	if presentation != null and int(enemy.shields) < field_before:
		presentation.record("shield_strip", "target", "shields", field_before, enemy.shields,
			-int(effects.get("break_shields", 0)))
	var damage: int = int(effects.get("damage", 0))
	if effects.has("retaliation"): damage += Persistent.retaliation(actor, int(effects.retaliation))
	var orbital := attack_advantage.begins_with("orbital_superiority:")
	var research := attack_advantage.get_slice(":", 2) if orbital else attack_advantage
	if research == "damage": damage = floori(damage * 1.5 + 0.5)
	if orbital: damage = floori(damage * (1.0 + float(attack_advantage.get_slice(":", 1))) + 0.5)
	var pierce: float = 1.0 if research == "penetration" else float(effects.get("pierce", 0.0))
	if damage > 0 and not action.get("attacked", false):
		action.attacked = true
		if action.get("landed", false) and int(enemy.hull) > 0:
			damage += Skills.take(actor, "opening_volley", presentation)
		damage += Persistent.spend(actor, "attack_bonus", presentation)
		if pierce < 1.0: pierce = minf(1.0, pierce + Persistent.spend(actor, "penetration", presentation) / 100.0)
	if damage > 0 and (pierce > 0.0 or enemy.shields == 0) and enemy.hull > 0 and action.get("landed", false):
		damage += Skills.take(actor, "predatory_instinct", presentation)
	if damage > 0 and Traps.kind(enemy) == "screen" and not action.shields_offline:
		var requested := Traps.consume(enemy, damage_report, presentation)
		var restored := _shield_restoration(requested, enemy, action, "target")
		enemy.shields += restored
		if presentation != null:
			presentation.trap_effect(damage_report.trap, "shield_restore", "target", "shields",
				enemy.shields - restored, enemy.shields, requested)
		damage_report.trap_value = restored
		damage_report.trap_shields_before_hit = enemy.shields
	var blocked := _opposing_hit(enemy, damage, pierce, damage_report, action)
	if blocked > 0:
		Skills.gain(enemy, "capacitor_absorption", "energy", presentation, "target")
	action.absorbed = int(action.get("absorbed", 0)) + blocked
	if field_before > 0 and enemy.shields == 0:
		action.broke_shields = true
		Skills.gain(actor, "shield_breach", "energy", presentation)
	if blocked > 0 and enemy.shields == 0:
		var recovered := int(effects.get("energy_on_shield_break", 0))
		actor.energy += recovered
		if presentation != null and recovered != 0:
			presentation.record("resource", "actor", "energy", actor.energy - recovered, actor.energy,
				recovered, {"cause": "shield_break"})
	var reclaimed := mini(blocked, int(effects.get("materials_from_shields", 0)))
	actor.materials += reclaimed
	if presentation != null and reclaimed != 0:
		presentation.record("resource", "actor", "materials", actor.materials - reclaimed, actor.materials,
			reclaimed, {"cause": "shield_contact"})
	if effects.has("steal") and Traps.kind(enemy) == "agent":
		var budget := Traps.consume(enemy, damage_report, presentation)
		var stolen := 0 if damage_report.trap.has("strike") else mini(int(actor.crew), budget)
		damage_report.trap_value = stolen
		actor.crew -= stolen
		enemy.crew += stolen
		if presentation != null and stolen > 0:
			presentation.trap_effect(damage_report.trap, "transfer", "actor", "crew", actor.crew + stolen,
				actor.crew, -budget, {"recipient_before": enemy.crew - stolen, "recipient_after": enemy.crew})
		action.block_theft = true
	for key in RESOURCES:
		var drain: Dictionary = effects.get("drain", {})
		var steal: Dictionary = effects.get("steal", {})
		var loss := mini(int(enemy[key]), int(drain.get(key, 0)))
		loss -= _countermeasure(enemy, key, loss, action, damage_report)
		enemy[key] -= loss
		if presentation != null and int(drain.get(key, 0)) > 0:
			presentation.record("drain", "target", key, enemy[key] + loss, enemy[key], -int(drain.get(key, 0)))
		var available: int = mini(enemy[key], int(steal.get(key, 0)))
		var taken: int = 0 if action.get("block_theft", false) else available
		if presentation != null and available > taken:
			presentation.trap_effect(damage_report.trap, "theft_prevention", "target", key, enemy[key],
				enemy[key], -int(steal[key]), {"prevented": available - taken})
		enemy[key] -= taken
		actor[key] += taken
		if presentation != null and int(steal.get(key, 0)) > 0 and not action.get("block_theft", false):
			presentation.record("transfer", "target", key, enemy[key] + taken, enemy[key], -int(steal.get(key, 0)),
				{"recipient_before": actor[key] - taken, "recipient_after": actor[key]})
		if taken > 0:
			Skills.gain(actor, "boarding_supplies", "crew", presentation)
	if effects.get("sabotage", false):
		for key in PRODUCTION:
			_change_enemy_production(enemy, key, -int(effects.sabotage), action, damage_report)
	if effects.get("random_sabotage", 0) > 0:
		# Simulation defaults to no lucky hit. AI may enumerate all three hypothetical targets.
		var target: int = simulation_production_target
		if not simulate:
			var source = forecast_draws if forecast_draws != null else (combat_rng if generator == null else generator)
			target = source.randi_range(0, PRODUCTION.size() - 1)
		if target >= 0 and target < PRODUCTION.size():
			var key: String = PRODUCTION[target]
			_change_enemy_production(enemy, key, -int(effects.random_sabotage), action, damage_report)
	# Self damage is direct hull loss for either acting ship; shields cannot absorb it.
	if not damage_report.has("actor_before"):
		damage_report.actor_before = actor.hull
	var regular_self: int = maxi(0, int(effects.get("self_damage_regular", 0))) + backlash
	var self_blocked: int = mini(actor.shields, regular_self)
	actor.shields -= self_blocked
	if action.get("capture_delivery", false) and self_blocked > 0:
		presentation.record("self_damage", "actor", "shields", actor.shields + self_blocked, actor.shields, -regular_self)
	var hull_loss: int = regular_self - self_blocked + maxi(0, int(effects.get("self_damage", 0))) + int(effects.get("hull_sacrifice", 0))
	damage_report.actor += mini(actor.hull, hull_loss)
	var before_hull: int = actor.hull
	actor.hull = maxi(0, actor.hull - hull_loss)
	if presentation != null and hull_loss > 0:
		presentation.record("self_damage", "actor", "hull", before_hull, actor.hull, -hull_loss)
	if hull_loss > 0:
		Skills.after_hull_loss(actor, before_hull, action.get("shields_offline", false), presentation)
	if effects.has("persistent") and action.has("grants"): action.grants.append(effects.persistent)
	var condition: Dictionary = effects.get("conditional", {})
	if not condition.is_empty():
		var matched := condition_matches(condition, actor, enemy)
		if presentation != null:
			presentation.record("condition", "actor", "", 0, 0, 0, {"success": matched, "branch": ("then" if matched else "else"), "has_alternate": condition.has("else")})
		var branch: Dictionary = condition.get("then" if matched else "else", {})
		_apply_effects(
			branch,
			family,
			actor,
			enemy,
			generator,
			simulate,
			damage_report,
			simulation_production_target,
			forecast_draws,
			attack_advantage,
			action
		)


static func _countermeasure(holder: Dictionary, key: String, loss: int, action: Dictionary, report: Dictionary) -> int:
	if loss <= 0: return 0
	var presentation: RefCounted = action.get("presentation")
	if Traps.kind(holder) == "counter":
		action.trap_guard = Traps.consume(holder, report, presentation)
		report.trap_value = 0
	var prevented := mini(loss, int(action.get("trap_guard", 0)))
	if prevented > 0:
		report.trap_value += prevented
		action.trap_guard -= prevented
		if presentation != null:
			presentation.trap_effect(report.trap, "disruption_prevention", "target", key, holder[key], holder[key],
				-loss, {"prevented": prevented, "remaining_budget": action.trap_guard})
	return prevented


static func _change_enemy_production(enemy: Dictionary, key: String, amount: int, action: Dictionary, report: Dictionary, allow_trap := true) -> void:
	var requested := amount
	var presentation: RefCounted = action.get("presentation")
	var role := "actor" if action.has("reaction") else "target"
	if amount < 0 and allow_trap:
		amount += _countermeasure(enemy, key, mini(-amount, int(enemy[key])), action, report)
	if amount < 0 and int(enemy[key]) > 0:
		if not action.has("production_guard"): action.production_guard = Persistent.spend(enemy, "production_guard", presentation, role)
		var prevented := mini(int(action.production_guard), mini(-amount, int(enemy[key])))
		action.production_guard -= prevented
		amount += prevented
	var before: int = enemy[key]
	enemy[key] = maxi(0, before + amount)
	if presentation != null and enemy[key] != before:
		_observe_hit(action, "production", key, before, enemy[key], requested, {"offline": enemy[key] == 0})
	if enemy[key] < before:
		action.reduced_production = true


## One counterattack at the end of the triggering exchange. An empty damage
## action keeps ordinary Hull guards while preventing recursive trap triggers.
static func resolve_trap_reaction(actor: Dictionary, holder: Dictionary, report: Dictionary,
	legacy_hit := 0, action: Dictionary = {}) -> void:
	var spec: Dictionary = report.get("trap", {})
	if spec.is_empty(): return
	Skills.trap_triggered(holder, action.get("shields_offline", false), action.get("presentation"))
	var compound := spec.has("strike")
	var damage: int = spec.get("strike", legacy_hit)
	if damage <= 0: return
	var extra := Skills.available(holder, "reactive_payload")
	var kind: String = spec.kind
	var presentation: RefCounted = action.get("presentation")
	var reaction := {"shields_offline": action.get("shields_offline", false), "allow_traps": false}
	if presentation != null:
		reaction.merge({"presentation": presentation, "reaction": spec, "capture_delivery": true})
	var shields_before: int = actor.shields
	var hull_before: int = actor.hull
	if compound and kind == "pursuit":
		actor.shields = maxi(0, actor.shields - int(spec.amount))
		report.trap_strip = shields_before - int(actor.shields)
		if presentation != null and report.trap_strip > 0:
			presentation.trap_effect(spec, "shield_strip", "actor", "shields", shields_before, actor.shields, -int(spec.amount))
	if compound and kind == "reflect":
		damage = clampi(int(action.get("absorbed", 0)) * 2, damage, int(spec.amount))
	damage += extra + Skills.take(holder, "counterfire", presentation, "target")
	var backlash := {"target": 0}
	var absorbed := _opposing_hit(actor, damage, 0.5 if compound and kind == "salvo" else 0.0, backlash, reaction)
	if absorbed > 0:
		Skills.gain(actor, "capacitor_absorption", "energy", presentation)
	if shields_before > 0 and actor.shields == 0:
		Skills.gain(holder, "shield_breach", "energy", presentation, "target")
	report.actor += backlash.target
	if not report.has("actor_before"): report.actor_before = hull_before
	report.trap_hull = backlash.target
	report.trap_shields = shields_before - int(actor.shields)
	report.trap_damage = int(backlash.get("direct_damage", 0))
	report.trap_lethal = hull_before > 0 and actor.hull <= 0
	if not compound:
		report.trap_value = report.trap_damage
		return
	var production: String = Traps.DISRUPTION.get(kind, "")
	if not production.is_empty():
		var previous: int = actor[production]
		_change_enemy_production(actor, production, -1, reaction, report, false)
		if previous != actor[production]: report.trap_production = production
	match kind:
		"emergency":
			var restored := 0 if action.get("shields_offline", false) else _shield_restoration(spec.amount, holder, {"presentation": presentation}, "target")
			holder.shields += restored
			if presentation != null:
				presentation.trap_effect(spec, "shield_restore", "target", "shields", holder.shields - restored,
					holder.shields, int(spec.amount))
			report.trap_value = restored
			report.trap_benefit = "Restored %d Shields" % restored
		"screen": report.trap_benefit = "Restored %d Shields" % report.trap_value
		"plating": report.trap_benefit = "Prevented %d Hull damage" % report.trap_value
		"counter": report.trap_benefit = "Protected %d reserves or production" % report.trap_value
		"agent": report.trap_benefit = "Blocked theft"
		"reserve": report.trap_benefit = "Gained %d of lowest resource" % report.trap_value
		"salvage", "reclaim": report.trap_benefit = "Gained %d Materials" % report.trap_value
		"absorb": report.trap_benefit = "Gained %d Energy" % report.trap_value


static func _shield_restoration(amount: int, ship: Dictionary, action: Dictionary, role := "actor") -> int:
	if action.get("restored_shields", false): return amount
	action.restored_shields = true
	var observer: RefCounted = action.get("presentation")
	var restored := maxi(0, amount + Persistent.spend(ship, "shield_bonus", observer, role) - Persistent.spend(ship, "shield_suppression", observer, role))
	return restored + Skills.take(ship, "shield_amplification", observer, role) if restored > 0 else restored


# Shield-first damage is shared by ordinary cards and already-deployed weapons.
static func _opposing_hit(enemy: Dictionary, damage: int, pierce: float, report: Dictionary, action: Dictionary = {}) -> int:
	var direct := floori(damage * pierce)
	var blocked := mini(int(enemy.shields), damage - direct)
	enemy.shields -= blocked
	var presentation: RefCounted = action.get("presentation")
	var role := "actor" if action.has("reaction") else "target"
	if presentation != null and action.get("capture_delivery", false) and damage > 0:
		_observe_hit(action, "attack", "", 0, 0, -damage, {"intercept": blocked > 0,
			"piercing": direct, "can_reach_hull": enemy.hull > 0 and damage > blocked})
	if presentation != null and blocked > 0:
		_observe_hit(action, "shield_absorption", "shields", enemy.shields + blocked, enemy.shields,
			-damage, {"piercing": direct})
	var hull_loss := maxi(0, damage - blocked)
	var prevented := 0
	var ordered: bool = presentation != null and action.get("capture_delivery", false)
	if hull_loss > 0 and int(enemy.hull) > 0:
		prevented = mini(mini(hull_loss, int(enemy.hull)), Persistent.spend(enemy, "hull_guard", presentation, role))
		if ordered and prevented > 0:
			_observe_mitigation(action, enemy.hull, hull_loss, prevented, "hull_guard")
	if not action.is_empty() and action.get("allow_traps", true) and hull_loss > prevented and enemy.hull > 0:
		if Traps.kind(enemy) == "plating":
			action.plating = Traps.consume(enemy, report, presentation)
			report.trap_value = 0
		var shielded := mini(hull_loss - prevented, int(action.get("plating", 0)))
		if shielded > 0:
			if hull_loss - prevented >= enemy.hull and hull_loss - prevented - shielded < enemy.hull:
				report.lethal_prevented = true
			var actual_blocked := mini(shielded, maxi(0, int(enemy.hull) - maxi(0, hull_loss - prevented - shielded)))
			report.trap_value += actual_blocked
			action.plating -= shielded
			prevented += shielded
			if presentation != null and actual_blocked > 0:
				presentation.trap_effect(report.trap, "armor_prevention", "target", "hull", enemy.hull, enemy.hull,
					-hull_loss, {"prevented": actual_blocked})
	var before: int = enemy.hull
	if hull_loss > prevented and before > 0:
		var dampening := mini(hull_loss - prevented, Skills.take(enemy, "impact_dampening", presentation, role))
		if ordered and dampening > 0:
			_observe_mitigation(action, before, hull_loss - prevented, dampening, "impact_dampening")
		prevented += dampening
	var actual := mini(before, hull_loss - prevented)
	Persistent.record_hit(enemy, damage, maxi(0, blocked), actual, prevented)
	report["direct_damage"] = int(report.get("direct_damage", 0)) + maxi(0, blocked) + actual
	report["direct_absorption"] = int(report.get("direct_absorption", 0)) + maxi(0, blocked)
	if not report.has("target_before"): report.target_before = enemy.hull
	report.target += actual
	enemy.hull = maxi(0, before - hull_loss + prevented)
	if presentation != null:
		if prevented > 0 and not ordered:
			_observe_hit(action, "prevention", "hull", before, before, -hull_loss, {"prevented": prevented})
		if actual > 0:
			_observe_hit(action, "hull_damage", "hull", before, enemy.hull,
				-hull_loss, {"piercing": direct, "absorbed": blocked})
	if actual > 0:
		Skills.after_hull_loss(enemy, before, action.get("shields_offline", false), presentation, role)
	return blocked


static func _observe_mitigation(action: Dictionary, hull: int, incoming: int, blocked: int, source: String) -> void:
	var actual := mini(blocked, maxi(0, hull - (incoming - blocked)))
	if actual > 0:
		_observe_hit(action, "mitigation", "hull", hull, hull, -incoming, {"prevented": actual, "mitigation": source})


static func _observe_hit(action: Dictionary, kind: String, key: String, before: int, after: int,
		requested: int, details: Dictionary = {}) -> void:
	var presentation: RefCounted = action.presentation
	if action.has("reaction"):
		presentation.trap_effect(action.reaction, kind, "actor", key, before, after, requested, details)
	else:
		if action.has("hit_cause"): details = details.merged({"cause": action.hit_cause})
		if action.has("hit_source"): details = details.merged({"source": action.hit_source})
		presentation.record(kind, "target", key, before, after, requested, details)


static func scheduled(actor: Dictionary, target: Dictionary, shields_offline: bool, report: Dictionary,
		observer: RefCounted = null) -> void:
	for id in ["scheduled_gain", "scheduled_shields", "scheduled_damage"]:
		var effect := Persistent.get_effect(actor, id)
		if effect.is_empty(): continue
		var amount := Persistent.spend(actor, id, observer)
		var details := {"cause": "scheduled", "source": effect.get("source", "")} if observer != null else {}
		match id:
			"scheduled_gain":
				actor[effect.stat] += amount
				if observer != null:
					observer.record("resource", "actor", effect.stat, actor[effect.stat] - amount, actor[effect.stat], amount, details)
			"scheduled_shields":
				var gained := 0 if shields_offline else _shield_restoration(amount, actor, {"presentation": observer})
				actor.shields += gained
				if observer != null:
					observer.record("shield_restore", "actor", "shields", actor.shields - gained, actor.shields, amount, details)
			"scheduled_damage":
				# Solar flare hides stored Shields from damage until the field returns.
				var stored: int = target.shields
				if shields_offline: target.shields = 0
				var absorbed := _opposing_hit(target, amount, 0.0, report, {"shields_offline": shields_offline,
					"allow_traps": false, "presentation": observer, "capture_delivery": observer != null,
					"hit_cause": "scheduled", "hit_source": effect.get("source", "")})
				if absorbed > 0:
					Skills.gain(target, "capacitor_absorption", "energy", observer, "target")
				if not shields_offline and stored > 0 and target.shields == 0:
					Skills.gain(actor, "shield_breach", "energy", observer)
				if shields_offline: target.shields = stored


#endregion

#region Predicates and random source


# TUNE in CardData.effects/upgrade_effects: target, attribute, comparison and threshold.
# Optional compare_target/compare_attribute compare two live stats; fraction_of uses capacity.
static func condition_matches(condition: Dictionary, actor: Dictionary, enemy: Dictionary) -> bool:
	var subject: Dictionary = actor if condition.get("target", "self") == "self" else enemy
	var value: float = float(subject.get(str(condition.get("attribute", "hull")), 0))
	var threshold: float = float(condition.get("threshold", 0))
	if condition.has("compare_attribute"):
		var other: Dictionary = (
			actor if condition.get("compare_target", "self") == "self" else enemy
		)
		threshold = float(other.get(str(condition.compare_attribute), 0))
	elif condition.has("fraction_of"):
		threshold *= float(subject.get(str(condition.fraction_of), subject.get("hull", 0)))
	match str(condition.get("comparison", "at_most")):
		"below":
			return value < threshold
		"at_most":
			return value <= threshold
		"equal":
			return value == threshold
		"at_least":
			return value >= threshold
		"above":
			return value > threshold
	return false


static func _new_rng() -> RandomNumberGenerator:
	var generator = RandomNumberGenerator.new()
	generator.randomize()
	return generator

#endregion
