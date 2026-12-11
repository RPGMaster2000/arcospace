extends Node3D

const SurfaceBinding = preload("res://scripts/presentation/surfaces/surface_binding.gd")
@export_file("*.tres") var surface_set_path: String

# DOES NOT: Decide damage or repair amounts; Board supplies the resulting strengths.
# RESPONSIBILITY: Animate the prototype mesh; never change combat state.

# BattleEffects owns impact tweens; Board3D owns terminal destruction playback.
signal hull_impact_started
@onready var body: Node3D = $Body
@onready var shield: MeshInstance3D = $Shield
@export var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
var engine_materials: Array[StandardMaterial3D] = []
var engine_colors: Array[Color] = []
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
var hover_time: float = 0.0
var shield_strength: int = 10
var shatter_effect: Node3D
var shield_effect_revision: int = 0
var shield_rest_tint: Color = Color(0.2, 0.65, 1.0)
var shield_was_offline: bool = false


func _process(delta: float) -> void:
	hover_time += delta
	var target: float = visual_settings.engine_ftl_multiplier if engine_boost else 1.0
	engine_multiplier = move_toward(
		engine_multiplier,
		target,
		(
			delta
			* (visual_settings.engine_ftl_multiplier - 1.0)
			/ visual_settings.engine_ftl_transition_duration
		)
	)
	for index in range(engine_materials.size()):
		var material = engine_materials[index]
		material.emission = (
			visual_settings.engine_glow_color
			if visual_settings.override_engine_color
			else engine_colors[index]
		)
		material.emission_energy_multiplier = (
			visual_settings.engine_glow_intensity
			* engine_multiplier
			* (
				1.0
				+ (
					sin(hover_time * TAU * visual_settings.engine_pulse_speed)
					* visual_settings.engine_pulse_amplitude
				)
			)
		)
	var phase: float = 1.7 if name == "EnemyShip" else 0.0
	# TUNE: 7.0 = seconds per hover loop; 0.07 = vertical travel in 3D units.
	position = rest_position + Vector3(0, sin(hover_time * TAU / 7.0 + phase) * 0.07, 0)
	# TUNE: Below 5 hull, add critical shaking; 0.012 below controls shake distance.
	if hull_strength < 5 and hull_strength > 0:
		position += Vector3(sin(hover_time * 43.0), sin(hover_time * 57.0), 0) * 0.012


func set_hull_strength(value: int) -> void:
	hull_strength = value
	# TUNE: Markings start below 15 hull, intensify below 5; 0.45 controls the mild coverage.
	damage_material.set_shader_parameter(
		"damage", 0.0 if value >= 15 else (1.0 if value < 5 else 0.45)
	)


# Duplicate per-instance materials so a hit/repair shader cannot change another ship's appearance.
func _ready() -> void:
	rest_position = position
	hull_material = $Body/Hull.material_override.duplicate()
	base_color = hull_material.albedo_color
	for part in body.get_children():
		if part is MeshInstance3D and part.name != "Engine":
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
	shield_material = shield.material_override.duplicate()
	shield.material_override = shield_material
	var authored_tint = shield_material.get_shader_parameter("tint")
	if authored_tint is Color:
		shield_rest_tint = authored_tint
	shield_material.set_shader_parameter("formation", 1.0)
	shield_material.set_shader_parameter("hit", 0.0)
	_configure_engines()
	preload("res://scripts/presentation/permanent_rim.gd").apply_tree(body)


func _configure_engines() -> void:
	engine_materials.clear()
	engine_colors.clear()
	for part in body.find_children("Engine*", "MeshInstance3D", true, false):
		if part.material_override is StandardMaterial3D:
			part.material_override = part.material_override.duplicate()
			part.material_override.emission_enabled = true
			engine_materials.append(part.material_override)
			engine_colors.append(part.material_override.emission)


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
				+ Vector3(
					0,
					(
						sin(shake * TAU * 3) * visual_settings.hull_shake_strength * (1.0 - shake)
						if hull_hit
						else 0.0
					),
					0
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


func begin_shield_shatter(settings: Resource) -> Callable:
	shield_effect_revision += 1
	shield_material.set_shader_parameter("formation", 1.0)
	if is_instance_valid(shatter_effect):
		shatter_effect.cancel()
	shatter_effect = preload("res://scenes/effects/shield_shatter_effect.tscn").instantiate()
	add_child(shatter_effect)
	shatter_effect.configure(shield, settings, shield_rest_tint)
	# The logical strength is zero; keep the collapsing bubble bright until its visual release.
	shield_material.set_shader_parameter("strength", 1.0)
	shield_material.set_shader_parameter("shell_emphasis", 0.0)
	return shatter_effect.seek


func set_shield_strength(value: int) -> void:
	shield_strength = value
	if value > 0 and is_instance_valid(shatter_effect) and shatter_effect.active:
		shatter_effect.cancel()
	var collapsing: bool = is_instance_valid(shatter_effect) and shatter_effect.active
	shield.visible = value > 0 or (collapsing and shatter_effect.intact_visible)
	# TUNE: 10.0 = shield strength required for full bubble opacity.
	shield_material.set_shader_parameter(
		"strength", 1.0 if collapsing else clampf(value / 10.0, 0.0, 1.0)
	)
	# Accrued Shields above ten add a restrained rim emphasis. The shatter
	# and impact layers retain their established brightness.
	shield_material.set_shader_parameter("shell_emphasis", 0.0 if collapsing else
		clampf((value - 10.0) / 90.0, 0.0, 1.0) * 0.16)


func animate_shield(tween: Tween, seconds: float, increase: bool = false) -> void:
	shield_effect_revision += 1
	var revision: int = shield_effect_revision
	var resting_tint: Color = shield_rest_tint
	if increase:
		shield_material.set_shader_parameter("keep_shell", not shield_was_offline)
		shield_material.set_shader_parameter("formation", 0.0)
		tween.tween_method(
			func(p: float):
				if revision == shield_effect_revision:
					shield_material.set_shader_parameter("formation", p),
			0.0,
			1.0,
			seconds
		)
	else:
		shield_material.set_shader_parameter("tint", visual_settings.shield_impact_color)
		shield_material.set_shader_parameter(
			"ripple_strength", visual_settings.shield_ripple_strength
		)
		shield_material.set_shader_parameter("ripple_speed", visual_settings.shield_ripple_speed)
		shield_material.set_shader_parameter("impact_opacity", visual_settings.shield_flash_opacity)
		tween.tween_method(
			func(p: float):
				if revision == shield_effect_revision:
					shield_material.set_shader_parameter("hit", p),
			0.001,
			1.0,
			minf(seconds, visual_settings.shield_flash_duration)
		)
	tween.tween_callback(
		func():
			if revision != shield_effect_revision:
				return
			shield_material.set_shader_parameter("formation", 1.0)
			shield_material.set_shader_parameter("hit", 0.0)
			shield_material.set_shader_parameter("tint", resting_tint)
	)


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
		_configure_engines()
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
	for part in body.find_children("*", "MeshInstance3D", true, false):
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
	for part in body.find_children("*", "MeshInstance3D", true, false):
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
func animate_destruction(sequence: Tween, audible := true) -> void:
	$Shield.hide()
	var rng := RandomNumberGenerator.new()
	rng.seed = 419
	var world := get_parent()
	var fragments: Array[MeshInstance3D] = []
	var directions: Array[Vector3] = []
	for node in $Body.find_children("*", "MeshInstance3D", true, false):
		var fragment := MeshInstance3D.new()
		fragment.mesh = node.mesh
		fragment.material_override = node.material_override
		fragment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(fragment)
		fragment.global_transform = node.global_transform
		fragment.hide()
		fragments.append(fragment)
		directions.append(Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1), rng.randf_range(-1, 1)).normalized())
	for i in range(DESTRUCTION_BURSTS):
		var flash := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.22
		sphere.height = 0.44
		sphere.radial_segments = 8
		sphere.rings = 4
		flash.mesh = sphere
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1, 0.65, 0.15)
		flash.material_override = material
		add_child(flash)
		flash.position = Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.2, 0.5), rng.randf_range(-0.5, 0.5))
		flash.hide()
		sequence.tween_callback(func():
			flash.show()
			if audible: preload("res://scripts/audio/sfx.gd").play(&"destruction_burst", self))
		sequence.tween_property(flash, "scale", Vector3.ONE * 3.0, DESTRUCTION_BURST_SECONDS / DESTRUCTION_BURSTS)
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
		sequence.parallel().tween_property(fragment, "position", fragment.position + directions[i] * 5.0, 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		sequence.parallel().tween_property(fragment, "rotation", fragment.rotation + directions[i] * 5.0, 0.85)
		sequence.parallel().tween_property(fragment, "scale", Vector3.ONE * 0.01, 0.85)
	sequence.chain().tween_callback(func():
		for fragment in fragments:
			fragment.queue_free())
