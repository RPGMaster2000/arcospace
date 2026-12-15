extends RefCounted
## Applies a look to explicit, scene-owned nodes. It does not own a camera or a clock.
const Profile = preload("res://scripts/presentation/lighting/light_profile.gd")
const LIGHT_PROPERTIES := [&"rotation", &"light_color", &"light_energy", &"light_specular", &"shadow_enabled"]

var world: WorldEnvironment
var key: DirectionalLight3D
var fill: DirectionalLight3D
var baseline: Dictionary
var _sky: Sky
var _sky_draw_guard: Callable


func _init(target: WorldEnvironment, key_light: DirectionalLight3D, fill_light: DirectionalLight3D) -> void:
	world = target
	key = key_light
	fill = fill_light
	if world.environment == null: world.environment = Environment.new()
	baseline = capture()
	restore_baseline()


func capture() -> Dictionary:
	var environment := world.environment.duplicate() as Environment
	var sky := environment.sky
	# Snapshots contain authoring data, so taking one does not queue a radiance bake.
	environment.sky = null
	var sky_state := {}
	if sky != null:
		sky_state = {"size": sky.radiance_size, "mode": sky.process_mode,
			"material": sky.sky_material.duplicate() if sky.sky_material != null else null}
	return {
		"environment": environment, "sky": sky_state, "key": _read_light(key),
		"fill": _read_light(fill),
	}


func restore(state: Dictionary) -> void:
	world.environment = state.environment.duplicate()
	var sky_state: Dictionary = state.sky
	if not sky_state.is_empty():
		var sky := _owned_sky()
		sky.radiance_size = sky_state.size
		sky.process_mode = sky_state.mode
		var material: Material = sky_state.material
		sky.sky_material = material.duplicate() if material != null else null
		world.environment.sky = sky
	_write_light(key, state.key)
	_write_light(fill, state.fill)


func restore_baseline() -> void:
	restore(baseline)


func apply(profile: Profile) -> void:
	restore_baseline()
	if profile == null: return
	key.rotation_degrees = profile.key_rotation
	key.light_color = profile.key_color
	key.light_energy = profile.key_energy
	key.light_specular = profile.key_specular
	key.shadow_enabled = profile.key_shadows
	fill.rotation_degrees = profile.fill_rotation
	fill.light_color = profile.fill_color
	fill.light_energy = profile.fill_energy
	fill.shadow_enabled = false
	var environment := world.environment
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_sky_contribution = 0.0
	environment.ambient_light_color = profile.ambient_color
	environment.ambient_light_energy = profile.ambient_energy
	environment.tonemap_mode = profile.tonemap if supports_hdr_post() else Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = profile.exposure
	environment.glow_intensity = profile.glow_strength
	environment.glow_hdr_threshold = 1.6
	environment.glow_bloom = 0.0
	set_glow(profile.glow)
	set_panorama(profile.panorama, profile.reflection_energy, profile.reflection_yaw)


# Lightweight live lighting auditions: use the scene's existing two
# directionals and ambient term. No new lights, sky bake or profile mutation.
const AUDITION_NAMES := [
	"Authored battlefield",
	"Reverse key · 180°",
	"Port sweep · −90°",
	"Starboard sweep · +90°",
	"High three-quarter key",
	"Grazing warm key / cool rim",
	"Soft neutral fill",
]


func capture_audition() -> Dictionary:
	return {
		"key": _capture_audition_light(key), "fill": _capture_audition_light(fill),
		"ambient_energy": world.environment.ambient_light_energy,
		"ambient_color": world.environment.ambient_light_color,
	}


# Store the actual transform instead of a round trip through Euler angles.
static func _capture_audition_light(light: DirectionalLight3D) -> Dictionary:
	var state := _read_light(light)
	state.erase(&"rotation")
	state["transform"] = light.transform
	return state


static func _restore_audition_light(light: DirectionalLight3D, state: Dictionary) -> void:
	for property in LIGHT_PROPERTIES:
		if property != &"rotation": light.set(property, state[property])
	light.transform = state.transform


func apply_audition(reference: Dictionary, index: int) -> void:
	_restore_audition_light(key, reference.key)
	_restore_audition_light(fill, reference.fill)
	var environment := world.environment
	environment.ambient_light_energy = reference.ambient_energy
	environment.ambient_light_color = reference.ambient_color
	# Reset must not reassign the authored rotation through degrees, even by 0°.
	if index == 0: return
	var yaw := 0.0
	match index:
		1: yaw = 180.0
		2: yaw = -90.0
		3: yaw = 90.0
		4:
			yaw = 135.0
			key.rotation_degrees.x = -48.0
			fill.rotation_degrees.x = -12.0
			fill.light_energy *= 0.75
		5:
			yaw = 150.0
			key.rotation_degrees.x = -12.0
			key.light_color = key.light_color.lerp(Color("ffe0b9"), 0.5)
			key.light_specular = maxf(key.light_specular, 0.85)
			fill.rotation_degrees.x = -24.0
			fill.light_color = fill.light_color.lerp(Color("89bfff"), 0.5)
			fill.light_energy *= 0.85
			environment.ambient_light_energy *= 0.75
		6:
			yaw = 180.0
			key.light_color = key.light_color.lerp(Color("e5efff"), 0.7)
			key.light_energy *= 0.8
			fill.light_color = fill.light_color.lerp(Color("d4e4ff"), 0.6)
			fill.light_energy *= 1.4
			environment.ambient_light_energy = maxf(0.25, environment.ambient_light_energy * 1.5)
	key.rotation_degrees.y += yaw
	fill.rotation_degrees.y += yaw


## Sample from the immutable authored audition pose, not last frame's light.
## Zero weight restores the exact transform and energy. No light creation,
## shadow maps, camera tracking, RNG or radiance updates during the sweep.
func sample_fill_sweep(reference: Dictionary, profile: Profile, phase: float, weight: float = 1.0) -> void:
	var base: Transform3D = reference.fill.transform
	var energy: float = reference.fill.light_energy
	if weight <= 0.0:
		fill.transform = base
		fill.light_energy = energy
		return
	var yaw := deg_to_rad(profile.fill_sweep_yaw) * sin(phase) * weight
	var pitch := deg_to_rad(profile.fill_sweep_pitch) * sin(phase * 2.0) * weight
	base.basis = Basis(Vector3.UP, yaw) * base.basis * Basis(Vector3.RIGHT, pitch)
	fill.transform = base
	fill.light_energy = energy * (1.0 + profile.fill_sweep_depth * sin(phase) * weight)


func set_panorama(texture: Texture2D, energy: float, yaw: float) -> void:
	var environment := world.environment
	# Maintain the visible background. Reflection maps are authored as hidden
	# lighting inputs. A scene using a visible sky keeps its own sky resource.
	if environment.background_mode == Environment.BG_SKY: return
	if texture == null or energy <= 0.0:
		environment.sky = null
		environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		return
	var sky := _owned_sky()
	var panorama := sky.sky_material as PanoramaSkyMaterial
	if panorama == null:
		panorama = PanoramaSkyMaterial.new()
		sky.sky_material = panorama
	panorama.panorama = texture
	panorama.energy_multiplier = energy
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	environment.sky = sky
	environment.sky_rotation.y = deg_to_rad(yaw)
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


func _owned_sky() -> Sky:
	if _sky == null: _sky = Sky.new()
	if (RenderingServer.get_current_rendering_method() == "gl_compatibility"
		and DisplayServer.get_name() != "headless"
		and (not _sky_draw_guard.is_valid() or not RenderingServer.frame_post_draw.is_connected(_sky_draw_guard))):
		# GLES3 queues radiance work when configuring a Sky. Keep the resource
		# alive through the draw even if the scene is reset in the same frame.
		var release := func(_pending: Sky): pass
		_sky_draw_guard = release.bind(_sky)
		RenderingServer.frame_post_draw.connect(_sky_draw_guard, CONNECT_ONE_SHOT)
	return _sky


func set_glow(enabled: bool) -> void:
	world.environment.glow_enabled = enabled


## Brightness-selective optical glow, not an object mask. No extra light nodes.
## Leave tonemapping and other environment settings untouched.
static func apply_highlight_glow(environment: Environment, enabled: bool, compact := false) -> void:
	if environment == null: return
	if not enabled:
		environment.glow_enabled = false
		return
	var method := RenderingServer.get_current_rendering_method()
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.6 if method == "forward_plus" else 0.9
	environment.glow_hdr_scale = 1.0
	environment.glow_intensity = (0.65 if compact else 1.15) if method == "mobile" else (0.18 if compact else 0.30)
	if method != "gl_compatibility":
		environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		environment.glow_normalized = false
		environment.glow_strength = 1.0
		var levels := [0.0, 0.8, 0.0 if compact else 0.3, 0.0, 0.0, 0.0, 0.0]
		for index in levels.size(): environment.set_glow_level(index, levels[index])
	environment.glow_enabled = true


static func supports_hdr_post() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


static func _read_light(light: DirectionalLight3D) -> Dictionary:
	var state := {}
	for property in LIGHT_PROPERTIES: state[property] = light.get(property)
	return state


static func _write_light(light: DirectionalLight3D, state: Dictionary) -> void:
	for property in LIGHT_PROPERTIES: light.set(property, state[property])
