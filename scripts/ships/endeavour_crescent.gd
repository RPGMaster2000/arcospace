extends "res://scripts/ships/ship_3d.gd"
## Experimental Crescent capital ship. Imported source stays editable; shared runtime
## batches reduce the original assembly's per-ship draw count without changing vertices.
const MODEL = preload("res://assets/spacecraft/crescent/endeavour_crescent_detailed.glb")
const METAL = preload("res://resources/presentation/materials/exposed_metal.tres")
const RIM = preload("res://resources/presentation/permanent_blue_rim.tres")
static var _batches: Dictionary = {}


## Imported GLB primitives contain positions (and decal UVs) but no authored
## normals. Bake clockwise triangle normals in assembled space once, retaining
## the decal atlas coordinates. This also avoids smoothing across hard panels.
static func _append_flat(builder: SurfaceTool, part: MeshInstance3D, surface: int, pose: Transform3D, decal: bool) -> void:
	var arrays: Array = part.mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices = arrays[Mesh.ARRAY_INDEX]
	var uvs = arrays[Mesh.ARRAY_TEX_UV]
	var indexed: bool = indices != null and not indices.is_empty()
	var count: int = indices.size() if indexed else points.size()
	for i in range(0, count - 2, 3):
		var ia: int = indices[i] if indexed else i
		var ib: int = indices[i + 1] if indexed else i + 1
		var ic: int = indices[i + 2] if indexed else i + 2
		var a: Vector3 = pose * points[ia]
		var b: Vector3 = pose * points[ib]
		var c: Vector3 = pose * points[ic]
		var normal := (c - a).cross(b - a).normalized()
		if normal.is_zero_approx(): normal = Vector3.UP
		for j in [ia, ib, ic]:
			builder.set_normal(normal)
			if decal: builder.set_uv(uvs[j] if uvs != null and j < uvs.size() else Vector2.ZERO)
			builder.add_vertex(pose * points[j])


static func _structural_material(key: String, source: BaseMaterial3D) -> BaseMaterial3D:
	# Reuse the shipped CC0 panel PBR maps. Triplanar sampling needs no new UV
	# atlas and preserves the imported geometry and existing emissive cutouts.
	if key not in ["Hull", "Deck", "Frame", "Recess"]: return source.duplicate() as BaseMaterial3D
	var material := METAL.duplicate() as ORMMaterial3D
	material.albedo_color = source.albedo_color
	material.uv1_scale = Vector3(3.0, 3.0, 3.0)
	material.normal_scale = 0.30 if key == "Hull" else 0.22
	material.metallic_specular = 0.42
	return material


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
			_append_flat(builders[key], part, index, pose, key == "Decals")
	for key in builders:
		var builder: SurfaceTool = builders[key]
		builder.index()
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
		part.material_override = _structural_material(key, material as BaseMaterial3D)
		if key == "Decals":
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	super._ready()
	# Keep the established silhouette rim, but attenuate it on this particular
	# heavily faceted model. A custom overlay is preserved by subsequent rim passes.
	var soft_rim := RIM.duplicate() as ShaderMaterial
	soft_rim.set_shader_parameter("strength", 0.12)
	soft_rim.set_shader_parameter("edge_width", 0.20)
	for part in body.find_children("*", "MeshInstance3D", true, false):
		if part.material_overlay == RIM: part.material_overlay = soft_rim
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
