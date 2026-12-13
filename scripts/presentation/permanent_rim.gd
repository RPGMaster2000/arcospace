extends RefCounted
## Shared, immutable overlay. Base textures, PBR, engine emission and hit passes stay intact.
const MechanicalDetail = preload("res://scripts/presentation/mechanical_detail.gd")
const MATERIAL = preload("res://resources/presentation/permanent_blue_rim.tres")
const PLANET_MATERIAL = preload("res://resources/presentation/permanent_planet_rim.tres")

static func eligible(material: Material) -> bool:
	if material is BaseMaterial3D:
		return material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	if material is ShaderMaterial and material.shader != null:
		return material.shader.resource_path in ["res://third_party/naejimer_planets/shaders/body.gdshader", "res://shaders/planet_surface.gdshader", "res://shaders/opening_world.gdshader"]
	return false

static func apply(node: GeometryInstance3D, enabled: bool = true) -> void:
	if node is MechanicalDetail: return
	if not enabled:
		if node.material_overlay in [MATERIAL, PLANET_MATERIAL]: node.material_overlay = null
		return
	# Do not replace an unrelated authored overlay.
	if node.material_overlay != null and node.material_overlay not in [MATERIAL, PLANET_MATERIAL]: return
	if node.material_override != null:
		if eligible(node.material_override):
			node.material_overlay = PLANET_MATERIAL if node.material_override is ShaderMaterial else MATERIAL
		return
	if node is MeshInstance3D and node.mesh != null:
		if node.mesh.get_surface_count() == 0: return
		for surface in range(node.mesh.get_surface_count()):
			if not eligible(node.get_active_material(surface)): return
		node.material_overlay = MATERIAL
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
		var mesh: Mesh = node.multimesh.mesh
		if mesh.get_surface_count() == 0: return
		for surface in range(mesh.get_surface_count()):
			if not eligible(mesh.surface_get_material(surface)): return
		node.material_overlay = MATERIAL

static func apply_tree(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		apply(node)
	for node in root.find_children("*", "MultiMeshInstance3D", true, false):
		apply(node)
