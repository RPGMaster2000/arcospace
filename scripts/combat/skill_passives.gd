extends RefCounted
## Battle-local triggers consume their own records on successful, resolved events.
const EFFECTS := "skill_passives"
const USED := "used_skill_passives"
const IDS := ["reactive_payload", "rapid_deployment", "opening_volley", "shield_breach",
	"impact_dampening", "repair_efficiency", "reactive_recovery", "last_stand", "industrial_reserve",
	"production_dividend", "battlefield_recovery", "shield_amplification", "capacitor_absorption",
	"discharge_recovery", "reactive_capacitors", "boarding_supplies", "signal_analysis", "system_shock",
	"interference_protocol", "adaptive_supplies", "coordinated_action", "reserve_recovery", "tactical_intelligence",
	"counterfire", "adaptive_tissue", "predatory_instinct"]


static func configured(purchased: Dictionary, nodes: Dictionary) -> Dictionary:
	var result := {}
	for id in purchased:
		var node: Dictionary = nodes[id]
		if node.effect == "passive":
			result[node.passive] = int(node.amount)
	return result


static func available(ship: Dictionary, id: String) -> int:
	return 0 if ship.get(USED, {}).has(id) else int(ship.get(EFFECTS, {}).get(id, 0))


static func take(ship: Dictionary, id: String) -> int:
	var amount := available(ship, id)
	if amount > 0:
		if not ship.has(USED):
			ship[USED] = {}
		ship[USED][id] = true
	return amount


static func gain(ship: Dictionary, id: String, resource: String) -> void:
	ship[resource] += take(ship, id)


static func repair(ship: Dictionary, id: String, restored: int = 0) -> int:
	var missing: int = int(ship.get("hull_capacity", ship.hull)) - int(ship.hull) - restored
	return mini(available(ship, id), maxi(0, missing))


static func after_hull_loss(ship: Dictionary, before: int, shields_offline: bool) -> void:
	var capacity: int = ship.get("hull_capacity", 0)
	if ship.hull > 0 and before * 2 >= capacity and int(ship.hull) * 2 < capacity:
		if not shields_offline:
			gain(ship, "last_stand", "shields")
		ship.hull += mini(maxi(0, capacity - int(ship.hull)), take(ship, "adaptive_tissue"))


static func trap_triggered(ship: Dictionary, shields_offline: bool) -> void:
	gain(ship, "battlefield_recovery", "materials")
	if ship.hull > 0:
		ship.hull += repair(ship, "reactive_recovery")
		take(ship, "reactive_recovery")
	if not shields_offline:
		gain(ship, "reactive_capacitors", "shields")


static func ordinary_discard(ship: Dictionary) -> void:
	var lowest := "materials"
	for resource in ["energy", "crew"]:
		if ship[resource] < ship[lowest]:
			lowest = resource
	gain(ship, "reserve_recovery", lowest)


static func after_tactic(ship: Dictionary, kind: String) -> void:
	match kind:
		"replace": gain(ship, "adaptive_supplies", "materials")
		"scan": gain(ship, "signal_analysis", "energy")
		"jam": gain(ship, "interference_protocol", "crew")
		"seek_success": gain(ship, "tactical_intelligence", "energy")


static func valid_state(ship: Dictionary) -> bool:
	var configured_effects: Variant = ship.get(EFFECTS, {})
	var consumed: Variant = ship.get(USED, {})
	if not configured_effects is Dictionary or not consumed is Dictionary:
		return false
	for id in configured_effects:
		if id not in IDS:
			return false
		var amount: Variant = configured_effects[id]
		if not (amount is int or amount is float) or amount <= 0 or amount > 100 or floor(amount) != amount:
			return false
	for id in consumed:
		if not configured_effects.has(id) or consumed[id] != true:
			return false
	return true
