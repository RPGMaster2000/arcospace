extends Node3D
## Ship-local presentation for a host that supplies a shield surface and mounts.
const Housing = preload("res://third_party/fertile_soil_shield/Spacestation_Structure_Fuselage_Straight_Horizontal_Vented.obj")
const SweepShader = preload("res://shaders/shield_operational_sweep.gdshader")
const SWEEP_SECONDS := 0.91
const SWEEP_COVERAGE := Vector3(0.84, 0.70, 0.84)
const ONLINE := Color("#3d9fff")
const OFFLINE := Color("#f14939")

@export var online_color := ONLINE
@export var offline_color := OFFLINE
var online := false
var interval := 8.0
var intensity := 0.56
var reduced_motion := false
var _sweep: MeshInstance3D
var _sweep_ink: ShaderMaterial
var _lamps: StandardMaterial3D
var _age := 0.0
var _remaining := 0.0
var _burst := 0.0
var _activity := 0.0
var _initialized := false
var _enabled := true
var _last_power := -1.0


func bind(surface: MeshInstance3D, mounts: Array[Transform3D], offset: float) -> void:
	_age = offset
	var case_material := StandardMaterial3D.new()
	case_material.albedo_color = Color("#283748")
	case_material.metallic = 0.76
	case_material.roughness = 0.38
	_add_modules(Housing, mounts, case_material)
	_lamps = StandardMaterial3D.new()
	_lamps.emission_enabled = true
	_lamps.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.70, 0.11, 0.20)
	var lamps: Array[Transform3D] = []
	for mount in mounts:
		for offset_z in [-0.20, 0.20]:
			lamps.append(mount.translated_local(Vector3(0.0, 0.94, offset_z)))
		for offset_z in [-0.46, 0.46]:
			lamps.append(mount.translated_local(Vector3(0.0, 0.56, offset_z)))
	_add_modules(lamp_mesh, lamps, _lamps)
	_sweep = MeshInstance3D.new()
	_sweep.name = "OperationalShieldSweep"
	_sweep.mesh = surface.mesh
	_sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sweep_ink = ShaderMaterial.new()
	_sweep_ink.shader = SweepShader
	_sweep.material_override = _sweep_ink
	_sweep.hide()
	# A sibling retains the shield's fitted transform while its main surface is hidden.
	surface.add_sibling(_sweep)
	_sweep.transform = surface.transform.scaled_local(SWEEP_COVERAGE)
	_sweep.set_meta("shield_surface", weakref(surface))


func _add_modules(mesh: Mesh, mounts: Array[Transform3D], material: Material) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = mounts.size()
	for index in mounts.size():
		batch.set_instance_transform(index, mounts[index])
	var modules := MultiMeshInstance3D.new()
	modules.multimesh = batch
	modules.material_override = material
	modules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(modules)


func configure(enabled: bool, motion: bool, cadence: float, gain: float) -> void:
	_enabled = enabled
	reduced_motion = not motion
	interval = maxf(cadence, SWEEP_SECONDS * 2.0)
	intensity = gain
	visible = enabled
	set_process(enabled and not reduced_motion)
	if not enabled or reduced_motion or intensity <= 0.0: cancel_transient()
	_paint()


func set_operational(active: bool) -> void:
	if _initialized and online == active: return
	online = active
	_last_power = -1.0
	if _initialized and _enabled and not reduced_motion:
		_burst = 1.0
		if active and _remaining == 0.0:
			_remaining = SWEEP_SECONDS
			_age = 0.0
	_initialized = true
	if not active:
		_remaining = 0.0
		_sweep.hide()
	_paint()


func set_colors(working: Color, warning: Color) -> void:
	online_color = working
	offline_color = warning
	_last_power = -1.0
	_paint()


func contact(strength: float) -> void:
	if online and _enabled and not reduced_motion:
		_burst = maxf(_burst, clampf(strength, 0.15, 1.0))
		_remaining = 0.0
		_activity = 0.6
		_sweep.hide()


func restoration() -> void:
	if not online or not _enabled or reduced_motion: return
	_burst = 1.0
	_age = interval - 0.18
	_activity = 0.60


func cancel_transient() -> void:
	_remaining = 0.0
	_burst = 0.0
	if is_instance_valid(_sweep): _sweep.hide()


func _process(delta: float) -> void:
	_burst = move_toward(_burst, 0.0, delta * (2.8 if online else 1.8))
	_activity = maxf(0.0, _activity - delta)
	_age += delta
	if online and not reduced_motion and intensity > 0.0 and _activity <= 0.0 and _age >= interval:
		_remaining = SWEEP_SECONDS
		_age = fmod(_age, interval)
	if _remaining > 0.0:
		_remaining = maxf(0.0, _remaining - delta)
		var surface: MeshInstance3D = _sweep.get_meta("shield_surface").get_ref()
		if is_instance_valid(surface):
			_sweep.transform = surface.transform.scaled_local(SWEEP_COVERAGE)
			_sweep.visible = _remaining > 0.0 and not surface.visible
		_sweep_ink.set_shader_parameter("tint", online_color.lightened(0.15))
		_sweep_ink.set_shader_parameter("phase", 1.0 - _remaining / SWEEP_SECONDS)
		_sweep_ink.set_shader_parameter("intensity", intensity)
	_paint()


func _paint() -> void:
	var glow := 0.45 if online else 0.14
	if not reduced_motion:
		var pulse := (0.5 + 0.5 * cos(_age * (1.45 if online else 2.1)))
		glow += pulse * pulse * (0.19 if online else 0.12) + _burst * 0.70
		if online and _remaining > 0.0: glow += sin(PI * _remaining / SWEEP_SECONDS) * 0.16
	glow = snappedf(glow, 0.035)
	if is_equal_approx(glow, _last_power): return
	_last_power = glow
	var tint := online_color if online else offline_color
	_lamps.albedo_color = tint * (glow + 0.16)
	_lamps.emission = tint
	_lamps.emission_energy_multiplier = glow


func _exit_tree() -> void:
	if is_instance_valid(_sweep) and not _sweep.is_queued_for_deletion():
		_sweep.hide()
		_sweep.queue_free()
