extends RefCounted
## Presentation-only catalogue. Empty scene paths retain the public procedural art.
## Each optional scene is wrapped so its transform is independent of gameplay.
const ENTRIES := {
	"radiation_nebula": {"frame": 2.85}, "spatial_anomaly": {"frame": 3.10},
	"unstable_wormhole": {"frame": 3.10}, "ancient_navigation_array": {"frame": 3.25},
	"gas_giant": {"frame": 3.05}, "sensor_relay": {"frame": 2.85},
	"research_station": {"frame": 2.35}, "fuel_depot": {"frame": 2.45},
	"quarantined_colony": {"frame": 2.30}, "hostile_ship": {"frame": 4.0},
	"occupied_planet": {"frame": 2.35}, "raider_cache": {"frame": 2.35},
	"distress_signal": {"frame": 2.20}, "pirate_debris_field": {"frame": 2.40},
	"derelict_starship": {"frame": 2.40}, "mining_operation": {"frame": 2.40},
	"incoming_missile": {"frame": 1.50}, "trading_outpost": {"frame": 3.0},
}

# Optional private configuration is deliberately outside the public asset tree.
# Load once per process; edits take effect on the next launch.
const GENERATED_CONFIG := "res://private/poi/playswap/catalog.cfg"
const PRIVATE_CONFIG := "res://private/poi/catalog.cfg"
static var _private_entries: Variant = null

static func read_config(path: String) -> Dictionary:
	var rows := {}
	var config := ConfigFile.new()
	if config.load(path) == OK:
		for section in config.get_sections():
			var row := {}
			for key in config.get_section_keys(section): row[key] = config.get_value(section, key)
			rows[section] = row
	return rows

static func merge_configs(generated: Dictionary, custom: Dictionary) -> Dictionary:
	var combined := generated.duplicate(true)
	for kind in custom:
		var row: Dictionary = combined.get(kind, {}).duplicate()
		row.merge(custom[kind], true)
		combined[kind] = row
	return combined

static func entry(kind: String) -> Dictionary:
	if _private_entries == null:
		_private_entries = merge_configs(read_config(GENERATED_CONFIG), read_config(PRIVATE_CONFIG))
	var result: Dictionary = ENTRIES.get(kind, {}).duplicate()
	result.merge(_private_entries.get(kind, {}), true)
	return result

static func frame(kind: String) -> float:
	return float(entry(kind).get("frame", 3.0))

static func optional_model(kind: String, detail: bool) -> Node3D:
	return load_entry(entry(kind), detail)

static func load_entry(entry: Dictionary, detail: bool) -> Node3D:
	var key := "dossier" if detail else "map"
	var path: String = entry.get(key + "_scene", "")
	if path.is_empty() or not ResourceLoader.exists(path): return null
	var scene = load(path)
	if not scene is PackedScene: return null
	var child = scene.instantiate()
	if not child is Node3D:
		child.free()
		return null
	var wrapper := Node3D.new()
	wrapper.name = "PoIReplacement"
	wrapper.add_child(child)
	# The dossier clock calls an optional pose hook at its bounded cadence.
	# Map replacements and hidden dossiers never need autonomous processing.
	child.process_mode = Node.PROCESS_MODE_DISABLED
	child.position = entry.get(key + "_offset", Vector3.ZERO)
	child.rotation_degrees = entry.get(key + "_rotation", Vector3.ZERO)
	child.scale = entry.get(key + "_scale", Vector3.ONE)
	var accent: Variant = entry.get(key + "_accent")
	if detail and accent is Color: apply_accent(child, accent)
	if not detail:
		# Chart copies never cast real-time shadows. Duplicate standard material
		# instances so later stellar calibration cannot modify the shared dossier.
		apply_accent(child, accent if accent is Color else Color.WHITE)
		var meshes: Array = [child]
		meshes.append_array(child.find_children("*", "MeshInstance3D", true, false))
		for mesh in meshes:
			if mesh is MeshInstance3D:
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return wrapper

# Duplicate only the affected standard materials. The source scene and other
# instances keep their authored materials and shared shaders.
static func apply_accent(model: Node3D, tint: Color) -> void:
	var nodes: Array = [model]
	nodes.append_array(model.find_children("*", "MeshInstance3D", true, false))
	var copies := {}
	for node in nodes:
		if not node is MeshInstance3D or node.mesh == null: continue
		if node.material_override is StandardMaterial3D:
			var original: StandardMaterial3D = node.material_override
			if not copies.has(original):
				copies[original] = original.duplicate()
				copies[original].albedo_color *= tint
			node.material_override = copies[original]
		else:
			for surface in node.mesh.get_surface_count():
				var original = node.get_active_material(surface)
				if not original is StandardMaterial3D: continue
				if not copies.has(original):
					copies[original] = original.duplicate()
					copies[original].albedo_color *= tint
				node.set_surface_override_material(surface, copies[original])

static func pose(model: Node3D, seconds: float) -> void:
	if model.name != "PoIReplacement" or model.get_child_count() == 0: return
	var visual := model.get_child(0)
	if visual.has_method("poi_pose"): visual.poi_pose(seconds)
