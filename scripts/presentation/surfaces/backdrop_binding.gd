extends RefCounted
## Shares the arena's world-ray projection and keeps its authored material for restoration.
const Profile = preload("res://scripts/presentation/surfaces/backdrop_profile.gd")
var _surface: MeshInstance3D
var _original: ShaderMaterial
var _override: ShaderMaterial
var _profile: Profile
var _compact := false


func _init(surface: MeshInstance3D) -> void:
	_surface = surface
	_original = surface.material_override as ShaderMaterial


func apply(profile: Profile, compact := false) -> void:
	if _original == null: return
	_profile = profile
	if profile == null:
		_surface.material_override = _original
		_override = null
		return
	if _override == null: _override = _original.duplicate()
	_compact = compact
	_bind_panorama()
	_override.set_shader_parameter("panorama_center", profile.panorama_center)
	_override.set_shader_parameter("panorama_brightness", profile.panorama_energy)
	_override.set_shader_parameter("angular_focus", profile.angular_focus.clamp(
		Vector4(0.01, 0.01, 0.01, 0.01), Vector4(0.49, 0.49, 0.49, 0.49)))
	_override.set_shader_parameter("panorama_tint", profile.tint)
	_override.set_shader_parameter("packed_stars", profile.packed_stars)
	_override.set_shader_parameter("cloud_window", profile.cloud_window)
	_override.set_shader_parameter("cloud_black_point", profile.cloud_black_point)
	var authored: Variant = _original.get_shader_parameter("panorama_basis")
	var basis: Basis = authored if authored is Basis else Basis.IDENTITY
	_override.set_shader_parameter("panorama_basis", basis)
	_override.set_shader_parameter("panorama_orientation", Basis.from_euler(profile.orientation * (PI / 180.0)))
	_surface.material_override = _override
	set_treatment(0.0)


func set_compact(compact: bool) -> void:
	if _compact == compact: return
	_compact = compact
	if _profile != null and _override != null: _bind_panorama()


func _bind_panorama() -> void:
	var texture := _profile.resolve_panorama(_compact)
	_override.set_shader_parameter("panorama", texture if texture != null
		else _original.get_shader_parameter("panorama"))
	var detail := _profile.angular_detail
	if _compact: detail *= Vector3(0.80, 0.62, 0.0)
	_override.set_shader_parameter("angular_detail", detail)


func set_treatment(amount: float) -> void:
	if _profile == null or _override == null: return
	_override.set_shader_parameter("backdrop_grade", _profile.playable_grade.lerp(_profile.scenic_grade, amount))
	_override.set_shader_parameter("backdrop_light", _profile.playable_light.lerp(_profile.scenic_light, amount))
