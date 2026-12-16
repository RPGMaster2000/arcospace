extends "res://scripts/ships/ship_3d.gd"
## Experimental Crescent capital ship. Imported source stays editable; shared runtime
## batches reduce the original assembly's per-ship draw count without changing vertices.
const MODEL = preload("res://assets/spacecraft/crescent/endeavour_crescent_detailed.glb")
static var _batches: Dictionary = {}


static func _source_pose(part: Node3D, source: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	var cursor: Node3D = part
	while cursor != null:
		pose = cursor.transform * pose
		if cursor == source: break
		cursor = cursor.get_parent() as Node3D
	return pose


static func _batch_key(part: MeshInstance3D, material: Material) -> String:
	match String(part.name):
		"Port_DriveCore": return "Engine"
		"Starboard_DriveCore": return "EngineStarboard"
		"CentralDrive_Core": return "EngineCentral"
	if String(part.name).begins_with("Detail_"): return "Decals"
	if String(part.name).ends_with("DriveGlowRing"): return "DriveRings"
	match material.resource_name.to_lower():
		"shell": return "Hull"
		"deck": return "Deck"
		"frame": return "Frame"
		"dark": return "Recess"
	return "Other_" + material.resource_name


static func _prepare_batches() -> void:
	if not _batches.is_empty(): return
	var source := MODEL.instantiate() as Node3D
	var builders: Dictionary = {}
	var materials: Dictionary = {}
	for child in source.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null: continue
		var pose := _source_pose(part, source)
		for index in part.mesh.get_surface_count():
			var material := part.get_active_material(index)
			if material == null: continue
			var key := _batch_key(part, material)
			if not builders.has(key):
				var builder := SurfaceTool.new()
				builder.begin(Mesh.PRIMITIVE_TRIANGLES)
				builders[key] = builder
				materials[key] = material
			(builders[key] as SurfaceTool).append_from(part.mesh, index, pose)
	for key in builders:
		var builder: SurfaceTool = builders[key]
		builder.set_material(materials[key])
		_batches[key] = builder.commit()
	source.free()


func _ready() -> void:
	_prepare_batches()
	var details := $Body/Details as Node3D
	for key in _batches:
		var path := NodePath("Body/" + key if key in ["Hull", "Engine"] else "Body/Details/" + key)
		var part := get_node_or_null(path) as MeshInstance3D
		if part == null:
			part = MechanicalDetail.new() if key == "Decals" else MeshInstance3D.new()
			part.name = key
			details.add_child(part)
		part.mesh = _batches[key]
		var material := part.mesh.surface_get_material(0)
		part.material_override = material.duplicate()
		if key == "Decals":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	super._ready()
	# Explicitly initialize the instance-owned shader uniform before any hit.
	set_hull_strength(hull_strength)
	# Decal cutouts keep the imported albedo/emission atlas. A solid damage
	# overlay would paint the transparent portions of the window rectangles.
	for part in details.get_children():
		if part is MeshInstance3D:
			if part.name == "Decals":
				part.material_override.next_pass = null
			else:
				part.material_override.next_pass = damage_material
	propulsion.rebind_materials()


func _process(delta: float) -> void:
	super._process(delta)
	# The surrounding emissive lip follows the primary drive's power state.
	var rings := get_node_or_null("Body/Details/DriveRings") as MeshInstance3D
	if rings != null and rings.material_override is StandardMaterial3D and not engine_materials.is_empty():
		rings.material_override.emission_energy_multiplier = engine_materials[0].emission_energy_multiplier
