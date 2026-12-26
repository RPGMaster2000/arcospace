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
const WorldPreview = preload("res://scripts/presentation/world/world_preview.gd")
const CardSources = preload("res://scripts/expedition/faction_doctrines.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const ShipState = preload("res://scripts/combat/ship_combat_state.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")

const ColdOrbit = preload("res://resources/presentation/lighting/cold_orbit.tres")
const Stage02Lighting = preload("res://resources/presentation/lighting/deep_space.tres")
const AurelineLight = preload("res://resources/presentation/lighting/aureline.tres")
const UmberLight = preload("res://resources/presentation/lighting/umber.tres")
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
var _refresh_lighting_controls: Callable
var _camera_picker: OptionButton
var _reset_audition_controls: Callable
var _weapon_variant: OptionButton
var _weapon_target: OptionButton
var _weapon_tint: ColorPickerButton
var _weapon_scale: SpinBox
var _weapon_budget: SpinBox
var _weapon_compact: CheckButton
var _weapon_audio: OptionButton
var _weapon_gain: SpinBox
var _weapon_card: OptionButton
var _weapon_upgrade: OptionButton
var _weapon_style: OptionButton
var _weapon_readout: Label
var _weapon_stats: Label
var _stats_age := 0.0
var world_preview: WorldPreview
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
	_build_environment_controls()
	_build_camera_controls()
	_build_audio_controls()
	_build_combat_controls()
	_build_propulsion_controls()
	_build_shield_controls()
	_build_world_controls()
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
	_restore_combat_preview()
	stage.prepare_playback()
	effects.feedback_speed = [0.5, 1.0, 1.5, 2.0][speed.selected]
	effects.reduced_override = int(reduced.button_pressed)
	return "player" if side_picker.selected == 0 else "enemy"


func _preview() -> void:
	var side := _start()
	if _weapon_card.selected > 0 or _weapon_style.selected > 0:
		_preview_profile(side)
		return
	var kind: StringName = effect_picker.get_selected_metadata()
	stage.play(kind, _options(side))


func _preview_profile(side: String) -> void:
	var card := _weapon_card.get_selected_metadata() as Resource
	if card != null: card = card.with_upgrade(_weapon_upgrade.selected)
	var style := Weapons.styles.get(_weapon_style.get_selected_metadata()) as Effects.Weapon.Style
	if style == null: style = Weapons.for_card(card)
	var options := _options(side)
	options.style = style
	options.family = style.family
	options.preview_contact = true
	var target_side := "enemy" if side == "player" else "player"
	var cue: StringName = style.cue
	var utility := style.delivery in ["local", "field", "transfer"]
	if card != null:
		var result := _sample_card(card, side, options.intercept)
		utility = not result.get("damage", {}).get("direct_damage", 0) > 0
		if not utility:
			options.intercept = result.damage.get("direct_absorption", 0) > 0
			if options.variant == "stage10" or style.delivery == "local":
				options.family = Effects.FeedbackProfile.weapon_family(card)
				options.style = null
		elif not result.is_empty():
			var source: Dictionary = result.actor
			var target: Dictionary = result.target
			if target.shields < result.target_shields:
				cue = &"shield_hit"
			elif source.hull > result.source_hull:
				cue = &"repair"
			elif source.shields > result.source_shields:
				cue = &"shield_restore"
	_weapon_readout.text = "%s · %s\n%s" % [card.card_name if card != null else style.title,
		"Resolved feedback" if utility else "Discharge and contact", style.source]
	if utility:
		options.cue = cue if cue != &"" else &"command"
		if options.cue in [&"shield_hit", &"disruption", &"transfer"]: options.side = target_side
		if options.variant == "stage10": options.style = null
		stage.play(&"weapon_utility", options)
	else:
		stage.play(&"weapon_profile", options)


func _sample_card(card: Resource, side: String, intercept: bool) -> Dictionary:
	var actor := ShipState.new()
	var target := ShipState.new()
	var index := 0 if side == "player" else 1
	actor.configure_profile(stage.profiles[index])
	target.configure_profile(stage.profiles[1 - index])
	actor.hull = maxi(1, actor.hull_capacity * 2 / 3)
	actor.set(card.family, maxi(int(actor.get(card.family)), card.payable_cost()))
	if not intercept: target.shields = 0
	var possibilities := Forecast.predict(card, actor.snapshot(), target.snapshot())
	if possibilities.outcomes.is_empty(): return {}
	var sample: Dictionary = possibilities.outcomes[0]
	sample.source_hull = actor.hull
	sample.source_shields = actor.shields
	sample.target_shields = target.shields
	return sample


func _process(delta: float) -> void:
	if not is_instance_valid(_weapon_stats) or not _weapon_stats.is_visible_in_tree() or not is_instance_valid(effects): return
	_stats_age += delta
	if _stats_age < 0.25: return
	_stats_age = 0.0
	var draws: int = _stage_viewport.get_render_info(SubViewport.RENDER_INFO_TYPE_VISIBLE, SubViewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	_weapon_stats.text = "%d draws   ·   %d live weapon/impact roots" % [draws, effects.imported_nodes.size()]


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
		console._close()
		remove_child(console)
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
	var result := {"side": side, "magnitude": int(magnitude.value), "seconds": preview_seconds.value,
		"speed": effects.feedback_speed, "reduced": effects.reduced_override, "audio": audio.button_pressed,
		"variant": ["default", "stage10", "original"][_weapon_variant.selected],
		"intercept": _weapon_target.selected == 0, "scale": _weapon_scale.value,
		"budget": int(_weapon_budget.value), "compact": _weapon_compact.button_pressed, "gain": _weapon_gain.value}
	if _weapon_tint.color.a > 0.0: result.color = _weapon_tint.color
	if _weapon_audio.selected > 0: result.audio_event = _weapon_audio.get_selected_metadata()
	return result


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


func _build_combat_controls() -> void:
	var panel := _tab("Combat VFX")
	_weapon_card = _choice(panel, "Card", ["Choose a card"])
	var cards: Array = CardSources.card_catalog().values()
	cards.sort_custom(func(a, b): return a.card_name.naturalnocasecmp_to(b.card_name) < 0)
	for card in cards:
		_weapon_card.add_item(card.card_name)
		_weapon_card.set_item_metadata(_weapon_card.item_count - 1, card)
		_weapon_card.set_item_tooltip(_weapon_card.item_count - 1, card.identity_key().get_file().get_basename())
	_weapon_upgrade = _choice(panel, "Card upgrade", ["Base card", "Upgrade +1", "Upgrade +2"])
	_weapon_card.item_selected.connect(func(index):
		var card := _weapon_card.get_item_metadata(index) as Resource
		for level in [1, 2]:
			_weapon_upgrade.set_item_disabled(level, card == null or level > mini(card.max_upgrades, card.upgrade_effects.size()))
		_weapon_upgrade.select(0)
		_weapon_style.select(0))
	_weapon_style = _choice(panel, "Weapon profile", ["Auto profile / selected effect"])
	for id in Weapons.styles:
		_weapon_style.add_item(Weapons.styles[id].title)
		_weapon_style.set_item_metadata(_weapon_style.item_count - 1, id)
	var buttons := HFlowContainer.new()
	panel.add_child(buttons)
	for title in ["Play selection", "Next profile", "Cancel playback"]:
		var button := Button.new()
		button.text = title
		_setup_control(buttons, button, title)
		match title:
			"Play selection": button.pressed.connect(_preview)
			"Next profile": button.pressed.connect(func():
				_weapon_card.select(0)
				_weapon_style.select(1 + _weapon_style.selected % (_weapon_style.item_count - 1))
				_preview())
			_: button.pressed.connect(func(): _start())
	_weapon_variant = OptionButton.new()
	for label in ["Expanded effects", "Stage 10 comparison", "Geometry-only plasma"]: _weapon_variant.add_item(label)
	_setup_control(panel, _weapon_variant, "Effect variant")
	_weapon_target = OptionButton.new()
	_weapon_target.add_item("Shield contact")
	_weapon_target.add_item("Hull contact")
	_setup_control(panel, _weapon_target, "Defender contact")
	_weapon_tint = ColorPickerButton.new()
	_weapon_tint.color = Color.TRANSPARENT
	_setup_control(panel, _weapon_tint, "Tint override, zero alpha uses family colour")
	_weapon_scale = _number(panel, "Discharge scale", 1.0, 2.0, 0.05)
	_weapon_scale.min_value = 0.35
	_weapon_budget = _number(panel, "Electrical branches", 6.0, 6.0, 1.0)
	_weapon_compact = CheckButton.new()
	_weapon_compact.text = "Compact effects"
	_weapon_compact.button_pressed = OS.has_feature("android")
	_setup_control(panel, _weapon_compact, _weapon_compact.text)
	_weapon_audio = OptionButton.new()
	_weapon_audio.add_item("Family sound")
	for family: StringName in Effects.Weapon.FAMILIES:
		_weapon_audio.add_item(String(family).replace("_", " ").capitalize())
		_weapon_audio.set_item_metadata(_weapon_audio.item_count - 1, Effects.Weapon.projectile_sound(family))
	_setup_control(panel, _weapon_audio, "Discharge audio")
	_weapon_gain = _number(panel, "Discharge volume", 1.0, 1.0, 0.05)
	var glow := CheckButton.new()
	glow.text = "Highlight glow"
	_setup_control(panel, glow, glow.text)
	var apply_glow := func(_value: bool):
		stage.LightingRig.apply_highlight_glow(stage.environment, glow.button_pressed, _weapon_compact.button_pressed)
	glow.toggled.connect(apply_glow)
	_weapon_compact.toggled.connect(apply_glow)
	_weapon_readout = Label.new()
	_weapon_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_weapon_readout)
	_weapon_stats = Label.new()
	panel.add_child(_weapon_stats)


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


func _build_world_controls() -> void:
	var panel := _tab("World")
	var location := _choice(panel, "World presentation", WorldPreview.Views)
	var treatment := _choice(panel, "Structure detail", ["Revised", "Original"])
	var quality := _choice(panel, "Geometry quality", ["Platform default", "Full", "Compact"])
	var angle := _choice(panel, "World camera", ["Approach", "Low exterior", "High exterior"])
	var sky := _choice(panel, "World backdrop", WorldPreview.sky_names())
	var planet := CheckButton.new()
	planet.text = "Planet in background"
	planet.button_pressed = true
	_setup_control(panel, planet, planet.text)
	var height := _number(panel, "Planet vertical offset", 0.0, 3.0, 0.1)
	height.min_value = -3.0
	var ambient := CheckButton.new()
	ambient.text = "Ambient machinery"
	ambient.button_pressed = Effects.Preferences.ui_motion() > 0
	_setup_control(panel, ambient, ambient.text)
	var open_preview := func():
		if not is_instance_valid(world_preview):
			if sequence != null: sequence.kill()
			stage.prepare_playback()
			stage.hide()
			stage.process_mode = Node.PROCESS_MODE_DISABLED
			world_preview = WorldPreview.new()
			world_preview.ship_profile = stage.profiles[0]
			_stage_viewport.add_child(world_preview)
		var compact := quality.selected == 2 or (quality.selected == 0 and OS.has_feature("android"))
		world_preview.show_case(location.selected, {"revised": treatment.selected == 0,
			"compact": compact, "angle": angle.selected, "sky": sky.selected,
			"planet": planet.button_pressed, "planet_height": height.value,
			"motion": ambient.button_pressed and not reduced.button_pressed})
	var refresh := func(_value):
		if is_instance_valid(world_preview): open_preview.call()
	for choice in [location, treatment, quality, angle, sky]: choice.item_selected.connect(refresh)
	for toggle in [planet, ambient, reduced]: toggle.toggled.connect(refresh)
	height.value_changed.connect(refresh)
	for item in [["Preview World", open_preview], ["Audition departure / docking", func():
			open_preview.call()
			world_preview.play_travel(audio.button_pressed)], ["Restore combat stage", _restore_combat_preview]]:
		var button := Button.new()
		button.text = item[0]
		button.pressed.connect(item[1])
		_setup_control(panel, button, button.text)
	_settings.tab_changed.connect(func(index: int):
		if _settings.get_tab_control(index).name != "World": _restore_combat_preview())


func _restore_combat_preview() -> void:
	if not is_instance_valid(world_preview): return
	world_preview.hide()
	world_preview.process_mode = Node.PROCESS_MODE_DISABLED
	world_preview.queue_free()
	world_preview = null
	stage.show()
	stage.process_mode = Node.PROCESS_MODE_INHERIT
	stage.camera.make_current()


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
	_camera_picker = view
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
		_reset_audition_controls.call()
		_refresh_ship_controls.call()
		_refresh_surface_controls.call())
	_setup_control(list, reset, reset.text)


func _build_propulsion_controls() -> void:
	var list := _tab("Engines")
	var modes := ["Offline", "Standby", "Idle", "Maneuvering", "Sustained thrust", "Acceleration",
		"Deceleration", "FTL charge", "FTL departure", "Disrupted"]
	var state := _choice(list, "Operating state", modes)
	state.select(Stage.Propulsion.Mode.IDLE)
	var thrust := _number(list, "Thrust", 0.14, 1, 0.01)
	var engine := func(): return stage.ship_for(_selected_side()).propulsion
	var command := func():
		stage.audition_propulsion(_selected_side(), state.selected, thrust.value,
			audio.button_pressed, reduced.button_pressed)
	state.item_selected.connect(func(index):
		thrust.set_value_no_signal(Stage.Propulsion.REPRESENTATIVE_THRUST[index])
		command.call())
	thrust.value_changed.connect(func(_value): command.call())
	audio.toggled.connect(func(audible):
		var ship := stage.ship_for(_selected_side())
		if stage._boosted_ship == ship: ship.propulsion.audio_level = float(audible))
	reduced.toggled.connect(func(value): engine.call().reduced_override = int(value))
	var tint := ColorPickerButton.new()
	tint.color = Color.TRANSPARENT
	_setup_control(list, tint, "Exhaust color · zero alpha uses nozzle color")
	tint.color_changed.connect(func(color): engine.call().color_override = color)
	for spec in [["Length", "length_scale", 1.0, 3.0], ["Width", "width_scale", 1.0, 3.0],
			["Aperture brightness", "aperture_gain", 1.0, 4.0], ["Glow", "glow", 1.0, 3.0],
			["Pulse", "pulse_scale", 1.0, 3.0], ["Audio pitch", "audio_pitch", 1.0, 2.0],
			["Audio gain (dB)", "audio_gain_db", 0.0, 15.0]]:
		var control := _number(list, spec[0], spec[2], spec[3], 0.05)
		if spec[1] == "audio_gain_db": control.min_value = -45.0
		var property: String = spec[1]
		control.value_changed.connect(func(value): engine.call().set(property, value))
	var nozzle := _number(list, "Nozzle index (starting at 1)", 1, 20, 1)
	nozzle.min_value = 1
	var enabled := CheckButton.new()
	enabled.text = "Nozzle enabled"
	enabled.button_pressed = true
	_setup_control(list, enabled, enabled.text)
	var entry_for := func():
		var nozzles: Array = engine.call().nozzles
		var index := int(nozzle.value) - 1
		return nozzles[index] if index < nozzles.size() else null
	enabled.toggled.connect(func(value):
		var entry = entry_for.call()
		if entry != null: entry.preview_active = value)
	var axes: Array[SpinBox] = []
	for axis in 3:
		var offset := _number(list, "Nozzle offset " + "XYZ"[axis], 0.0, 1.0, 0.01)
		offset.min_value = -1.0
		axes.append(offset)
		offset.value_changed.connect(func(value):
			var entry = entry_for.call()
			if entry != null: entry.preview_offset[axis] = value)
	var refresh := func():
		var entry = entry_for.call()
		enabled.set_pressed_no_signal(entry != null and entry.preview_active)
		for axis in 3:
			axes[axis].set_value_no_signal(entry.preview_offset[axis] if entry != null else 0.0)
	nozzle.value_changed.connect(func(_value): refresh.call())
	side_picker.item_selected.connect(func(_index): refresh.call())


func _build_shield_controls() -> void:
	var list := _tab("Shields")
	var shell := CheckButton.new()
	shell.text = "Persistent shield comparison"
	_setup_control(list, shell, shell.text)
	shell.toggled.connect(func(checked): stage.ship_for(_selected_side()).persistent_shield_preview = checked)
	side_picker.item_selected.connect(func(_index):
		shell.set_pressed_no_signal(stage.ship_for(_selected_side()).persistent_shield_preview))
	var azimuth := _number(list, "Impact azimuth", 0, 180, 1)
	azimuth.min_value = -180
	azimuth.set_value_no_signal(stage.shield_azimuth)
	azimuth.value_changed.connect(func(value): stage.shield_azimuth = value)
	var elevation := _number(list, "Impact elevation", stage.shield_elevation, 89, 1)
	elevation.min_value = -89
	elevation.value_changed.connect(func(value): stage.shield_elevation = value)
	var modules := CheckButton.new()
	modules.text = "Physical shield emitters"
	list.add_child(modules)
	var interval := _number(list, "Sweep interval", 8.0, 15.0, 0.5)
	interval.min_value = 6.0
	var sweep := _number(list, "Sweep intensity", 0.56, 1.0, 0.05)
	var height := _number(list, "Emitter height", 0.0, 0.24, 0.01)
	height.min_value = -0.24
	var working_color := ColorPickerButton.new()
	working_color.color = Color("#3d9fff")
	_setup_control(list, working_color, "Online emitter color")
	var warning_color := ColorPickerButton.new()
	warning_color.color = Color("#f14939")
	_setup_control(list, warning_color, "Offline emitter color")
	var apply_identity := func():
		var ship = stage.ship_for(_selected_side())
		ship.configure_shield_identity(modules.button_pressed, not stage._reduced(), interval.value, sweep.value)
		if is_instance_valid(ship.shield_identity):
			ship.shield_identity.position.y = height.value
			ship.shield_identity.set_colors(working_color.color, warning_color.color)
	modules.toggled.connect(func(_value): apply_identity.call())
	for picker in [working_color, warning_color]:
		picker.color_changed.connect(func(_value): apply_identity.call())
	for field in [interval, sweep, height]:
		field.value_changed.connect(func(_value): apply_identity.call())
	for state in [["Online", 12], ["Depleted", 0], ["Restore", 12]]:
		var button := Button.new()
		button.text = state[0]
		_setup_control(list, button, "")
		button.pressed.connect(func():
			modules.set_pressed_no_signal(true)
			apply_identity.call()
			var ship = stage.ship_for(_selected_side())
			ship.set_shield_strength(state[1])
			if state[0] == "Restore": ship.animate_shield(stage._shield_animation(), 0.72, true))
	var tint := ColorPickerButton.new()
	tint.color = Color.TRANSPARENT
	_setup_control(list, tint, "Impact color · zero alpha uses shield tint")
	tint.color_changed.connect(func(color): stage.shield_impact_tint = color)
	_number(list, "Burst intensity", 1, 2, 0.05).value_changed.connect(
		func(value): stage.shield_burst_gain = value)
	var length := _number(list, "Effect seconds (0 = authored)", 0, 5, 0.05)
	for fixture in [["Normal impact", &"shield_hit"], ["Heavy impact", &"shield_heavy_impact"],
			["Consecutive impacts", &"shield_repeated_impacts"], ["Collapse", &"shield_collapse"],
			["Restoration", &"shield_restore"]]:
		var button := Button.new()
		button.text = fixture[0]
		var cue: StringName = fixture[1]
		button.pressed.connect(func():
			var side := _start()
			var options := _options(side)
			options.seconds = length.value
			stage.play(cue, options))
		_setup_control(list, button, button.text)


func _build_lighting_controls() -> void:
	var list := _tab("Lighting")
	var profiles := [null, Stage02Lighting, stage.default_lighting, ColdOrbit, AurelineLight, UmberLight]
	var preset := _choice(list, "Lighting profile", ["Original authored lighting", "Deep Space · Stage 02",
		stage.default_lighting.title, ColdOrbit.title, AurelineLight.title, UmberLight.title])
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
	_setup_control(list, glow, glow.text)
	var glow_quality := _choice(list, "Glow treatment", ["Full", "Compact"])
	var glow_strength := _number(list, "Highlight glow intensity", 0, 2, 0.05)
	var glow_threshold := _number(list, "Highlight threshold", 0.9, 2, 0.05)
	var apply_glow := func(enabled: bool):
		stage.LightingRig.apply_highlight_glow(stage.environment, enabled, glow_quality.selected == 1)
		glow_strength.set_value_no_signal(stage.environment.glow_intensity)
		glow_threshold.set_value_no_signal(stage.environment.glow_hdr_threshold)
	glow.toggled.connect(apply_glow)
	glow_quality.item_selected.connect(func(_index): apply_glow.call(glow.button_pressed))
	glow_strength.value_changed.connect(func(value): stage.environment.glow_intensity = value)
	glow_threshold.value_changed.connect(func(value): stage.environment.glow_hdr_threshold = value)
	var refresh := func():
		preset.select(maxi(0, profiles.find(stage.selected_lighting)))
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
		glow_strength.set_value_no_signal(environment.glow_intensity)
		glow_threshold.set_value_no_signal(environment.glow_hdr_threshold)
	_refresh_lighting_controls = refresh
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
	var reset := Button.new()
	reset.text = "Reset surfaces"
	reset.pressed.connect(func():
		_start()
		for side in 2: stage.select_surfaces(side, true)
		_refresh_surface_controls.call())
	_setup_control(list, reset, reset.text)
	_refresh_surface_controls.call()


func _build_environment_controls() -> void:
	var list := _tab("Environment")
	var arena := _choice(list, "Environment profile", ["Tarantula Reach", "Aureline Orbit", "Iris Veil", "Umber Belt", "Viridian Sea"])
	var sky := _choice(list, "Visible backdrop", ["Profile default", "Authored arena", "Tarantula · Stage 03", "Rose Nebula"])
	var scenic := CheckButton.new()
	scenic.text = "Cinematic treatment"
	_setup_control(list, scenic, scenic.text)
	var compact := CheckButton.new()
	compact.text = "2K backdrop preview"
	compact.set_pressed_no_signal(stage.compact_backdrop)
	_setup_control(list, compact, compact.text)
	var objects := CheckButton.new()
	objects.text = "Show scenery"
	objects.set_pressed_no_signal(true)
	_setup_control(list, objects, objects.text)
	objects.toggled.connect(stage.set_objects_visible)
	var yaw := _number(list, "Backdrop rotation", 0, 180, 1)
	yaw.min_value = -180
	var saturation := _number(list, "Saturation", 1, 2, 0.01)
	var contrast := _number(list, "Contrast", 1, 2, 0.01)
	var softness := _number(list, "Mip softness", 0, 3, 0.05)
	var clearance := _number(list, "Ship-lane attenuation", 0, 1, 0.01)
	var exposure := _number(list, "Backdrop exposure", 1, 2, 0.01)
	var stars := _number(list, "Stars", 1, 2, 0.01)
	var clouds := _number(list, "Nebula", 1, 2, 0.01)
	var tint := ColorPickerButton.new()
	tint.edit_alpha = false
	_setup_control(list, tint, "Backdrop tint")
	var anchored := _number(list, "Planet height", 0, 120, 1)
	anchored.min_value = -120
	var drift := _number(list, "Planet horizontal position", 0, 280, 1)
	drift.min_value = -280
	var apply_edits := func(_value):
		if stage.selected_backdrop == null: return
		var look = stage.selected_backdrop.duplicate()
		look.orientation.y = yaw.value
		look.tint = tint.color
		var grade := Vector4(saturation.value, contrast.value, softness.value, clearance.value)
		var energy := Vector3(exposure.value, stars.value, clouds.value)
		if scenic.button_pressed:
			look.scenic_grade = grade
			look.scenic_light = energy
		else:
			look.playable_grade = grade
			look.playable_light = energy
		stage.select_backdrop(look)
	for control in [yaw, saturation, contrast, softness, clearance, exposure, stars, clouds]:
		control.value_changed.connect(apply_edits)
	tint.color_changed.connect(apply_edits)
	var refresh := func():
		var look := stage.selected_backdrop
		var separated: bool = look != null and look.packed_stars
		var grade := Vector4(1, 1, 0, 0)
		var energy := Vector3.ONE
		if look != null:
			grade = look.scenic_grade if scenic.button_pressed else look.playable_grade
			energy = look.scenic_light if scenic.button_pressed else look.playable_light
		for control: SpinBox in [saturation, contrast, softness, clearance, exposure, stars, clouds]:
			control.editable = separated
		compact.disabled = not separated
		yaw.editable = look != null
		tint.disabled = look == null
		tint.color = look.tint if look != null else Color.WHITE
		yaw.set_value_no_signal(look.orientation.y if look != null else 0)
		saturation.set_value_no_signal(grade.x)
		contrast.set_value_no_signal(grade.y)
		softness.set_value_no_signal(grade.z)
		clearance.set_value_no_signal(grade.w)
		exposure.set_value_no_signal(energy.x)
		stars.set_value_no_signal(energy.y)
		clouds.set_value_no_signal(energy.z)
		var planet := stage.environment_look.planet()
		anchored.editable = planet != null
		drift.editable = planet != null
		anchored.set_value_no_signal(planet.position.y if planet != null else 0)
		drift.set_value_no_signal(planet.position.x if planet != null else 0)
	anchored.value_changed.connect(func(value):
		var planet := stage.environment_look.planet()
		if planet != null: planet.position.y = value)
	drift.value_changed.connect(func(value):
		var planet := stage.environment_look.planet()
		if planet != null: planet.position.x = value)
	scenic.toggled.connect(func(enabled):
		stage.environment_look.transition(stage, enabled, not reduced.button_pressed)
		refresh.call())
	compact.toggled.connect(func(enabled):
		stage.compact_backdrop = enabled
		stage.select_backdrop(stage.selected_backdrop))
	sky.item_selected.connect(func(index):
		var authored := stage.environment_look.profile
		var looks := [authored.backdrop if authored != null else stage.default_backdrop, null, stage.default_backdrop, RoseNebula]
		stage.select_backdrop(looks[index])
		refresh.call())
	var reset := Button.new()
	reset.text = "Restore profile defaults"
	_setup_control(list, reset, reset.text)
	var refresh_scene := func():
		sky.select(0)
		scenic.set_pressed_no_signal(false)
		objects.set_pressed_no_signal(true)
		_refresh_lighting_controls.call()
		_refresh_ship_controls.call()
		_refresh_surface_controls.call()
		refresh.call()
	arena.item_selected.connect(func(index):
		_start()
		stage.select_environment(index)
		_camera_picker.select(0)
		_reset_audition_controls.call()
		refresh_scene.call())
	reset.pressed.connect(func():
		stage.reset_environment()
		refresh_scene.call())
	refresh.call()


func _build_camera_controls() -> void:
	var list := _tab("Camera")
	list.name = "ShotControls"
	var shots := Stage.CameraShots.gameplay + Stage.CameraShots.cinematic + [Stage.CameraShots.close_pursuit]
	var picker := _choice(list, "Shared shot library", shots.map(func(shot): return shot.title))
	picker.name = "ShotPicker"
	picker.allow_reselect = true
	var subject := _choice(list, "Focus", ["Player ship", "Enemy ship"])
	var grade := _choice(list, "Backdrop grade", ["From shot", "Playable", "Cinematic"])
	var reset := Button.new()
	reset.text = "Restore authored camera"
	_setup_control(list, reset, reset.text)
	var move := Button.new()
	move.text = "Replay camera move"
	_setup_control(list, move, move.text)
	var cuts := Button.new()
	cuts.text = "Launch / reaction cuts"
	_setup_control(list, cuts, "Preview launch and reaction cuts")
	var lens := _number(list, "Field of view", 30.0, 85.0, 0.1)
	lens.min_value = 5.0
	var offset: Array[SpinBox] = []
	for title in ["Fore and aft", "Elevation", "Side"]:
		var axis := _number(list, title, 0.0, 8.0, 0.02)
		axis.min_value = -8.0
		offset.append(axis)
	var bias := _number(list, "Primary emphasis", 0.5, 1.0, 0.01)
	var crop := _number(list, "Hull frame limit", 1.0, 1.45, 0.01)
	crop.min_value = 0.35
	var duration := _number(list, "Preview move seconds", 0.6, 2.5, 0.01)
	var choose := func(animated: bool):
		var shot = shots[picker.selected].duplicate()
		shot.offset = Vector3(offset[0].value, offset[1].value, offset[2].value)
		shot.fov = lens.value
		shot.primary_weight = bias.value
		if not is_equal_approx(crop.value, maxf(shot.hull_limit.x, shot.hull_limit.y)):
			shot.hull_limit = Vector2.ONE * crop.value
		shot.transition_seconds = duration.value
		if grade.selected != 0: shot.scenic = grade.selected == 2
		stage.audition_camera(shot, subject.selected == 1, animated and not reduced.button_pressed)
	var sync := func():
		var shot = shots[picker.selected]
		lens.set_value_no_signal(shot.fov)
		for axis in 3: offset[axis].set_value_no_signal(shot.offset[axis])
		bias.set_value_no_signal(shot.primary_weight)
		crop.set_value_no_signal(maxf(shot.hull_limit.x, shot.hull_limit.y))
		duration.set_value_no_signal(shot.transition_seconds)
		for control in [lens, crop, duration] + offset:
			control.editable = picker.selected != 0
		bias.editable = shot.framing == Stage.CameraFraming.Shot.Framing.ENCOUNTER
	_reset_audition_controls = func():
		picker.select(0)
		grade.select(0)
		sync.call()
	reset.pressed.connect(func():
		_reset_audition_controls.call()
		stage.restore_authored_camera())
	picker.item_selected.connect(func(_value):
		sync.call()
		choose.call(false))
	for choice in [subject, grade]:
		choice.item_selected.connect(func(_value): choose.call(false))
	for control in [lens, bias, crop] + offset:
		control.value_changed.connect(func(_value): choose.call(false))
	move.pressed.connect(func():
		stage.audition_camera(Stage.CameraShots.establishing, subject.selected == 1, false)
		choose.call(true))
	cuts.pressed.connect(func(): stage.audition_cut_pair(subject.selected == 1, not reduced.button_pressed))
	_settings.tab_changed.connect(func(index):
		if _settings.get_tab_control(index) == list.get_parent(): choose.call(false))
	sync.call()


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
