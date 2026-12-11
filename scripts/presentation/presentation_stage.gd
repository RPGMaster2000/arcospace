extends Node3D
## Standalone presentation host. Callers supply ship profiles and preview parameters.
const Arena = preload("res://scenes/battlefield_3d.tscn")
const Effects = preload("res://scripts/battle_effects.gd")
const Rims = preload("res://scripts/presentation/permanent_rim.gd")

@export var field_scene: PackedScene = Arena
@export var cue_profile: Resource
var field: Node3D
var effects: Node
var profiles: Array[Resource] = []
var environment: Environment
var camera: Camera3D
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var registry := {}
var _motion: Tween
var _restore_motion: Callable
var _boosted_ship: Node3D
var _changed_ship := false


func _ready() -> void:
	for kind: StringName in Effects.FeedbackProfile.CUES:
		register(kind, _feedback.bind(kind))
	register(&"beam", _weapon.bind(false))
	register(&"projectile", _weapon.bind(true))
	register(&"destruction", _destroy)
	register(&"shield_collapse", _collapse)
	register(&"ship_shield_impact", _physical.bind(&"shield_hit"))
	register(&"ship_hull_impact", _physical.bind(&"hull_hit"))
	register(&"ship_hull_repair", _physical.bind(&"repair"))
	register(&"engine_burn", _engine)
	rebuild()


func register(id: StringName, playback: Callable) -> bool:
	if id.is_empty() or registry.has(id) or not playback.is_valid(): return false
	registry[id] = playback
	return true


func rebuild(preserve_look := false) -> void:
	var look := {}
	if preserve_look and is_instance_valid(field):
		look = {"camera": camera.transform, "fov": camera.fov, "sun": sun.transform,
			"color": sun.light_color, "key": sun.light_energy, "fill": fill.light_energy,
			"ambient": environment.ambient_light_energy, "ambient_color": environment.ambient_light_color,
			"reflection": environment.reflected_light_source}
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
	world.environment = world.environment.duplicate()
	environment = world.environment
	add_child(field)
	Rims.apply_tree(field)
	for index in mini(profiles.size(), 2):
		var profile := profiles[index]
		if profile == null: continue
		var ship = ship_for("player" if index == 0 else "enemy")
		ship.set_hull_color(profile.hull_color)
		ship.set_hull_strength(profile.hull_capacity)
		ship.set_shield_strength(profile.shields)
	camera = field.get_node("Camera3D")
	sun = field.get_node("Sun")
	fill = field.get_node("RimLight")
	effects = Effects.new()
	effects.preview_vfx = true
	if cue_profile != null: effects.feedback_profile = cue_profile.duplicate(true)
	field.add_child(effects)
	view_from(0)
	if not look.is_empty():
		camera.transform = look.camera
		camera.fov = look.fov
		sun.transform = look.sun
		sun.light_color = look.color
		sun.light_energy = look.key
		fill.light_energy = look.fill
		environment.ambient_light_energy = look.ambient
		environment.ambient_light_color = look.ambient_color
		environment.reflected_light_source = look.reflection
	_changed_ship = false


func ship_for(side: String) -> Node3D:
	return field.get_node("EnemyShip" if side == "enemy" else "PlayerShip")


func view_from(angle: int) -> void:
	var positions := [Vector3(0.5, 3.4, 15.0), Vector3(-3.8, 2.4, 8.0),
		Vector3(4.0, 3.3, 10.0), Vector3(0.5, 12.0, 6.0)]
	camera.position = positions[clampi(angle, 0, positions.size() - 1)]
	camera.look_at(Vector3(0.5, 0.0, 0.0))
	camera.fov = 47.0


func play(id: StringName, options: Dictionary = {}) -> bool:
	if not registry.has(id) or not is_instance_valid(effects): return false
	if _changed_ship or _motion != null:
		prepare_playback()
	effects.feedback_speed = clampf(float(options.get("speed", 1.0)), 0.25, 4.0)
	effects.reduced_override = clampi(int(options.get("reduced", -1)), -1, 1)
	registry[id].call({
		"side": "enemy" if options.get("side") == "enemy" else "player",
		"magnitude": clampi(int(options.get("magnitude", 12)), 1, 99),
		"seconds": clampf(float(options.get("seconds", 0.0)), 0.0, 5.0),
		"audio": bool(options.get("audio", true)),
	})
	return true


func prepare_playback() -> void:
	if _changed_ship: rebuild(true)
	else: cancel()


func cancel() -> void:
	if is_instance_valid(_boosted_ship): _boosted_ship.engine_boost = false
	_boosted_ship = null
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


func _weapon(options: Dictionary, plasma: bool) -> void:
	effects.preview_weapon(options.side, options.seconds if options.seconds > 0 else Effects.BEAM_SECONDS,
		plasma, options.audio)


func _destroy(options: Dictionary) -> void:
	if _reduced():
		_feedback(options, &"destroyed")
		return
	_changed_ship = true
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	ship_for(options.side).animate_destruction(_motion, options.audio)


func _engine(options: Dictionary) -> void:
	var ship := ship_for(options.side)
	if _motion != null and _motion.is_valid(): _motion.kill()
	if is_instance_valid(_boosted_ship): _boosted_ship.engine_boost = false
	_boosted_ship = ship
	ship.engine_boost = true
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	_motion.tween_interval(options.seconds if options.seconds > 0.0 else 0.8)
	_motion.tween_callback(func(): ship.engine_boost = false)


func _reduced() -> bool:
	return effects.reduced_override == 1 or (effects.reduced_override < 0 and Effects.Preferences.ui_motion() == 0)


func _physical(options: Dictionary, kind: StringName) -> void:
	_feedback(options, kind)
	if _reduced(): return
	var ship = ship_for(options.side)
	var duration: float = options.seconds if options.seconds > 0 else 0.45
	_motion = create_tween().set_speed_scale(effects.feedback_speed)
	match kind:
		&"hull_hit":
			var origin: Vector3 = ship.body.position
			_restore_motion = func():
				ship.body.position = origin
				ship.hull_material.albedo_color = ship.base_color
			ship.animate_hit(_motion, true, duration)
		&"repair":
			_restore_motion = func(): ship.repair_material.set_shader_parameter("progress", -1.0)
			ship.animate_repair(_motion, duration)
		&"shield_hit":
			var strength: int = ship.shield_strength
			_restore_motion = func():
				ship.shield_material.set_shader_parameter("hit", 0.0)
				ship.shield_material.set_shader_parameter("tint", ship.shield_rest_tint)
				ship.set_shield_strength(strength)
			ship.set_shield_strength(maxi(strength, options.magnitude))
			ship.animate_shield(_motion, duration)


func _collapse(options: Dictionary) -> void:
	_feedback(options, &"shield_break")
	if _reduced(): return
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
	_restore_motion = func():
		if is_instance_valid(ship.shatter_effect): ship.shatter_effect.cancel()
		ship.set_shield_strength(strength)
