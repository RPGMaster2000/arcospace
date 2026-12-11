extends CanvasLayer
## Developer-only preview. Uses the real battlefield, ship models and BattleEffects.
const Build = preload("res://scripts/build_profile.gd")
const Effects = preload("res://scripts/battle_effects.gd")
const Stage = preload("res://scripts/presentation/presentation_stage.gd")
const Console = preload("res://scripts/ui/developer_combat_console.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")

const ColdOrbit = preload("res://resources/presentation/lighting/cold_orbit.tres")
const Stage02Lighting = preload("res://resources/presentation/lighting/deep_space.tres")
const RoseNebula = preload("res://resources/presentation/backdrops/rose_nebula.tres")
const MATERIAL_PREVIEWS: Array[BaseMaterial3D] = [null, null,
	preload("res://resources/presentation/materials/painted_armour.tres"),
	preload("res://resources/presentation/materials/salvaged_armour.tres"),
	preload("res://resources/presentation/materials/exposed_metal.tres"),
	preload("res://resources/presentation/materials/emissive_technology.tres"),
	preload("res://resources/presentation/materials/industrial_panels.tres")]
const HDRIS := [null,
	preload("res://third_party/poly_haven/lighting/studio_small_04_256.exr"),
	preload("res://third_party/poly_haven/lighting/studio_small_06_256.exr"),
	preload("res://third_party/poly_haven/lighting/ferndale_studio_04_256.exr")]

var profile: Resource
var stage: Stage
var console: CanvasLayer
var preview_seconds: SpinBox
var _settings: TabContainer
var _audition: AudioStreamPlayer
var _stage_viewport: SubViewport
var _refresh_ship_controls: Callable
var _refresh_surface_controls: Callable
var effects: Node:
	get: return stage.effects if is_instance_valid(stage) else null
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
	var header := HFlowContainer.new()
	column.add_child(header)
	var heading := Label.new()
	heading.text = "Presentation Lab"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_override("font", Style.DISPLAY_FONT)
	heading.add_theme_font_size_override("font_size", 28)
	header.add_child(heading)
	var customize := Button.new()
	customize.text = "Stage & Audio"
	customize.pressed.connect(func(): _settings.visible = not _settings.visible)
	_setup_control(header, customize, customize.text)
	var battle := Button.new()
	battle.text = "Combat Bench"
	battle.pressed.connect(open_console)
	_setup_control(header, battle, battle.text)

	var stage_row := HBoxContainer.new()
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(stage_row)
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.custom_minimum_size = Vector2(220, 100)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_row.add_child(container)
	_stage_viewport = SubViewport.new()
	_stage_viewport.own_world_3d = true
	container.add_child(_stage_viewport)
	stage = Stage.new()
	stage.profiles.assign([profile if profile != null else Ships.PLAYERS[0], Console.BENCHMARK_ENEMY])
	_stage_viewport.add_child(stage)

	_settings = TabContainer.new()
	_settings.custom_minimum_size.x = 280
	stage_row.add_child(_settings)
	_build_stage_controls()
	_build_lighting_controls()
	_build_surface_controls()
	_build_audio_controls()
	_settings.hide()

	var controls := HFlowContainer.new()
	column.add_child(controls)
	for key: StringName in stage.registry:
		effect_picker.add_item(String(key).replace("_", " ").capitalize())
		effect_picker.set_item_metadata(effect_picker.item_count - 1, key)
		if key == &"beam": effect_picker.select(effect_picker.item_count - 1)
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
	reduced.button_pressed = Effects.Preferences.ui_motion() == 0
	_setup_control(controls, reduced, reduced.text)
	audio.text = "Audio preview"
	audio.button_pressed = true
	_setup_control(controls, audio, audio.text)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	for entry in [[replay, "Replay", _preview], [sequence_button, "Combined sequence", _combined],
			[Button.new(), "Stop", _start], [back, "Return", _close]]:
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
	stage.prepare_playback()
	effects.feedback_speed = [0.5, 1.0, 1.5, 2.0][speed.selected]
	effects.reduced_override = int(reduced.button_pressed)
	return "player" if side_picker.selected == 0 else "enemy"


func _preview() -> void:
	var side := _start()
	var kind: StringName = effect_picker.get_selected_metadata()
	stage.play(kind, _options(side))


func _weapon(side: String) -> void:
	stage.play(&"beam", _options(side))


func _combined() -> void:
	var side := _start()
	var target := "enemy" if side == "player" else "player"
	var strength := int(magnitude.value)
	_weapon(side)
	sequence = create_tween().set_speed_scale(effects.feedback_speed)
	sequence.tween_interval(float(preview_seconds.value) if preview_seconds.value > 0 else Effects.BEAM_SECONDS)
	sequence.tween_callback(effects.present_feedback.bind(&"shield_break", target, strength, audio.button_pressed))
	sequence.tween_callback(effects.present_feedback.bind(&"hull_hit", target, maxi(1, strength >> 1), audio.button_pressed))
	sequence.tween_interval(0.35)
	sequence.tween_callback(effects.present_feedback.bind(&"repair", target, strength, audio.button_pressed))
	sequence.tween_callback(effects.present_feedback.bind(&"shield_restore", target, strength, audio.button_pressed))


func _close() -> void:
	if is_instance_valid(console):
		remove_child(console)
		console.queue_free()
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
	if not is_instance_valid(console) and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _options(side: String) -> Dictionary:
	return {"side": side, "magnitude": int(magnitude.value), "seconds": preview_seconds.value,
		"speed": effects.feedback_speed, "reduced": effects.reduced_override, "audio": audio.button_pressed}


func open_console() -> void:
	if not Build.developer_tools() or is_instance_valid(console): return
	_start()
	_audition.stop()
	_stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	console = Console.new()
	console.tree_exited.connect(func():
		if not is_inside_tree() or is_queued_for_deletion(): return
		stage.process_mode = Node.PROCESS_MODE_INHERIT
		_stage_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE)
	add_child(console)


func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list


func _number(parent: Control, caption: String, value: float, maximum: float, step: float) -> SpinBox:
	var label := Label.new()
	label.text = caption
	parent.add_child(label)
	var control := SpinBox.new()
	control.max_value = maximum
	control.step = step
	control.set_value_no_signal(value)
	_setup_control(parent, control, caption)
	return control


func _choice(parent: Control, caption: String, names: Array) -> OptionButton:
	var control := OptionButton.new()
	for title in names: control.add_item(title)
	_setup_control(parent, control, caption)
	return control


func _build_stage_controls() -> void:
	var list := _tab("Stage")
	for index in 2:
		var library: Array = Ships.PLAYERS if index == 0 else Ships.ENEMIES
		var selector := _choice(list, "Player vessel" if index == 0 else "Enemy vessel",
			library.map(func(ship): return ship.ship_name))
		selector.select(maxi(0, library.find(stage.profiles[index])))
		selector.item_selected.connect(func(selected):
			_start()
			stage.profiles[index] = library[selected]
			stage.rebuild(true)
			_refresh_ship_controls.call()
			_refresh_surface_controls.call())
	var view := _choice(list, "Camera angle", ["Wide angle", "Player detail", "Enemy detail", "Overhead",
		"Rear quarter", "Low approach", "Telephoto", "Confrontation"])
	view.item_selected.connect(func(i): stage.view_from(i))
	var shield := _number(list, "Shield strength", stage.ship_for("player").shield_strength, 100, 1)
	shield.value_changed.connect(func(value): stage.ship_for(_selected_side()).set_shield_strength(int(value)))
	var hull := _number(list, "Visible Hull", stage.ship_for("player").hull_strength, 100, 1)
	hull.value_changed.connect(func(value): stage.ship_for(_selected_side()).set_hull_strength(int(value)))
	var color := ColorPickerButton.new()
	color.color = stage.ship_for("player").base_color
	color.edit_alpha = false
	color.color_changed.connect(func(tint): stage.ship_for(_selected_side()).set_hull_color(tint))
	_setup_control(list, color, "Preview Hull tint")
	_refresh_ship_controls = func():
		var ship = stage.ship_for(_selected_side())
		shield.set_value_no_signal(ship.shield_strength)
		hull.set_value_no_signal(ship.hull_strength)
		color.color = ship.base_color
	side_picker.item_selected.connect(func(_index): _refresh_ship_controls.call())
	_refresh_ship_controls.call()
	preview_seconds = _number(list, "Effect seconds (0 = authored)", 0, 5, 0.05)
	var reset := Button.new()
	reset.text = "Reset stage"
	reset.pressed.connect(func():
		_start()
		stage.rebuild(true)
		stage.view_from(0)
		view.select(0)
		_refresh_ship_controls.call()
		_refresh_surface_controls.call())
	_setup_control(list, reset, reset.text)


func _build_lighting_controls() -> void:
	var list := _tab("Lighting")
	var profiles := [null, Stage02Lighting, stage.default_lighting, ColdOrbit]
	var preset := _choice(list, "Lighting profile", ["Original authored lighting", "Deep Space · Stage 02",
		stage.default_lighting.title, ColdOrbit.title])
	var reset := Button.new()
	reset.text = "Restore original lighting"
	_setup_control(list, reset, reset.text)
	var hdri := _choice(list, "Reflection environment",
		["No HDRI", "Studio Small 04", "Studio Small 06", "Ferndale Studio 04"])
	var reflection := _number(list, "Reflection energy", 0.4, 2, 0.01)
	var yaw := _number(list, "Reflection yaw", 0, 180, 1)
	yaw.min_value = -180
	var update_reflection := func(_value):
		stage.lighting.set_panorama(HDRIS[hdri.selected], reflection.value, yaw.value)
	hdri.item_selected.connect(update_reflection)
	reflection.value_changed.connect(update_reflection)
	yaw.value_changed.connect(update_reflection)

	var key_sync := _lamp_controls(list, "Key", func(): return stage.sun)
	var fill_sync := _lamp_controls(list, "Fill", func(): return stage.fill)
	var shadows := CheckButton.new()
	shadows.text = "Key shadows"
	shadows.toggled.connect(func(enabled): stage.sun.shadow_enabled = enabled)
	_setup_control(list, shadows, shadows.text)
	var ambient := _number(list, "Ambient energy", 0.0, 2, 0.01)
	ambient.value_changed.connect(func(value): stage.environment.ambient_light_energy = value)
	var ambient_color := ColorPickerButton.new()
	ambient_color.edit_alpha = false
	ambient_color.color_changed.connect(func(color): stage.environment.ambient_light_color = color)
	_setup_control(list, ambient_color, "Ambient tint")
	var exposure := _number(list, "Exposure", 1.0, 2.0, 0.05)
	exposure.min_value = 0.25
	exposure.value_changed.connect(func(value): stage.environment.tonemap_exposure = value)
	var tone := _choice(list, "Tonemap", ["Linear", "Reinhard", "Filmic", "ACES", "AgX"])
	tone.disabled = not stage.LightingRig.supports_hdr_post()
	tone.item_selected.connect(func(index): stage.environment.tonemap_mode = index)
	var glow := CheckButton.new()
	glow.text = "Highlight glow"
	glow.disabled = not stage.LightingRig.supports_hdr_post()
	glow.toggled.connect(func(enabled): stage.lighting.set_glow(enabled))
	_setup_control(list, glow, glow.text)
	var glow_strength: SpinBox
	if stage.LightingRig.supports_hdr_post():
		glow_strength = _number(list, "Highlight glow intensity", 0, 1, 0.05)
		glow_strength.value_changed.connect(func(value): stage.environment.glow_intensity = value)
	var refresh := func():
		var environment: Environment = stage.environment
		var reflected = environment.sky.sky_material if environment.sky != null else null
		hdri.select(maxi(0, HDRIS.find(reflected.panorama)) if reflected is PanoramaSkyMaterial else 0)
		reflection.set_value_no_signal(reflected.energy_multiplier if reflected is PanoramaSkyMaterial else 0.4)
		yaw.set_value_no_signal(rad_to_deg(environment.sky_rotation.y) if reflected != null else 0.0)
		key_sync.call()
		fill_sync.call()
		shadows.set_pressed_no_signal(stage.sun.shadow_enabled)
		ambient.set_value_no_signal(environment.ambient_light_energy)
		ambient_color.color = environment.ambient_light_color
		exposure.set_value_no_signal(environment.tonemap_exposure)
		tone.select(environment.tonemap_mode)
		glow.set_pressed_no_signal(environment.glow_enabled)
		if glow_strength != null: glow_strength.set_value_no_signal(environment.glow_intensity)
	preset.select(maxi(0, profiles.find(stage.selected_lighting)))
	preset.item_selected.connect(func(index):
		stage.select_lighting(profiles[index])
		refresh.call())
	reset.pressed.connect(func():
		stage.select_lighting(null)
		preset.select(0)
		refresh.call())
	refresh.call()


func _build_surface_controls() -> void:
	var list := _tab("Surfaces")
	var titles := ["Original spacecraft materials", "Authored spacecraft finishes"]
	for material in MATERIAL_PREVIEWS.slice(2): titles.append(material.resource_name)
	var preset := _choice(list, "Material preset", titles)
	var roughness := _number(list, "Roughness", 0, 1, 0.01)
	var metallic := _number(list, "Metalness", 0, 1, 0.01)
	var normal := _number(list, "Normal strength", 0, 2, 0.01)
	roughness.tooltip_text = "Scales the roughness map when the finish uses a packed texture."
	metallic.tooltip_text = "Scales the metalness map when the finish uses a packed texture."
	var emission := _number(list, "Emission energy", 0, 3, 0.05)
	var tint := ColorPickerButton.new()
	tint.edit_alpha = false
	_setup_control(list, tint, "Emission color")
	for control in [[roughness, &"roughness"], [metallic, &"metallic"], [normal, &"normal_scale"]]:
		var property: StringName = control[1]
		control[0].value_changed.connect(func(value): stage.edit_surface(side_picker.selected, property, value))
	emission.value_changed.connect(func(value):
		stage.edit_surface(side_picker.selected, &"emission_enabled", value > 0)
		stage.edit_surface(side_picker.selected, &"emission_energy_multiplier", value))
	tint.color_changed.connect(func(value): stage.edit_surface(side_picker.selected, &"emission", value))
	_refresh_surface_controls = func():
		var side := maxi(0, side_picker.selected)
		var preview := stage.material_previews[side]
		preset.select(MATERIAL_PREVIEWS.find(preview) if preview != null else int(stage.revised_surfaces[side]))
		var material: BaseMaterial3D = stage.ship_for(_selected_side()).hull_material
		roughness.set_value_no_signal(1.0 if material is ORMMaterial3D else material.roughness)
		metallic.set_value_no_signal(1.0 if material is ORMMaterial3D else material.metallic)
		normal.set_value_no_signal(material.normal_scale if material.normal_enabled else 0)
		normal.editable = material.normal_enabled
		emission.set_value_no_signal(material.emission_energy_multiplier if material.emission_enabled else 0)
		tint.color = material.emission
	preset.item_selected.connect(func(index):
		_start()
		stage.select_surfaces(side_picker.selected, index == 1, MATERIAL_PREVIEWS[index])
		_refresh_surface_controls.call())
	side_picker.item_selected.connect(func(_index): _refresh_surface_controls.call())
	var backdrops := [null, stage.default_backdrop, RoseNebula]
	var sky := _choice(list, "Backdrop", ["Original galaxy", stage.default_backdrop.title, RoseNebula.title])
	sky.select(maxi(0, backdrops.find(stage.selected_backdrop)))
	sky.item_selected.connect(func(index): stage.select_backdrop(backdrops[index]))
	var reset := Button.new()
	reset.text = "Reset surfaces and backdrop"
	reset.pressed.connect(func():
		_start()
		for side in 2: stage.select_surfaces(side, true)
		stage.select_backdrop(stage.default_backdrop)
		sky.select(1)
		_refresh_surface_controls.call())
	_setup_control(list, reset, reset.text)
	_refresh_surface_controls.call()


func _lamp_controls(list: VBoxContainer, title: String, get_light: Callable) -> Callable:
	var heading := _number(list, title + " azimuth", 0, 360, 1)
	heading.value_changed.connect(func(value): get_light.call().rotation_degrees.y = value)
	var elevation := _number(list, title + " elevation", 0, 90, 1)
	elevation.min_value = -90
	elevation.value_changed.connect(func(value): get_light.call().rotation_degrees.x = -value)
	var color := ColorPickerButton.new()
	color.edit_alpha = false
	color.color_changed.connect(func(tint): get_light.call().light_color = tint)
	_setup_control(list, color, title + " color")
	var energy := _number(list, title + " energy", 0, 6, 0.05)
	energy.value_changed.connect(func(value): get_light.call().light_energy = value)
	return func():
		var light: DirectionalLight3D = get_light.call()
		heading.set_value_no_signal(fposmod(light.rotation_degrees.y, 360.0))
		elevation.set_value_no_signal(-light.rotation_degrees.x)
		color.color = light.light_color
		energy.set_value_no_signal(light.light_energy)


func _selected_side() -> String:
	return "enemy" if side_picker.selected == 1 else "player"


func _build_audio_controls() -> void:
	var list := _tab("Audio")
	_audition = AudioStreamPlayer.new()
	_audition.bus = &"SFX"
	add_child(_audition)
	var sound = get_node("/root/Sfx")
	var events: Array = sound.catalog.events.filter(func(event): return event.enabled and not event.streams.is_empty())
	var picker := _choice(list, "Sound event", events.map(func(event): return String(event.event_id)))
	var variant := OptionButton.new()
	_setup_control(list, variant, "Sound variant")
	var configure_variant := func(index: int):
		variant.clear()
		for i in events[index].streams.size(): variant.add_item("Variant %d" % (i + 1))
	picker.item_selected.connect(configure_variant)
	if not events.is_empty(): configure_variant.call(0)
	var gain := _number(list, "Trim dB", 0, 12, 0.5)
	gain.min_value = -24
	var pitch := _number(list, "Pitch multiplier", 1, 2, 0.05)
	pitch.min_value = 0.25
	var listen := Button.new()
	listen.text = "Audition"
	listen.disabled = events.is_empty()
	listen.pressed.connect(func():
		_audition.stop()
		var event = events[picker.selected]
		_audition.stream = sound.one_shot(event.streams[variant.selected])
		_audition.volume_db = event.volume_db + gain.value
		_audition.pitch_scale = event.pitch_scale * pitch.value
		if _audition.stream != null: _audition.play())
	_setup_control(list, listen, listen.text)
	var stop := Button.new()
	stop.text = "Stop"
	stop.pressed.connect(_audition.stop)
	_setup_control(list, stop, stop.text)
