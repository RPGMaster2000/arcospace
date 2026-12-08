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
