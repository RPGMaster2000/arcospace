extends RefCounted
## Map-only material calibration; permanent silhouette overlay supplements stellar lighting.
const Rim = preload("res://scripts/presentation/permanent_rim.gd")
const SOLID_LIGHT_LAYER: int = 1 << 19
const SHADERS = ["res://third_party/naejimer_planets/shaders/body.gdshader",
	"res://third_party/naejimer_planets/shaders/clouds.gdshader",
	"res://third_party/naejimer_planets/shaders/atmosphere.gdshader",
	"res://shaders/planet_surface.gdshader", "res://shaders/licensed_planet_surface.gdshader",
	"res://shaders/licensed_planet_clouds.gdshader"]

static func shader(material: ShaderMaterial, settings: Resource, star: Vector3 = Vector3.ZERO) -> void:
	material.set_shader_parameter("stellar_lighting_enabled", true)
	material.set_shader_parameter("stellar_position", star)
	material.set_shader_parameter("stellar_dark_fill", settings.dark_side_fill)
	var surface: bool = material.shader.resource_path in [SHADERS[0], SHADERS[3], SHADERS[4]]
	var refined: bool = surface and settings.refined_world
	material.set_shader_parameter("stellar_contrast", settings.day_night_contrast)
	material.set_shader_parameter("stellar_rim_intensity", settings.directional_rim_intensity * (1.18 if refined else 1.0))

static func calibrate(root: Node3D, settings: Resource, star: Vector3) -> void:
	var cache: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node.material_override != null:
			var material: Material = _material(node.material_override, settings, star, cache)
			if material != null:
				node.material_override = material
				if material is BaseMaterial3D: node.layers |= SOLID_LIGHT_LAYER
		elif node.mesh != null:
			for index in range(node.mesh.get_surface_count()):
				var material: Material = _material(node.get_active_material(index), settings, star, cache)
				if material != null:
					node.set_surface_override_material(index, material)
					if material is BaseMaterial3D: node.layers |= SOLID_LIGHT_LAYER
		Rim.apply(node, settings.directional_rim_intensity > 0.0)
	# Asteroids share a mesh across instances; retain batching with one material override.
	for node in root.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh == null or node.multimesh.mesh == null: continue
		var source: Material = node.material_override
		if source == null: source = node.multimesh.mesh.surface_get_material(0)
		var material: Material = _material(source, settings, star, cache)
		if material is BaseMaterial3D:
			node.material_override = material
			node.layers |= SOLID_LIGHT_LAYER
		Rim.apply(node, settings.directional_rim_intensity > 0.0)

static func _material(source: Material, settings: Resource, star: Vector3, cache: Dictionary) -> Material:
	if source == null: return null
	if cache.has(source): return cache[source]
	if source is ShaderMaterial:
		if source.shader == null or source.shader.resource_path not in SHADERS: return null
	elif source is BaseMaterial3D:
		# Preserve unshaded effects; lit emissive hulls and stations still need a rim.
		if source.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: return null
	else: return null
	# Authored shared resources must not leak map tuning into battle/menu scenes.
	# Procedural and ship-owned duplicates retain references used by hull tinting.
	var material: Material = source.duplicate() if not source.resource_path.is_empty() or source.has_meta("shared_structure_material") else source
	cache[source] = material
	if material is ShaderMaterial:
		shader(material,settings,star)
	else:
		# Godot's native rim is light-dependent, preserves PBR/textures and costs no pass.
		material.rim_enabled = settings.directional_rim_intensity > 0.0 and settings.solid_rim_strength > 0.0
		material.rim = settings.solid_rim_strength
		material.rim_tint = 0.25
	return material
