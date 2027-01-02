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
const SettingsButton = preload("res://scripts/ui/settings_button.gd")
const Responsive = preload("res://scripts/ui/responsive_metrics.gd")
const Preparations = preload("res://scripts/expedition/interception_preparations.gd")
const CYAN := Color("87dff5")
const RED := Color("f6a0a9")
const AMBER := Color("ffd098")

var context: Label
var enter: Button
var cancel: Button
var skip: Button
var settings: Button
var options: Array[Button] = []
var _responses: Array[Dictionary] = []
var selected := -1
var locked := true
var readouts: Array[Dictionary] = []
var panels: Array[Control] = []
var lower: VBoxContainer
var title_band: VBoxContainer
var ship_columns: HBoxContainer
var modifier_button: Button
var modifier_details: PanelContainer
var urgency: Label
var dossier_miniature: Control
var dossier_backdrop: TextureRect
var dossier_blur: SubViewport
var dossier_frame: Panel
var _modifier_motion: Tween
var motion: Tween
var countermeasure_caption: Label
var _state: Resource
var _index: int
var _setup: RefCounted
var _faction := ""
var _doctrine_name := ""
var _doctrine_description := ""
var _dossier_fit_queued := false
var _voluntary := false
var intelligence: VBoxContainer
var compare_button: Button
var footer: HBoxContainer
var timer: HBoxContainer
var footer_balance: Control
var actions: HBoxContainer
var comparison_shade: Control
var comparison_close: Button


func configure(state: Resource, index: int, setup: RefCounted, faction: String, local_context: String) -> void:
	_state = state
	_index = index
	_setup = setup
	_faction = faction
	name = "EngagementAssessment"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 100
	var voluntary: bool = state.can_withdraw_contact(index)
	_voluntary = voluntary
	title_band = VBoxContainer.new()
	add_child(title_band)
	title_band.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title_band.offset_left = 22
	title_band.offset_right = -22
	title_band.offset_top = 18
	title_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep the interactive intelligence above the miniature ornaments' Z layers.
	title_band.z_index = 5
	context = _label("HOSTILE CONTACT" if voluntary else "FORCED INTERCEPTION", 32, CYAN if voluntary else RED, Type.Identity)
	context.name = "ContactContext"
	context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	context.accessibility_description = "Strategic time paused · " + local_context
	title_band.add_child(context)
	# The hazard alone occupies the subtitle, leaving room for the scene.
	var subtitle := HBoxContainer.new()
	subtitle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_band.add_child(subtitle)
	_build_modifier(setup, subtitle)

	lower = VBoxContainer.new()
	lower.z_index = 5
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
	_ship_panel(ship_columns, setup.player_profile, "", CYAN, true)
	_ship_panel(ship_columns, setup.enemy_profile, "", RED, false)
	# Retain a real doctrine or collapse cue, but not the generic ship description.
	var doctrine: Dictionary = state.Doctrines.DEFINITIONS.get(state.encounters[index].get("enemy_development", {}).get("doctrine", ""), {})
	var behavior := _label(doctrine.get("name", ""), 15, AMBER, Type.Heading)
	behavior.name = "EnemyDoctrine"
	behavior.tooltip_text = doctrine.get("description", "")
	behavior.accessibility_description = behavior.tooltip_text
	if state.command_collapse(index):
		behavior.text = "COMMAND COLLAPSE"
		behavior.tooltip_text = "Reduced Shields, income and Salvage"
		behavior.accessibility_description = behavior.tooltip_text
	behavior.visible = not behavior.text.is_empty()
	_doctrine_name = behavior.text
	_doctrine_description = behavior.tooltip_text
	behavior.free()
	var unit: Dictionary = state.defense.unit_for(index)
	var threat: String = Details.contact_arrival(state, unit)
	var urgency_ink := AMBER
	if not unit.is_empty() and state.defense.invasion != null:
		var attacks: Dictionary = state.defense.invasion.attacks
		var seconds: float = float(attacks.get(str(index), state.defense.route_seconds(unit)))
		urgency_ink = RED if seconds <= 5.0 else (AMBER if seconds <= 15.0 else CYAN)
	urgency = _label(threat.replace("Homeworld in ", "Reaches Homeworld in "), 21, urgency_ink, Type.Heading)
	urgency.name = "HomeworldReadout"
	urgency.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	urgency.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	urgency.tooltip_text = urgency.text
	urgency.visible = not urgency.text.is_empty()

	_responses = state.contact_countermeasures(index)
	if not _responses.is_empty():
		countermeasure_caption = _label("", 18, CYAN, Type.Heading)
		countermeasure_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lower.add_child(countermeasure_caption)
		countermeasure_caption.text = "CHOOSE PREPARATION"
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation", 6)
		lower.add_child(choices)
		var group := ButtonGroup.new()
		for ordinal in range(_responses.size()):
			var response: Dictionary = _responses[ordinal]
			var effect: String = state.describe_modifiers(response.get("modifiers", {}))
			if int(response.get("hull", 0)) != 0:
				effect += "  |  %+d Hull" % int(response.hull)
			if effect.is_empty(): effect = "No opening adjustment"
			var button := _action(response.title + "\n" + effect, choices, CYAN, false)
			button.toggle_mode = true
			button.button_group = group
			button.tooltip_text = "Player starting values for this battle. Consumed or depleted normally."
			if Preparations.caps_emp(response, ordinal): button.tooltip_text += " EMP charge is capped below immediate activation."
			button.pressed.connect(_choose.bind(ordinal))
			options.append(button)

	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	lower.add_child(footer)
	footer_balance = Control.new()
	footer_balance.custom_minimum_size.x = 48
	footer_balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(footer_balance)
	actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 12)
	footer.add_child(actions)
	if voluntary:
		cancel = _action("Cancel", actions, CYAN, false)
		cancel.name = "CancelEngagement"
		cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cancel.pressed.connect(func(): if not locked: withdrawn.emit())
	timer = HBoxContainer.new()
	timer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timer.alignment = BoxContainer.ALIGNMENT_CENTER
	timer.visible = urgency.visible
	var clock := Glyph.new()
	clock.kind = "clock"
	clock.ink = urgency_ink
	clock.custom_minimum_size = Vector2(26, 26)
	clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	timer.add_child(clock)
	urgency.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	urgency.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	timer.add_child(urgency)
	actions.add_child(timer)
	enter = _action("Engage Combat", actions, RED, true)
	enter.name = "CombatEntry"
	enter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter.pressed.connect(func(): if not locked: authorized.emit())
	# Reuse the exact chart cog and skin, but open the host's existing menu.
	settings = SettingsButton.new()
	settings.style = Holo.STRATEGIC
	settings.owns_menu = false
	settings.accessibility_name = "Settings"
	footer.add_child(settings)
	settings.pressed.connect(func(): if not locked: settings_requested.emit())
	resized.connect(_fit_readouts)
	get_window().size_changed.connect(_fit_readouts)
	# A forced contact, wrapped skill bonuses, response selection and mobile
	# action heights can all change the bottom stack after the viewport reflows.
	lower.item_rect_changed.connect(_queue_dossier_fit)
	lower.visibility_changed.connect(_queue_dossier_fit)
	title_band.item_rect_changed.connect(_queue_dossier_fit)
	subtitle.item_rect_changed.connect(_queue_dossier_fit)
	_fit_readouts()
	skip = _action("Skip cinematic", title_band, CYAN, false)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip.pressed.connect(func(): skip_requested.emit())
	skip.hide()
	project(setup)
	set_locked(true)
	lower.hide()


# The parked chart texture is captured once. The hero uses the same bounded
# viewport and ship factory as the other Starfront dossiers.
func present_dossier(frame: Texture2D, profile: Resource, animated: bool) -> void:
	dossier_blur = SubViewport.new()
	dossier_blur.size = Vector2i(384, 216)
	dossier_blur.disable_3d = true
	dossier_blur.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(dossier_blur)
	var source := TextureRect.new()
	source.texture = frame
	source.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var blur := ShaderMaterial.new()
	blur.shader = preload("res://shaders/derelict_map_blur.gdshader")
	source.material = blur
	dossier_blur.add_child(source)
	source.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dossier_backdrop = TextureRect.new()
	dossier_backdrop.texture = dossier_blur.get_texture()
	dossier_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dossier_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	dossier_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dossier_backdrop)
	move_child(dossier_backdrop, 0)
	dossier_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dossier_frame = Panel.new()
	dossier_frame.name = "HostileDossierFrame"
	dossier_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dossier_frame.clip_contents = true
	dossier_frame.add_theme_stylebox_override("panel", Holo.instrument_frame(RED, 0.88, 12.0))
	add_child(dossier_frame)
	move_child(dossier_frame, 1)
	dossier_frame.anchor_left = 0.07
	dossier_frame.anchor_right = 0.93
	# Vertical bounds are measured against the actual title and readout
	# stack, not a fixed fraction that a forced interception can overrun.
	dossier_frame.anchor_top = 0.0
	dossier_frame.anchor_bottom = 0.0
	dossier_miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd").new()
	dossier_miniature.name = "HostileMiniature"
	dossier_miniature.contact_portrait = true
	dossier_frame.add_child(dossier_miniature)
	dossier_miniature.present("hostile_ship", 0, profile)
	var overlay := preload("res://scripts/ui/hostile_dossier_overlay.gd").new()
	overlay.z_index = 3
	dossier_frame.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dossier_miniature.anchor_right = 0.57
	overlay.anchor_right = 0.57
	intelligence = VBoxContainer.new()
	intelligence.name = "EnemyIntelligence"
	intelligence.add_theme_constant_override("separation", 8)
	intelligence.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dossier_frame.add_child(intelligence)
	intelligence.anchor_left = 0.57
	intelligence.offset_left = 14
	intelligence.offset_right = -14
	intelligence.offset_top = 12
	intelligence.offset_bottom = -12
	var identity := VBoxContainer.new()
	identity.name = "HostileIdentity"
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.z_index = 4
	identity.position = Vector2(18, 14)
	intelligence.add_child(identity)
	identity.add_child(_label(profile.ship_name.to_upper(), 21, RED, Type.Heading))
	identity.add_child(_label(_faction.to_upper(), 15, RED, Type.Heading))
	var detail := _label("CLASS  ·  " + profile.strategic_class.to_upper(), 15, Color("d7e8ee"), Type.Heading)
	detail.tooltip_text = profile.summary
	identity.add_child(detail)
	if not _doctrine_name.is_empty():
		var doctrine := _label(_doctrine_name.to_upper(), 14, AMBER, Type.Heading)
		doctrine.tooltip_text = _doctrine_description
		doctrine.accessibility_description = _doctrine_description
		identity.add_child(doctrine)
	panels[1].reparent(intelligence)
	readouts[1].column.get_child(0).hide()
	for data in [[readouts[1].hull, "HULL"], [readouts[1].shields, "SHIELDS"]]:
		var value: Label = data[0]
		var row := value.get_parent()
		var caption := _label(data[1], 17, Color("d7e8ee"), Type.Heading)
		row.add_child(caption)
		row.move_child(caption, value.get_index())
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intelligence.add_child(spacer)
	# Forced choices remain in the full-width lower strip. Comparison stays
	# accessible beside Engage without reducing the height of the portrait.
	compare_button = _action("Compare ships", intelligence if _voluntary else actions, CYAN, false)
	compare_button.name = "CompareShips"
	compare_button.toggle_mode = true
	compare_button.accessibility_name = "Compare player and enemy ship statistics"
	compare_button.toggled.connect(_set_comparison)
	compare_button.disabled = locked
	if _voluntary:
		timer.reparent(intelligence)
		footer.reparent(intelligence)
		footer_balance.hide()
		enter.size_flags_stretch_ratio = 2.0
	else:
		actions.move_child(compare_button, 0)
		compare_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		footer_balance.hide()
	_build_comparison(profile)
	_fit_readouts()
	dossier_frame.modulate.a = 0.0 if animated else 1.0


# The guided briefing must highlight the live telemetry, not the former
# lower stack once its children have been moved into the split dossier.
func briefing_anchor() -> Control:
	if is_instance_valid(intelligence):
		return panels[1]
	return lower


func restore_dossier() -> void:
	if is_instance_valid(dossier_backdrop): dossier_backdrop.show()
	if is_instance_valid(dossier_frame):
		dossier_frame.modulate.a = 1.0
		dossier_frame.show()
	if is_instance_valid(dossier_miniature):
		dossier_miniature.show()
		dossier_miniature._sync_render()


func close_dossier() -> void:
	if is_instance_valid(dossier_backdrop): dossier_backdrop.hide()
	if is_instance_valid(dossier_miniature):
		dossier_miniature.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		dossier_miniature.hide()
	if is_instance_valid(dossier_frame): dossier_frame.hide()
	if is_instance_valid(dossier_blur): dossier_blur.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _fit_readouts() -> void:
	# Leave a narrow gutter on small screens; exploit ultrawide rather than
	# fixing both readouts to an 800px strip regardless of available space.
	ship_columns.custom_minimum_size.x = minf(1200.0, size.x * 0.72)
	var action_width := clampf(size.x * 0.25, 136.0, 370.0)
	var metrics = Responsive.from_control(self)
	if is_instance_valid(intelligence):
		if _voluntary:
			action_width = 0.0
			enter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		compare_button.custom_minimum_size.y = metrics.action_height(48.0)
		compare_button.add_theme_font_size_override("font_size", metrics.font_pixels(17, 15))
		comparison_close.custom_minimum_size.y = metrics.action_height(48.0)
		comparison_close.add_theme_font_size_override("font_size", metrics.font_pixels(17, 15))
	enter.custom_minimum_size.x = action_width
	enter.custom_minimum_size.y = metrics.action_height(48.0)
	enter.add_theme_font_size_override("font_size", metrics.font_pixels(17, 15))
	if is_instance_valid(cancel):
		cancel.custom_minimum_size.x = action_width * 0.72
		cancel.custom_minimum_size.y = metrics.action_height(48.0)
		cancel.add_theme_font_size_override("font_size", metrics.font_pixels(17, 15))
	settings.custom_minimum_size = Vector2.ONE * metrics.action_height(48.0)
	for button in options:
		button.custom_minimum_size.y = metrics.action_height(48.0)
		button.add_theme_font_size_override("font_size", metrics.font_pixels(17, 12))
	for index in readouts.size():
		var readout: Dictionary = readouts[index]
		for value in [readout.hull, readout.shields] + readout.values:
			value.add_theme_font_size_override("font_size", metrics.font_pixels(23 if index == 1 else 19, 12))
		for income in readout.production:
			income.add_theme_font_size_override("font_size", metrics.font_pixels(16, 10))
		if readout.emp != null: readout.emp.add_theme_font_size_override("font_size", metrics.font_pixels(19, 12))
		if readout.resist != null: readout.resist.add_theme_font_size_override("font_size", metrics.font_pixels(15, 11))
	if is_instance_valid(dossier_frame):
		_queue_dossier_fit()
		var identity := dossier_frame.find_child("HostileIdentity", true, false)
		if identity != null:
			for index in identity.get_child_count():
				identity.get_child(index).add_theme_font_size_override("font_size",
					metrics.font_pixels(40 if index == 0 else 17, 15 if index == 0 else 12))
	modifier_details.custom_minimum_size.x = minf(460.0, maxf(0.0, size.x - 56.0))


func _build_comparison(profile: Resource) -> void:
	comparison_shade = Control.new()
	comparison_shade.name = "ComparisonOverlay"
	comparison_shade.z_index = 20
	comparison_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(comparison_shade)
	comparison_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color("020811d9")
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	comparison_shade.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var plate := PanelContainer.new()
	plate.name = "ComparisonWindow"
	plate.add_theme_stylebox_override("panel", Holo.instrument_frame(CYAN, 0.96, 12.0))
	comparison_shade.add_child(plate)
	plate.anchor_left = 0.10
	plate.anchor_right = 0.90
	plate.anchor_top = 0.26 if _voluntary else 0.15
	plate.anchor_bottom = 0.74 if _voluntary else 0.85
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	plate.add_child(content)
	var heading := _label("SHIP COMPARISON", 25, CYAN, Type.Identity)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(heading)
	ship_columns.reparent(content)
	ship_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ship_panel(ship_columns, profile, "", RED, false)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(spacer)
	comparison_close = _action("Close comparison", content, CYAN, false)
	comparison_close.name = "CloseComparison"
	comparison_close.pressed.connect(func(): compare_button.button_pressed = false)
	comparison_shade.hide()
	project(_setup)


func _set_comparison(show_comparison: bool) -> void:
	if not is_instance_valid(comparison_shade): return
	comparison_shade.visible = show_comparison and not locked
	if comparison_shade.visible: comparison_close.grab_focus()
	elif not locked: compare_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(comparison_shade) and comparison_shade.visible and event.is_action_pressed("ui_cancel"):
		compare_button.button_pressed = false
		get_viewport().set_input_as_handled()


func _queue_dossier_fit() -> void:
	if _dossier_fit_queued or not is_instance_valid(dossier_frame): return
	_dossier_fit_queued = true
	_fit_dossier.call_deferred()


func _fit_dossier() -> void:
	_dossier_fit_queued = false
	if not is_instance_valid(dossier_frame) or not is_instance_valid(lower): return
	var subtitle: Control = title_band.get_child(1)
	# Preserve the original voluntary framing when there is room. For a taller
	# forced panel, fit the hero into the measured gap instead. Modifier details
	# are an overlay above the art, not another permanent title row.
	var bottom := lower.position.y - 8.0
	var top := maxf(size.y * 0.09, title_band.position.y + subtitle.position.y + subtitle.size.y + 6.0)
	dossier_frame.offset_top = maxf(0.0, minf(top, bottom))
	dossier_frame.offset_bottom = maxf(0.0, bottom)


func _exit_tree() -> void:
	if get_window().size_changed.is_connected(_fit_readouts):
		get_window().size_changed.disconnect(_fit_readouts)


func _modifier_tint(kind: int) -> Color:
	if Modifiers.STORMS.has(kind): return Modifiers.storm_color(kind).lightened(0.28)
	if kind in [4, 5]: return Color("cba7ef")
	return CYAN if kind == 0 else AMBER


func _build_modifier(setup: RefCounted, subtitle: HBoxContainer) -> void:
	var kind: int = setup.modifier
	var tint := _modifier_tint(kind)
	modifier_button = _action("No hazard" if kind == 0 else Modifiers.NAMES[kind], subtitle, tint, false)
	modifier_button.visible = kind != 0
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


func _ship_panel(parent: HBoxContainer, profile: Resource, identification: String, tint: Color, player: bool) -> void:
	var column := _section(parent, tint)
	column.add_theme_constant_override("separation", 5)
	var header := HBoxContainer.new()
	column.add_child(header)
	var heading := _label(profile.ship_name, 26, tint, Type.Identity)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.tooltip_text = profile.ship_name
	header.add_child(heading)
	if not identification.is_empty():
		var faction := _label(identification.to_upper(), 14, tint, Type.Heading)
		faction.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		faction.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		faction.tooltip_text = identification
		faction.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		faction.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		header.add_child(faction)

	var hull_row := HBoxContainer.new()
	hull_row.add_theme_constant_override("separation", 8)
	column.add_child(hull_row)
	var hull := _stat_value(hull_row, "hull", Holo.family("hull"), 22)
	var gauge := ProgressBar.new()
	gauge.custom_minimum_size.y = 10
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gauge.show_percentage = false
	hull_row.add_child(gauge)
	Gauge.attach(gauge, tint, Color("22384b"), Preferences.ui_motion() > 0)

	var defense_row := HBoxContainer.new()
	defense_row.add_theme_constant_override("separation", 8)
	column.add_child(defense_row)
	var shield := _stat_value(defense_row, "shields", Holo.family("shields"), 22)
	shield.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var emp: Label
	if player:
		emp = _stat_value(defense_row, "emp", Holo.DEFAULT.emp_bright, 20)
	var resist: Label
	if player:
		resist = _label("", 15, Holo.DEFAULT.emp_bright)
		resist.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		defense_row.add_child(resist)

	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 7)
	column.add_child(resources)
	var values: Array[Label] = []
	var production_values: Array[Label] = []
	for key in ["materials", "energy", "crew"]:
		var tile := HBoxContainer.new()
		tile.add_theme_constant_override("separation", 4)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		resources.add_child(tile)
		values.append(_stat_value(tile, key, Holo.family(key), 22))
		var income := _label("", 16, Holo.family(key), Type.Heading)
		income.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tile.add_child(income)
		production_values.append(income)
	var bonus := _label("", 14, tint)
	bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bonus.max_lines_visible = 2
	column.add_child(bonus)
	readouts.append({"column": column, "hull": hull, "gauge": gauge, "shields": shield, "emp": emp,
		"resist": resist, "values": values, "production": production_values, "bonus": bonus})


func _stat_value(parent: HBoxContainer, key: String, tint: Color, font_size: int) -> Label:
	var glyph := Glyph.new()
	glyph.name = key.capitalize() + "Glyph"
	glyph.kind = key
	glyph.ink = tint
	glyph.custom_minimum_size = Vector2.ONE * (24 if font_size >= 22 else 21)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(glyph)
	var value := _label("", font_size, tint, Type.Heading)
	value.name = key.capitalize() + "Value"
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(value)
	return value


func _action(text: String, parent: Container, tint: Color, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Holo.tactical_action(button, primary, tint)
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 17)
	parent.add_child(button)
	return button


func project(setup: RefCounted) -> void:
	_setup = setup
	for i in range(readouts.size()):
		var data: RefCounted = setup.player_state if i == 0 else setup.enemy_state
		var profile: Resource = setup.player_profile if i == 0 else setup.enemy_profile
		var display := readouts[i]
		display.hull.text = "%d/%d" % [data.hull, data.hull_capacity]
		display.hull.accessibility_name = "Hull " + display.hull.text
		display.gauge.max_value = data.hull_capacity
		display.gauge.value = data.hull
		display.shields.text = str(data.shields)
		display.shields.accessibility_name = "Shields " + display.shields.text
		if i == 0:
			var charge: int = setup.emp_charge
			var target: int = profile.ftl_turns + setup.emp_requirement_bonus
			if setup.chasedown_charge_cap: charge = mini(charge, maxi(0, target - 2))
			display.emp.text = "EMP %d/%d" % [clampi(charge, 0, target), target]
			display.emp.accessibility_name = "EMP charge %d of %d" % [clampi(charge, 0, target), target]
			display.resist.text = "Resist %d%%" % roundi(profile.ftl_resistance * 100.0)
			display.resist.tooltip_text = "EMP resistance"
		for j in range(3):
			var key: String = ["materials", "energy", "crew"][j]
			var production: String = ["synthesizer", "reactor", "quarters"][j]
			display.values[j].text = str(data.get(key))
			display.production[j].text = "+%d/t" % data.get(production)
			display.values[j].accessibility_name = key.capitalize() + " " + display.values[j].text + " " + display.production[j].text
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
	if locked or index < 0 or index >= _responses.size(): return
	selected = index
	var response := _responses[index]
	countermeasure_caption.text = "SELECTED  ·  " + response.title
	if Preparations.caps_emp(response, index): countermeasure_caption.text += "  |  EMP charge capped before activation"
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
	if is_instance_valid(compare_button): compare_button.disabled = value
	if value and is_instance_valid(comparison_shade):
		compare_button.set_pressed_no_signal(false)
		comparison_shade.hide()


func reveal(animated: bool) -> void:
	if is_instance_valid(dossier_frame): dossier_frame.modulate.a = 0.0 if animated else 1.0
	lower.show()
	if animated:
		motion = create_tween().set_parallel(true)
		if is_instance_valid(dossier_frame): motion.tween_property(dossier_frame, "modulate:a", 1.0, 0.45)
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
		if is_instance_valid(dossier_frame): motion.parallel().tween_property(dossier_frame, "modulate:a", 0.0, 0.52).set_trans(Tween.TRANS_SINE)
		await motion.finished
	lower.hide()
