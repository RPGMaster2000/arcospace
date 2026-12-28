extends Control
## Read-only tactical intelligence built from the same BattleSetup used at authorization.
signal response_selected(index: int)
signal authorized
signal withdrawn
signal skip_requested
signal settings_requested

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Gauge = preload("res://scripts/ui/holographic/segmented_meter.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const Modifiers = preload("res://scripts/combat_modifier.gd")
const Briefing = preload("res://scripts/ui/tactical_briefing.gd")
const Details = preload("res://scripts/ui/system_details.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const CYAN := Color("87dff5")
const RED := Color("f6a0a9")
const AMBER := Color("ffd098")

var context: Label
var enter: Button
var cancel: Button
var skip: Button
var settings: Button
var options: Array[Button] = []
var selected := -1
var locked := true
var readouts: Array[Dictionary] = []
var panels: Array[Control] = []
var lower: VBoxContainer
var title_band: VBoxContainer
var contact_location: Label
var ship_columns: HBoxContainer
var modifier_button: Button
var modifier_details: PanelContainer
var _modifier_motion: Tween
var motion: Tween
var countermeasure_caption: Label
var _state: Resource
var _index: int
var _setup: RefCounted


func configure(state: Resource, index: int, setup: RefCounted, faction: String, local_context: String) -> void:
	_state = state
	_index = index
	_setup = setup
	name = "EngagementAssessment"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 100
	var voluntary: bool = state.can_withdraw_contact(index)
	title_band = VBoxContainer.new()
	add_child(title_band)
	title_band.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title_band.offset_left = 22
	title_band.offset_right = -22
	title_band.offset_top = 18
	title_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context = _label("HOSTILE CONTACT" if voluntary else "FORCED INTERCEPTION", 32, CYAN if voluntary else RED, Type.Identity)
	context.name = "ContactContext"
	context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_band.add_child(context)
	# Share the subtitle row so the modifier does not take a second strip
	# out of the clear space reserved for the assessment hulls.
	var subtitle := HBoxContainer.new()
	subtitle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.add_theme_constant_override("separation", 12)
	title_band.add_child(subtitle)
	contact_location = _label("STRATEGIC TIME PAUSED  |  " + local_context, 17, Color("cce6ef"))
	contact_location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	contact_location.tooltip_text = contact_location.text
	contact_location.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	contact_location.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.add_child(contact_location)
	_build_modifier(setup, subtitle)

	lower = VBoxContainer.new()
	lower.add_theme_constant_override("separation", 6)
	add_child(lower)
	lower.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	lower.grow_vertical = Control.GROW_DIRECTION_BEGIN
	lower.offset_left = 20
	lower.offset_right = -20
	lower.offset_top = -12
	lower.offset_bottom = -12
	ship_columns = HBoxContainer.new()
	ship_columns.name = "VesselReadouts"
	ship_columns.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ship_columns.add_theme_constant_override("separation", 10)
	lower.add_child(ship_columns)
	_ship_panel(ship_columns, setup.player_profile, "ALLIED VESSEL", CYAN)
	_ship_panel(ship_columns, setup.enemy_profile, faction + "  |  LV %d" % state.difficulty_level(), RED)
	resized.connect(_fit_readouts)
	_fit_readouts()
	var doctrine: Dictionary = state.Doctrines.DEFINITIONS.get(state.encounters[index].get("enemy_development", {}).get("doctrine", ""), {})
	var behavior := _label(doctrine.get("name", setup.enemy_profile.role) + "  |  " + doctrine.get("description", setup.enemy_profile.summary), 14)
	if state.command_collapse(index):
		behavior.text = "COMMAND COLLAPSE · Reduced Shields, income and Salvage"
	behavior.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	behavior.tooltip_text = behavior.text
	readouts[1].column.add_child(behavior)
	var threat: String = Details.contact_details(state, state.defense.unit_for(index)).get_slice("\n", 0)
	var urgency := _label("Homeworld integrity %d%%  |  %s" % [roundi(100.0 * state.defense.integrity / state.defense.tuning.base_integrity), threat], 15)
	urgency.name = "HomeworldReadout"
	urgency.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	urgency.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	urgency.tooltip_text = urgency.text
	lower.add_child(urgency)

	var responses: Array[Dictionary] = state.contact_countermeasures(index)
	if not responses.is_empty():
		countermeasure_caption = _label("", 18, CYAN, Type.Heading)
		countermeasure_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lower.add_child(countermeasure_caption)
		countermeasure_caption.text = "COUNTERMEASURES  |  Choose one starting adjustment for this battle"
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation", 6)
		lower.add_child(choices)
		var group := ButtonGroup.new()
		for ordinal in range(responses.size()):
			var response: Dictionary = responses[ordinal]
			var effect: String = state.describe_modifiers(response.get("modifiers", {}))
			if int(response.get("hull", 0)) != 0:
				effect += "  |  %+d Hull" % int(response.hull)
			if effect.is_empty(): effect = "No opening adjustment"
			var button := _action(response.title + "\n" + effect, choices, CYAN, false)
			button.toggle_mode = true
			button.button_group = group
			button.tooltip_text = "Player starting values for this battle. Consumed or depleted normally."
			if ordinal == 1: button.tooltip_text += " EMP charge is capped below immediate activation."
			button.pressed.connect(_choose.bind(ordinal))
			options.append(button)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 14)
	lower.add_child(actions)
	if voluntary:
		cancel = _action("Cancel", actions, CYAN, false)
		cancel.name = "CancelEngagement"
		cancel.pressed.connect(func(): if not locked: withdrawn.emit())
	settings = _action("Settings", actions, CYAN, false)
	settings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings.pressed.connect(func(): if not locked: settings_requested.emit())
	enter = _action("Engage Combat", actions, RED, true)
	enter.name = "CombatEntry"
	enter.pressed.connect(func(): if not locked: authorized.emit())
	skip = _action("Skip cinematic", title_band, CYAN, false)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.pressed.connect(func(): skip_requested.emit())
	skip.hide()
	project(setup)
	set_locked(true)
	lower.hide()


func _fit_readouts() -> void:
	var font := contact_location.get_theme_font("font")
	var width := font.get_string_size(contact_location.text, HORIZONTAL_ALIGNMENT_LEFT, -1, contact_location.get_theme_font_size("font_size")).x
	contact_location.custom_minimum_size.x = minf(ceilf(width) + 2.0, size.x * 0.65)
	ship_columns.custom_minimum_size.x = minf(800.0, size.x * 0.79)
	modifier_details.custom_minimum_size.x = minf(460.0, maxf(0.0, size.x - 56.0))


func _modifier_tint(kind: int) -> Color:
	if Modifiers.STORMS.has(kind): return Modifiers.storm_color(kind).lightened(0.28)
	if kind in [4, 5]: return Color("cba7ef")
	return CYAN if kind == 0 else AMBER


func _build_modifier(setup: RefCounted, subtitle: HBoxContainer) -> void:
	var kind: int = setup.modifier
	var tint := _modifier_tint(kind)
	modifier_button = _action("No hazard" if kind == 0 else Modifiers.NAMES[kind], subtitle, tint, false)
	modifier_button.name = "TacticalModifier"
	modifier_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	modifier_button.add_theme_color_override("font_color", tint)
	modifier_button.add_theme_color_override("font_hover_color", tint.lightened(0.15))
	modifier_button.accessibility_name = modifier_button.text + " details"
	modifier_button.tooltip_text = "Show modifier details"
	modifier_button.toggle_mode = true
	modifier_button.toggled.connect(_set_modifier_details)

	modifier_details = PanelContainer.new()
	modifier_details.name = "ModifierDetails"
	modifier_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modifier_details.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var frame := Holo.frame("panel", tint)
	frame.bg_color = Color("101e2cf5")
	frame.depth_color = Color("07121bea")
	frame.set_content_margin_all(9)
	modifier_details.add_theme_stylebox_override("panel", frame)
	title_band.add_child(modifier_details)
	var lines: PackedStringArray = [Briefing.modifier_summary(kind)]
	if kind in [1, 2, 3, 6, 7]:
		lines.append("First event R%d–%d; repeats %d–%d rounds after it ends." % [1 + Modifiers.MIN_INTERVAL, 1 + Modifiers.MAX_INTERVAL, Modifiers.MIN_INTERVAL, Modifiers.MAX_INTERVAL])
	if setup.environment.has("temporal_anomaly"):
		lines.append("Temporal Rift: Tier 2 draws ×2")
	if setup.environment.has("mothership_advantage"):
		var advantage: String = setup.environment.mothership_advantage
		lines.append("Orbital Superiority: +%d%% damage" % roundi(float(advantage.get_slice(":", 1)) * 100.0) if advantage.begins_with("orbital_superiority:") else "Mothership research: " + advantage.capitalize())
	var support: Dictionary = setup.environment.get("friendly_support", {})
	if not support.is_empty():
		lines.append("Allied support: %d damage / %d rounds" % [support.damage, support.interval])
	var body := _label("\n".join(lines), 15)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.tooltip_text = Modifiers.description(kind)
	modifier_details.add_child(body)
	modifier_details.hide()


func _set_modifier_details(show_details: bool) -> void:
	if _modifier_motion != null: _modifier_motion.kill()
	modifier_details.visible = show_details and not locked
	modifier_details.modulate.a = 1.0
	if modifier_details.visible and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics():
		modifier_details.modulate.a = 0.0
		_modifier_motion = create_tween().set_trans(Tween.TRANS_SINE)
		_modifier_motion.tween_property(modifier_details, "modulate:a", 1.0, 0.18)


func _label(text: String, font_size: int, tint := Color("d7e8ee"), face := Type.Body) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", Type.face(face))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color("07111c"))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _section(parent: HBoxContainer, tint: Color) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var frame := Holo.frame("panel", tint)
	frame.bg_color = Color("101e2ce9")
	frame.depth_color = Color("07121bea")
	frame.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", frame)
	parent.add_child(panel)
	panels.append(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	panel.add_child(column)
	return column


func _ship_panel(parent: HBoxContainer, profile: Resource, identification: String, tint: Color) -> void:
	var column := _section(parent, tint)
	column.add_child(_label(identification.to_upper(), 14, tint, Type.Heading))
	var heading := _label(profile.ship_name, 22, tint, Type.Identity)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.tooltip_text = profile.ship_name
	column.add_child(heading)
	var archetype: String = profile.subtitle.get_slice(" \u00b7 ", 1) if profile.subtitle.contains(" \u00b7 ") and tint == RED else profile.subtitle
	var role := _label(archetype, 15)
	role.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	role.tooltip_text = archetype
	column.add_child(role)
	var hull_row := HBoxContainer.new()
	hull_row.add_theme_constant_override("separation", 8)
	column.add_child(hull_row)
	var hull := _label("", 16, tint, Type.Heading)
	hull_row.add_child(hull)
	var gauge := ProgressBar.new()
	gauge.custom_minimum_size.y = 7
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gauge.show_percentage = false
	hull_row.add_child(gauge)
	Gauge.attach(gauge, tint, Color("22384b"), Preferences.ui_motion() > 0)
	var defense := _label("", 15)
	defense.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(defense)
	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 7)
	column.add_child(resources)
	var values: Array[Label] = []
	for key in ["materials", "energy", "crew"]:
		var glyph := Glyph.new()
		glyph.kind = key
		glyph.ink = Holo.family(key)
		glyph.custom_minimum_size = Vector2(18, 18)
		resources.add_child(glyph)
		var value := _label("", 16, Holo.family(key))
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resources.add_child(value)
		values.append(value)
	var bonus := _label("", 14, tint)
	bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus.max_lines_visible = 2
	column.add_child(bonus)
	readouts.append({"column": column, "hull": hull, "gauge": gauge, "defense": defense, "values": values, "bonus": bonus})


func _action(text: String, parent: Container, tint: Color, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Holo.tactical_action(button, primary, tint)
	button.custom_minimum_size.y = 46
	button.add_theme_font_size_override("font_size", 17)
	parent.add_child(button)
	return button


func project(setup: RefCounted) -> void:
	_setup = setup
	for i in range(2):
		var data: RefCounted = setup.player_state if i == 0 else setup.enemy_state
		var profile: Resource = setup.player_profile if i == 0 else setup.enemy_profile
		var display := readouts[i]
		display.hull.text = "HULL  %d / %d" % [data.hull, data.hull_capacity]
		display.gauge.max_value = data.hull_capacity
		display.gauge.value = data.hull
		var charge: int = setup.emp_charge if i == 0 else 0
		var target: int = profile.ftl_turns + (setup.emp_requirement_bonus if i == 0 else 0)
		if i == 0 and setup.chasedown_charge_cap: charge = mini(charge, maxi(0, target - 2))
		display.defense.text = "SHIELDS %d  |  EMP %d/%d  |  Resist %d%%" % [data.shields, clampi(charge, 0, target), target, roundi(profile.ftl_resistance * 100.0)] if i == 0 else "SHIELDS %d  |  EMP threshold %d" % [data.shields, setup.player_profile.ftl_turns + setup.emp_requirement_bonus]
		display.defense.tooltip_text = display.defense.text
		for j in range(3):
			var key: String = ["materials", "energy", "crew"][j]
			var production: String = ["synthesizer", "reactor", "quarters"][j]
			display.values[j].text = "%d +%d" % [data.get(key), data.get(production)]
		var bonus_parts: PackedStringArray = []
		if i == 0:
			for source in setup.start_adjustments:
				var entry: String = _state.describe_modifiers(setup.start_adjustments[source])
				if not entry.is_empty(): bonus_parts.append(source + ": " + entry)
			if setup.emp_offline > 0: bonus_parts.append("EMP offline %d turns" % setup.emp_offline)
		display.bonus.text = "  |  ".join(bonus_parts)
		display.bonus.tooltip_text = display.bonus.text
		display.bonus.visible = not bonus_parts.is_empty()


func _choose(index: int) -> void:
	if locked: return
	selected = index
	countermeasure_caption.text = "PREPARATION SELECTED  |  " + _state.rules.chasedown_responses[index].title
	if index == 1: countermeasure_caption.text += "  |  EMP charge capped before activation"
	response_selected.emit(index)


func set_locked(value: bool) -> void:
	locked = value
	enter.disabled = value
	settings.disabled = value
	modifier_button.disabled = value
	if value:
		modifier_button.set_pressed_no_signal(false)
		_set_modifier_details(false)
	if is_instance_valid(cancel): cancel.disabled = value
	for button in options: button.disabled = value


func reveal(animated: bool) -> void:
	lower.show()
	if animated:
		motion = create_tween().set_parallel(true)
		for i in range(panels.size()):
			panels[i].modulate.a = 0.0
			motion.tween_property(panels[i], "modulate:a", 1.0, 0.30).set_delay(i * 0.13)
		lower.modulate.a = 0.0
		motion.tween_property(lower, "modulate:a", 1.0, 0.55)
		await motion.finished
	set_locked(false)
	enter.grab_focus()


func retract(animated: bool, message: String) -> void:
	set_locked(true)
	context.text = message
	if animated:
		motion = create_tween()
		motion.tween_property(lower, "modulate:a", 0.0, 0.52).set_trans(Tween.TRANS_SINE)
		await motion.finished
	lower.hide()
