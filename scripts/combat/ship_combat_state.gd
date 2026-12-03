extends RefCounted
# Authoritative ship attributes. Rule modules receive detached snapshots.
const RESOURCES = ["materials", "energy", "crew"]
const PRODUCTION = ["synthesizer", "reactor", "quarters"]
const ATTRIBUTES = ["hull", "shields"] + RESOURCES + PRODUCTION

var hull: int = 30
var hull_capacity: int = 30
var shields: int = 10
var materials: int = 16
var energy: int = 16
var crew: int = 16
var synthesizer: int = 2
var reactor: int = 2
var quarters: int = 2
var active_effects: Dictionary[String, Dictionary] = {}
var armed_trap: Dictionary = {}
var combat_history: Dictionary = {}
var skill_passives: Dictionary = {}
var used_skill_passives: Dictionary = {}


func snapshot() -> Dictionary:
	var result := {
		"hull": hull,
		"hull_capacity": hull_capacity,
		"shields": shields,
		"materials": materials,
		"energy": energy,
		"crew": crew,
		"synthesizer": synthesizer,
		"reactor": reactor,
		"quarters": quarters,
	}
	if not active_effects.is_empty(): result.active_effects = active_effects.duplicate(true)
	if not combat_history.is_empty(): result.combat_history = combat_history.duplicate(true)
	if not armed_trap.is_empty(): result.armed_trap = armed_trap.duplicate(true)
	if not skill_passives.is_empty(): result.skill_passives = skill_passives.duplicate()
	if not used_skill_passives.is_empty(): result.used_skill_passives = used_skill_passives.duplicate()
	return result


# Only combat attributes, effect records and bounded history cross this boundary.
func apply_snapshot(values: Dictionary) -> void:
	hull = int(values["hull"])
	hull_capacity = int(values["hull_capacity"])
	shields = int(values["shields"])
	materials = int(values["materials"])
	energy = int(values["energy"])
	crew = int(values["crew"])
	synthesizer = int(values["synthesizer"])
	reactor = int(values["reactor"])
	quarters = int(values["quarters"])
	armed_trap = values.get("armed_trap", {}).duplicate(true)
	active_effects.assign(values.get("active_effects", {}).duplicate(true))
	combat_history = values.get("combat_history", {}).duplicate(true)
	skill_passives = values.get("skill_passives", {}).duplicate()
	used_skill_passives = values.get("used_skill_passives", {}).duplicate()


func copy() -> RefCounted:
	var result = get_script().new()
	result.apply_snapshot(snapshot())
	return result


func configure_profile(profile: Resource) -> void:
	armed_trap.clear()
	active_effects.clear()
	combat_history.clear()
	skill_passives.clear()
	used_skill_passives.clear()
	hull = profile.hull_capacity
	hull_capacity = profile.hull_capacity
	shields = profile.shields
	materials = profile.materials
	energy = profile.energy
	crew = profile.crew
	synthesizer = profile.synthesizer
	reactor = profile.reactor
	quarters = profile.quarters
