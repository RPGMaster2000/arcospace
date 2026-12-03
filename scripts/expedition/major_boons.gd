extends RefCounted

const OVERDRIVE := "resource_overdrive"
const PRODUCTION := {"materials": "Synthesizer", "energy": "Reactor", "crew": "Quarters"}
const DEFINITIONS := {
	OVERDRIVE: {"name": "Resource Overdrive", "system": 1, "cost": 45, "damage": 40,
		"shields": 45, "charge": 1, "cooldown": 10},
}
var owned: Dictionary = {}
var pending: Array[String] = []


func award(completed_system: int) -> void:
	for id in DEFINITIONS:
		if completed_system >= DEFINITIONS[id].system and not owned.has(id):
			owned[id] = ""
			pending.append(id)


func assign_resource(id: String, family: String) -> bool:
	if not PRODUCTION.has(family) or not id in pending or owned.get(id) != "":
		return false
	owned[id] = family
	pending.erase(id)
	return true


func overdrive_link() -> String:
	return owned.get(OVERDRIVE, "")


func snapshot() -> Dictionary:
	return {"owned": owned.duplicate(), "pending": pending.duplicate()}


func restore(value: Variant) -> bool:
	if not value is Dictionary or not value.get("owned") is Dictionary or not value.get("pending") is Array:
		return false
	var waiting := {}
	for id in value.pending:
		if not id in DEFINITIONS or waiting.has(id) or value.owned.get(id) != "":
			return false
		waiting[id] = true
	for id in value.owned:
		if not id in DEFINITIONS or (not PRODUCTION.has(value.owned[id]) and not waiting.has(id)):
			return false
	owned = value.owned.duplicate()
	pending.assign(value.pending)
	return true
