extends MultiMeshInstance3D
## Cosmetic-only world-space particles, using the map's soft stardust material.
## Anchor to the arena once, not the camera. No ticking or new particle emitter.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Graphics = preload("res://scripts/presentation/graphics_quality.gd")
const FULL_COUNT := 96
const MOBILE_COUNT := 56
const POWER_COUNT := 32
const CLEAR_RADIUS := 8.5
var _quality: Graphics
# Dummy-renderer regressions can inspect the authored positions even without GPU
# MultiMesh transform readback. The renderer consumes this same immutable batch.
var anchors: Array[Vector3] = []


func configure(camera_pose: Transform3D, cosmetic_seed: int, quality: Graphics) -> void:
	_quality = quality
	var rng := RandomNumberGenerator.new()
	rng.seed = cosmetic_seed ^ 0x4D4F5445
	var mesh := QuadMesh.new()
	mesh.size = Vector2.ONE * 0.045
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/stardust.gdshader")
	material.set_shader_parameter("world_anchored", true)
	material.set_shader_parameter("opacity", 0.28)
	mesh.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = FULL_COUNT
	for i in range(FULL_COUNT):
		var near := i % 2 == 0
		# Alternate depths so both are represented on the reduced budget. The
		# authored view gets most motes; a sparse halo covers alternate views.
		var depth := rng.randf_range(11.0, 22.0) if near else rng.randf_range(24.0, 42.0)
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
		batch.set_instance_custom_data(i, Color(rng.randf_range(0.4, 0.6) if near else rng.randf_range(0.625, 0.9),
			rng.randf_range(0.55, 1.0), 0.0, 1.0))
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Billboards expand slightly beyond the point bounds calculated on the CPU.
	extra_cull_margin = 0.15
	_quality.changed.connect(_sync_preferences)
	Preferences.events.battle_vfx_changed.connect(_sync_preferences)
	Preferences.events.ui_motion_changed.connect(_sync_preferences)
	_sync_preferences()


func _sync_preferences(_value: Variant = null) -> void:
	visible = Preferences.battle_vfx() and Preferences.ui_motion() > 0
	multimesh.visible_instance_count = POWER_COUNT if _quality.preset == Graphics.Preset.POWER else (
		MOBILE_COUNT if OS.has_feature("android") or _quality.mobile() else FULL_COUNT)
