extends RefCounted
## Local map art only; preserves shared materials, geometry, and emissive colors.
const MIDTONE := 0.90
const HIGHLIGHT := 1.32
const RIM_GAIN := 1.38
const Rim = preload("res://scripts/presentation/permanent_rim.gd")
const FX_SHADERS := [
	"res://shaders/spatial_anomaly.gdshader",
	"res://shaders/anomaly_ring.gdshader",
	"res://shaders/cosmic_layer.gdshader",
]

static func apply(root: Node3D, strength := 1.0) -> void:
	if strength <= 0.0: return
	var cache := {}
	var rim: ShaderMaterial = null
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override != null:
			mesh.material_override = _graded(mesh.material_override, cache, strength)
		elif mesh.mesh != null:
			for surface in mesh.mesh.get_surface_count():
				var material: Material = mesh.get_active_material(surface)
				if material != null:
					mesh.set_surface_override_material(surface, _graded(material, cache, strength))
		# Strengthen the existing silhouette pass rather than add any new lights or draw calls.
		if mesh.material_overlay == Rim.MATERIAL:
			if rim == null:
				rim = Rim.MATERIAL.duplicate() as ShaderMaterial
				var baseline: float = Rim.MATERIAL.get_shader_parameter("strength")
				rim.set_shader_parameter("strength", minf(1.0, baseline * lerpf(1.0, RIM_GAIN, strength)))
			mesh.material_overlay = rim

static func _graded(source: Material, cache: Dictionary, strength: float) -> Material:
	if cache.has(source): return cache[source]
	var result: Material = source
	var midtone := lerpf(1.0, MIDTONE, strength)
	var highlight := lerpf(1.0, HIGHLIGHT, strength)
	if source is BaseMaterial3D:
		if source.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or source.emission_enabled:
			var material := source.duplicate() as BaseMaterial3D
			if material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				var color := material.albedo_color
				material.albedo_color = Color(color.r * midtone, color.g * midtone, color.b * midtone, color.a)
				material.roughness = clampf(material.roughness * lerpf(1.0, 0.92, strength), 0.06, 1.0)
				material.metallic_specular = minf(1.0, material.metallic_specular * highlight)
				if material.rim_enabled: material.rim = minf(1.0, material.rim * highlight)
			if material.emission_enabled: material.emission_energy_multiplier *= highlight
			result = material
	elif source is ShaderMaterial and source.shader != null and source.shader.resource_path in FX_SHADERS:
		# DestinationModels creates these effects per-instance; retain the
		# anomaly's live motion-setting signal on its own shader material.
		var material := (source if source.resource_path.is_empty() else source.duplicate()) as ShaderMaterial
		material.set_shader_parameter("poi_contrast", strength)
		result = material
	cache[source] = result
	return result
