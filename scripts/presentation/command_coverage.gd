extends RefCounted
## Eligibility combines the authored effect vocabulary with a replay of the
## observed display values. This replay never computes a combat outcome.
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const State = preload("res://scripts/combat/ship_combat_state.gd")
const STATS = ["hull", "shields"] + State.RESOURCES + State.PRODUCTION
const KEYS = [
	"hull", "shields", "energy", "materials", "crew", "reactor", "synthesizer", "quarters",
	"production_other", "enemy_production", "swap_resource", "random_gain", "random_gain_other",
	"random_gain_range_other", "swap_shields", "shield_collapse", "shield_collapse_below",
	"break_shields", "damage", "retaliation", "pierce", "shield_sacrifice", "energy_on_shield_break",
	"materials_from_shields", "drain", "steal", "sabotage", "random_sabotage", "self_damage_regular",
	"self_damage", "hull_sacrifice", "persistent", "conditional",
]


static func supports(effects: Dictionary) -> bool:
	for key in effects:
		if key not in KEYS: return false
	var condition: Dictionary = effects.get("conditional", {})
	return condition.is_empty() or (supports(condition.get("then", {})) and supports(condition.get("else", {})))


static func observed(exchange: Dictionary, side: String, events: Array[Dictionary]) -> bool:
	var other := "enemy" if side == "player" else "player"
	var displayed := {}
	for combatant in [side, other]:
		displayed[combatant] = {Persistent.ACTIVE: exchange.before[combatant].get(Persistent.ACTIVE, {}).duplicate()}
		for key in STATS: displayed[combatant][key] = exchange.before[combatant][key]
	for event in events:
		var values: Dictionary = displayed[event.side]
		if event.has("effect_id"):
			var effects: Dictionary = values[Persistent.ACTIVE]
			if effects.get(event.effect_id, {}) != event.effect_before: return false
			if event.effect_after.is_empty(): effects.erase(event.effect_id)
			else: effects[event.effect_id] = event.effect_after
		elif event.stat in STATS:
			if values[event.stat] != event.before: return false
			values[event.stat] = event.after
			if event.has("recipient_after"):
				var recipient: Dictionary = displayed[event.get("source_side", event.actor)]
				if recipient[event.stat] != event.recipient_before: return false
				recipient[event.stat] = event.recipient_after
	for combatant in [side, other]:
		var resolved: Dictionary = exchange.actor if combatant == side else exchange.target
		for key in STATS:
			if displayed[combatant][key] != resolved[key]: return false
		if displayed[combatant][Persistent.ACTIVE] != resolved.get(Persistent.ACTIVE, {}): return false
	return true
