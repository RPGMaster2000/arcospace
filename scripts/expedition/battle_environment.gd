extends RefCounted
## Shared scene-free wire model. ExpeditionState owns mutable instances; consumers
## receive detached read-only views. Selection is pure and snapshots never track the world.
const SkyArt = preload("res://scripts/presentation/star_system/starfront_art_profile.gd")
const Preparation = preload("res://scripts/combat/combat_preparation.gd")
const Installations = preload("res://scripts/expedition/defense_installations.gd")
const NONE = "NONE"
const ASTEROID_FIELD = "ASTEROID_FIELD"
const SOLAR_INTERFERENCE = "SOLAR_INTERFERENCE"
const SPACE_STORM = "SPACE_STORM"
const TEMPORAL_RIFT = "TEMPORAL_RIFT"
const TYPES = [NONE, ASTEROID_FIELD, SOLAR_INTERFERENCE, SPACE_STORM, TEMPORAL_RIFT]
const Asteroids = preload("res://scripts/expedition/asteroid_regions.gd")
const Solar = preload("res://scripts/expedition/solar_regions.gd")
const Storms = preload("res://scripts/expedition/storm_regions.gd")
const Rifts = preload("res://scripts/expedition/temporal_rift.gd")
const Navigation = preload("res://scripts/expedition/navigation_state.gd")
const Modifiers = preload("res://scripts/combat_modifier.gd")


# JSON-shaped records keep visuals and future simulation on the same instance ID.
# Physical geometry is validated below; future types retain reserved wire data.
static func instance(id: String, type: String, position: Array = []) -> Dictionary:
	return {"id": id, "type": type, "position": position.duplicate(),
		"region": {}, "intensity": 1.0, "configuration": {}, "visual": {},
		"simulation": {}, "generation": {}}


static func valid_instances(value: Variant, storm_limit: int = 2, rift_limit: int = 1) -> bool:
	if not value is Array or value.size() > 128: return false
	var ids: Dictionary = {}
	var physical_storm := 0
	var physical_rifts := 0
	for item in value:
		if not item is Dictionary: return false
		if not item.get("id") is String or item.id.is_empty() or item.id.length() > 128 or ids.has(item.id): return false
		ids[item.id] = true
		if item.get("type") not in TYPES or not Navigation.valid_point(item.get("position")): return false
		if not _intensity(item.get("intensity")): return false
		for key in ["region", "configuration", "visual", "simulation", "generation"]:
			if not item.get(key) is Dictionary or not _wire(item[key]): return false
		# Empty Phase 1 reserved records remain valid but cannot select an effect.
		if item.type == ASTEROID_FIELD and not item.region.is_empty() and (not Asteroids.valid(item) or not Asteroids.valid_visual(item.visual)): return false
		if item.type == SOLAR_INTERFERENCE and not item.region.is_empty() and (not Solar.valid(item) or not Solar.valid_visual(item.visual)): return false
		if item.type == SPACE_STORM and not item.region.is_empty():
			physical_storm += 1
			if physical_storm > storm_limit: return false
			if not Storms.valid(item) or not Storms.valid_visual(item.visual, item.configuration.subtype): return false
			if not Storms.valid_generation(item.generation): return false
		if item.type == TEMPORAL_RIFT and not item.region.is_empty():
			physical_rifts += 1
			if physical_rifts > rift_limit or not Rifts.valid_instance(item): return false
	return true


# Legacy > solar > temporal rift > asteroid > storm. Lexical ID breaks ties
# within each type, independent of record order. Empty reserved records remain neutral.
static func evaluate(state: Resource, location: Array, instances: Array,
		encounter_index: int = -1, legacy_modifier: int = 0, overlap: bool = false) -> Dictionary:
	var result: Dictionary = {"version": 1, "type": NONE, "instance_id": "",
		"intensity": 0.0, "configuration": {}, "visual": {},
		"location": location, "run_seed": str(state.seed_used),
		"system_number": state.system_number, "encounter_index": encounter_index,
		"legacy_modifier": legacy_modifier}
	if legacy_modifier == 0:
		var selected := _select(location, instances, overlap, result)
		if not selected.is_empty():
			result.type = selected.type
			result.instance_id = selected.id
			result.intensity = selected.intensity
			result.configuration = selected.configuration.duplicate(true)
			result.configuration.region = selected.region.duplicate(true)
			result.configuration.position = selected.position.duplicate()
			# The frozen geometry needs the same size contract as its world record.
			# Historical snapshots omit this optional flag and retain the old bounds.
			if selected.type == SPACE_STORM and selected.generation.get("extended", false):
				result.configuration.extended = true
			if selected.generation.get("front", false): result.configuration.front = true
			result.visual = selected.visual.duplicate(true)
	return snapshot(result)


# Live marker tooltips need an ID, never a serializable battle receipt.
# Use the same geometry, validation, precedence and tie resolution as entry.
static func preview_id(location: Array, instances: Array, legacy: int, overlap: bool) -> int:
	if legacy != 0: return legacy
	if location.is_empty(): return 0
	return modifier_id(_select(location, instances, overlap))


static func _select(location: Array, instances: Array, overlap: bool, result: Dictionary = {}) -> Dictionary:
	var selected: Dictionary = {}
	var temporal: Dictionary = {}
	var selected_priority := 0
	for item in instances:
		if not item is Dictionary or not item.get("id") is String: continue
		var priority: int = _priority(item, location)
		if priority == 0: continue
		if overlap and item.type == TEMPORAL_RIFT:
			if _wins_tie(item, temporal, true): temporal = item
			continue
		if priority > selected_priority or (priority == selected_priority and _wins_tie(item, selected, overlap)):
			selected = item
			selected_priority = priority
	if selected.is_empty(): selected = temporal
	elif not temporal.is_empty():
		# One timed battle modifier plus the existing passive rift draw rule.
		result.temporal_anomaly = {"id":temporal.id, "position":temporal.position, "region":temporal.region}
	return selected


static func _wins_tie(candidate: Dictionary, current: Dictionary, compare_intensity: bool) -> bool:
	if current.is_empty(): return true
	if compare_intensity and candidate.intensity != current.intensity: return candidate.intensity > current.intensity
	return candidate.id < current.id


static func temporal_draw(value: Dictionary) -> bool:
	return value.get("type") == TEMPORAL_RIFT or value.has("temporal_anomaly")


static func name_for(value: Dictionary) -> String:
	var label: String = Modifiers.NAMES[modifier_id(value)]
	return label + " + Temporal Rift" if value.has("temporal_anomaly") else label


# Only the selection boundary maps physical phenomena to existing mechanics/arenas.
static func modifier_id(value: Dictionary) -> int:
	var legacy: int = int(value.get("legacy_modifier", 0))
	if legacy != 0: return legacy
	match value.get("type"):
		SOLAR_INTERFERENCE: return 3
		TEMPORAL_RIFT: return 5
		ASTEROID_FIELD: return 1
		SPACE_STORM:
			var configuration: Variant = value.get("configuration")
			return Storms.modifier_id(configuration.get("subtype")) if configuration is Dictionary else 0
	return 0


# Canonical typed snapshot fields make JSON restoration identical to live entry.
# Seeds stay decimal strings; arbitrary configuration/visual records use JSON types.
static func snapshot(value: Dictionary) -> Dictionary:
	# Match the single-slot codec's JSON precision before freezing, including
	# optional visual values and non-integral positions.
	var copy: Dictionary = JSON.parse_string(JSON.stringify(value))
	for key in ["version", "system_number", "encounter_index", "legacy_modifier"]:
		copy[key] = int(copy[key])
	copy.intensity = float(copy.intensity)
	if copy.has("starfront_cloud"): copy.starfront_cloud = int(copy.starfront_cloud)
	if copy.has("preparations"):
		for side in ["player", "enemy"]: copy.preparations[side] = Preparation.canonical(copy.preparations[side])
	if not copy.get("friendly_support", {}).is_empty():
		copy.friendly_support.damage = int(copy.friendly_support.damage)
		copy.friendly_support.interval = int(copy.friendly_support.interval)
		if copy.friendly_support.get("source") == "allied_fleet":
			copy.friendly_support.strength = int(copy.friendly_support.strength)
	var location: Array = []
	for coordinate in copy.location: location.append(float(coordinate))
	copy.location = location
	return frozen(copy)


static func valid_snapshot(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.get("version") != 1 or value.get("type") not in TYPES: return false
	if not value.get("instance_id") is String or value.instance_id.length() > 128: return false
	if not _intensity(value.get("intensity")): return false
	if value.has("starfront_cloud") and (not _integer(value.starfront_cloud, 0) or not SkyArt.valid_painted_bank(int(value.starfront_cloud))): return false
	if value.has("local_presentation"):
		var local: Variant = value.local_presentation
		if not local is Dictionary or not local.get("orbit") is bool or not local.get("star_tint") is String or not Color.html_is_valid(local.star_tint): return false
		if not local.get("name") is String or local.name.length() > 160: return false
		if local.has("near_trade_station") and not local.near_trade_station is bool: return false
		if local.has("planet"):
			var planet: Variant = local.planet
			if not local.orbit or not planet is Dictionary or planet.get("type") not in ["rocky", "barren", "terrestrial", "desert", "frozen", "volcanic", "gas_giant"]: return false
			if not _wire(planet) or not planet.get("seed") is String or not planet.seed.is_valid_int() or not planet.get("alien") is bool: return false
			if planet.has("licensed_skin") and (not planet.licensed_skin is String or planet.licensed_skin.length() > 32): return false
			if planet.has("licensed_flatten") and (not _intensity(planet.licensed_flatten) or float(planet.licensed_flatten) < 0.8 or float(planet.licensed_flatten) > 1.0): return false
			if not _intensity(planet.get("radius")) or float(planet.radius) <= 0.0 or not (planet.get("rotation") is float or planet.get("rotation") is int): return false
	var advantage: Variant = value.get("mothership_advantage", "")
	if not advantage is String: return false
	if advantage not in ["", "penetration", "damage"]:
		if not advantage.begins_with("orbital_superiority:"): return false
		var factor: String = advantage.get_slice(":", 1)
		if not factor.is_valid_float() or float(factor) < 0.0 or float(factor) > 5.0: return false
		if advantage.get_slice(":", 2) not in ["", "damage", "penetration"]: return false
	if value.has("preparations"):
		var packages: Variant = value.preparations
		if not packages is Dictionary or packages.size() != 2 or not Preparation.valid(packages.get("player")) \
			or not Preparation.valid(packages.get("enemy")): return false
	var support: Variant = value.get("friendly_support", {})
	if not Installations.valid_support(support): return false
	if support.has("source") and (
		support.source != "allied_fleet" or not Installations._positive_integer(support.get("strength"), 1000000)
	): return false
	if value.type == NONE and (value.instance_id != "" or value.intensity != 0): return false
	if value.has("temporal_anomaly"):
		var anomaly: Variant = value.temporal_anomaly
		if value.type not in [SOLAR_INTERFERENCE, ASTEROID_FIELD, SPACE_STORM] or not anomaly is Dictionary \
			or not anomaly.get("id") is String or not anomaly.id.begins_with("rift-") or anomaly.id.length() > 128 \
			or not _wire(anomaly) or not Rifts.contains({"position":anomaly.get("position"), "region":anomaly.get("region"),
				"generation":{"front":true}}, value.get("location", [])):
			return false
	if not Navigation.valid_point(value.get("location")): return false
	if not value.get("run_seed") is String or not value.run_seed.is_valid_int(): return false
	if not _integer(value.get("system_number"), 1) or not _integer(value.get("encounter_index"), -1): return false
	if not _integer(value.get("legacy_modifier"), 0) or value.legacy_modifier >= Modifiers.NAMES.size(): return false
	for key in ["configuration", "visual"]:
		if not value.get(key) is Dictionary or not _wire(value[key]): return false
	if value.type == ASTEROID_FIELD:
		if value.instance_id.is_empty() or value.legacy_modifier != 0 or not Asteroids.valid_visual(value.visual): return false
		if not Asteroids.valid({"position": value.configuration.get("position"), "region": value.configuration.get("region")}): return false
	if value.type == SOLAR_INTERFERENCE:
		if value.instance_id.is_empty() or value.legacy_modifier != 0 or not Solar.valid_visual(value.visual): return false
		if not Solar.valid({"position": value.configuration.get("position"), "region": value.configuration.get("region"), "configuration": value.configuration}): return false
	if value.type == SPACE_STORM:
		if value.instance_id.is_empty() or value.legacy_modifier != 0: return false
		if not Storms.valid_visual(value.visual, value.configuration.get("subtype")): return false
		var extended: Variant = value.configuration.get("extended", false)
		var front: Variant = value.configuration.get("front", false)
		if not extended is bool or not front is bool: return false
		if not Storms.valid({"position": value.configuration.get("position"),
				"region": value.configuration.get("region"), "configuration": value.configuration,
				"generation": {"extended": extended, "front":front}}): return false
	if value.type == TEMPORAL_RIFT:
		if value.instance_id.is_empty() or value.legacy_modifier != 0 or not Rifts.valid_visual(value.visual): return false
		if not Rifts.contains({"position": value.configuration.get("position"),
				"region": value.configuration.get("region"),
				"generation":{"front":value.configuration.get("front", false)}}, value.location): return false
	return true


static func _priority(item: Dictionary, location: Array) -> int:
	if item.get("type") == SOLAR_INTERFERENCE and Solar.valid_visual(item.get("visual")) and Solar.contains(item, location): return 4
	if item.get("type") == TEMPORAL_RIFT and Rifts.valid_visual(item.get("visual")) and Rifts.contains(item, location): return 3
	if item.get("type") == ASTEROID_FIELD and Asteroids.valid_visual(item.get("visual")) and Asteroids.contains(item, location): return 2
	if item.get("type") == SPACE_STORM and Storms.contains(item, location):
		if Storms.valid_visual(item.get("visual"), item.configuration.subtype): return 1
	return 0


static func frozen(value: Variant) -> Variant:
	var copy: Variant = value.duplicate(true)
	_freeze(copy)
	return copy


static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for child in value.values(): _freeze(child)
		value.make_read_only()
	elif value is Array:
		for child in value: _freeze(child)
		value.make_read_only()


static func _integer(value: Variant, minimum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(float(value)) and value >= minimum and value <= 1000000000


static func _intensity(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= 1000000


# Bound optional data and reject objects/resources/non-finite values at the save boundary.
static func _wire(value: Variant, depth: int = 0) -> bool:
	if depth > 8: return false
	if value is Dictionary:
		if value.size() > 128: return false
		for key in value:
			if not key is String or key.length() > 128 or not _wire(value[key], depth + 1): return false
		return true
	if value is Array:
		if value.size() > 256: return false
		for child in value:
			if not _wire(child, depth + 1): return false
		return true
	if value is String: return value.length() <= 4096
	if value is float: return is_finite(value)
	if value is int: return value >= -9007199254740991 and value <= 9007199254740991
	return value == null or value is bool
