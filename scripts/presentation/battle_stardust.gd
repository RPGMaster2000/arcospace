extends MultiMeshInstance3D
## Cosmetic-only world-space particles, using the map's soft stardust material.
## Anchor to the arena once, not the camera. No ticking or new particle emitter.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Graphics = preload("res://scripts/presentation/graphics_quality.gd")
const FULL_COUNT := 192
const MOBILE_COUNT := 112
const POWER_COUNT := 64
const CLEAR_RADIUS := 8.5
const REST_OPACITY := 0.38
const CINEMATIC_OPACITY := 0.58
const CINEMATIC_SIZE := 1.22
const EMPHASIS_SECONDS := 0.24
const NEAR_DEPTH := Vector2(8.5, 17.0)
const FAR_DEPTH := Vector2(23.0, 42.0)
var _quality: Graphics
var _material: ShaderMaterial
var _cinematic := false
var _emphasis_tween: Tween
# Dummy-renderer regressions can inspect the authored positions even without GPU
# MultiMesh transform readback. The renderer consumes this same immutable batch.
var anchors: Array[Vector3] = []


func configure(camera_pose: Transform3D, cosmetic_seed: int, quality: Graphics) -> void:
	_quality = quality
	var rng := RandomNumberGenerator.new()
	rng.seed = cosmetic_seed ^ 0x4D4F5445
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.030
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/stardust.gdshader")
	_material.set_shader_parameter("world_anchored", true)
	_material.set_shader_parameter("opacity", REST_OPACITY)
	mesh.material = _material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = FULL_COUNT
	for i in range(FULL_COUNT):
		var near := i % 2 == 0
		# Alternate depths so both are represented on the reduced budget. The
		# authored view gets most motes; a sparse halo covers alternate views.
		var depth := rng.randf_range(NEAR_DEPTH.x, NEAR_DEPTH.y) if near else rng.randf_range(FAR_DEPTH.x, FAR_DEPTH.y)
		var offset := Vector3(rng.randf_range(-0.75, 0.75) * depth,
			rng.randf_range(-0.41, 0.41) * depth, -depth)
		var at: Vector3 = camera_pose * offset
		if i % 4 >= 2 and i % 8 >= 6:
			var azimuth := rng.randf_range(0.0, TAU)
			var y := rng.randf_range(-0.95, 0.95)
			var horizontal := sqrt(1.0 - y * y)
			at = Vector3(cos(azimuth) * horizontal, y, sin(azimuth) * horizontal) * depth
		# The central combat volume is not full of particles: no local hull or
		# weapon effect shares a mote's anchor. Depth testing still occludes it.
		if at.length_squared() < CLEAR_RADIUS * CLEAR_RADIUS:
			at = at.normalized() * CLEAR_RADIUS if not at.is_zero_approx() else Vector3.UP * CLEAR_RADIUS
		anchors.append(at)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		batch.set_instance_custom_data(i, Color(rng.randf_range(0.65, 0.88) if near else rng.randf_range(0.50, 0.75),
			rng.randf_range(0.55, 1.0), 0.0, 1.0))
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Billboards expand slightly beyond the point bounds calculated on the CPU.
	extra_cull_margin = 0.24
	_quality.changed.connect(_sync_preferences)
	Preferences.events.battle_vfx_changed.connect(_sync_preferences)
	Preferences.events.ui_motion_changed.connect(_sync_preferences)
	_sync_preferences()


func _sync_preferences(_value: Variant = null) -> void:
	visible = Preferences.battle_vfx() and Preferences.ui_motion() > 0
	multimesh.visible_instance_count = POWER_COUNT if _quality.preset == Graphics.Preset.POWER else (
		MOBILE_COUNT if OS.has_feature("android") or _quality.mobile() else FULL_COUNT)
	_apply_emphasis(false)


# Director signals change only this one material. The world anchors and
# instance counts never move or grow, and there's no per-frame camera polling.
func set_cinematic(active: bool) -> void:
	if _cinematic == active: return
	_cinematic = active
	_apply_emphasis(visible and is_inside_tree())


func _apply_emphasis(animated: bool) -> void:
	if _material == null: return
	if _emphasis_tween and _emphasis_tween.is_valid(): _emphasis_tween.kill()
	_emphasis_tween = null
	var boosted := visible and _cinematic
	var opacity := CINEMATIC_OPACITY if boosted else REST_OPACITY
	var size := CINEMATIC_SIZE if boosted else 1.0
	if not animated:
		_material.set_shader_parameter("opacity", opacity)
		_material.set_shader_parameter("world_size_gain", size)
		return
	_emphasis_tween = create_tween().set_parallel(true)
	_emphasis_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_emphasis_tween.tween_property(_material, "shader_parameter/opacity", opacity, EMPHASIS_SECONDS)
	_emphasis_tween.tween_property(_material, "shader_parameter/world_size_gain", size, EMPHASIS_SECONDS)
