extends CanvasLayer
## Developer-only preview. Uses the real battlefield, ship models and BattleEffects.
const Build = preload("res://scripts/build_profile.gd")
const Effects = preload("res://scripts/battle_effects.gd")
const Arena = preload("res://scenes/battlefield_3d.tscn")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")

var profile: Resource
var effects: Node
var effect_picker: OptionButton
var side_picker: OptionButton
var magnitude: SpinBox
var speed: OptionButton
var reduced: CheckButton
var audio: CheckButton
var replay: Button
var sequence_button: Button
var back: Button
var sequence: Tween
var previous_focus: WeakRef
var back_quits := true
var owns_back := false


func _ready() -> void:
	if not Build.developer_tools():
		queue_free()
		return
	effect_picker = OptionButton.new()
	side_picker = OptionButton.new()
	magnitude = SpinBox.new()
	speed = OptionButton.new()
	reduced = CheckButton.new()
	audio = CheckButton.new()
	replay = Button.new()
	sequence_button = Button.new()
	back = Button.new()
	layer = 223
	var owner := get_viewport().gui_get_focus_owner()
	if owner != null: previous_focus = weakref(owner)
	back_quits = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	owns_back = true
	var shade := ColorRect.new()
	shade.color = Color("08131f")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	shade.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	shade.resized.connect(_fit.bind(shade, margin))
	var column := VBoxContainer.new()
	margin.add_child(column)
	var heading := Label.new()
	heading.text = "Combat Presentation Lab"
	heading.add_theme_font_override("font", Style.DISPLAY_FONT)
	heading.add_theme_font_size_override("font_size", 28)
	column.add_child(heading)

	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	container.add_child(viewport)
	var field := Arena.instantiate()
	var enemy: Resource = Ships.PLAYERS[1]
	for candidate in Ships.ENEMIES:
		if candidate.model_scene != null:
			enemy = candidate
			break
	for entry in [["PlayerShip", profile if profile != null else Ships.PLAYERS[0]], ["EnemyShip", enemy]]:
		var fallback: Node3D = field.get_node(entry[0])
		if entry[1].model_scene == null: continue
		var ship: Node3D = entry[1].model_scene.instantiate()
		ship.name = entry[0]
		ship.transform = Transform3D(fallback.basis.orthonormalized(), fallback.position) * ship.transform
		field.remove_child(fallback)
		fallback.free()
		field.add_child(ship)
	viewport.add_child(field)
	var camera := field.get_node("Camera3D") as Camera3D
	camera.position = Vector3(0.5, 3.4, 15.0)
	camera.look_at(Vector3(0.5, 0.0, 0.0))
	camera.fov = 47.0
	effects = Effects.new()
	effects.preview_vfx = true
	field.add_child(effects)

	var controls := HFlowContainer.new()
	column.add_child(controls)
	effect_picker.add_item("Weapon sequence")
	effect_picker.set_item_metadata(0, &"beam")
	for key in Effects.FeedbackProfile.CUES:
		effect_picker.add_item(String(key).replace("_", " ").capitalize())
		effect_picker.set_item_metadata(effect_picker.item_count - 1, key)
	_setup_control(controls, effect_picker, "Effect")
	side_picker.add_item("Player ship")
	side_picker.add_item("Enemy ship")
	_setup_control(controls, side_picker, "Ship")
	magnitude.min_value = 1
	magnitude.max_value = 99
	magnitude.value = 12
	_setup_control(controls, magnitude, "Magnitude")
	for caption in ["0.5×", "1×", "1.5×", "2×"]: speed.add_item(caption)
	speed.select(1)
	_setup_control(controls, speed, "Speed")
	reduced.text = "Reduced motion"
	_setup_control(controls, reduced, reduced.text)
	audio.text = "Audio preview"
	audio.button_pressed = true
	_setup_control(controls, audio, audio.text)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	for entry in [[replay, "Replay", _preview], [sequence_button, "Combined sequence", _combined], [back, "Return", _close]]:
		var button: Button = entry[0]
		button.text = entry[1]
		button.pressed.connect(entry[2])
		_setup_control(actions, button, button.text)
	_fit(shade, margin)
	replay.grab_focus()


func _fit(shade: Control, margin: MarginContainer) -> void:
	var insets := Layout.safe_insets(shade)
	for index in 4:
		margin.add_theme_constant_override("margin_" + ["left", "top", "right", "bottom"][index], 10 + roundi(insets[index]))
	var metrics = Metrics.from_control(shade)
	for control in [effect_picker, side_picker, magnitude, speed, reduced, audio, replay, sequence_button, back]:
		control.custom_minimum_size.y = metrics.action_height(44)
		control.add_theme_font_size_override("font_size", metrics.font_pixels(18, 13))
	magnitude.get_line_edit().add_theme_font_size_override("font_size", metrics.font_pixels(18, 13))


func _setup_control(parent: Control, control: Control, caption: String) -> void:
	control.custom_minimum_size.y = 48
	control.accessibility_name = caption
	control.tooltip_text = caption
	if control is Button: Style.action(control)
	parent.add_child(control)


func _start() -> String:
	if sequence != null: sequence.kill()
	effects.cancel_preview()
	effects.feedback_speed = [0.5, 1.0, 1.5, 2.0][speed.selected]
	effects.reduced_override = int(reduced.button_pressed)
	return "player" if side_picker.selected == 0 else "enemy"


func _preview() -> void:
	var side := _start()
	var kind: StringName = effect_picker.get_selected_metadata()
	if kind == &"beam": _weapon(side)
	else: effects.present_feedback(kind, side, int(magnitude.value), audio.button_pressed)


func _weapon(side: String) -> void:
	var shot: Tween = effects._play_direct_damage(side, Effects.BEAM_SECONDS, false, audio.button_pressed)
	if shot != null: shot.set_speed_scale(effects.feedback_speed)


func _combined() -> void:
	var side := _start()
	var target := "enemy" if side == "player" else "player"
	var strength := int(magnitude.value)
	_weapon(side)
	sequence = create_tween().set_speed_scale(effects.feedback_speed)
	sequence.tween_interval(Effects.BEAM_SECONDS)
	sequence.tween_callback(effects.present_feedback.bind(&"shield_break", target, strength, audio.button_pressed))
	sequence.tween_callback(effects.present_feedback.bind(&"hull_hit", target, maxi(1, strength >> 1), audio.button_pressed))
	sequence.tween_interval(0.35)
	sequence.tween_callback(effects.present_feedback.bind(&"repair", target, strength, audio.button_pressed))
	sequence.tween_callback(effects.present_feedback.bind(&"shield_restore", target, strength, audio.button_pressed))


func _close() -> void:
	_restore_back()
	if previous_focus != null:
		var owner: Control = previous_focus.get_ref()
		if is_instance_valid(owner) and owner.is_visible_in_tree(): owner.grab_focus()
	queue_free()


func _restore_back() -> void:
	if not owns_back: return
	owns_back = false
	get_tree().quit_on_go_back = back_quits


func _exit_tree() -> void:
	_restore_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()
