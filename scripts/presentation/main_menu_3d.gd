extends Node3D
## Presentation owns the camera, selected model and timed launch cues.
signal phase_changed
signal selection_ready
signal hangar_entered
signal departure_finished

const Sound = preload("res://scripts/audio/sfx.gd")
const Transitions = preload("res://scripts/presentation/opening/cinematic_transition.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Drydock = preload("res://scripts/presentation/opening/orbital_drydock.gd")

# Showcase-only scale; the live map constructs its own ship.
const HANGAR_SHIP_SCALE := 1.8
const HANGAR_HULL_FLOOR := 0.62
const DRYDOCK_YAW_OFFSET := -10.0

enum Phase { INTRO_BACKGROUND, INTRO_LOGO, PRESS_TO_PLAY, CAMERA_TRANSITION, SHIP_SELECTION, LAUNCHING, LOADING }
@export_group("Title")
@export var title_text := "ARCOSPACE"
@export var logo_texture: Texture2D
@export_range(24, 160) var title_font_size := 110
@export_range(0.1, 8) var background_fade_duration := 1.24
@export_range(0.1, 8) var logo_fade_duration := 0.88
@export var title_vertical_position := 0.37
@export var prompt_vertical_position := 0.495
@export_group("Camera")
@export var title_anchor: Node3D
@export var selection_anchor: Node3D
@export_range(0.05, 8) var camera_transition_duration := 0.92
@export_range(0.05, 3) var selection_duration := 0.47
@export_group("Launch")
@export_range(0.05, 14) var launch_duration := 8.65

var models: Array[Node3D] = []
var selected_model: Node3D
var selected_index := 0
var camera_tween: Tween
var phase: Phase = Phase.INTRO_BACKGROUND:
	set(value):
		phase = value
		phase_changed.emit()
var phase_tween: Tween
var skip_cinematics := false
var explicit_title_menu := false
var title_menu_revealed := false
var _title_fov := 43.0
var launch_shortened := false
var _departure_committed := false
var _elapsed := 0.0
var _hangar_preview := false
var _hull_bounds: Array[AABB] = []
var _showcase_bottom := 0.60
var _showcase_pose := Transform3D.IDENTITY
var _showcase_aim := Vector3.ZERO
var _showcase_fov := 23.0
var _departure_camera := Transform3D.IDENTITY
var _departure_framing := Basis.IDENTITY
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
var _launch_audio := false
@onready var camera: Camera3D = $Camera3D
@onready var logo: Control = $Title/Logo
@onready var prompt: Label = $Title/Prompt
@onready var curtain: ColorRect = $Title/Curtain
@onready var hangar: Drydock = $Hangar
@onready var orbit = get_node_or_null("OrbitalStage")


func prepare_hangar_preview() -> void:
	# Called before the audition enters the tree. The title sky and patrol
	# ships need no renderer resources for a bay-only preview.
	_hangar_preview = true
	$OrbitalStage.free()


func _ready() -> void:
	selection_anchor.look_at(Vector3(190, -0.10, 0))
	# Standalone title/preview scene is valid before the fleet is populated.
	var initial := hangar.transform * hangar.berth_frame(0)
	_showcase_aim = initial * Vector3(0, 0.6, 0)
	_showcase_pose = Transform3D(Basis.IDENTITY, initial * _selection_offset()).looking_at(_showcase_aim, Vector3.UP)
	get_viewport().size_changed.connect(_refresh_selection_frame)
	if _hangar_preview:
		$Title.hide()
		phase = Phase.SHIP_SELECTION
		return
	camera.transform = title_anchor.transform
	_title_fov = camera.fov
	orbit.configure_background($WorldEnvironment.environment)
	$Title/Logo/Text.text = title_text
	$Title/Logo/Image.texture = logo_texture
	$Title/Logo/Image.visible = logo_texture != null
	$Title/Logo/Text.visible = logo_texture == null
	logo.anchor_top = title_vertical_position
	logo.anchor_bottom = title_vertical_position
	prompt.anchor_top = prompt_vertical_position
	prompt.anchor_bottom = prompt_vertical_position
	prompt.text = "TAP TO CONTINUE" if DisplayServer.is_touchscreen_available() else "PRESS ANY BUTTON TO CONTINUE"
	get_viewport().size_changed.connect(_fit_title)
	_fit_title()
	logo.modulate.a = 0
	prompt.hide()
	if reduced_motion():
		_finish_intro()
		return
	phase_tween = create_tween().set_trans(Tween.TRANS_SINE)
	Transitions.tint(phase_tween, curtain, Color(Transitions.NIGHT, 0), background_fade_duration)
	phase_tween.tween_callback(func(): phase = Phase.INTRO_LOGO)
	phase_tween.tween_property(logo, "modulate:a", 1.0, logo_fade_duration)
	phase_tween.tween_callback(_finish_intro)


func reduced_motion() -> bool:
	return skip_cinematics or Preferences.ui_motion() == 0


func _fit_title() -> void:
	var size := get_viewport().get_visible_rect().size
	var title_label: Label = $Title/Logo/Text
	var font := title_label.get_theme_font("font")
	var word_width := font.get_string_size(title_text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_font_size).x
	var points := int(title_font_size * minf(size.y / 720.0, minf(1.0, size.x * 0.69 / maxf(word_width, 1.0))))
	title_label.add_theme_font_size_override("font_size", maxi(24, points))
	var height := minf(63.0, size.y * 0.0875)
	logo.offset_top = -height
	logo.offset_bottom = height
	prompt.add_theme_font_size_override("font_size", clampi(int(size.y * 0.027), 14, 21))


func _process(delta: float) -> void:
	if reduced_motion(): return
	_elapsed += delta
	if phase <= Phase.PRESS_TO_PLAY:
		orbit.idle(delta)
		camera.position = title_anchor.position + Vector3(sin(_elapsed * 0.13) * 0.70, sin(_elapsed * 0.19) * 0.20, 0)
		if phase == Phase.PRESS_TO_PLAY and not title_menu_revealed:
			prompt.modulate.a = 0.82 + cos(_elapsed * 2.15) * 0.14
	elif phase == Phase.SHIP_SELECTION and selected_model != null:
		hangar.idle(delta)
		_set_thrust(0.12 + sin(_elapsed * 1.9) * 0.035)


func _stop_tween() -> void:
	if phase_tween != null: phase_tween.kill()


func _finish_intro() -> void:
	curtain.color.a = 0
	logo.modulate.a = 0.0 if title_menu_revealed else 1.0
	prompt.modulate.a = 1
	prompt.visible = not title_menu_revealed
	phase = Phase.PRESS_TO_PLAY


func advance() -> void:
	if phase in [Phase.INTRO_BACKGROUND, Phase.INTRO_LOGO]:
		_stop_tween()
		_finish_intro()
	elif phase == Phase.PRESS_TO_PLAY:
		phase = Phase.CAMERA_TRANSITION
		Sound.play(&"ui_confirm", self)
		prompt.hide()
		_stop_tween()
		var seconds := 0.08 if reduced_motion() else camera_transition_duration
		phase_tween = create_tween().set_trans(Tween.TRANS_SINE)
		Transitions.tint(phase_tween, curtain, Transitions.NIGHT, seconds * 0.42)
		phase_tween.parallel().tween_property(logo, "modulate:a", 0.0, seconds * 0.36)
		phase_tween.tween_callback(_show_hangar)
		Transitions.tint(phase_tween, curtain, Color(Transitions.NIGHT, 0), seconds * 0.58)
		if not reduced_motion():
			phase_tween.parallel().tween_method(_establish_drydock, 0.0, 1.0, seconds * 0.58)
		phase_tween.tween_callback(func():
			phase = Phase.SHIP_SELECTION
			selection_ready.emit())


func return_to_title() -> void:
	if phase != Phase.SHIP_SELECTION: return
	if camera_tween != null: camera_tween.kill()
	_stop_tween()
	phase = Phase.CAMERA_TRANSITION
	var seconds := 0.08 if reduced_motion() else camera_transition_duration
	phase_tween = create_tween().set_trans(Tween.TRANS_SINE)
	Transitions.tint(phase_tween, curtain, Transitions.NIGHT, seconds * 0.42)
	phase_tween.tween_callback(func():
		hangar.hide()
		$Fleet.hide()
		orbit.set_active(true)
		camera.transform = title_anchor.transform
		camera.fov = _title_fov)
	Transitions.tint(phase_tween, curtain, Color(Transitions.NIGHT, 0), seconds * 0.58)
	if explicit_title_menu: title_menu_revealed = true
	else: phase_tween.parallel().tween_property(logo, "modulate:a", 1.0, seconds * 0.58)
	phase_tween.tween_callback(_finish_intro)


func _show_hangar() -> void:
	if orbit != null: orbit.set_active(false)
	hangar.show()
	$Fleet.show()
	camera.transform = _selection_pose()
	camera.fov = _showcase_fov
	hangar_entered.emit()


func populate(profiles: Array) -> void:
	hangar.build(profiles.size())
	for index in range(profiles.size()):
		var profile: Resource = profiles[index]
		var mount := Node3D.new()
		mount.name = profile.ship_name
		$Fleet.add_child(mount)
		var bay: Transform3D = hangar.berth_frame(index)
		mount.transform = bay * Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0, 0.86, 0))
		var model: Node3D = profile.model_scene.instantiate()
		mount.add_child(model)
		model.set_meta("hangar_original_scale", model.scale)
		model.scale *= HANGAR_SHIP_SCALE
		# Keep even the lowest imported hull clear of the tallest docking cradle.
		var bounds: AABB = model.transform * model.measure_hull()
		mount.position.y = maxf(0.86, HANGAR_HULL_FLOOR - bounds.position.y)
		model.apply_surface_set(model.authored_surface_set())
		model.set_hull_color(profile.hull_color)
		model.set_hull_strength(profile.hull_capacity)
		model.get_node("Shield").hide()
		model.set_process(false)
		model.set_propulsion(Propulsion.Mode.STANDBY, 0.04, 0.0, true)
		for light in model.find_children("*", "Light3D", true, false): light.hide()
		models.append(mount)
		# Cache the actual authored body envelope once, in mount space. This
		# includes fittings, not shield/engine VFX, and costs nothing per frame.
		var envelope := AABB()
		var first := true
		for part: MeshInstance3D in model.get_node("Body").find_children("*", "MeshInstance3D", true, false):
			if part.mesh == null: continue
			var part_bounds: AABB = (mount.global_transform.affine_inverse() * part.global_transform) * part.mesh.get_aabb()
			envelope = part_bounds if first else envelope.merge(part_bounds)
			first = false
		_hull_bounds.append(envelope)


func set_showcase_bottom(bottom: float) -> void:
	_showcase_bottom = clampf(bottom, 0.38, 0.78)
	_refresh_selection_frame()


func _refresh_selection_frame() -> void:
	if selected_model == null: return
	_fit_selection_frame()
	if phase == Phase.SHIP_SELECTION and (camera_tween == null or not camera_tween.is_running()):
		_settle_selection_camera()


func _settle_selection_camera() -> void:
	if phase != Phase.SHIP_SELECTION: return
	camera.transform = _selection_pose()
	camera.fov = _showcase_fov


func _fit_selection_frame() -> void:
	var frame := hangar.transform * hangar.berth_frame(selected_index)
	var at := frame * _selection_offset()
	var envelope := _hull_bounds[selected_index]
	var center := selected_model.to_global(envelope.get_center())
	var aligned := Transform3D(Basis.IDENTITY, at).looking_at(center, Vector3.UP)
	var inverse := aligned.affine_inverse()
	var extent := maxf(_showcase_bottom - 0.14 - 0.045, 0.20)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var tangent := tan(deg_to_rad(4.0))
	for i in range(8):
		var point := inverse * selected_model.to_global(envelope.get_endpoint(i))
		var depth := maxf(0.1, -point.z)
		tangent = maxf(tangent, absf(point.x) / (depth * maxf(0.5, aspect) * 0.73))
		tangent = maxf(tangent, absf(point.y) / (depth * extent * 0.90))
	_showcase_fov = clampf(rad_to_deg(2.0 * atan(tangent * 1.04)), 8.0, 45.0)
	var midpoint := (0.14 + _showcase_bottom - 0.045) * 0.5
	var pitch := atan(tan(deg_to_rad(_showcase_fov * 0.5)) * (1.0 - midpoint * 2.0))
	aligned.basis *= Basis(Vector3.RIGHT, -pitch)
	_showcase_pose = aligned
	_showcase_aim = at - aligned.basis.z * at.distance_to(center)


func _selection_pose() -> Transform3D:
	return _showcase_pose


func _selection_offset() -> Vector3:
	# Rotate the authored long-lens establishing offset left in every berth's
	# local frame; preserve its distance and height.
	return Basis(Vector3.UP, deg_to_rad(DRYDOCK_YAW_OFFSET)) * (selection_anchor.position - hangar.position)


func _establish_drydock(amount: float) -> void:
	var basis: Basis = hangar.berth_frame(selected_index).basis
	var wide: Vector3 = hangar.position + basis * Vector3(46, 57, 84)
	var high_angle: Vector3 = hangar.position + basis * Vector3(15, 25, 50)
	var target := _selection_pose()
	var t := smoothstep(0.0, 1.0, amount)
	# Curve down to the selected berth after showing the hex and planet.
	var via := wide.lerp(high_angle, t).lerp(high_angle.lerp(target.origin, t), t)
	camera.transform = Transitions.shot(camera, via, hangar.position.lerp(_showcase_aim, t))
	camera.fov = lerpf(43.0, _showcase_fov, t)
	if amount >= 1.0: camera.transform = target


func _orbit_selection(amount: float, from: Transform3D, to: Transform3D) -> void:
	var start := from.origin - hangar.position
	var finish := to.origin - hangar.position
	var first := atan2(start.x, start.z)
	var last := atan2(finish.x, finish.z)
	var angle := lerp_angle(first, last, amount)
	var radius := lerpf(Vector2(start.x, start.z).length(), Vector2(finish.x, finish.z).length(), amount)
	# A chord cuts through the station when players quickly jump several bays.
	# Travel at the same orbital radius instead; retarget from the current shot.
	var at := hangar.position + Vector3(sin(angle) * radius, lerpf(start.y, finish.y, amount), cos(angle) * radius)
	camera.transform = Transform3D(from.basis.slerp(to.basis, amount), at)
	if amount >= 1.0: camera.transform = to


func _selection_seconds(from: Transform3D, to: Transform3D, retargeting: bool) -> float:
	var a := from.origin - hangar.position
	var b := to.origin - hangar.position
	var angle := absf(angle_difference(atan2(a.x, a.z), atan2(b.x, b.z)))
	var duration := selection_duration * clampf(angle / (TAU / float(models.size())), 0.35, 1.75)
	return maxf(0.08, duration * (0.60 if retargeting else 1.0))


func select_ship(index: int, immediate: bool = false) -> void:
	if models.is_empty(): return
	if selected_model != null and selected_model != models[index]: _set_thrust(0.0)
	selected_index = index
	selected_model = models[index]
	_fit_selection_frame()
	hangar.select(index)
	_set_thrust(0.12)
	var retargeting := camera_tween != null and camera_tween.is_running()
	if camera_tween != null: camera_tween.kill()
	if phase != Phase.SHIP_SELECTION: return
	if not hangar.visible: _show_hangar()
	if immediate or reduced_motion():
		_settle_selection_camera()
	else:
		var from := camera.transform
		var to := _selection_pose()
		camera_tween = create_tween()
		var seconds := _selection_seconds(from, to, retargeting)
		camera_tween.tween_method(_orbit_selection.bind(from, to), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE) \
			.set_ease(Tween.EASE_OUT if retargeting else Tween.EASE_IN_OUT)
		camera_tween.parallel().tween_property(camera, "fov", _showcase_fov, seconds).set_trans(Tween.TRANS_SINE)
		# A viewport resize during the tween may have recomputed the fitting.
		camera_tween.tween_callback(_settle_selection_camera)


func _set_thrust(power: float) -> void:
	var model = selected_model.get_child(0)
	var state := Propulsion.Mode.STANDBY
	if phase == Phase.LAUNCHING:
		state = Propulsion.Mode.ACCELERATE
	model.propulsion.audio_gain_db = 15.0
	model.set_propulsion(state, power, 1.0 if _launch_audio else 0.0, true)


func depart() -> void:
	if phase != Phase.SHIP_SELECTION or selected_model == null: return
	phase = Phase.LAUNCHING
	if camera_tween != null: camera_tween.kill()
	_stop_tween()
	launch_shortened = reduced_motion()
	phase_tween = create_tween()
	if launch_shortened:
		phase_tween.tween_callback(_finish_departure)
		return

	var duration := launch_duration
	var start := selected_model.global_position
	# Hold the selected long-lens composition during engine start. Pan a
	# fixed tripod during departure, keeping the initial framing and lens;
	# never translate the camera along with the accelerating ship.
	_departure_camera = camera.transform
	var center := selected_model.to_global(_hull_bounds[selected_index].get_center())
	var aligned := Transform3D(Basis.IDENTITY, _departure_camera.origin).looking_at(center, Vector3.UP)
	_departure_framing = aligned.basis.inverse() * _departure_camera.basis
	phase_tween.tween_method(_set_thrust, 0.12, 0.48, duration * 0.143)
	phase_tween.tween_callback(_engage_engines)
	phase_tween.tween_method(hangar.launch_open, 0.0, 1.0, duration * 0.205).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	phase_tween.parallel().tween_method(_lift_departure.bind(start), 0.0, 1.0, duration * 0.205).set_trans(Tween.TRANS_SINE)
	phase_tween.parallel().tween_method(_set_thrust, 0.48, 0.72, duration * 0.205)
	phase_tween.tween_callback(func(): Sound.play(&"ship_departure", self))
	# Keep the longer visible departure and fade timing, scaling
	# proportionally for accelerated test/preview fixtures.
	var factor := duration / 8.65
	var travel := duration * 0.229 + 2.0 * factor
	var fade := duration * 0.065 + 1.0 * factor
	phase_tween.tween_method(_follow_departure.bind(start), 0.0, 1.0, travel + fade)
	phase_tween.parallel().tween_method(_set_thrust, 0.72, 0.92, travel)
	Transitions.tint(phase_tween.parallel(), curtain, Transitions.SKY, fade).set_delay(travel)
	# The drydock is already in orbit. Hand off under the same opaque cover
	# directly to the live map instead of showing a second ship-over-planet shot.
	phase_tween.tween_callback(_finish_departure)


func _engage_engines() -> void:
	Sound.play(&"map_arrival", self)
	_launch_audio = true
	_set_thrust(0.48)


func _lift_departure(amount: float, start: Vector3) -> void:
	var basis: Basis = hangar.berth_frame(selected_index).basis
	selected_model.global_position = start + basis * Vector3(0, 0, 1.3) * amount
	_track_departure()


func _follow_departure(amount: float, start: Vector3) -> void:
	# Preserve the 1.3-unit clamp-release pose, then double the
	# accelerating travel over the existing flight and fade duration.
	var track := 1.3 + 2.0 * (amount * 8.0 + amount * amount * 11.0)
	var basis: Basis = hangar.berth_frame(selected_index).basis
	# Continue smoothly along the open berth, without vertical lift.
	var at := start + basis * Vector3(0, 0, track)
	selected_model.global_position = at
	_track_departure()


func _track_departure() -> void:
	if phase != Phase.LAUNCHING: return
	var center := selected_model.to_global(_hull_bounds[selected_index].get_center())
	var aligned := Transform3D(Basis.IDENTITY, _departure_camera.origin).looking_at(center, Vector3.UP)
	# Keep the hull's original normalized screen anchor but let its apparent
	# size and the perspective on the dock change naturally with distance.
	aligned.basis *= _departure_framing
	camera.transform = aligned


func skip_departure() -> void:
	if phase != Phase.LAUNCHING or _departure_committed: return
	launch_shortened = true
	_stop_tween()
	_finish_departure()


func _finish_departure() -> void:
	if _departure_committed: return
	_departure_committed = true
	if is_instance_valid(selected_model):
		var model = selected_model.get_child(0)
		model.propulsion.stop_audio()
		model.set_propulsion(Propulsion.Mode.STANDBY, 0.04, 0.0, true)
	departure_finished.emit()


func _exit_tree() -> void:
	_stop_tween()
	if camera_tween != null: camera_tween.kill()
