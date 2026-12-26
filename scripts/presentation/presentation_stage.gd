extends Node3D
## Standalone presentation host. Callers supply ship profiles and preview parameters.
const Arena = preload("res://scenes/battlefield_3d.tscn")
const Effects = preload("res://scripts/battle_effects.gd")
const EMP = preload("res://scripts/presentation/emp_cinematic_effect.gd")
const LightingRig = preload("res://scripts/presentation/lighting/light_rig.gd")
const SurfaceSet = preload("res://scripts/presentation/surfaces/surface_set.gd")
const CameraFraming = preload("res://scripts/presentation/cameras/camera_framing.gd")
const CameraShots = preload("res://resources/presentation/cameras/spacecraft_shots.tres")
const BackdropBinding = preload("res://scripts/presentation/surfaces/backdrop_binding.gd")
const EnvironmentCatalog = preload("res://scripts/presentation/environments/environment_catalog.gd")
const EnvironmentBinding = preload("res://scripts/presentation/environments/environment_binding.gd")
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Rims = preload("res://scripts/presentation/permanent_rim.gd")

@export var field_scene: PackedScene = Arena
@export var cue_profile: Resource
@export var default_lighting: LightingRig.Profile = preload("res://resources/presentation/lighting/stellar_foundry.tres")
@export var default_backdrop: BackdropBinding.Profile = preload("res://resources/presentation/backdrops/tarantula.tres")
var lighting: LightingRig
var selected_lighting: LightingRig.Profile
var backdrop: BackdropBinding
var selected_backdrop: BackdropBinding.Profile
var environment_look: EnvironmentBinding
var _environment_override: EnvironmentBinding.Profile
var compact_backdrop := OS.has_feature("android"):
	set(value):
		compact_backdrop = value
		if is_instance_valid(field):
			_apply_ship_detail_quality()
			if environment_look != null: environment_look.set_compact(value)
var objects_visible := true
var revised_surfaces: Array[bool] = [true, true]
var material_previews: Array[BaseMaterial3D] = [null, null]
var _surface_parameters: Array[Dictionary] = [{}, {}]
var field: Node3D
var effects: Node
var profiles: Array[Resource] = []
var environment: Environment:
	get: return lighting.world.environment
var camera: Camera3D
var _camera_rest: Transform3D
var _camera_rest_fov: float
var _camera_rest_axis: Camera3D.KeepAspect
var _backdrop_rest: Transform3D
var _camera_tween: Tween
var _audition_shot: CameraFraming.Shot
var _audition_enemy := false
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var registry := {}
var _motion: Tween
var _restore_motion: Callable
var _boosted_ship: Node3D
var _shield_tweens: Array[Tween] = []
var shield_azimuth := -25.0
var shield_elevation := 15.0
var shield_impact_tint := Color.TRANSPARENT
var shield_burst_gain := 1.0
var _changed_ship := false


func _ready() -> void:
	for kind: StringName in Effects.FeedbackProfile.CUES:
		if kind not in [&"shield_hit", &"shield_restore", &"shield_break", &"emp"]:
			register(kind, _feedback.bind(kind))
	register(&"shield_hit", _shield_audition.bind(0))
	register(&"shield_heavy_impact", _shield_audition.bind(1))
	register(&"shield_repeated_impacts", _shield_audition.bind(2))
	register(&"shield_restore", _shield_restore)
	register(&"shield_break", _collapse)
	register(&"beam", _weapon.bind(Effects.Weapon.BEAM))
	register(&"projectile", _weapon.bind(Effects.Weapon.PLASMA))
	register(&"weapon_profile", _weapon.bind(Effects.Weapon.BEAM))
	register(&"weapon_utility", _utility_profile)
	for family: StringName in Effects.Weapon.FAMILIES:
		if family not in [Effects.Weapon.BEAM, Effects.Weapon.PLASMA]:
			register(family, _weapon.bind(family))
	register(&"destruction", _destroy)
	register(&"shield_collapse", _collapse)
	register(&"shield_overflow", _collapse.bind(true))
	register(&"emp", _emp_audition)
	register(&"ship_shield_impact", _shield_audition.bind(0))
	register(&"ship_hull_impact", _physical.bind(&"hull_hit"))
	register(&"ship_hull_repair", _physical.bind(&"repair"))
	register(&"engine_burn", _engine)
	get_viewport().size_changed.connect(_refit_audition)
	rebuild()


func register(id: StringName, playback: Callable) -> bool:
	if id.is_empty() or registry.has(id) or not playback.is_valid(): return false
	registry[id] = playback
	return true


func rebuild(preserve_look := false) -> void:
	var look := {}
	if preserve_look and is_instance_valid(field):
		var landmark := environment_look.planet()
		look = {"camera": camera.transform, "fov": camera.fov, "axis": camera.keep_aspect, "lighting": lighting.capture(),
			"backdrop": field.get_node("MeshInstance3D").transform, "shot": _audition_shot, "enemy_focus": _audition_enemy,
			"scenic": environment_look.amount, "planet": landmark.position if landmark != null else null}
	_stop_camera_tween()
	if is_instance_valid(field): environment_look.apply(null, compact_backdrop)
	cancel()
	if is_instance_valid(field):
		field.free()
	field = field_scene.instantiate()
	for index in mini(profiles.size(), 2):
		var profile := profiles[index]
		if profile == null or profile.model_scene == null: continue
		var fallback: Node3D = field.get_node("PlayerShip" if index == 0 else "EnemyShip")
		var ship: Node3D = profile.model_scene.instantiate()
		ship.name = fallback.name
		ship.transform = Transform3D(fallback.basis.orthonormalized(), fallback.position) * ship.transform
		field.remove_child(fallback)
		fallback.free()
		field.add_child(ship)
	var world := field.get_node("WorldEnvironment") as WorldEnvironment
	add_child(field)
	_apply_ship_detail_quality()
	Rims.apply_tree(field)
	for index in mini(profiles.size(), 2):
		var profile := profiles[index]
		if profile == null: continue
		var ship = ship_for("player" if index == 0 else "enemy")
		ship.set_hull_color(profile.hull_color)
		ship.set_hull_strength(profile.hull_capacity)
		ship.set_shield_strength(profile.shields)
	camera = field.get_node("Camera3D")
	_camera_rest = camera.global_transform
	_camera_rest_fov = camera.fov
	_camera_rest_axis = camera.keep_aspect
	_backdrop_rest = field.get_node("MeshInstance3D").transform
	sun = field.get_node("Sun")
	fill = field.get_node("RimLight")
	lighting = LightingRig.new(world, sun, fill)
	backdrop = BackdropBinding.new(field.get_node("MeshInstance3D"))
	environment_look = EnvironmentBinding.new(field, backdrop)
	var authored := _environment_override if _environment_override != null else EnvironmentCatalog.for_scene(field.scene_file_path)
	environment_look.apply(authored, compact_backdrop)
	if look.is_empty():
		select_lighting(authored.lighting if authored != null else default_lighting)
		selected_backdrop = authored.backdrop if authored != null else default_backdrop
	select_backdrop(selected_backdrop)
	set_objects_visible(objects_visible)
	for index in 2: _apply_surfaces(index)
	effects = Effects.new()
	effects.preview_vfx = true
	if cue_profile != null: effects.feedback_profile = cue_profile.duplicate(true)
	field.add_child(effects)
	view_from(0)
	if not look.is_empty():
		camera.keep_aspect = look.axis
		camera.transform = look.camera
		camera.fov = look.fov
		field.get_node("MeshInstance3D").transform = look.backdrop
		_audition_shot = look.shot
		_audition_enemy = look.enemy_focus
		lighting.restore(look.lighting)
		environment_look.set_treatment(look.scenic)
		if look.planet != null and environment_look.planet() != null:
			environment_look.planet().position = look.planet
	_changed_ship = false


func _apply_ship_detail_quality() -> void:
	for side in ["player", "enemy"]:
		ship_for(side).set_compact_details(compact_backdrop)


func select_lighting(profile: LightingRig.Profile) -> void:
	selected_lighting = profile
	lighting.apply(profile)


func select_backdrop(profile: BackdropBinding.Profile) -> void:
	selected_backdrop = profile
	backdrop.apply(profile, compact_backdrop)
	backdrop.set_treatment(environment_look.amount)


func select_environment(index: int) -> void:
	_environment_override = load(EnvironmentCatalog.VIRIDIAN_SEA) as EnvironmentBinding.Profile if index == EnvironmentCatalog.SCENES.size() else null
	field_scene = load(EnvironmentCatalog.SCENES[3 if _environment_override != null else index]) as PackedScene
	objects_visible = true
	rebuild()


func reset_environment() -> void:
	var authored := _environment_override if _environment_override != null else EnvironmentCatalog.for_scene(field.scene_file_path)
	environment_look.apply(authored, compact_backdrop)
	select_backdrop(authored.backdrop if authored != null else default_backdrop)
	select_lighting(authored.lighting if authored != null else default_lighting)
	set_objects_visible(true)


func set_objects_visible(value: bool) -> void:
	objects_visible = value
	for path in ["BackgroundObjects", "EnvironmentGeometry", "Asteroids"]:
		var scenery := field.get_node_or_null(path) as Node3D
		if scenery != null:
			# The old belt's drift field is covered by the curated composition.
			var hidden: bool = environment_look.profile != null and NodePath(path) in environment_look.profile.hidden
			scenery.visible = value and not hidden


func select_surfaces(side: int, revised: bool, preview: BaseMaterial3D = null) -> void:
	revised_surfaces[side] = revised
	material_previews[side] = preview
	_surface_parameters[side].clear()
	_apply_surfaces(side)


func edit_surface(side: int, property: StringName, value: Variant) -> void:
	_surface_parameters[side][property] = value
	ship_for("enemy" if side == 1 else "player").edit_hull_surface(property, value)


func _apply_surfaces(side: int) -> void:
	var ship = ship_for("enemy" if side == 1 else "player")
	var preview := material_previews[side]
	var profile: SurfaceSet
	if preview != null:
		profile = SurfaceSet.new()
		profile.materials[NodePath("Hull")] = preview
	elif revised_surfaces[side]:
		profile = ship.authored_surface_set()
	ship.apply_surface_set(profile)
	for property in _surface_parameters[side]:
		ship.edit_hull_surface(property, _surface_parameters[side][property])


func ship_for(side: String) -> Node3D:
	return field.get_node("EnemyShip" if side == "enemy" else "PlayerShip")


func view_from(angle: int) -> void:
	_audition_shot = null
	_stop_camera_tween()
	camera.keep_aspect = _camera_rest_axis
	field.get_node("MeshInstance3D").transform = _backdrop_rest
	var player := ship_for("player").global_position
	var enemy := ship_for("enemy").global_position
	var aim := Vector3(0.5, 0.0, 0.0)
	var eye := Vector3(0.5, 3.4, 15.0)
	var lens := 47.0
	match angle:
		1:
			aim = player
			eye = aim + Vector3(-1.6, 2.0, 5.2)
		2:
			aim = enemy
			eye = aim + Vector3(2.0, 2.8, 5.5)
		3: eye = Vector3(0.5, 12.0, 6.0)
		4:
			aim = player
			eye = aim + Vector3(-4.3, 1.8, -3.4)
		5:
			aim = enemy
			eye = aim + Vector3(3.2, -1.5, 5.0)
		6:
			eye = Vector3(0.7, 5.2, 27.0)
			lens = 26.0
		7:
			aim = player.lerp(enemy, 0.69)
			eye = player + Vector3(-2.6, 0.63, 2.15)
			lens = 58.0
	camera.global_position = eye
	camera.look_at(aim)
	camera.fov = lens


func restore_authored_camera() -> void:
	_audition_shot = null
	_stop_camera_tween()
	camera.keep_aspect = _camera_rest_axis
	camera.global_transform = _camera_rest
	camera.fov = _camera_rest_fov
	field.get_node("MeshInstance3D").transform = _backdrop_rest
	environment_look.set_treatment(0.0)


func audition_camera(shot: CameraFraming.Shot, enemy_focus: bool, animate: bool, apply_grade := true) -> void:
	if shot.framing == CameraFraming.Shot.Framing.AUTHORED:
		restore_authored_camera()
		if apply_grade and shot.scenic: environment_look.transition(self, true, animate)
		return
	_stop_camera_tween()
	_audition_shot = shot
	_audition_enemy = enemy_focus
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var pose := _audition_pose(shot, enemy_focus)
	if apply_grade: environment_look.transition(self, shot.scenic, animate)
	if not animate or shot.transition_seconds <= 0.0:
		_set_camera(pose, shot.fov)
		return
	var start := camera.global_transform
	var lens := camera.fov
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_method(func(amount: float):
		_set_camera(start.interpolate_with(pose, amount), lerpf(lens, shot.fov, amount)),
		0.0, 1.0, shot.transition_seconds)


func audition_cut_pair(enemy_focus: bool, animate: bool) -> void:
	var launch := CameraShots.launch
	var impact := CameraShots.terminal_reaction
	if not animate:
		audition_camera(impact, not enemy_focus, false)
		return
	audition_camera(launch, enemy_focus, false)
	_camera_tween = create_tween()
	_camera_tween.tween_interval(0.42)
	_camera_tween.tween_callback(func():
		_audition_shot = impact
		_audition_enemy = not enemy_focus
		_set_camera(_audition_pose(impact, _audition_enemy), impact.fov)
		environment_look.transition(self, impact.scenic, true))


func _refit_audition() -> void:
	if _audition_shot != null and is_instance_valid(camera):
		audition_camera(_audition_shot, _audition_enemy, false, false)


func _audition_pose(shot: CameraFraming.Shot, enemy_focus: bool) -> Transform3D:
	var primary = ship_for("enemy" if enemy_focus else "player")
	var secondary = ship_for("player" if enemy_focus else "enemy")
	return CameraFraming.solve(shot, _camera_rest, camera, primary.global_transform, primary.measure_hull(),
		secondary.global_transform, secondary.measure_hull())


func _set_camera(pose: Transform3D, lens: float) -> void:
	CameraFraming.apply(camera, field.get_node("MeshInstance3D"), pose, lens)


func _stop_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid(): _camera_tween.kill()
	_camera_tween = null


func play(id: StringName, options: Dictionary = {}) -> bool:
	if not registry.has(id) or not is_instance_valid(effects): return false
	if _changed_ship or _motion != null:
		prepare_playback()
	effects.feedback_speed = clampf(float(options.get("speed", 1.0)), 0.25, 4.0)
	effects.reduced_override = clampi(int(options.get("reduced", -1)), -1, 1)
	var playback := options.duplicate()
	playback.side = "enemy" if options.get("side") == "enemy" else "player"
	playback.magnitude = clampi(int(options.get("magnitude", 12)), 1, 99)
	playback.seconds = clampf(float(options.get("seconds", 0.0)), 0.0, 5.0)
	playback.audio = bool(options.get("audio", true))
	registry[id].call(playback)
	return true


func prepare_playback() -> void:
	if _changed_ship or not is_instance_valid(field): rebuild(true)
	else: cancel()


func cancel() -> void:
	_stop_engine_preview()
	for tween in _shield_tweens:
		if tween.is_valid(): tween.kill()
	_shield_tweens.clear()
	if _motion != null and _motion.is_valid(): _motion.kill()
	_motion = null
	if _restore_motion.is_valid(): _restore_motion.call()
	_restore_motion = Callable()
	if is_instance_valid(effects): effects.cancel_preview()
	if _changed_ship and is_instance_valid(field):
		# Free producer-owned fragments and stop ship-scoped audio together.
		field.free()
		field = null
		effects = null
		_changed_ship = false


func _feedback(options: Dictionary, kind: StringName) -> void:
	effects.present_feedback(kind, options.side, options.magnitude, options.audio, options.seconds)


func _weapon(options: Dictionary, family: StringName) -> void:
	options.family = options.get("family", family)
	var target := ship_for("enemy" if options.side == "player" else "player")
	if not options.has("intercept"): options.intercept = target.shield_strength > 0
	effects.preview_weapon(options.side, options.seconds if options.seconds > 0 else Effects.BEAM_SECONDS,
		family == Effects.Weapon.PLASMA and options.get("variant") == "legacy", options.audio, options)


func _utility_profile(options: Dictionary) -> void:
	var cue: StringName = options.get("cue", &"command")
	if cue == &"shield_restore":
		_shield_restore(options)
	elif cue == &"shield_hit":
		if options.style != null and options.style.impact == "shatter":
			_collapse(options)
		else:
			_shield_audition(options, 0)
	elif cue == &"repair":
		_physical(options, cue)
	else:
		effects.present_feedback(cue, options.side, options.magnitude, options.audio, options.seconds,
			false, false, options)


func _emp_audition(options: Dictionary) -> void:
	if _reduced() or options.get("variant") == "legacy":
		_feedback(options, &"emp")
		return
	var source := ship_for(options.side)
	var target := ship_for("enemy" if options.side == "player" else "player")
	var pulse := EMP.new()
	field.add_child(pulse)
	var radius: float = source.measure_hull().size.length() * 0.5
	var target_radius: float = target.measure_hull().size.length() * 0.5
	pulse.setup(Effects.ImportedVFX.beam_origin(source), radius, target, Effects.ImportedVFX.beam_origin(target),
		target_radius, 4702, options.audio, options.get("compact", OS.has_feature("android")),
		options.get("variant") != "stage10")
	var span: float = options.seconds if options.seconds > 0 else 1.1
	_restore_motion = func():
		if is_instance_valid(pulse):
			pulse.restore_power()
			pulse.hide()
			pulse.queue_free()
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	_motion.tween_method(func(t: float): pulse.charge(t, camera), 0.0, 1.0, span * 0.42)
	_motion.tween_callback(pulse.discharge)
	_motion.tween_method(pulse.expand, 0.0, 1.0, span * 0.58)
	_motion.tween_callback(_restore_motion)


func _destroy(options: Dictionary) -> void:
	if _reduced():
		_feedback(options, &"destroyed")
		return
	_changed_ship = true
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	ship_for(options.side).animate_destruction(_motion, options.audio, options.get("variant") == "legacy",
		options.get("variant") == "stage10")


func _stop_engine_preview() -> void:
	if not is_instance_valid(_boosted_ship): return
	_boosted_ship.propulsion.stop_audio()
	_boosted_ship.set_propulsion(Propulsion.Mode.IDLE, -1.0, 0.0, true)
	_boosted_ship = null


func audition_propulsion(side: String, state: Propulsion.Mode, power: float, audible: bool,
		reduced: bool) -> void:
	var ship := ship_for(side)
	if _boosted_ship != ship: _stop_engine_preview()
	_boosted_ship = ship
	ship.propulsion.reduced_override = int(reduced)
	ship.set_propulsion(state, power, 1.0 if audible else 0.0)


func _engine(options: Dictionary) -> void:
	audition_propulsion(options.side, Propulsion.Mode.FTL_CHARGE, -1.0, options.audio, _reduced())
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	var seconds: float = options.seconds if options.seconds > 0 else 0.95
	_motion.tween_interval(seconds * 0.62)
	_motion.tween_callback(func():
		audition_propulsion(options.side, Propulsion.Mode.FTL_DEPART, 1.0, options.audio, _reduced())
		if options.audio: Effects.Sound.play(&"ship_departure", effects))
	_motion.tween_interval(seconds * 0.38)
	_motion.tween_callback(_stop_engine_preview)


func _reduced() -> bool:
	return effects.reduced_override == 1 or (effects.reduced_override < 0 and Effects.Preferences.ui_motion() == 0)


func _physical(options: Dictionary, kind: StringName) -> void:
	_feedback(options, kind)
	var ship = ship_for(options.side)
	var duration: float = options.seconds if options.seconds > 0 else 0.45
	if kind == &"hull_hit":
		var target := ship_for("enemy" if options.side == "player" else "player")
		var source := Effects.ImportedVFX.muzzle_origin(target, ship)
		var point := Effects.ImportedVFX.weapon_endpoint(source, ship, false, true)
		var hull: Node3D = ship.get_node("Body/Hull")
		effects._hit(ship, true, false, options.side, false,
			{"point": hull.to_local(point), "direction": hull.global_basis.inverse() * (point - source)}, options.magnitude)
		return
	if _reduced(): return
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	_restore_motion = func(): ship.repair_material.set_shader_parameter("progress", -1.0)
	ship.animate_repair(_motion, duration)


func _shield_animation() -> Tween:
	var tween := create_tween().set_speed_scale(effects.feedback_speed)
	_shield_tweens.append(tween)
	tween.finished.connect(func(): _shield_tweens.erase(tween))
	return tween


func _shield_audition(options: Dictionary, variant: int) -> void:
	var ship := ship_for(options.side)
	var duration: float = options.seconds if options.seconds > 0 else ship.visual_settings.shield_flash_duration
	_reactive_hit(ship, options, duration, max(18, options.magnitude) if variant == 1 else options.magnitude, 0.0)
	if variant == 2:
		var stagger := _shield_animation()
		stagger.tween_interval(duration * 0.36)
		stagger.tween_callback(_reactive_hit.bind(ship, options, duration, int(options.magnitude), 32.0))


func _reactive_hit(ship: Node3D, options: Dictionary, duration: float, strength: int, offset: float) -> void:
	_shield_feedback(options, &"shield_hit")
	var direction := Vector3.RIGHT.rotated(Vector3.BACK, deg_to_rad(shield_elevation))
	direction = direction.rotated(Vector3.UP, deg_to_rad(shield_azimuth + offset))
	var origin: Vector3 = ship.shield.to_global(direction * 4.0)
	var contact: Vector3 = ship.shield_contact_from(origin, ship.shield.global_position)
	ship.flash_shield(_shield_animation(), contact, contact - origin, strength, duration,
		shield_impact_tint, shield_burst_gain, _reduced())


func _shield_restore(options: Dictionary) -> void:
	_shield_feedback(options, &"shield_restore")
	var ship := ship_for(options.side)
	var duration: float = options.seconds if options.seconds > 0 else ship.visual_settings.shield_seconds
	ship.animate_shield(_shield_animation(), duration, true)


func _collapse(options: Dictionary, overflow := false) -> void:
	_shield_feedback(options, &"shield_break")
	var ship = ship_for(options.side)
	var shatter: Resource = ship.visual_settings.shield_shatter
	if not shatter.shatter_enabled: return
	var strength: int = ship.shield_strength
	var seek: Callable = ship.begin_shield_shatter(shatter)
	ship.set_shield_strength(0)
	var total: float = shatter.shatter_total_duration
	var seconds: float = options.seconds if options.seconds > 0 else total
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	_motion.tween_method(seek, 0.0, total, seconds)
	if overflow:
		var overflow_tween := _shield_animation()
		overflow_tween.tween_interval(seconds * shatter.shatter_burst_start / total)
		overflow_tween.tween_callback(_physical.bind(options, &"hull_hit"))
	_restore_motion = func():
		if is_instance_valid(ship.shatter_effect): ship.shatter_effect.cancel()
		ship.set_shield_strength(strength)


func _shield_feedback(options: Dictionary, kind: StringName) -> void:
	effects.present_feedback(kind, options.side, options.magnitude, options.audio, options.seconds, false, true, options)
