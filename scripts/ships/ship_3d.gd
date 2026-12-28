extends Node3D

const MechanicalDetail = preload("res://scripts/presentation/mechanical_detail.gd")
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const ReactiveShield = preload("res://scripts/effects/reactive_shield.gd")
const ShieldIdentity = preload("res://scripts/effects/shield_identity.gd")
const SurfaceBinding = preload("res://scripts/presentation/surfaces/surface_binding.gd")
const WeaponPresentation = preload("res://scripts/effects/weapon_presentation.gd")
const Reaction = preload("res://scripts/effects/ship_reaction.gd")
@export_file("*.tres") var surface_set_path: String
## Opt in for assemblies whose armour and hardpoints extend beyond Body/Hull.
@export var authored_hull_contacts := false

# DOES NOT: Decide damage or repair amounts; Board supplies the resulting strengths.
# RESPONSIBILITY: Animate the prototype mesh; never change combat state.

# BattleEffects owns impact tweens; Board3D owns terminal destruction playback.
signal hull_impact_started
@onready var body: Node3D = $Body
@onready var shield: MeshInstance3D = $Shield
@export var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
var propulsion: Propulsion
var engine_materials: Array[StandardMaterial3D]:
	get: return propulsion.materials
var engine_colors: Array[Color]:
	get: return propulsion.colors
var _hull_meshes: Array[MeshInstance3D] = []
var _mechanical_details: Array[MechanicalDetail] = []
var _contact_faces: Dictionary[Mesh, PackedVector3Array] = {}
var _rest_body_basis: Basis
var _rest_shield_basis: Basis
var _body_to_shield: Vector3
var _motion_mass := 1.0
var _reaction_shift := Vector3.ZERO
var _reaction_rotation := Basis.IDENTITY
var _reaction_origin := Vector3.ZERO
var _reaction_id := 0
var _reaction_light: OmniLight3D
var _idle_attitude := Basis.IDENTITY
const DESTRUCTION_BURST_SECONDS: float = 1.72
const DESTRUCTION_BURSTS: int = 9
var engine_boost: bool = false
var engine_multiplier: float = 1.0
var hull_material: BaseMaterial3D
var _hull_panels: Array[MeshInstance3D] = []
var _painted_materials: Array[BaseMaterial3D] = []
var _surface_binding: SurfaceBinding
var _pre_edit_hull: BaseMaterial3D
var shield_material: ShaderMaterial
var repair_material: ShaderMaterial
var base_color: Color
var damage_material: ShaderMaterial
var hull_strength: int = 30
var rest_position: Vector3
# The deployment director temporarily owns the root pose; propulsion and body idle remain live.
var engagement_pose_owned := false
var hover_time: float = 0.0
var shield_strength: int = 10
var shatter_effect: Node3D
var shield_effect_revision: int = 0
var shield_rest_tint: Color = Color(0.2, 0.65, 1.0)
var shield_contacts: ReactiveShield
var shield_identity: ShieldIdentity
var _shield_restoring := false
var _idle_gain_pulse := false
var _destroyed := false
var _shield_enabled := true
var _idle_field := false
var _idle_fit := Vector3.ZERO
var _field_pulse: Tween
var persistent_shield_preview := false:
	set(value):
		persistent_shield_preview = value
		if is_instance_valid(shield): refresh_shield_visibility()


func _process(delta: float) -> void:
	hover_time += delta
	var target: float = visual_settings.engine_ftl_multiplier if engine_boost else 1.0
	engine_multiplier = move_toward(
		engine_multiplier,
		target,
		(
			delta
			* (visual_settings.engine_ftl_multiplier - 1.0)
			/ maxf(0.03, visual_settings.engine_ftl_transition_duration)
		)
	)
	propulsion.update_presentation(delta, engine_multiplier, engine_boost, hull_strength in [1, 2, 3, 4])
	var reduced := Propulsion.Preferences.ui_motion() == 0
	var phase := 1.7 if name == "EnemyShip" else 0.0
	var t := hover_time / _motion_mass + phase
	var drift := (sin(t * 0.91) * 0.029 + sin(t * 0.37) * 0.024) / sqrt(_motion_mass)
	if not reduced and hull_strength > 0 and hull_strength < 5:
		drift += sin(t * 51.0) * (0.008 / _motion_mass)
	if not engagement_pose_owned:
		position = rest_position if reduced else rest_position + Vector3.UP * drift
	# The departure director drives Body and Shield together during its boost.
	if engine_boost: return
	var pitch := (sin(t * 0.83) * 0.011 + sin(t * 0.46) * 0.004) / _motion_mass
	_idle_attitude = Basis(Vector3.BACK, 0.0 if reduced else pitch)
	_align_combat_parts()


func _align_combat_parts() -> void:
	var attitude := _idle_attitude * _reaction_rotation
	body.basis = attitude * _rest_body_basis
	shield.basis = attitude * _rest_shield_basis
	shield.position = body.position + attitude * _body_to_shield


func set_propulsion(state: Propulsion.Mode, power := -1.0, sound := 0.0, immediate := false) -> void:
	if _destroyed: return
	propulsion.command(state, power, sound, immediate)
	if immediate: propulsion.update_presentation(0.0, engine_multiplier, engine_boost)


func hull_meshes() -> Array[MeshInstance3D]:
	return _hull_meshes.duplicate()


func authored_hull_contact(origin: Vector3, aim: Vector3) -> Vector3:
	if not authored_hull_contacts: return Vector3.INF
	var nearest := Vector3.INF
	var nearest_distance := INF
	for part in _hull_meshes:
		if part.mesh == null or not part.visible: continue
		var inverse := part.global_transform.affine_inverse()
		var start := inverse * origin
		var end := inverse * aim
		if part.get_aabb().intersects_segment(start, end) == null: continue
		if not _contact_faces.has(part.mesh): _contact_faces[part.mesh] = part.mesh.get_faces()
		var faces := _contact_faces[part.mesh]
		for i in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(start, end, faces[i], faces[i + 1], faces[i + 2])
			if hit is not Vector3: continue
			var point := part.to_global(hit)
			var distance := origin.distance_squared_to(point)
			if distance < nearest_distance:
				nearest = point
				nearest_distance = distance
	return nearest


func set_compact_details(compact: bool) -> void:
	for detail in _mechanical_details:
		detail.set_compact(compact)


func configure_shield_identity(enabled: bool, motion: bool, cadence: float, intensity: float, stagger := 0.0) -> void:
	if enabled and not _destroyed and not is_instance_valid(shield_identity):
		var mounts: Array[Transform3D] = []
		for marker in body.find_children("ShieldEmitter*", "Marker3D", true, false):
			mounts.append(body.global_transform.affine_inverse() * marker.global_transform)
		if mounts.is_empty():
			var hull := $Body/Hull as MeshInstance3D
			var bounds := hull.get_aabb()
			var shell := body.global_transform.affine_inverse() * hull.global_transform
			var width := clampf(measure_hull().size.x * 0.10, 0.15, 0.37)
			for side in [-1.0, 1.0]:
				for lateral in [0.26, 0.15, 0.05]:
					var probe := bounds.get_center() + Vector3(-0.14, 0.75, side * lateral) * bounds.size
					var location := _shield_mount_surface(shell * probe)
					if location.is_finite():
						var module := Basis.from_scale(Vector3(width, width * 0.36, width * 0.85))
						mounts.append(Transform3D(module, location - Vector3.UP * width * 0.09))
						break
		shield_identity = ShieldIdentity.new()
		shield_identity.name = "ShieldIdentity"
		body.add_child(shield_identity)
		shield_identity.bind(shield, mounts, stagger)
		shield_identity.set_operational(_shield_enabled and shield_strength > 0)
	if is_instance_valid(shield_identity):
		shield_identity.configure(enabled and not _destroyed, motion, cadence, intensity)


func _shield_mount_surface(probe: Vector3) -> Vector3:
	var best := Vector3.INF
	var top := -INF
	for part in _hull_meshes:
		if part.mesh == null: continue
		var from_body := part.global_transform.affine_inverse() * body.global_transform
		var to_body := from_body.affine_inverse()
		var origin := from_body * (probe + Vector3.UP * 4.0)
		var direction := (from_body.basis * Vector3.DOWN).normalized()
		var points := part.mesh.get_faces()
		for i in range(0, points.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction, points[i], points[i + 1], points[i + 2])
			if hit is Vector3:
				var local: Vector3 = to_body * hit
				if local.y > top:
					top = local.y
					best = local
	return best


func set_hull_strength(value: int) -> void:
	hull_strength = value
	# TUNE: Markings start below 15 hull, intensify below 5; 0.45 controls the mild coverage.
	damage_material.set_shader_parameter(
		"damage", 0.0 if value >= 15 else (1.0 if value < 5 else 0.45)
	)


# Duplicate per-instance materials so a hit/repair shader cannot change another ship's appearance.
func _ready() -> void:
	rest_position = position
	_rest_body_basis = body.basis
	_rest_shield_basis = shield.basis
	_body_to_shield = shield.position - body.position
	for part in body.find_children("*", "MeshInstance3D", true, false):
		if part is MechanicalDetail: _mechanical_details.append(part)
		else: _hull_meshes.append(part)
	_motion_mass = clampf(measure_hull().size.x / 3.2, 0.75, 2.4)
	hull_material = $Body/Hull.material_override.duplicate()
	base_color = hull_material.albedo_color
	for part in body.get_children():
		if part is MeshInstance3D and not part is MechanicalDetail and part.name != "Engine":
			part.material_override = hull_material
			_hull_panels.append(part)
	_painted_materials.append(hull_material)
	repair_material = ShaderMaterial.new()
	repair_material.shader = preload("res://shaders/repair_3d.gdshader")
	repair_material.set_shader_parameter("progress", -1.0)
	damage_material = ShaderMaterial.new()
	damage_material.shader = preload("res://shaders/hull_damage_3d.gdshader")
	hull_material.next_pass = damage_material
	damage_material.next_pass = repair_material
	var detail_materials := {}
	for detail in _mechanical_details:
		var authored := detail.material_override as BaseMaterial3D
		if authored == null: continue
		if not detail_materials.has(authored):
			var local := authored.duplicate() as BaseMaterial3D
			local.next_pass = damage_material
			detail_materials[authored] = local
		detail.material_override = detail_materials[authored]
	set_compact_details(OS.has_feature("android"))
	shield_material = shield.material_override.duplicate()
	shield.material_override = shield_material
	var authored_tint = shield_material.get_shader_parameter("tint")
	if authored_tint is Color:
		shield_rest_tint = authored_tint
	shield_material.set_shader_parameter("formation", 1.0)
	shield_material.set_shader_parameter("hit", 0.0)
	shield.hide()
	shield_contacts = ReactiveShield.new()
	shield_contacts.name = "ReactiveShield"
	shield_contacts.surface = shield
	add_child(shield_contacts)
	propulsion = Propulsion.new()
	propulsion.name = "Propulsion"
	body.add_child(propulsion)
	propulsion.bind(body, visual_settings, _hull_meshes)
	preload("res://scripts/presentation/permanent_rim.gd").apply_tree(body)


func animate_hit(tween: Tween, hull_hit: bool, seconds: float) -> void:
	if hull_hit:
		hull_impact_started.emit()
	var origin: Vector3 = body.position
	tween.tween_method(
		func(p: float):
			var elapsed: float = p * seconds
			var shake: float = minf(1.0, elapsed / visual_settings.hull_shake_duration)
			body.position = (
				origin
				+ body.basis.y.normalized() * (
						sin(shake * TAU * 3) * visual_settings.hull_shake_strength * (1.0 - shake)
						if hull_hit
						else 0.0
				)
			)
			if hull_hit:
				_paint_hull(base_color.lerp(
					visual_settings.hull_flash_color,
					(
						sin(minf(1.0, elapsed / visual_settings.hull_flash_duration) * PI)
						* visual_settings.hull_flash_opacity
					)
				)),
		0.0,
		1.0,
		seconds
	)
	tween.tween_callback(
		func():
			body.position = origin
			_paint_hull(base_color)
	)


func animate_combat_impulse(tween: Tween, incoming: Vector3, point: Vector3,
		amplitude: Vector3, ink: Color, illuminate: bool, firing: bool) -> void:
	_reaction_id += 1
	var revision := _reaction_id
	if _reaction_shift.is_zero_approx(): _reaction_origin = body.position
	var carried := _reaction_shift
	var carried_rotation := _reaction_rotation.get_rotation_quaternion()
	var direction := (global_basis.inverse() * incoming).normalized()
	var local_point := to_local(point)
	var arm := (local_point - body.position).normalized()
	var torque := arm.cross(direction)
	if torque.length_squared() < 0.03: torque = Vector3.UP.cross(direction) * 0.38
	var axis := torque.normalized() if not torque.is_zero_approx() else Vector3.UP
	if illuminate:
		if not is_instance_valid(_reaction_light):
			_reaction_light = OmniLight3D.new()
			_reaction_light.name = "CombatContactLight"
			_reaction_light.shadow_enabled = false
			_reaction_light.omni_attenuation = 2.2
			_reaction_light.light_cull_mask = $Body/Hull.layers
			body.add_child(_reaction_light)
		_reaction_light.position = body.to_local(point - incoming.normalized() * 0.10)
		_reaction_light.light_color = ink
		_reaction_light.omni_range = clampf(0.78 * sqrt(_motion_mass), 0.6, 1.25)
	elif is_instance_valid(_reaction_light):
		_reaction_light.hide()
	tween.tween_method(func(p: float):
		if revision != _reaction_id: return
		var impulse := Reaction.envelope(p, 0.13 if firing else 0.17)
		var previous := 1.0 - smoothstep(0.0, 0.38, p)
		_reaction_shift = carried * previous + direction * amplitude.x * impulse
		_reaction_rotation = Basis(Quaternion.IDENTITY.slerp(carried_rotation, previous)) \
			* Basis(axis, impulse * amplitude.y * minf(torque.length(), 1.0))
		body.position = _reaction_origin + _reaction_shift
		if not engine_boost: _align_combat_parts()
		if illuminate:
			_reaction_light.light_energy = (0.32 if firing else 0.53) * (1.0 - smoothstep(0.0, 0.46, p))
			_reaction_light.visible = _reaction_light.light_energy > 0.01,
		0.0, 1.0, amplitude.z)
	tween.tween_callback(func():
		if revision == _reaction_id: clear_combat_impulse())


func clear_combat_impulse() -> void:
	_reaction_id += 1
	if not _reaction_shift.is_zero_approx(): body.position = _reaction_origin
	_reaction_shift = Vector3.ZERO
	_reaction_rotation = Basis.IDENTITY
	if is_node_ready() and not engine_boost: _align_combat_parts()
	if is_instance_valid(_reaction_light): _reaction_light.hide()


func combat_motion_mass() -> float:
	return _motion_mass


func begin_shield_shatter(settings: Resource, directional := false) -> Callable:
	shield_effect_revision += 1
	_shield_restoring = false
	_idle_gain_pulse = false
	_clear_field_pulse()
	shield_material.set_shader_parameter("idle_field", false)
	shield_material.set_shader_parameter("keep_shell", false)
	shield_material.set_shader_parameter("formation", 1.0)
	shield_material.set_shader_parameter("reactive_formation", false)
	if is_instance_valid(shatter_effect):
		shatter_effect.cancel()
	shatter_effect = preload("res://scenes/effects/shield_shatter_effect.tscn").instantiate()
	add_child(shatter_effect)
	shatter_effect.configure(shield, settings, shield_rest_tint, directional)
	# The logical strength is zero; keep the collapsing bubble bright until its visual release.
	shield_material.set_shader_parameter("strength", 1.0)
	shield_material.set_shader_parameter("shell_emphasis", 0.0)
	return shatter_effect.seek


func set_shield_strength(value: int) -> void:
	if value == shield_strength: return
	shield_strength = value
	if is_instance_valid(shield_identity): shield_identity.set_operational(_shield_enabled and value > 0)
	var collapsing: bool = is_instance_valid(shatter_effect) and shatter_effect.active
	refresh_shield_visibility()
	# TUNE: 10.0 = shield strength required for full bubble opacity.
	shield_material.set_shader_parameter(
		"strength", 1.0 if collapsing else clampf(value / 10.0, 0.0, 1.0)
	)
	# Accrued Shields above ten add a restrained rim emphasis. The shatter
	# and impact layers retain their established brightness.
	shield_material.set_shader_parameter("shell_emphasis", 0.0 if collapsing else
		clampf((value - 10.0) / 90.0, 0.0, 1.0) * 0.16)


func set_shield_enabled(enabled: bool) -> void:
	if _shield_enabled == enabled: return
	_shield_enabled = enabled
	if is_instance_valid(shield_identity): shield_identity.set_operational(enabled and shield_strength > 0)
	if not enabled: clear_shield_effects()
	else: refresh_shield_visibility()


func refresh_shield_visibility() -> void:
	var collapsing: bool = is_instance_valid(shatter_effect) and shatter_effect.active
	var resting := (_idle_field and _shield_enabled and (shield_strength > 0 or _idle_gain_pulse) and not _destroyed
		and not collapsing and (not _shield_restoring or _idle_gain_pulse) and not persistent_shield_preview)
	shield_material.set_shader_parameter("idle_field", resting)
	shield.visible = _shield_enabled and not _destroyed and (shatter_effect.intact_visible if collapsing
		else _shield_restoring or resting or (persistent_shield_preview and shield_strength > 0))


func configure_idle_shield_field(enabled: bool) -> void:
	if _idle_field == enabled: return
	_idle_field = enabled
	if enabled and _idle_fit.is_zero_approx():
		var points := PackedVector3Array()
		var low := Vector3.INF
		var high := -Vector3.INF
		for part in _hull_meshes:
			if part.mesh == null: continue
			var local := shield.global_transform.affine_inverse() * part.global_transform
			for point in part.mesh.get_faces():
				var vertex := local * point
				points.append(vertex)
				low = low.min(vertex)
				high = high.max(vertex)
		# Tighten only the painted surface. The original ellipsoid owns contact and recoil clearance.
		var center := (low + high) * 0.5 if not points.is_empty() else Vector3.ZERO
		var axis := (high - low) * 0.5 + Vector3(0.040, 0.065, 0.045) if not points.is_empty() else Vector3.ONE
		var radius := 1.02
		for point in points: radius = maxf(radius, ((point - center) / axis).length() + 0.034)
		_idle_fit = (axis * radius).clamp(Vector3(0.55, 0.42, 0.52), Vector3.ONE)
		shield_material.set_shader_parameter("idle_scale", _idle_fit)
		shield_material.set_shader_parameter("idle_center", center)
	elif not enabled:
		_clear_field_pulse()
	refresh_shield_visibility()


func _clear_field_pulse() -> void:
	if _field_pulse != null and _field_pulse.is_valid(): _field_pulse.kill()
	_field_pulse = null
	shield_material.set_shader_parameter("idle_flare", 0.0)


func shield_contact_from(origin: Vector3, aim: Vector3) -> Vector3:
	return ReactiveShield.intercept(shield, origin, aim)


func flash_shield(tween: Tween, contact: Vector3, incoming: Vector3, magnitude := 1,
		seconds := -1.0, tint := Color.TRANSPARENT, gain := 1.0, reduced := false) -> void:
	if _destroyed or not _shield_enabled: return
	var intensity := lerpf(0.95, 2.35, smoothstep(2.0, 18.0, float(magnitude))) * gain
	var duration: float = visual_settings.shield_flash_duration if seconds < 0.0 else seconds
	if is_instance_valid(shield_identity): shield_identity.contact(intensity * 0.42)
	shield_contacts.flash(tween, contact, incoming, shield_rest_tint if tint.a == 0.0 else tint,
		intensity, duration, reduced or OS.has_feature("android"))
	if _idle_field and shield_strength > 0 and not _shield_restoring and not reduced:
		_clear_field_pulse()
		_field_pulse = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_field_pulse.tween_method(func(level: float):
			shield_material.set_shader_parameter("idle_flare", level),
			clampf(intensity * 0.55, 0.35, 1.0), 0.0, duration)


func animate_shield(tween: Tween, seconds: float, increase: bool = false) -> void:
	if _destroyed or not _shield_enabled: return
	if not increase:
		var origin := shield.to_global(Vector3.RIGHT * 4.0)
		flash_shield(tween, shield_contact_from(origin, shield.global_position), -shield.global_basis.x,
			1, minf(seconds, visual_settings.shield_flash_duration))
		return
	if is_instance_valid(shatter_effect) and shatter_effect.active: shatter_effect.cancel()
	if is_instance_valid(shield_identity): shield_identity.restoration()
	if _idle_field and not persistent_shield_preview:
		# Both first restoration and reinforcement use the fitted envelope.
		shield_effect_revision += 1
		var pulse_revision := shield_effect_revision
		_end_shield_restoration()
		_clear_field_pulse()
		_shield_restoring = true
		_idle_gain_pulse = true
		refresh_shield_visibility()
		shield_material.set_shader_parameter("idle_flare", 0.52)
		tween.tween_method(func(level: float):
			if pulse_revision == shield_effect_revision:
				shield_material.set_shader_parameter("idle_flare", level),
			0.52, 0.0, seconds)
		tween.tween_callback(func():
			if pulse_revision == shield_effect_revision: _end_shield_restoration())
		return
	shield_effect_revision += 1
	var revision := shield_effect_revision
	_shield_restoring = true
	refresh_shield_visibility()
	shield_material.set_shader_parameter("tint", shield_rest_tint)
	shield_material.set_shader_parameter("keep_shell", false)
	shield_material.set_shader_parameter("reactive_formation", true)
	shield_material.set_shader_parameter("formation", 0.01)
	tween.tween_method(func(p: float):
		if revision == shield_effect_revision:
			shield_material.set_shader_parameter("formation", p), 0.01, 1.0, seconds)
	tween.tween_callback(func():
		if revision == shield_effect_revision: _end_shield_restoration())


func _end_shield_restoration() -> void:
	_shield_restoring = false
	_idle_gain_pulse = false
	shield_material.set_shader_parameter("idle_flare", 0.0)
	shield_material.set_shader_parameter("formation", 1.0)
	shield_material.set_shader_parameter("reactive_formation", false)
	refresh_shield_visibility()


func clear_shield_effects() -> void:
	shield_effect_revision += 1
	_clear_field_pulse()
	shield_contacts.clear()
	if is_instance_valid(shield_identity): shield_identity.cancel_transient()
	if is_instance_valid(shatter_effect) and shatter_effect.active: shatter_effect.cancel()
	_end_shield_restoration()


func animate_repair(tween: Tween, seconds: float) -> void:
	repair_material.set_shader_parameter("center_y", global_position.y)
	tween.tween_method(
		func(p: float): repair_material.set_shader_parameter("progress", p), 0.0, 1.0, seconds
	)
	tween.tween_callback(func(): repair_material.set_shader_parameter("progress", -1.0))


func animate_explosions(tween: Tween, seconds: float) -> void:
	# Small temporary flashes on actual hull surfaces; no physics or gameplay changes.
	var flashes: Array[MeshInstance3D] = []
	var hull_mesh: MeshInstance3D = $Body/Hull
	var faces: PackedVector3Array = hull_mesh.mesh.get_faces()
	var visible_faces: Array[int] = []
	var camera: Camera3D = get_viewport().get_camera_3d()
	for face_index in range(0, faces.size(), 3):
		var a: Vector3 = hull_mesh.to_global(faces[face_index])
		var b: Vector3 = hull_mesh.to_global(faces[face_index + 1])
		var c: Vector3 = hull_mesh.to_global(faces[face_index + 2])
		# Godot triangles use clockwise front-face winding.
		if camera == null or (c - a).cross(b - a).dot(camera.global_position - a) > 0.0:
			visible_faces.append(face_index)
	if visible_faces.is_empty():
		visible_faces.append(0)
	for i in range(5):
		var face: int = visible_faces.pick_random()
		var a: Vector3 = faces[face]
		var b: Vector3 = faces[face + 1]
		var c: Vector3 = faces[face + 2]
		var u: float = sqrt(randf())
		var v: float = randf()
		var flash := MeshInstance3D.new()
		flash.mesh = SphereMesh.new()
		flash.mesh.radius = 0.12
		flash.mesh.height = 0.24
		flash.mesh.radial_segments = 8
		flash.mesh.rings = 4
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(1, 0.5, 0.08)
		flash.material_override = material
		hull_mesh.add_child(flash)
		flash.position = (
			a * (1.0 - u) + b * u * (1.0 - v) + c * u * v + (c - a).cross(b - a).normalized() * 0.06
		)
		flash.scale = Vector3.ONE * 0.001
		flashes.append(flash)
	tween.tween_method(
		func(p: float):
			for i in range(flashes.size()):
				var age: float = clampf((p - i * 0.1) / 0.6, 0.0, 1.0)
				flashes[i].scale = Vector3.ONE * maxf(0.001, sin(age * PI) * 1.8)
				flashes[i].material_override.albedo_color = Color(
					1, 0.55 * (1.0 - age), 0.05, 1.0 - age
				),
		0.0,
		1.0,
		seconds
	)
	tween.tween_callback(
		func():
			for flash in flashes:
				flash.queue_free()
	)


func set_hull_color(color: Color) -> void:
	base_color = color
	_paint_hull(color)


func _paint_hull(color: Color) -> void:
	for material in _painted_materials: material.albedo_color = color


func authored_surface_set() -> SurfaceBinding.SurfaceSet:
	return load(surface_set_path) as SurfaceBinding.SurfaceSet if not surface_set_path.is_empty() else null


func apply_surface_set(profile: SurfaceBinding.SurfaceSet) -> void:
	if _pre_edit_hull != null:
		$Body/Hull.material_override = _pre_edit_hull
		_pre_edit_hull = null
	if _surface_binding == null:
		if profile != null: _surface_binding = SurfaceBinding.new(body)
	if _surface_binding != null:
		_surface_binding.apply(profile)
		propulsion.rebind_materials()
	_record_hull_materials()
	_paint_hull(base_color)


func _record_hull_materials() -> void:
	hull_material = $Body/Hull.material_override
	_painted_materials.clear()
	for part in _hull_panels:
		var material := part.material_override as BaseMaterial3D
		if material != null and not _painted_materials.has(material): _painted_materials.append(material)


func edit_hull_surface(property: StringName, value: Variant) -> void:
	var needs_channels := hull_material is ORMMaterial3D and property in [&"roughness", &"metallic"]
	if _pre_edit_hull == null or needs_channels:
		if _pre_edit_hull == null: _pre_edit_hull = hull_material
		$Body/Hull.material_override = (SurfaceBinding.with_channel_controls(hull_material)
			if needs_channels else hull_material.duplicate())
		_record_hull_materials()
	hull_material.set(property, value)


func measure_hull() -> AABB:
	var bounds := AABB()
	var first := true
	for part in _hull_meshes:
		if part.mesh == null:
			continue
		var part_bounds: AABB = (global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		bounds = part_bounds if first else bounds.merge(part_bounds)
		first = false
	return bounds


func add_visibility_light(hull_layer: int) -> OmniLight3D:
	var bounds := measure_hull()
	var light := OmniLight3D.new()
	light.name = "HullVisibilityLight"
	light.light_color = Color(.73, .84, 1.0)
	light.light_energy = 1.65
	light.light_specular = .55
	light.light_cull_mask = hull_layer
	light.shadow_enabled = false
	light.omni_attenuation = 1.35
	var hull_scale := global_basis.get_scale().abs()
	light.omni_range = clampf((bounds.size * hull_scale).length() * .85, 2.0, 5.5)
	for part in _hull_meshes + _mechanical_details:
		part.layers |= hull_layer
	body.add_child(light)
	# Offset toward the nose and camera-facing flank so the hull keeps a dark side.
	var flank := signf(global_basis.z.dot(Vector3.BACK))
	var offset := Vector3(bounds.size.x * .32, bounds.size.y * .8 + .24, flank * (bounds.size.z * .55 + .18))
	light.position = body.to_local(to_global(bounds.get_center() + offset))
	return light


# Experimental, shadowless hull-local spotlights. Bounds-derived positions
# are deliberately approximate until individual ships receive authored fixtures.
func add_hull_accent_lights(hull_layer: int) -> Array[SpotLight3D]:
	var bounds := measure_hull()
	var center := bounds.get_center()
	var lights: Array[SpotLight3D] = []
	for flank: float in [-1.0, 1.0]:
		var source := center + Vector3(-bounds.size.x * 0.26,
			bounds.size.y * 0.5 + bounds.size.x * 0.12, flank * bounds.size.z * 0.55)
		var target := center + Vector3(bounds.size.x * 0.14,
			bounds.size.y * 0.30, flank * bounds.size.z * 0.19)
		var light := SpotLight3D.new()
		light.name = "HullAccentPort" if flank < 0.0 else "HullAccentStarboard"
		light.light_color = Color(0.76, 0.88, 1.0)
		light.light_energy = 1.6
		light.light_specular = 0.8
		light.light_cull_mask = hull_layer
		light.shadow_enabled = false
		light.spot_range = maxf(0.5, to_global(source).distance_to(to_global(target)) * 1.55)
		light.spot_angle = 24.0
		light.spot_attenuation = 1.3
		light.spot_angle_attenuation = 2.0
		body.add_child(light)
		light.position = body.to_local(to_global(source))
		light.look_at(to_global(target), Vector3.UP)
		lights.append(light)
	return lights


# Terminal presentation only: deterministic visual fragments, no physics or combat mutations.
func animate_destruction(sequence: Tween, audible := true, legacy := false, stage10 := false) -> void:
	_destroyed = true
	if is_instance_valid(shield_identity): shield_identity.configure(false, false, 8.0, 0.0)
	clear_shield_effects()
	propulsion.stop_audio()
	propulsion.command(Propulsion.Mode.OFFLINE, 0.0, 0.0, true)
	propulsion.update_presentation(0.0, engine_multiplier, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 419
	var world := get_parent()
	var fragments: Array[MeshInstance3D] = []
	var directions: Array[Vector3] = []
	var bounds := measure_hull()
	var wreck_scale := clampf(bounds.size.length() / 4.0, 0.65, 2.2)
	var compact := OS.has_feature("android") or preload("res://scripts/ui/menu_preferences.gd").ui_motion() == 0
	var breakup_parts := _hull_meshes.duplicate()
	for detail in _mechanical_details:
		if detail.include_in_breakup and detail.is_visible_in_tree() and detail.mesh != null: breakup_parts.append(detail)
	for node in breakup_parts:
		var fragment := MeshInstance3D.new()
		fragment.mesh = node.mesh
		fragment.material_override = node.material_override
		fragment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(fragment)
		fragment.global_transform = node.global_transform
		fragment.hide()
		fragments.append(fragment)
		var kick := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1))
		var part_center: Vector3 = node.to_global(node.get_aabb().get_center()) if authored_hull_contacts else node.global_position
		var outward := (to_local(part_center) - bounds.get_center()) / maxf(wreck_scale, 0.1)
		directions.append(kick.normalized() if legacy else (global_basis * outward + kick * 0.36).normalized())
	for i in range(DESTRUCTION_BURSTS):
		var flash := MeshInstance3D.new()
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		sphere.radial_segments = 8
		sphere.rings = 4
		flash.mesh = sphere
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.72, 0.35)
		flash.material_override = material
		var plasma: ShaderMaterial
		var radiant: ShaderMaterial
		if not legacy and not stage10 and i in [0, 4, 8]:
			flash.mesh = WeaponPresentation.Optics.QUAD
			radiant = WeaponPresentation.Optics.layer(WeaponPresentation.Optics.RADIANT,
				Color("ff9646"), Color("fff5cb"))
			radiant.set_shader_parameter("power", 2.1 if i == 8 else 1.52)
			radiant.set_shader_parameter("shot_seed", float(i) * 0.23)
			flash.material_override = radiant
		elif not legacy and not compact:
			flash.mesh = WeaponPresentation.quad
			plasma = ShaderMaterial.new()
			plasma.shader = WeaponPresentation.ORB
			plasma.set_shader_parameter("noise_tex", WeaponPresentation.NOISE)
			plasma.set_shader_parameter("swirl", 0.84)
			plasma.set_shader_parameter("gain", 2.55 if i == 0 else 1.65)
			plasma.set_shader_parameter("shot_seed", float(i) * 0.23)
			flash.material_override = plasma
		add_child(flash)
		var scatter := Vector3(rng.randf_range(-0.38, 0.38), rng.randf_range(-0.32, 0.32), rng.randf_range(-0.38, 0.38))
		flash.position = bounds.get_center() + bounds.size * scatter
		flash.hide()
		sequence.tween_callback(func():
			flash.show()
			if audible: preload("res://scripts/audio/sfx.gd").play(&"destruction_burst", self))
		var span := DESTRUCTION_BURST_SECONDS / DESTRUCTION_BURSTS
		var radius := 3.0 if legacy else wreck_scale * lerpf(1.55, 2.65, float(i) / (DESTRUCTION_BURSTS - 1))
		sequence.tween_property(flash, "scale", Vector3.ONE * radius, span).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		if radiant != null:
			sequence.parallel().tween_method(func(t: float): radiant.set_shader_parameter("age", t), 0.0, 1.0, span)
		elif plasma != null:
			sequence.parallel().tween_method(func(alpha: float): plasma.set_shader_parameter("fade", alpha), 1.0, 0.0, span)
		sequence.tween_callback(flash.queue_free)
	sequence.tween_callback(func():
		for light in $Body.find_children("*", "Light3D", true, false):
			light.hide()
		$Body.hide()
		$Shield.hide()
		if audible: preload("res://scripts/audio/sfx.gd").play(&"ship_destroyed", self)
		for fragment in fragments:
			fragment.show())
	for i in range(fragments.size()):
		var fragment := fragments[i]
		sequence.parallel().tween_property(fragment, "position", fragment.position + directions[i] * (5.0 if legacy else 4.0 * wreck_scale), 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		sequence.parallel().tween_property(fragment, "rotation", fragment.rotation + directions[i] * 5.0, 0.85)
		sequence.parallel().tween_property(fragment, "scale", Vector3.ONE * 0.01, 0.85)
	sequence.chain().tween_callback(func():
		for fragment in fragments:
			fragment.queue_free())
