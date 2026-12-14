extends RefCounted

# RESPONSIBILITY: Check win conditions and grant production income.
# DOES NOT: Select cards, change hands or update the scene.
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const RESOURCES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const SYSTEMS_FAILURE_THRESHOLD = 2
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION


static func wins(_actor: Dictionary, enemy: Dictionary) -> bool:
	return (
		enemy.hull <= 0
		or (
			int(enemy.get("systems_failure_remaining", -1)) == 0
			and systems_failure_triggered(enemy)
		)
	)


static func offline_systems(ship: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for key in PRODUCTION:
		if int(ship[key]) <= 0:
			result.append(key)
	return result


static func systems_failure_triggered(ship: Dictionary) -> bool:
	return offline_systems(ship).size() >= SYSTEMS_FAILURE_THRESHOLD


static func income(actor: Dictionary, observer: RefCounted = null) -> Dictionary:
	var earned := {}
	for index in range(RESOURCES.size()):
		var resource: String = RESOURCES[index]
		var production: String = PRODUCTION[index]
		var requested := int(actor[production]) + Persistent.income_delta(actor, production, observer)
		var amount := maxi(0, requested)
		actor[resource] += amount
		earned[resource] = amount
		if observer != null:
			observer.record("income", "actor", resource, actor[resource] - amount, actor[resource], requested,
				{"cause": "turn_income", "production": production, "base": actor[production]})
	return earned
