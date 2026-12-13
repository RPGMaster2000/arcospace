extends RefCounted
## Instance-local material overrides. Meshes, textures and effect shaders remain shared inputs.
const SurfaceSet = preload("res://scripts/presentation/surfaces/surface_set.gd")
const PACKED_SURFACE_PARAMETERS := [
	&"albedo_color", &"albedo_texture", &"metallic_specular", &"normal_enabled",
	&"normal_texture", &"normal_scale", &"ao_enabled", &"ao_light_affect",
	&"emission_enabled", &"emission", &"emission_energy_multiplier", &"emission_operator",
	&"emission_texture", &"uv1_scale", &"uv1_offset", &"uv1_triplanar",
	&"uv1_triplanar_sharpness", &"uv1_world_triplanar", &"texture_filter", &"texture_repeat", &"next_pass",
]

var _root: Node3D
var _original: Dictionary[MeshInstance3D, Material] = {}


func _init(root_node: Node3D) -> void:
	_root = root_node


func apply(profile: SurfaceSet) -> void:
	for mesh: MeshInstance3D in _original:
		if is_instance_valid(mesh): mesh.material_override = _original[mesh]
	_original.clear()
	if profile == null: return
	# Split hull pieces can share one local atlas and the ship's effect chain.
	var local_materials := {}
	for path: NodePath in profile.materials:
		if path.is_empty() or path.is_absolute(): continue
		var mesh := _root.get_node_or_null(path) as MeshInstance3D
		var template := profile.materials[path]
		if mesh == null or template == null or not _root.is_ancestor_of(mesh): continue
		var previous := mesh.material_override
		_original[mesh] = previous
		var pass_material: Material = previous.next_pass if previous != null else null
		var key := [template, pass_material]
		if not local_materials.has(key):
			var local := template.duplicate() as BaseMaterial3D
			local.next_pass = pass_material
			local_materials[key] = local
		mesh.material_override = local_materials[key]


## StandardMaterial3D lets authoring previews scale the channels of a packed surface.
## Shipping surfaces keep the single ORM sample until such an override is requested.
static func with_channel_controls(source: ORMMaterial3D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	for parameter in PACKED_SURFACE_PARAMETERS: material.set(parameter, source.get(parameter))
	material.roughness = 1.0
	material.metallic = 1.0
	material.ao_texture = source.orm_texture
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness_texture = source.orm_texture
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	material.metallic_texture = source.orm_texture
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return material
