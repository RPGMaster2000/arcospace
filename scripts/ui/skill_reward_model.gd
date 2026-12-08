extends RefCounted
## Pure read models for the reward showcase. Temporary preparations are not permanent upgrades.
const Graph = preload("res://scripts/expedition/skill_graph.gd")


static func permanent_value(state: Resource, key: String) -> int:
	if key == "hull_capacity": return state.hull_capacity()
	if key in state.PRODUCTION: return state.production(key)
	return int(state.ship().get(key)) + int(state.skill_bonuses().get(key, 0))


static func discipline(state: Resource, region: String) -> Dictionary:
	var summary := {"total":0, "purchased":0, "cards":0, "card_total":0, "passives":0, "bonuses":{}}
	for node in Graph.nodes().values():
		if node.region != region or node.effect == "start": continue
		summary.total += 1
		if node.effect == "card": summary.card_total += 1
		if not state.skills.purchased.has(node.id): continue
		summary.purchased += 1
		if node.effect == "card": summary.cards += 1
		elif node.effect in ["passive", "victory_salvage", "victory_repair"]: summary.passives += 1
		var key: String = node.get("stat", state.skills.choices.get(node.id, ""))
		if not key.is_empty():
			summary.bonuses[key] = int(summary.bonuses.get(key, 0)) + int(node.amount)
	return summary

# Readouts retain the actual meaning of each authored passive, with the full
# authored trigger description displayed immediately below.
const PASSIVE_READOUTS := {
	"reactive_payload": ["+", "Retaliation damage"],
	"rapid_deployment": ["−", "First trap cost"],
	"opening_volley": ["+", "First attack damage"],
	"shield_breach": ["+", "Energy on Shield break"],
	"impact_dampening": ["", "Hull damage prevented"],
	"repair_efficiency": ["+", "Extra Hull repair"],
	"reactive_recovery": ["+", "Hull repair on trap"],
	"last_stand": ["+", "Shields at low Hull"],
	"industrial_reserve": ["+", "Materials on Systems card"],
	"production_dividend": ["+", "Materials on production gain"],
	"battlefield_recovery": ["+", "Materials on trap"],
	"shield_amplification": ["+", "Extra Shields"],
	"capacitor_absorption": ["+", "Energy on Shield absorption"],
	"discharge_recovery": ["+", "Crew on Shield sacrifice"],
	"reactive_capacitors": ["+", "Shields on trap"],
	"boarding_supplies": ["+", "Crew on resource theft"],
	"signal_analysis": ["+", "Energy on Scan"],
	"system_shock": ["+", "Sabotage damage"],
	"interference_protocol": ["+", "Crew on Jam"],
	"adaptive_supplies": ["+", "Materials on replacement"],
	"coordinated_action": ["+", "Crew on Play Again"],
	"reserve_recovery": ["+", "Lowest resource on discard"],
	"tactical_intelligence": ["+", "Energy on Seek"],
}


static func passive_readout(node: Dictionary) -> Dictionary:
	var readout: Array = PASSIVE_READOUTS.get(node.passive, ["", "Passive effect"])
	return {"value": str(readout[0]) + str(node.amount), "label": readout[1]}
