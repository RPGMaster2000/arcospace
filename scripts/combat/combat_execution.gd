extends RefCounted
# Shared rule sequence for live presentation and headless diagnostics.
# Callers own hands, RNG policy and impact cues; existing modules own effect formulas.
const Tactics = preload("res://scripts/combat/hand_tactics.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Modifier = preload("res://scripts/combat_modifier.gd")
const Rules = preload("res://scripts/match_rules.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
const Skills = preload("res://scripts/combat/skill_passives.gd")

class Resolution extends RefCounted:
	var announcement: String = ""
	var hull_damage: Dictionary = {"actor": 0, "target": 0}
	var extra_action: bool = false
	var direct_damage: int = 0
	var armed := false
	var disarmed := false
	var paid: int = 0
	var tax_paid := 0
	var tactic: Dictionary = {}
	var presentation: RefCounted


static func can_play(card: Resource, discard: bool, actor: Dictionary, context: Dictionary = {}) -> bool:
	return card != null and (discard or Modifier.can_play_in_context(card, actor, context))


# Resolve into caller-owned snapshots. Live combat may stage Hull loss before committing them.
static func resolve(
	card: Resource, discard: bool, actor: Dictionary, target: Dictionary,
	modifier: Node = null, generator: RandomNumberGenerator = null, attack_advantage: String = "",
	developer_lethal_hit: bool = false, slot: int = -1, round_number: int = 1,
	hand_action: Dictionary = {}, defer_hand_result := false, presentation: RefCounted = null
) -> Resolution:
	if not can_play(card, discard, actor, modifier.forecast_context() if modifier != null else {}):
		return null
	if not Tactics.legal(card, slot, discard, hand_action): return null
	var result = Resolution.new()
	result.presentation = presentation
	result.paid = 0 if discard else Persistent.cost(card, actor)
	if not discard: result.tax_paid = int(Persistent.get_effect(actor, "tax").get("amount", 0))
	if actor.has(Traps.KEY) and slot == Traps.occupied(actor):
		if not discard or actor[Traps.KEY].card != card.identity_key(): return null
		actor.erase(Traps.KEY)
		Persistent.record_action(actor, false)
		if not hand_action.is_empty(): hand_action.hand.forget_slot(slot)
		result.disarmed = true
		if presentation != null: presentation.record("trap_disarmed", "actor")
		return result
	if card.effects.has("trap") and not discard:
		if slot < 0 or slot >= 6: return null
		actor[card.family] -= result.paid
		if presentation != null:
			presentation.record("payment", "actor", card.family, actor[card.family] + result.paid, actor[card.family], -result.paid)
		Persistent.consume_price(card, actor, presentation)
		Skills.take(actor, "rapid_deployment", presentation)
		if not hand_action.is_empty(): hand_action.hand.forget_slot(slot)
		Persistent.record_action(actor, false)
		Traps.arm(card, actor, slot, round_number)
		result.armed = true
		if presentation != null: presentation.record("trap_armed", "actor")
		return result
	if discard:
		Persistent.record_action(actor, true)
		var refund := floori(card.cost / 3.0)
		actor[card.family] += refund
		if presentation != null:
			presentation.record("discard_refund", "actor", card.family, actor[card.family] - refund, actor[card.family], refund)
		Skills.ordinary_discard(actor, presentation)
		Traps.after_discard(target, result.hull_damage, presentation)
		Effects.resolve_trap_reaction(actor, target, result.hull_damage, 0,
			{"shields_offline": modifier != null and modifier.shields_disabled(), "presentation": presentation})
	elif modifier != null:
		result.announcement = modifier.play(card, actor, target, -1.0, attack_advantage, presentation)
		result.hull_damage = modifier.last_hull_damage.duplicate(true)
	else:
		Effects.play(card, actor, target, generator, false, result.hull_damage, -1, null, attack_advantage,
			false, true, presentation)
	result.direct_damage = int(result.hull_damage.get("direct_damage", 0))
	# Use the resolved hit (including absorbed damage), so a miss, discard,
	# utility effect or self-hit cannot trigger the developer override.
	if developer_lethal_hit and result.direct_damage > 0:
		if presentation != null: presentation.record("developer_lethal", "target", "hull", target.hull, 0)
		result.hull_damage.target = int(result.hull_damage.get("target", 0)) + int(target.hull)
		target.hull = 0
		target.shields = 0
	result.extra_action = not discard and card.play_again
	if not defer_hand_result:
		presented_hand_result(result, card, slot, actor, target, hand_action)
	return result


## Commit the card's hand-side result at the same boundary as its ship state.
## Resolution may be previewed earlier for a confirmed trap cinematic.
static func presented_hand_result(
	result: Resolution, card: Resource, slot: int, actor: Dictionary, target: Dictionary, hand_action: Dictionary
) -> void:
	if not hand_action.is_empty():
		var hand: Node = hand_action.hand
		hand.forget_slot(slot)
		var spec: Dictionary = result.hull_damage.get("hand_tactic", {})
		if not spec.is_empty() and actor.hull > 0 and target.hull > 0:
			Tactics.apply(spec, hand_action, result.tactic)
			if result.presentation != null:
				result.presentation.record("hand_tactic", "actor", "", 0, 0, 0, {"outcome": result.tactic.get("kind", "")})
			Skills.after_tactic(actor, result.tactic.get("kind", ""), result.presentation)
		if card.effects.has("hand_tactic") and result.extra_action:
			result.extra_action = not hand.tactical_extra_used
			hand.tactical_extra_used = true
	if result.extra_action and actor.hull > 0 and target.hull > 0:
		Skills.gain(actor, "coordinated_action", "crew", result.presentation)
		if result.presentation != null: result.presentation.record("extra_action", "actor")


static func begin_turn(actor: Dictionary, target: Dictionary = {}, shields_offline: bool = false,
		observer: RefCounted = null) -> Dictionary:
	var report := {"actor": 0, "target": 0, "income": {}}
	if target.get("hull", 1) <= 0 or actor.hull <= 0: return report
	report.income = Rules.income(actor, observer)
	if not target.is_empty(): Effects.scheduled(actor, target, shields_offline, report, observer)
	return report


static func resolve_overdrive(defensive: bool, power: int, actor: Dictionary, target: Dictionary,
		shields_offline: bool, presentation: RefCounted = null) -> Dictionary:
	var report := {"actor": 0, "target": 0, "defensive": defensive, "shields_gained": 0}
	if defensive:
		if not shields_offline:
			report.shields_gained = Effects._shield_restoration(power, actor, {})
			actor.shields += report.shields_gained
		return report
	var stored: Dictionary = {"actor": actor.shields, "target": target.shields}
	var action := {"landed": false, "shields_offline": shields_offline}
	if presentation != null:
		action.merge({"presentation": presentation, "capture_delivery": target.has(Traps.KEY)})
	if shields_offline:
		actor.shields = 0
		target.shields = 0
	elif Traps.kind(target) == "screen":
		var requested := Traps.consume(target, report, presentation)
		var added := Effects._shield_restoration(requested, target, action)
		target.shields += added
		if presentation != null:
			presentation.trap_effect(report.trap, "shield_restore", "target", "shields", target.shields - added,
				target.shields, requested)
		report.trap_value = added
		report.trap_shields_before_hit = target.shields
	action.absorbed = Effects._opposing_hit(target, power, 0.0, report, action)
	if action.absorbed > 0:
		Skills.gain(target, "capacitor_absorption", "energy")
	action.broke_shields = not shields_offline and stored.target > 0 and target.shields == 0
	if action.broke_shields:
		Skills.gain(actor, "shield_breach", "energy")
	var retaliation := Traps.after_card(target, report, action) if not report.has("trap") else 0
	Effects.resolve_trap_reaction(actor, target, report, retaliation, action)
	if shields_offline:
		actor.shields = stored.actor
		target.shields = stored.target
	report.absorbed = action.absorbed
	return report


# Sync before decrementing: recovery and own-turn activation exemption precede expiry.
static func end_turn(states: Dictionary, clock: RefCounted, side: String, duration: int,
		observations: Variant = null, observer: RefCounted = null) -> PackedStringArray:
	var expired := Persistent.turn_end(states[side], states["enemy" if side == "player" else "player"], observer)
	if observations != null: observations.append_array(expired)
	var notices: PackedStringArray = clock.sync(states, side, duration)
	clock.end_turn(side)
	return notices


static func next_turn(side: String, round_number: int) -> Dictionary:
	return {"side": "enemy" if side == "player" else "player",
		"round": round_number + int(side == "enemy")}


# Hull precedence includes simultaneous losses, before Systems Failure outcomes.
static func outcome(states: Dictionary, clock: RefCounted) -> String:
	var player: Dictionary = states.player
	var enemy: Dictionary = states.enemy
	if player.hull <= 0 and enemy.hull <= 0:
		return "draw_hull"
	if enemy.hull <= 0:
		return "win_hull"
	if player.hull <= 0:
		return "loss_hull"
	var player_failed: bool = clock.remaining.player == 0 and Rules.systems_failure_triggered(player)
	var enemy_failed: bool = clock.remaining.enemy == 0 and Rules.systems_failure_triggered(enemy)
	if player_failed and enemy_failed:
		return "draw_systems"
	if enemy_failed:
		return "win_systems"
	if player_failed:
		return "loss_systems"
	return ""
