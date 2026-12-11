extends RefCounted
## Shares the arena's world-ray projection and keeps its authored material for restoration.
const Profile = preload("res://scripts/presentation/surfaces/backdrop_profile.gd")
var _surface: MeshInstance3D
var _original: ShaderMaterial
var _override: ShaderMaterial


func _init(surface: MeshInstance3D) -> void:
	_surface = surface
	_original = surface.material_override as ShaderMaterial


func apply(profile: Profile) -> void:
	if _original == null: return
	if profile == null:
		_surface.material_override = _original
		return
	if _override == null: _override = _original.duplicate()
	_override.set_shader_parameter("panorama", profile.panorama if profile.panorama != null
		else _original.get_shader_parameter("panorama"))
	_override.set_shader_parameter("panorama_center", profile.panorama_center)
	_override.set_shader_parameter("panorama_brightness", profile.panorama_energy)
	_override.set_shader_parameter("angular_focus", profile.angular_focus.clamp(
		Vector4(0.01, 0.01, 0.01, 0.01), Vector4(0.49, 0.49, 0.49, 0.49)))
	_surface.material_override = _override
