extends Control

const FrameTiming = preload("res://scripts/ui/frame_capture.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const HullMeter = preload("res://scripts/hull_bar.gd")
const Meter = preload("res://scripts/ui/holographic/segmented_meter.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
# Shared edge HUD layout and introduction typography. Reuses the screen's actual controls.
signal settled
signal geometry_changed
signal system_details_requested
signal warzone_wait_requested # Legacy direct wait action remains usable by existing tests.
signal warzone_wait_held(pressed: bool)
signal lattice_overlay_changed(enabled: bool)

enum Mode { HIDDEN, OVERVIEW, FOCUS }
const WarzoneIcons = preload("res://scripts/ui/warzone_indicators.gd")
var mode: Mode = Mode.HIDDEN
var _resource_bar: Control
var _jump_button: Button
var _skill_button: Button
var _utility_actions: Array[Button] = []
var _resource_actions: Array[Button] = []
var _zoom_actions: Array[Button] = []
var _zoom_source: WeakRef
var panels: Array[Control] = []
var reserved: Array[Rect2] = []
var resources: HBoxContainer
var status: VBoxContainer
var utilities: HBoxContainer
var metagame: Label
var defense_mode := false
var warzone_mode := false
var lattice_mode := false
var lattice_button: Button
var war_effort_bar: ProgressBar
var warzone_mission: Label
var warzone_hold_bar: ProgressBar
var _warzone_holding := false
var war_effort_gain: Label
var warzone_summary: HBoxContainer
var warzone_counts: Array[Label] = []
var territory_bar: ProgressBar
var warzone_warning: HBoxContainer
var warzone_warning_text: Label
var _warzone_instance := 0
var _warzone_effort := 0
var _warzone_event := 0
var _gain_fade: Tween
var _warning_fade: Tween
var wait_button: Button
var _wait_held := false
var _wait_elapsed := 0.0
var wait_touch_index := -1
var pressure_bar: ProgressBar
var pressure_fill: Control
var pressure_gap: Control
var homeworld_row: HBoxContainer
var homeworld_bar: ProgressBar
var homeworld_fill: Control
var homeworld_value: Label
var status_actions: VBoxContainer
var details_button: Button
var travel_boost: Label
var hull_bar: Control
var identifier: Label
var title: Label
var subtitle: Label
var active: bool:
	get: return mode != Mode.HIDDEN
var focused: bool:
	get: return mode == Mode.FOCUS
var economy: BoxContainer
var identity_rule: HSeparator
var identity_slash: Label
var pressure_value: Label
var invasion_layout := false
var tactical := false
var _ftl_available := false
var objective_panel: PanelContainer
var objective_column: VBoxContainer
var ship_readouts: HBoxContainer
var hull_readout: VBoxContainer
var hull_instrument: PanelContainer
var _defense_overview_layout := false
var _defense_backing: StyleBox
var persistent_focus := false
var command_dock: HBoxContainer
var inventory_button: Button
var _inventory_icon: Control
var _dock_rules: Array[VSeparator] = []
var _command_contents: HBoxContainer
var _command_sp: Label
var _command_upgrades: Label
var _command_card_icon: Control
var _progression_caption := "Command Center"
var _details_icon: Texture2D
var _dock_frame: StyleBox
var _utility_panel_style: StyleBox
var dock_scale := 1.0
var _action_styles: Dictionary = {}
var _legacy_panel: StyleBox
var originals: Dictionary = {}
var blocked_buttons: Dictionary = {}
var motion: Tween
var revision := 0
var _layout_queued := false
var system_name := ""
var faction_label: Label
var system_number := 1

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 100
	for corner in range(5):
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", Holo.frame("compact", Color.TRANSPARENT, "", Holo.STRATEGIC))
		add_child(panel)
		panels.append(panel)
		panel.minimum_size_changed.connect(queue_layout)
	objective_panel = PanelContainer.new()
	objective_panel.name = "StarfrontObjective"
	objective_panel.add_theme_stylebox_override("panel", _command_frame(Holo.DEFAULT.friendly))
	add_child(objective_panel)
	panels.append(objective_panel)
	objective_panel.minimum_size_changed.connect(queue_layout)
	objective_column = VBoxContainer.new()
	objective_column.add_theme_constant_override("separation", 5)
	objective_panel.add_child(objective_column)
	objective_panel.hide()
	identifier = Label.new()
	identifier.add_theme_font_override("font", Holo.DISPLAY_FONT)
	identifier.add_theme_color_override("font_color", Holo.STRATEGIC.text)
	identifier.add_theme_font_size_override("font_size",30)
	economy = BoxContainer.new()
	economy.add_theme_constant_override("separation",4)
	panels[0].add_child(economy)
	_legacy_panel = panels[0].get_theme_stylebox("panel")
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation",0)
	economy.add_child(names)
	var identity_row := HBoxContainer.new()
	identity_row.mouse_filter = MOUSE_FILTER_IGNORE
	names.add_child(identity_row)
	identity_slash = Label.new()
	identity_slash.text = "/"
	identity_slash.mouse_filter = MOUSE_FILTER_IGNORE
	identity_slash.add_theme_font_override("font", Type.face(Type.Identity))
	identity_slash.add_theme_color_override("font_color", Holo.DEFAULT.friendly)
	identity_slash.add_theme_font_size_override("font_size", 26)
	identity_row.add_child(identity_slash)
	identity_slash.hide()
	identity_row.add_child(identifier)
	faction_label = Label.new()
	faction_label.name = "ControllingFaction"
	faction_label.add_theme_font_size_override("font_size",14)
	faction_label.add_theme_color_override("font_color", Holo.STRATEGIC.muted)
	faction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	faction_label.hide()
	names.add_child(faction_label)
	identity_rule = HSeparator.new()
	var rule := StyleBoxLine.new()
	rule.color = Color(Holo.DEFAULT.friendly, 0.46)
	identity_rule.add_theme_stylebox_override("separator", rule)
	identity_rule.mouse_filter = MOUSE_FILTER_IGNORE
	names.add_child(identity_rule)
	identity_rule.hide()
	resources = HBoxContainer.new()
	resources.add_theme_constant_override("separation",2)
	economy.add_child(resources)
	panels[1].hide()
	status = VBoxContainer.new()
	status.add_theme_constant_override("separation",2)
	panels[2].add_child(status)
	metagame = Label.new()
	metagame.name = "SystemPressure"
	metagame.add_theme_font_size_override("font_size", 14)
	metagame.mouse_filter = MOUSE_FILTER_IGNORE
	status.add_child(metagame)
	warzone_mission = Label.new()
	warzone_mission.name = "WarzoneMission"
	warzone_mission.mouse_filter = MOUSE_FILTER_IGNORE
	warzone_mission.add_theme_font_size_override("font_size", 13)
	warzone_mission.add_theme_color_override("font_color", Color("ffe4a2"))
	warzone_mission.hide()
	status.add_child(warzone_mission)
	warzone_hold_bar = WarzoneIcons.bar(Color("ffe4a2"), 4)
	warzone_hold_bar.name = "WarzoneConsolidation"
	warzone_hold_bar.hide()
	status.add_child(warzone_hold_bar)
	war_effort_bar = WarzoneIcons.bar(WarzoneIcons.ALLIED, 8)
	status.add_child(war_effort_bar)
	war_effort_gain = Label.new()
	war_effort_gain.mouse_filter = MOUSE_FILTER_IGNORE
	war_effort_gain.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	war_effort_gain.add_theme_color_override("font_color", WarzoneIcons.ALLIED)
	war_effort_gain.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	war_effort_gain.position = Vector2(-48, -27)
	war_effort_gain.size.x = 46
	war_effort_bar.add_child(war_effort_gain)
	warzone_summary = HBoxContainer.new()
	warzone_summary.mouse_filter = MOUSE_FILTER_IGNORE
	warzone_summary.add_theme_constant_override("separation", 7)
	status.add_child(warzone_summary)
	for group in ["allied", "hostile", "combat"]:
		var tint: Color = Color("ffdc85") if group == "combat" else WarzoneIcons.tint(group)
		var icon := WarzoneIcons.icon("combat" if group == "combat" else "fleet", tint)
		warzone_summary.add_child(icon)
		var count := Label.new()
		count.accessibility_name = "Engagements" if group == "combat" else group.capitalize() + " fleets"
		count.add_theme_color_override("font_color", tint)
		count.mouse_filter = MOUSE_FILTER_IGNORE
		warzone_summary.add_child(count)
		warzone_counts.append(count)
	territory_bar = WarzoneIcons.bar(WarzoneIcons.ALLIED, 4, WarzoneIcons.HOSTILE)
	status.add_child(territory_bar)
	warzone_warning = HBoxContainer.new()
	warzone_warning.mouse_filter = MOUSE_FILTER_IGNORE
	warzone_warning.add_child(WarzoneIcons.icon("warning", Color("ffdc85"), 18))
	warzone_warning_text = Label.new()
	warzone_warning_text.mouse_filter = MOUSE_FILTER_IGNORE
	warzone_warning_text.add_theme_font_size_override("font_size", 13)
	warzone_warning.add_child(warzone_warning_text)
	status.add_child(warzone_warning)
	for control in [war_effort_bar, warzone_summary, territory_bar, warzone_warning]: control.hide()
	pressure_value = Label.new()
	pressure_value.mouse_filter = MOUSE_FILTER_IGNORE
	pressure_value.add_theme_font_override("font", Type.face(Type.Heading))
	pressure_value.add_theme_font_size_override("font_size", 15)
	status.add_child(pressure_value)
	pressure_value.hide()
	# Unlike legacy strategic pressure, the modern invasion instrument is
	# protective health: green for healthy, amber/red as integrity falls.
	homeworld_row = HBoxContainer.new()
	homeworld_row.name = "HomeworldIntegrity"
	homeworld_row.mouse_filter = MOUSE_FILTER_IGNORE
	homeworld_row.add_theme_constant_override("separation", 7)
	status.add_child(homeworld_row)
	var homeworld_label := Label.new()
	homeworld_label.text = "HOMEWORLD"
	homeworld_label.mouse_filter = MOUSE_FILTER_IGNORE
	homeworld_label.add_theme_font_override("font", Type.face(Type.Heading))
	homeworld_label.add_theme_font_size_override("font_size", 14)
	homeworld_label.add_theme_color_override("font_color", Holo.DEFAULT.text)
	homeworld_row.add_child(homeworld_label)
	homeworld_bar = ProgressBar.new()
	homeworld_bar.name = "HomeworldHealth"
	homeworld_bar.mouse_filter = MOUSE_FILTER_IGNORE
	homeworld_bar.custom_minimum_size = Vector2(112, 10)
	homeworld_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	homeworld_bar.size_flags_vertical = SIZE_SHRINK_CENTER
	homeworld_bar.show_percentage = false
	homeworld_bar.value = 100
	homeworld_fill = Meter.attach(homeworld_bar, Holo.integrity_color(1.0))
	homeworld_row.add_child(homeworld_bar)
	homeworld_value = Label.new()
	homeworld_value.name = "HomeworldHealthValue"
	homeworld_value.mouse_filter = MOUSE_FILTER_IGNORE
	homeworld_value.text = "100%"
	homeworld_value.add_theme_font_override("font", Type.face(Type.Heading))
	homeworld_value.add_theme_font_size_override("font_size", 15)
	homeworld_value.custom_minimum_size.x = 40
	homeworld_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	homeworld_row.add_child(homeworld_value)
	homeworld_row.hide()
	pressure_bar = ProgressBar.new()
	pressure_bar.name = "StrategicPressure"
	pressure_bar.custom_minimum_size = Vector2(210,6)
	pressure_bar.show_percentage = false
	pressure_bar.mouse_filter = MOUSE_FILTER_IGNORE
	pressure_fill = Meter.attach(pressure_bar, Holo.DEFAULT.warning)
	status.add_child(pressure_bar)
	pressure_gap = Control.new()
	pressure_gap.custom_minimum_size.y = 18
	pressure_gap.mouse_filter = MOUSE_FILTER_IGNORE
	status.add_child(pressure_gap)
	# Reuse the unused edge slot for a transparent group above the utility row.
	panels[1].add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	panels[1].mouse_filter = MOUSE_FILTER_IGNORE
	status_actions = VBoxContainer.new()
	status_actions.add_theme_constant_override("separation",4)
	status_actions.mouse_filter = MOUSE_FILTER_IGNORE
	panels[1].add_child(status_actions)
	details_button = Button.new()
	Presentation.action(details_button, false, Holo.STRATEGIC)
	details_button.name = "SystemStatus"
	details_button.tooltip_text = "System Status"
	details_button.icon = preload("res://assets/ui/system_status.svg")
	_details_icon = details_button.icon
	details_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	details_button.custom_minimum_size = Vector2(48,48)
	details_button.add_theme_font_size_override("font_size",18)
	details_button.pressed.connect(system_details_requested.emit)
	travel_boost = Label.new()
	travel_boost.add_theme_font_size_override("font_size",14)
	travel_boost.mouse_filter = MOUSE_FILTER_IGNORE
	travel_boost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_actions.add_child(travel_boost)
	status_actions.add_child(details_button)
	wait_button = Button.new()
	wait_button.name = "WarzoneWait"
	wait_button.custom_minimum_size = Vector2(124, 48)
	Presentation.action(wait_button, false, Holo.STRATEGIC)
	wait_button.button_down.connect(func(): warzone_wait_held.emit(true))
	wait_button.button_up.connect(func(): warzone_wait_held.emit(false))
	# Godot's touchscreen action path can deliver GUI touch events without
	# emitting the mouse-oriented button_down/up pair. Handle both directly;
	# the coordinator ignores repeated starts and releases.
	wait_button.gui_input.connect(func(event: InputEvent):
		if event is InputEventScreenTouch:
			if event.pressed: wait_touch_index = event.index
			warzone_wait_held.emit(event.pressed))
	status_actions.add_child(wait_button)
	lattice_button = Button.new()
	lattice_button.text = "Lattice"
	lattice_button.custom_minimum_size = Vector2(96, 48)
	lattice_button.toggle_mode = true
	lattice_button.toggled.connect(func(enabled: bool):
		_sync_strategic_controls()
		lattice_overlay_changed.emit(enabled))
	Presentation.action(lattice_button, false, Holo.STRATEGIC)
	status_actions.add_child(lattice_button)
	lattice_button.hide()
	wait_button.hide()
	for node in [pressure_bar,pressure_gap,details_button,travel_boost]: node.hide()
	hull_bar = HullMeter.new()
	hull_bar.custom_minimum_size.y = 5
	hull_bar.hull_color = Holo.DEFAULT.hull
	hull_bar.accessibility_name = "Ship Hull"
	hull_bar.mouse_filter = MOUSE_FILTER_IGNORE
	utilities = HBoxContainer.new()
	utilities.add_theme_constant_override("separation",4)
	panels[4].add_child(utilities)
	command_dock = HBoxContainer.new()
	command_dock.name = "StarfrontCommandDock"
	command_dock.mouse_filter = MOUSE_FILTER_IGNORE
	command_dock.add_theme_constant_override("separation", 10)
	panels[4].add_child(command_dock)
	command_dock.hide()
	inventory_button = Button.new()
	inventory_button.name = "StrategicInventory"
	inventory_button.custom_minimum_size = Vector2(48,48)
	inventory_button.accessibility_name = "Inventory"
	Presentation.Holo.tactical_action(inventory_button, false, Holo.DEFAULT.friendly, true)
	# Park the defense-only button outside the legacy utility row.
	add_child(inventory_button)
	_inventory_icon = Glyph.new()
	_inventory_icon.kind = "inventory"
	_inventory_icon.ink = Holo.DEFAULT.friendly
	_inventory_icon.glyph_scale = 0.63
	inventory_button.add_child(_inventory_icon)
	_inventory_icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	inventory_button.hide()
	for index in range(2):
		var dock_rule := VSeparator.new()
		dock_rule.mouse_filter = MOUSE_FILTER_IGNORE
		dock_rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dock_rule.custom_minimum_size.y = 30
		var dock_line := StyleBoxLine.new()
		dock_line.vertical = true
		dock_line.color = Color(Holo.DEFAULT.friendly, 0.26)
		dock_rule.add_theme_stylebox_override("separator", dock_line)
		command_dock.add_child(dock_rule)
		_dock_rules.append(dock_rule)
	_dock_frame = Holo.instrument_frame(Holo.DEFAULT.friendly, 0.79, 14.0)
	_dock_frame.set_content_margin_all(4)
	_dock_frame.content_margin_left = 18
	_dock_frame.content_margin_right = 14
	title = Label.new()
	title.add_theme_font_override("font", Holo.DISPLAY_FONT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",96)
	title.add_theme_color_override("font_outline_color",Color("03101d"))
	title.add_theme_constant_override("outline_size",4)
	title.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(title)
	subtitle = Label.new()
	subtitle.add_theme_font_override("font", Holo.DISPLAY_FONT)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size",44)
	subtitle.add_theme_color_override("font_outline_color",Color("03101d"))
	subtitle.add_theme_constant_override("outline_size",3)
	subtitle.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(subtitle)
	resized.connect(queue_layout)
	hide()

# Screen supplies existing controls once. This component alone owns their mounting/style.
# No State, screen owner or gameplay callback is retained here.
func bind_controls(bar: Control, jump: Button, utilities_actions: Array[Button], skill_button: Button = null) -> void:
	assert(_resource_bar == null, "HUD controls must only be bound once")
	_resource_bar = bar
	_jump_button = jump
	_utility_actions = utilities_actions
	_skill_button = skill_button
	if _skill_button != null:
		_skill_button.visibility_changed.connect(_sync_strategic_controls)
		_build_command_counters()


func _build_command_counters() -> void:
	_command_contents = HBoxContainer.new()
	_command_contents.name = "CommandCounters"
	_command_contents.mouse_filter = MOUSE_FILTER_IGNORE
	_command_contents.alignment = BoxContainer.ALIGNMENT_END
	_command_contents.add_theme_constant_override("separation", 5)
	_command_contents.z_index = 1
	# Keep counters in the HUD's stable canvas, not under the button that
	# is repeatedly borrowed/reparented across overview and destination modes.
	add_child(_command_contents)
	_command_contents.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	_skill_button.item_rect_changed.connect(func(): _fit_command_counters.call_deferred())
	_command_sp = _counter_label("0 SP", 15, Holo.DEFAULT.muted)
	_command_sp.custom_minimum_size.x = 41
	_command_contents.add_child(_command_sp)
	_command_upgrades = _counter_label("0", 15, Holo.DEFAULT.muted)
	_command_upgrades.custom_minimum_size.x = 18
	_command_contents.add_child(_command_upgrades)
	_command_card_icon = Glyph.new()
	_command_card_icon.kind = "card_upgrade"
	_command_card_icon.ink = Holo.DEFAULT.muted
	_command_card_icon.custom_minimum_size = Vector2(19,22)
	_command_card_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_command_contents.add_child(_command_card_icon)
	_command_contents.hide()
	_command_contents.minimum_size_changed.connect(queue_layout)


func _counter_label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Type.face(Type.Reserve))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label


func set_progression_counters(points: int, upgrades: int) -> void:
	if not is_instance_valid(_command_contents): return
	_command_sp.text = "%d SP" % points
	_command_upgrades.text = str(upgrades)
	_command_sp.add_theme_color_override("font_color", Color("8ce4ad") if points > 0 else Holo.DEFAULT.muted)
	var ink: Color = Holo.DEFAULT.reward if upgrades > 0 else Holo.DEFAULT.muted
	_command_upgrades.add_theme_color_override("font_color", ink)
	_command_card_icon.ink = ink
	var pending := PackedStringArray()
	if points: pending.append("%d SP" % points)
	if upgrades: pending.append("%d card upgrades" % upgrades)
	_progression_caption = "Command Center" + ("\n" + " · ".join(pending) if not pending.is_empty() else "")
	_skill_button.accessibility_name = "Command Center, %d skill points, %d card upgrades" % [points, upgrades]
	_present_command_counters()
	queue_layout()


func _present_command_counters() -> void:
	if not is_instance_valid(_command_contents): return
	_command_contents.visible = _defense_overview_layout and _skill_button.is_visible_in_tree()
	_skill_button.text = "Command Center" if _defense_overview_layout else _progression_caption
	_skill_button.alignment = HORIZONTAL_ALIGNMENT_LEFT if _defense_overview_layout else HORIZONTAL_ALIGNMENT_CENTER
	if _defense_overview_layout:
		# The native title is deliberately visible: do not make the entire
		# command depend on a custom child HBox rendering after a reparent.
		for color in ["font_color", "font_hover_color", "font_pressed_color",
				"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			_skill_button.add_theme_color_override(color, Holo.DEFAULT.muted if color == "font_disabled_color" else Holo.DEFAULT.text)
		var font := _skill_button.get_theme_font("font")
		var title_width := font.get_string_size("Command Center", HORIZONTAL_ALIGNMENT_LEFT, -1,
			_skill_button.get_theme_font_size("font_size")).x
		_skill_button.custom_minimum_size = Vector2(ceilf(title_width) + _command_contents.get_combined_minimum_size().x + 52, 48)
		_fit_command_counters.call_deferred()


func _fit_command_counters() -> void:
	if not is_instance_valid(_command_contents) or not is_instance_valid(_skill_button): return
	_command_contents.visible = _defense_overview_layout and _skill_button.is_visible_in_tree()
	if not _command_contents.visible: return
	var counter_width := _command_contents.get_combined_minimum_size().x
	var pose := get_global_transform().affine_inverse() * _skill_button.get_global_transform()
	_command_contents.position = pose * Vector2(_skill_button.size.x - counter_width - 10.0, 0)
	_command_contents.scale = pose.get_scale()
	_command_contents.size = Vector2(counter_width, _skill_button.size.y)
	_command_contents.queue_sort()


func _borrow(control: Control, parent: Node) -> void:
	if not originals.has(control):
		originals[control] = {
			"parent": weakref(control.get_parent()),
			"index": control.get_index(),
			"minimum": control.custom_minimum_size,
		}
	control.reparent(parent)


func _restore_controls() -> void:
	var controls: Array = originals.keys()
	controls.sort_custom(func(a, b): return originals[a].index < originals[b].index)
	for control in controls:
		if not is_instance_valid(control): continue
		var saved: Dictionary = originals[control]
		var parent: Node = saved.parent.get_ref()
		if parent == null:
			control.get_parent().remove_child(control)
			control.queue_free()
			continue
		control.reparent(parent)
		parent.move_child(control, mini(saved.index, parent.get_child_count() - 1))
		control.custom_minimum_size = saved.minimum
	originals.clear()


func set_mode(next: Mode) -> void:
	if mode == next: return
	var was_active := active
	mode = next
	_sync_strategic_controls()
	if active and not was_active:
		_mount_controls()
	elif not active and was_active:
		_unmount_controls()
	visible = active
	panels[3].visible = mode == Mode.OVERVIEW
	panels[4].visible = mode == Mode.OVERVIEW
	_sync_strategic_controls()
	if mode != Mode.OVERVIEW:
		for button in [_jump_button] + _utility_actions + _zoom_actions:
			if is_instance_valid(button): button.release_focus()
	layout()
	_fit_command_counters.call_deferred()


func _mount_controls() -> void:
	# Snapshot siblings before moving any of them out of the same container.
	_resource_actions.assign(_resource_bar.entries.values())
	for control in [_resource_bar] + _resource_actions + [_jump_button] + _utility_actions:
		originals[control] = {"parent": weakref(control.get_parent()), "index": control.get_index(), "minimum": control.custom_minimum_size}
	_borrow(_resource_bar, self)
	_resource_bar.position = Vector2(-1000, -1000)
	_resource_bar.show() # Its existing CanvasLayer modal and heartbeat retain their lifecycle.
	for key in (["materials", "energy", "crew", "salvage"] if tactical else ["salvage", "materials", "energy", "crew"]):
		_borrow(_resource_bar.entries[key], resources)
	_borrow(_resource_bar.entries.hull, status)
	status.add_child(hull_bar)
	var row := HBoxContainer.new()
	row.name = "ShieldEmp"
	status.add_child(row)
	ship_readouts = HBoxContainer.new()
	ship_readouts.name = "ShipReadouts"
	ship_readouts.add_theme_constant_override("separation", 8)
	status.add_child(ship_readouts)
	hull_instrument = PanelContainer.new()
	hull_instrument.name = "HullInstrument"
	var hull_frame := Holo.instrument_frame(Holo.DEFAULT.friendly, 0.62, 15.0)
	hull_frame.content_margin_left = 12.0
	hull_frame.content_margin_right = 12.0
	hull_instrument.add_theme_stylebox_override("panel", hull_frame)
	ship_readouts.add_child(hull_instrument)
	hull_readout = VBoxContainer.new()
	hull_readout.add_theme_constant_override("separation", 1)
	hull_instrument.add_child(hull_readout)
	ship_readouts.hide()
	for key in ["shields", "jump"]:
		_borrow(_resource_bar.entries[key], row)
	_style_resources(true)
	_borrow(_jump_button, panels[3])
	_jump_button.set_anchors_and_offsets_preset(PRESET_TOP_LEFT)
	for button in _utility_actions:
		_borrow(button, utilities)
	if _skill_button != null:
		_borrow(_skill_button, utilities if tactical else status_actions)
		_sync_strategic_controls()
	_update_action_styles()
	_sync_strategic_controls()
	refresh()


func _unmount_controls() -> void:
	cancel()
	_set_defense_overview_layout(false)
	_restore_action_styles()
	_style_resources(false)
	_release_zoom()
	_restore_controls()
	if hull_bar.get_parent() != null: hull_bar.get_parent().remove_child(hull_bar)
	var row := status.get_node_or_null("ShieldEmp")
	if row != null: row.free()
	if is_instance_valid(ship_readouts): ship_readouts.free()
	ship_readouts = null
	hull_readout = null
	hull_instrument = null
	_jump_button.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_resource_actions.clear()


func _command_frame(tint: Color, opacity: float = 0.62) -> Holo.Frame:
	return Holo.instrument_frame(tint, opacity, 17.0)


# Move only already-owned controls. No duplicate buttons, callbacks or state.
func _set_defense_overview_layout(enabled: bool) -> void:
	if _defense_overview_layout == enabled or _resource_actions.is_empty(): return
	_defense_overview_layout = enabled
	var entries: Dictionary = _resource_bar.entries
	var row: HBoxContainer = status.get_node("ShieldEmp")
	if enabled:
		for node in [metagame, homeworld_row, pressure_value, pressure_bar]: node.reparent(objective_column, false)
		ship_readouts.reparent(command_dock, false)
		resources.reparent(command_dock, false)
		entries.salvage.reparent(utilities, false)
		inventory_button.reparent(utilities, false)
		if not _utility_actions.is_empty():
			var settings := _utility_actions.back() as Button
			utilities.move_child(inventory_button, -1)
			utilities.move_child(entries.salvage, settings.get_index())
			utilities.move_child(inventory_button, settings.get_index())
		utilities.reparent(command_dock, false)
		for group in [ship_readouts, resources, utilities]:
			group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			group.alignment = BoxContainer.ALIGNMENT_CENTER
		utilities.alignment = BoxContainer.ALIGNMENT_END
		command_dock.move_child(ship_readouts, 0)
		command_dock.move_child(_dock_rules[0], 1)
		command_dock.move_child(resources, 2)
		command_dock.move_child(_dock_rules[1], 3)
		entries.salvage.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		details_button.reparent(panels[0], false)
		details_button.icon = null
		details_button.custom_minimum_size = Vector2(48, 54)
		details_button.size_flags_horizontal = Control.SIZE_FILL
		details_button.tooltip_text = "System Status"
		details_button.accessibility_name = "System Status"
		travel_boost.reparent(objective_column, false)
		_utility_panel_style = panels[4].get_theme_stylebox("panel")
		panels[4].add_theme_stylebox_override("panel", _dock_frame)
		command_dock.show()
		_resource_bar.command_dock = true
		if is_instance_valid(_skill_button) and _skill_button.get_parent() == utilities: utilities.move_child(_skill_button, -1)
		entries.hull.reparent(hull_readout, false)
		hull_bar.reparent(hull_readout, false)
		entries.shields.reparent(ship_readouts, false)
		entries.jump.reparent(ship_readouts, false)
		entries.jump.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		entries.salvage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ship_readouts.add_theme_constant_override("separation", 2)
		hull_instrument.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		row.hide()
		ship_readouts.show()
		_resource_bar.salvage_caption = false
		metagame.uppercase = true
		resources.add_theme_constant_override("separation", 5)
		pressure_bar.custom_minimum_size.x = 244
		var identity_frame := Holo.instrument_frame(Holo.DEFAULT.friendly, 0.48, 22.0)
		identity_frame.content_margin_top = 5
		panels[0].add_theme_stylebox_override("panel", identity_frame)
		panels[2].add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	else:
		metagame.reparent(status, false)
		status.move_child(metagame, 0)
		homeworld_row.reparent(status, false)
		pressure_value.reparent(status, false)
		pressure_bar.reparent(status, false)
		status.move_child(homeworld_row, pressure_gap.get_index())
		status.move_child(pressure_value, pressure_gap.get_index())
		status.move_child(pressure_bar, pressure_gap.get_index())
		ship_readouts.reparent(status, false)
		resources.reparent(economy, false)
		utilities.reparent(panels[4], false)
		inventory_button.hide()
		inventory_button.reparent(self, false)
		for group in [ship_readouts, resources, utilities]:
			group.size_flags_horizontal = Control.SIZE_FILL
			group.alignment = BoxContainer.ALIGNMENT_BEGIN
		entries.salvage.reparent(resources, false)
		resources.move_child(entries.salvage, -1 if tactical else 0)
		details_button.reparent(status_actions, false)
		details_button.icon = _details_icon
		details_button.custom_minimum_size = Vector2(48,48)
		details_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		travel_boost.reparent(status_actions, false)
		status_actions.move_child(travel_boost, 0)
		panels[4].add_theme_stylebox_override("panel", _utility_panel_style)
		command_dock.hide()
		_resource_bar.command_dock = false
		for panel in panels: panel.scale = Vector2.ONE
		dock_scale = 1.0
		status_actions.move_child(details_button, 1)
		entries.hull.reparent(status, false)
		hull_bar.reparent(status, false)
		status.move_child(row, -1)
		entries.shields.reparent(row, false)
		entries.jump.reparent(row, false)
		entries.jump.size_flags_horizontal = Control.SIZE_FILL
		entries.salvage.size_flags_horizontal = Control.SIZE_FILL
		row.show()
		ship_readouts.hide()
		_resource_bar.salvage_caption = false
		metagame.uppercase = false
		resources.add_theme_constant_override("separation", 2)
		pressure_bar.custom_minimum_size.x = 210
		if _defense_backing != null:
			for index in [0, 2]: panels[index].add_theme_stylebox_override("panel", _defense_backing if tactical else _legacy_panel)
	# HIDDEN immediately unmounts the controls and restores their original
	# styles. Avoid building a second set of map styles just to discard it.
	if active: _style_resources(true)
	_restore_action_styles()
	if active: _update_action_styles()
	_present_command_counters()


func _style_resources(map_style: bool) -> void:
	for button in _resource_actions:
		var font_size := 20 if not map_style or tactical else 17
		var salvage: bool = _defense_overview_layout and button == _resource_bar.entries.salvage
		var emp: bool = _defense_overview_layout and button == _resource_bar.entries.jump
		var defense: bool = _defense_overview_layout and button in [_resource_bar.entries.hull, _resource_bar.entries.shields]
		if _defense_overview_layout: font_size = 17
		if salvage: font_size = 19
		if emp: font_size = 16
		button.custom_minimum_size.y = 44 if map_style else 48
		if map_style and _defense_overview_layout: button.custom_minimum_size.y = 44
		var original: Dictionary = originals[button]
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			if not map_style:
				button.add_theme_stylebox_override(state, original[state])
				continue
			var base: Holo.Frame = button.get_theme_stylebox(state)
			if not original.has(state): original[state] = base
			var authored: Holo.Frame = original[state]
			var box: Holo.Frame = authored.duplicate()
			var accent := authored.border_color.lerp(Holo.STRATEGIC.edge, 0.53)
			box.bg_color = Holo.STRATEGIC.surface.lerp(authored.bg_color, 0.25)
			box.border_color = Color(accent, 0.78 if state in ["hover", "pressed", "focus"] else 0.54)
			if tactical:
				box.bg_color = Color(Holo.DEFAULT.surface_depth, 0.88)
				box.border_color = Color(authored.border_color, 0.8)
				box.draw_center = state not in ["normal", "focus"]
				if state == "normal": box.border_color.a = 0.0
			box.details = 1 if state in ["pressed", "focus"] else 0
			if _defense_overview_layout and (salvage or emp or defense):
				var tint: Color = Holo.DEFAULT.reward if salvage else (Holo.DEFAULT.emp_color if emp else Holo.DEFAULT.friendly)
				box = Holo.instrument_frame(tint, 0.68 if salvage else (0.18 if emp else 0.58), 11.0 if salvage or emp else 15.0)
				if salvage:
					# Same open readout treatment as the reserves; gold ink and
					# a faint amber illumination retain the currency hierarchy.
					box.details = 0
					box.content_margin_left = 5
					box.content_margin_right = 5
					box.bg_color = Color(tint, 0.08)
					box.border_color = Color(tint, 0.40 if state in ["normal", "disabled"] else 0.90)
					if state in ["normal", "disabled"]: box.draw_center = true
				if defense or emp:
					box.details = 0
					box.content_margin_left = 6.0
					box.content_margin_right = 6.0
					if state in ["normal", "disabled"]:
						box.draw_center = false
						box.border_color.a = 0.0
				if state in ["hover", "pressed", "focus"]: box.border_color = Color(tint, 0.95)
			if _defense_overview_layout and not salvage:
				box.content_margin_left = 4
				box.content_margin_right = 4
			box.shadow_size = 0
			button.add_theme_stylebox_override(state, box)
		button.add_theme_font_size_override("font_size", font_size)
		var value_font := Type.face(Type.Reserve) if map_style and tactical else (Holo.DISPLAY_FONT if map_style else Presentation.UI_FONT)
		button.add_theme_font_override("font", value_font)
		for label in button.get_node("Values").get_children():
			if label is not Label: continue
			label.add_theme_font_size_override("font_size", font_size)
			label.add_theme_font_override("font", value_font)
			if label.name == "Base":
				if button == _resource_bar.entries.salvage:
					label.add_theme_color_override("font_color", Holo.DEFAULT.reward.lightened(0.28) if salvage else Color("edf3fa"))
					label.add_theme_color_override("font_outline_color", Color(Holo.DEFAULT.reward, 0.24) if salvage else Color.TRANSPARENT)
					label.add_theme_constant_override("outline_size", 2 if salvage else 0)
				if button == _resource_bar.entries.jump: label.add_theme_color_override("font_color", Holo.DEFAULT.emp_bright if emp else Color("edf3fa"))
		var glyph: Control = button.get_node_or_null("Values/Glyph")
		if is_instance_valid(glyph):
			glyph.custom_minimum_size = Vector2(18, 18) if emp else (Vector2(26, 24) if salvage else Vector2(23, 22))


func set_tactical(value: bool) -> void:
	if tactical == value: return
	tactical = value
	_ftl_available = false
	hull_bar.animate_changes = tactical
	economy.vertical = tactical
	identity_rule.visible = tactical
	identity_slash.visible = tactical
	identifier.add_theme_font_override("font", Type.face(Type.Identity) if tactical else Holo.DISPLAY_FONT)
	faction_label.add_theme_font_override("font", Type.face(Type.Body) if tactical else Presentation.UI_FONT)
	metagame.add_theme_font_override("font", Type.face(Type.Command) if tactical else Presentation.UI_FONT)
	metagame.add_theme_font_size_override("font_size", 23 if tactical else 14)
	_set_defense_overview_layout(false)
	var backing := Holo.frame("compact", Holo.DEFAULT.friendly)
	backing.border_color.a = 0.0
	backing.shadow_size = 0
	backing.details = 0
	backing.bg_color.a = 0.82
	backing.set_content_margin_all(7)
	_defense_backing = backing
	for index in [0, 2, 3, 4]:
		panels[index].add_theme_stylebox_override("panel", backing if tactical and index in [0, 2] else (
			StyleBoxEmpty.new() if tactical else _legacy_panel))
	if active:
		_style_resources(true)
		if _resource_bar.entries.has("salvage") and _resource_bar.entries.salvage.get_parent() == resources:
			resources.move_child(_resource_bar.entries.salvage, -1 if tactical else 0)
		if _skill_button != null and originals.has(_skill_button):
			_skill_button.reparent(utilities if tactical else status_actions)
		if tactical: _update_action_styles()
		else: _restore_action_styles()
	_sync_strategic_controls()
	refresh()


func _update_action_styles() -> void:
	if not tactical: return
	for button in [_jump_button, _skill_button, details_button] + _utility_actions + _zoom_actions:
		if not is_instance_valid(button) or _action_styles.has(button): continue
		var saved := {"minimum": button.custom_minimum_size, "font": button.get_theme_font("font"),
			"font_size": button.get_theme_font_size("font_size"), "boxes": {}, "colors": {}}
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			saved.boxes[state] = button.get_theme_stylebox(state)
		for color in ["font_color", "font_hover_color", "font_pressed_color",
				"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
			saved.colors[color] = button.get_theme_color(color)
		_action_styles[button] = saved
		var primary: bool = button in [_jump_button, _skill_button]
		button.custom_minimum_size.x = 150 if primary else button.custom_minimum_size.x
		Holo.tactical_action(button, primary, Color.TRANSPARENT, not primary)
		if _defense_overview_layout:
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
				var tint: Color = Holo.DEFAULT.friendly if primary else Holo.DEFAULT.edge
				var box := Holo.instrument_frame(tint, 0.75 if primary else 0.26, 13.0 if primary else 5.0)
				box.details = 1 if primary or state in ["hover", "pressed", "focus"] else 0
				if not primary and state == "normal": box.draw_center = false
				box.content_margin_left = 16 if button == _skill_button else 10
				box.content_margin_right = 10
				box.border_color.a = 0.30 if state == "disabled" else (0.95 if state in ["hover", "pressed", "focus"] else (0.78 if primary else 0.28))
				button.add_theme_stylebox_override(state, box)
		if button in _zoom_actions: button.add_theme_font_size_override("font_size", 24)
		if _defense_overview_layout and button == details_button:
			for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			button.custom_minimum_size = Vector2(48,54)


func _restore_action_styles() -> void:
	for button in _action_styles.keys(): _restore_action_style(button)


func _restore_action_style(button: Button) -> void:
	if not is_instance_valid(button) or not _action_styles.has(button): return
	var saved: Dictionary = _action_styles[button]
	button.custom_minimum_size = saved.minimum
	button.add_theme_font_override("font", saved.font)
	button.add_theme_font_size_override("font_size", saved.font_size)
	for key in saved.boxes: button.add_theme_stylebox_override(key, saved.boxes[key])
	for key in saved.colors: button.add_theme_color_override(key, saved.colors[key])
	_action_styles.erase(button)


func refresh() -> void:
	identifier.text = ("%02d   %s" if tactical else "%02d | %s") % [system_number,system_name.to_upper() if tactical else system_name]
	queue_layout()

func queue_layout() -> void:
	if _layout_queued or not is_inside_tree(): return
	_layout_queued = true
	_flush_layout.call_deferred()


func _flush_layout() -> void:
	_layout_queued = false
	if is_inside_tree(): layout()


func layout() -> void:
	var started := FrameTiming.begin_work()
	_perform_layout()
	FrameTiming.end_work("strategic_hud_layout", started)


func _perform_layout() -> void:
	if not active: return
	var inset := Vector4(12,12,12,12)
	if OS.has_feature("android"):
		inset += preload("res://scripts/ui/battle_layout.gd").safe_insets(self)
	# Keep longer generated names readable inside the existing screen space.
	var title_width: float = title.get_theme_font("font").get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,96).x
	var title_size := mini(96, int(96 * size.x * 0.9 / maxf(1, title_width)))
	if title.get_theme_font_size("font_size") != title_size:
		title.add_theme_font_size_override("font_size", title_size)
	var identifier_width: float = identifier.get_theme_font("font").get_string_size(identifier.text,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x
	var heading_size := 27 if tactical else 20
	if identifier.get_theme_font_size("font_size") != heading_size:
		identifier.add_theme_font_size_override("font_size", heading_size)
	identifier.clip_text = false
	identifier.tooltip_text = identifier.text
	identifier.custom_minimum_size.x = minf(identifier_width*20.0/30.0+8,size.x*0.24)
	identifier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _defense_overview_layout:
		_layout_command_dock(inset)
		return
	for panel in panels: panel.reset_size()
	panels[0].custom_minimum_size.x = 0
	panels[0].size.x = minf(panels[0].size.x,size.x-inset.x-inset.z-(0 if focused else panels[3].size.x+10))
	panels[0].position = Vector2(inset.x,inset.y)
	panels[2].position = Vector2(inset.x,size.y-panels[2].size.y-inset.w)
	panels[3].position = Vector2(size.x-panels[3].size.x-inset.z,inset.y)
	if tactical and not focused and panels[0].get_rect().grow(8).intersects(panels[3].get_rect()):
		panels[3].position.y = panels[0].get_rect().end.y + 6
	panels[4].position = size-panels[4].size-Vector2(inset.z,inset.w)
	if tactical and panels[2].get_rect().grow(8).intersects(panels[4].get_rect()):
		panels[4].position.y = panels[2].position.y - panels[4].size.y - 6
	panels[1].position = Vector2(size.x-panels[1].size.x-inset.z,panels[4].position.y-panels[1].size.y-10)
	title.position = Vector2(0,size.y*0.38)
	title.size = Vector2(size.x,124)
	subtitle.position = Vector2(0,size.y*0.38+128)
	subtitle.size = Vector2(size.x,62)
	reserved.clear()
	for panel in panels:
		if panel.visible: reserved.append(panel.get_global_rect().grow(4))
	geometry_changed.emit()

# Keep the layout fixed. Fit the complete row as a single unit only when
# necessary; desktop uses a slightly smaller common scale, not a second layout.
func _layout_command_dock(inset: Vector4) -> void:
	_present_command_counters()
	var available := maxf(1.0, size.x - inset.x - inset.z)
	var dock: Control = panels[4]
	dock.custom_minimum_size.x = 0
	var natural: Vector2 = dock.get_combined_minimum_size()
	var preferred := 1.0 if OS.has_feature("android") else 0.88
	dock_scale = minf(preferred, available / maxf(1.0, natural.x))
	for panel in [panels[0], panels[3], objective_panel, dock]:
		panel.scale = Vector2.ONE * dock_scale
		panel.reset_size()
	dock.size = Vector2(available / dock_scale, natural.y)
	dock.position = Vector2(inset.x, size.y - inset.w - dock.size.y * dock_scale)
	_fit_command_counters.call_deferred()
	panels[0].position = Vector2(inset.x,inset.y)
	objective_panel.position = Vector2(size.x - inset.z - objective_panel.size.x * dock_scale, inset.y)
	if panels[0].get_global_rect().grow(8).intersects(objective_panel.get_global_rect()):
		objective_panel.position.y = panels[0].position.y + panels[0].size.y * dock_scale + 8
	panels[3].position = Vector2((size.x - panels[3].size.x * dock_scale) * 0.5, inset.y)
	if panels[3].visible:
		for header_panel in [panels[0], objective_panel]:
			if panels[3].get_global_rect().grow(8).intersects(header_panel.get_global_rect()):
				panels[3].position.y = maxf(panels[3].position.y, header_panel.position.y + header_panel.size.y * dock_scale + 8)
	title.position = Vector2(0,size.y*0.38)
	title.size = Vector2(size.x,124)
	subtitle.position = Vector2(0,size.y*0.38+128)
	subtitle.size = Vector2(size.x,62)
	reserved.clear()
	for panel in panels:
		if panel.visible: reserved.append(panel.get_global_rect().grow(4))
	geometry_changed.emit()


# Availability is driven by the expedition, not the HUD.
func set_inventory_access(available: bool, enabled: bool, count: int, targeting: bool) -> void:
	available = available and _defense_overview_layout
	if inventory_button.visible != available:
		inventory_button.visible = available
		queue_layout()
	inventory_button.disabled = not enabled
	var caption := "Cancel Ion targeting" if targeting else "Inventory (%d)" % count
	if inventory_button.tooltip_text != caption:
		inventory_button.tooltip_text = caption
		inventory_button.accessibility_name = caption
	_inventory_icon.visible = not targeting
	var label := "×" if targeting else ""
	if inventory_button.text != label: inventory_button.text = label


func regions() -> Array[Rect2]:
	return reserved if active else []

func prepare_introduction(name_value: String, number: int, geography: String = "") -> void:
	cancel()
	system_name = name_value
	system_number = number
	title.text = name_value.to_upper()
	subtitle.text = "SYSTEM %02d" % number
	if not geography.is_empty(): subtitle.text += " · " + geography.to_upper()
	title.modulate.a = 0
	subtitle.modulate.a = 0
	title.show()
	subtitle.show()
	for panel in panels:
		panel.modulate.a = 0
		panel.mouse_filter = MOUSE_FILTER_IGNORE
	if is_instance_valid(_command_contents): _command_contents.modulate.a = 0
	for panel in panels:
		for button in panel.find_children("*","BaseButton",true,false):
			blocked_buttons[button] = [button.disabled,button.focus_mode]
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
	mouse_filter = MOUSE_FILTER_STOP
	layout()

func introduce(duration: float) -> bool:
	var request: int = revision
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	motion.tween_property(title,"modulate:a",1.0,0.6).set_delay(duration*0.08)
	motion.tween_property(subtitle,"modulate:a",1.0,0.5).set_delay(duration*0.28)
	motion.chain().tween_interval(maxf(0.0,duration*0.78-(duration*0.28+0.5)))
	motion.chain().tween_property(title,"modulate:a",0.0,duration*0.12)
	motion.parallel().tween_property(subtitle,"modulate:a",0.0,duration*0.12)
	for i in range(panels.size()):
		motion.parallel().tween_property(panels[i],"modulate:a",1.0,duration*0.06).set_delay(i*duration*0.0125+duration*0.12)
	if is_instance_valid(_command_contents):
		motion.parallel().tween_property(_command_contents, "modulate:a", 1.0, duration*0.06).set_delay(4*duration*0.0125+duration*0.12)
	motion.chain().tween_callback(settled.emit)
	await settled
	if request != revision or not is_inside_tree(): return false
	title.hide()
	subtitle.hide()
	restore_input()
	mouse_filter = MOUSE_FILTER_IGNORE
	for panel in panels: panel.mouse_filter = MOUSE_FILTER_STOP
	return true

func introduce_opening(duration: float) -> bool:
	var request := revision
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	motion.tween_property(title, "modulate:a", 0.94, duration * 0.13).set_delay(duration * 0.40)
	motion.tween_property(subtitle, "modulate:a", 0.88, duration * 0.13).set_delay(duration * 0.45)
	motion.chain().tween_property(title, "modulate:a", 0.0, duration * 0.19)
	motion.parallel().tween_property(subtitle, "modulate:a", 0.0, duration * 0.18)
	for index in panels.size():
		motion.parallel().tween_property(panels[index], "modulate:a", 1.0, duration * 0.14).set_delay(duration * (0.18 + 0.025 * index))
	if is_instance_valid(_command_contents):
		motion.parallel().tween_property(_command_contents, "modulate:a", 1.0, duration * 0.14).set_delay(duration * (0.18 + 0.025 * 4))
	# Keep input locked until the opening camera and chart have settled.
	motion.parallel().tween_interval(duration * 0.42)
	motion.chain().tween_callback(settled.emit)
	await settled
	if request != revision or not is_inside_tree(): return false
	title.hide()
	subtitle.hide()
	restore_input()
	mouse_filter = MOUSE_FILTER_IGNORE
	for panel in panels: panel.mouse_filter = MOUSE_FILTER_STOP
	return true


func restore_input() -> void:
	for button in blocked_buttons:
		if is_instance_valid(button):
			button.disabled = blocked_buttons[button][0]
			button.focus_mode = blocked_buttons[button][1]
	blocked_buttons.clear()

func cancel() -> void:
	restore_input()
	revision += 1
	if motion and motion.is_valid(): motion.kill()
	if is_instance_valid(title):
		title.hide()
		subtitle.hide()
	for panel in panels:
		panel.modulate.a = 1
		panel.mouse_filter = MOUSE_FILTER_STOP
	if is_instance_valid(_command_contents): _command_contents.modulate.a = 1
	mouse_filter = MOUSE_FILTER_IGNORE
	settled.emit()

func _exit_tree() -> void:
	cancel()
	if is_instance_valid(hull_bar) and hull_bar.get_parent()==null: hull_bar.free()

# Zoom controls belong to a map generation, not to the screen. Replacement is explicit.
func attach_zoom(map: Control) -> void:
	if not active: return
	if _zoom_source != null and _zoom_source.get_ref() == map: return
	_release_zoom()
	_zoom_source = weakref(map)
	map.external_zoom_controls = true
	if defense_mode:
		map.zoom_controls.hide()
		return
	for button in map.zoom_controls.get_children():
		_zoom_actions.append(button)
		_borrow(button, utilities)
	if tactical and is_instance_valid(_skill_button) and _skill_button.get_parent() == utilities:
		utilities.move_child(_skill_button, -1)
	_update_action_styles()
	queue_layout()


func _release_zoom() -> void:
	var map: Node = _zoom_source.get_ref() if _zoom_source != null else null
	if map != null: map.external_zoom_controls = false
	for button in _zoom_actions:
		if not is_instance_valid(button): continue
		_restore_action_style(button)
		var saved: Dictionary = originals[button]
		var parent: Node = saved.parent.get_ref()
		if parent != null:
			button.reparent(parent)
			parent.move_child(button, mini(saved.index, parent.get_child_count() - 1))
		else:
			button.get_parent().remove_child(button)
			button.queue_free()
		originals.erase(button)
	_zoom_actions.clear()
	_zoom_source = null


# Read-only facts from the expedition screen; no gameplay state is stored here.
func set_metagame(profile: String, pressure: int, access: String) -> void:
	defense_mode = false
	warzone_mode = false
	_sync_strategic_controls()
	metagame.text = "%s · PRESSURE %d / 12\n%s" % [profile, pressure, access]
	metagame.add_theme_color_override("font_color", Color("ff8e9b") if pressure >= 7 else (Color("e3bb6b") if pressure >= 4 else Holo.STRATEGIC.muted))
	queue_layout()

# Presentation only: use the same pressure denominator as the strategic simulation.
func set_defense_status(state: Resource) -> void:
	# A travel sample arrives every frame. Build the final visible captions once
	# instead of briefly clearing/replacing them and invalidating the entire dock.
	var mode_changed := not defense_mode or warzone_mode
	var next_invasion: bool = state.defense.invasion != null
	mode_changed = mode_changed or invasion_layout != next_invasion
	defense_mode = true
	warzone_mode = false
	invasion_layout = next_invasion
	var ratio := clampf(state.defense.pressure / maxf(1.0,state.defense.tuning.pressure_maximum),0,1)
	var pressure_caption := "PRESSURE    %d / %d" % [int(state.defense.pressure),int(state.defense.tuning.pressure_maximum)]
	var available: bool = state.can_jump()
	var newly_available := available and not _ftl_available
	var access_changed := available != _ftl_available
	_ftl_available = available
	var mission: String
	if state.defense.complete:
		mission = "System secured" if invasion_layout else "System liberated"
	elif state.defense.mothership_destroyed():
		mission = "Command Collapse · Clear threats" if state.opening_relief_active() else "Clear remaining threats"
	elif state.defense.mothership_advancing:
		mission = "Intercept the mothership"
	elif state.defense.revealed:
		mission = "Neutralize the mothership"
	else:
		mission = "Protect the Homeworld"
	pressure_bar.value = ratio*100
	var pressure_tint := Holo.DEFAULT.friendly if ratio < 0.5 else (Holo.DEFAULT.warning if ratio < 0.8 else Holo.DEFAULT.hostile)
	pressure_fill.set_tint(pressure_tint)
	if invasion_layout:
		var invasion = state.defense.invasion
		if state.defense.complete:
			pressure_caption = "FTL ready" if available else ("Finish Random Arsenal at the outpost" if not state.arsenal.random_offers.is_empty() else "Finish pending decisions")
		elif state.defense.mothership_destroyed():
			pressure_caption = "Fighters %d · Missiles %d" % [state.defense.active_attackers(), state.defense.missiles.active.size()]
		elif invasion.all_liberated():
			pressure_caption = "+%d%% damage against the mothership" % roundi(invasion.rules.superiority_damage * 100.0)
		else:
			pressure_caption = ""
		_present_homeworld_integrity(state.defense.integrity, state.defense.tuning.base_integrity)
	if not tactical and not pressure_caption.is_empty(): mission = pressure_caption + "\n" + mission
	var boost := "Travel +50%" if state.poi_effects.fuel > 0 else ""
	var layout_changed := mode_changed or access_changed or pressure_value.text != pressure_caption or metagame.text != mission or travel_boost.text != boost
	if pressure_value.text != pressure_caption: pressure_value.text = pressure_caption
	if metagame.text != mission: metagame.text = mission
	if travel_boost.text != boost: travel_boost.text = boost
	var label_tint: Color = Holo.DEFAULT.friendly if invasion_layout else pressure_tint
	if pressure_value.get_theme_color("font_color") != label_tint: pressure_value.add_theme_color_override("font_color", label_tint)
	if metagame.get_theme_color("font_color") != Holo.DEFAULT.text: metagame.add_theme_color_override("font_color", Holo.DEFAULT.text)
	var tooltip := "Pressure %.1f / %.1f" % [state.defense.pressure,state.defense.tuning.pressure_maximum]
	if pressure_bar.tooltip_text != tooltip: pressure_bar.tooltip_text = tooltip
	_sync_strategic_controls(layout_changed)
	if newly_available and _defense_overview_layout and is_instance_valid(_jump_button) and _jump_button.is_visible_in_tree():
		Motion.reveal(_jump_button, 0.24)
	if layout_changed: queue_layout()


func _present_homeworld_integrity(integrity: int, maximum: int) -> void:
	var ratio := clampf(float(integrity) / maxf(1.0, float(maximum)), 0.0, 1.0)
	var tint := Holo.integrity_color(ratio)
	var caption := "%d%%" % roundi(ratio * 100.0)
	if homeworld_bar.max_value != maximum: homeworld_bar.max_value = maximum
	if homeworld_bar.value != integrity: homeworld_bar.value = integrity
	homeworld_fill.set_tint(tint)
	if homeworld_value.text != caption: homeworld_value.text = caption
	if homeworld_value.get_theme_color("font_color") != tint:
		homeworld_value.add_theme_color_override("font_color", tint)
	var description := "Homeworld integrity %d / %d (%s)" % [integrity, maximum, caption]
	if homeworld_row.tooltip_text != description:
		homeworld_row.tooltip_text = description
		homeworld_bar.accessibility_name = description


func set_warzone_status(state: Resource) -> void:
	defense_mode = false
	warzone_mode = true
	var operation = state.warzone
	lattice_mode = operation.is_lattice()
	if lattice_mode:
		_present_lattice_status(state, operation)
	else:
		_warzone_holding = false
		_set_legacy_warzone_text(state, operation)
	metagame.add_theme_color_override("font_color", Holo.STRATEGIC.muted)
	wait_button.text = "Waiting %.1fs" % (ceilf(_wait_elapsed * 2.0) / 2.0) if _wait_held else "Hold to Wait"
	wait_button.disabled = operation.complete or state.navigation.leg_active or not state.can_navigate()
	_sync_strategic_controls()
	queue_layout()


# The button is deliberately a hold gesture; no one-second click is
# connected to gameplay. The coordinator owns elapsed strategic time.
func set_wait_held(held: bool, seconds: float = 0.0) -> void:
	_wait_held = held
	_wait_elapsed = maxf(0.0, seconds) if held else 0.0
	wait_button.text = "Waiting %.1fs" % (ceilf(_wait_elapsed * 2.0) / 2.0) if held else "Hold to Wait"


func _present_lattice_status(state: Resource, operation: RefCounted) -> void:
	var goal: int = operation.tuning.effort_goal
	var percent := clampi(roundi(100.0 * operation.effort / goal), 0, 100)
	war_effort_bar.max_value = goal
	war_effort_bar.value = operation.effort
	war_effort_bar.accessibility_name = "War Effort %d of %d" % [operation.effort, goal]
	metagame.text = "WAR EFFORT  %d%%" % percent
	_warzone_holding = false
	if operation.complete:
		metagame.text = state.warzone_outcome.grade + " · FTL Ready"
		warzone_mission.text = "Sector secured · FTL available"
	elif operation.final_command >= 0:
		var target: int = operation.final_command
		var command_name: String = operation.objective_name(target)
		_warzone_holding = operation._command_ready()
		if _warzone_holding:
			var seconds: int = operation.tuning.consolidation_seconds
			warzone_mission.text = "FINAL · Hold %s · %d/%ds" % [command_name, operation.consolidation, seconds]
			warzone_hold_bar.max_value = seconds
			warzone_hold_bar.value = operation.consolidation
			warzone_hold_bar.accessibility_name = "Final objective consolidation %d of %d seconds" % [operation.consolidation, seconds]
		else:
			warzone_mission.text = "FINAL · Secure %s + supply" % command_name
	else:
		warzone_mission.text = "Capture supplied territory · %d Effort remaining" % maxi(0, goal - operation.effort)
	if not operation.complete and operation.player_alert > 0:
		var alert: String = "HUNTED" if operation.player_hunter >= 0 else ("HIGH" if operation.player_alert >= operation.tuning.alert_to_hunt else "RISING")
		warzone_mission.text += "\nENEMY ALERT · " + alert
	var counts := [operation.fleet_count("allied"), operation.fleet_count("hostile"),
		0 if operation.complete else operation.engagement_count()]
	for i in warzone_counts.size():
		warzone_counts[i].text = ["A %d", "H %d", "%d"][i] % counts[i]
	var allied: int = operation.objectives.filter(func(site): return site.owner == "allied").size()
	var hostile: int = operation.objectives.filter(func(site): return site.owner == "hostile").size()
	territory_bar.max_value = maxi(1, allied + hostile)
	territory_bar.value = allied
	territory_bar.accessibility_name = "Territory · %d allied, %d hostile" % [allied, hostile]
	if _warzone_instance != operation.get_instance_id():
		_warzone_instance = operation.get_instance_id()
		_warzone_effort = operation.effort
		_warzone_event = operation.event_revision
		war_effort_gain.text = ""
		warzone_warning_text.text = ""
	if operation.effort > _warzone_effort:
		if _gain_fade != null: _gain_fade.kill()
		war_effort_gain.text = "+%d" % (operation.effort - _warzone_effort)
		war_effort_gain.modulate.a = 1.0
		_gain_fade = create_tween()
		_gain_fade.tween_property(war_effort_gain, "modulate:a", 0.0, 0.4).set_delay(1.0)
	_warzone_effort = operation.effort
	if operation.event_revision != _warzone_event:
		for event in operation.events_since(_warzone_event):
			if event.begins_with("FINAL DEFENSE"):
				_flash_warzone_warning("FINAL DEFENSE · HOSTILES CONVERGING")
			elif event.begins_with("Hostile pursuit inbound"):
				_flash_warzone_warning("HOSTILE PURSUIT INBOUND")
			elif event.begins_with("Hostile patrol responding"):
				_flash_warzone_warning("Hostile patrol responding")
			elif event.begins_with("Hostile counterattack"):
				_flash_warzone_warning("Counterattack")
			elif event.begins_with("Allied") and event.ends_with("destroyed."):
				_flash_warzone_warning("Allied fleet lost")
			elif event.contains("captured"):
				_flash_warzone_warning("Site captured" if event.begins_with("Allied") else "Site lost")
			elif event.contains("reinforcements entering the sector."):
				_flash_warzone_warning(event.get_slice(" ", 0) + " reinforcements")
			elif event.begins_with("Capture link severed"):
				_flash_warzone_warning("Capture link severed")
			elif event.contains("Severed hostile supply"):
				_flash_warzone_warning("Hostile supply cut")
		_warzone_event = operation.event_revision


func _flash_warzone_warning(message: String) -> void:
	if _warning_fade != null: _warning_fade.kill()
	warzone_warning_text.text = message
	warzone_warning.modulate.a = 1.0
	_warning_fade = create_tween()
	_warning_fade.tween_property(warzone_warning, "modulate:a", 0.0, 0.35).set_delay(2.5)
	_warning_fade.tween_callback(func():
		warzone_warning_text.text = ""
		warzone_warning.hide())


func _set_legacy_warzone_text(state: Resource, operation: RefCounted) -> void:
	metagame.text = "WARZONE · OBJECTIVES %d / %d\nFleets · Allied %d / Hostile %d · %d fights" % [
		operation.controlled(), state.Warzone.REQUIRED_OBJECTIVES,
		operation.fleet_count("allied"), operation.fleet_count("hostile"), operation.engagement_count()]
	if operation.complete:
		metagame.text += "\n" + state.warzone_outcome.grade
	elif operation.consolidation > 0:
		metagame.text += "\nHolding · %ds / %ds" % [operation.consolidation, operation.tuning.consolidation_seconds]
	else:
		var threat: String = operation.main_threat()
		metagame.text += "\n" + (threat if not threat.is_empty() else "Capture and hold two objectives")
	if not operation.events.is_empty():
		var latest: String = operation.events.back()
		metagame.text += "\n" + (latest.left(40) + "…" if latest.length() > 40 else latest)



func _sync_strategic_controls(refresh_counters := true) -> void:
	_set_defense_overview_layout(tactical and defense_mode and (mode == Mode.OVERVIEW or (focused and persistent_focus)))
	objective_panel.visible = _defense_overview_layout
	panels[3].visible = mode == Mode.OVERVIEW and (not defense_mode or _ftl_available)
	if is_instance_valid(_jump_button) and active and _jump_button.get_parent() == panels[3]:
		_jump_button.visible = panels[3].visible
	pressure_bar.visible = not invasion_layout and (_defense_overview_layout or (defense_mode and mode == Mode.OVERVIEW))
	pressure_gap.visible = defense_mode and mode == Mode.OVERVIEW and not _defense_overview_layout and not invasion_layout
	var show_objective := _defense_overview_layout or (defense_mode and mode == Mode.OVERVIEW)
	homeworld_row.visible = invasion_layout and show_objective
	pressure_value.visible = not pressure_value.text.is_empty() and (
		_defense_overview_layout or (defense_mode and mode == Mode.OVERVIEW and tactical))
	var show_actions: bool = mode == Mode.OVERVIEW and (defense_mode or warzone_mode)
	panels[1].visible = not _defense_overview_layout and (show_actions or (mode == Mode.OVERVIEW and _skill_button != null and _skill_button.visible))
	details_button.visible = show_actions or _defense_overview_layout
	panels[2].visible = not _defense_overview_layout
	panels[4].visible = mode == Mode.OVERVIEW or _defense_overview_layout
	if _defense_overview_layout:
		command_dock.show()
		utilities.show()
		if refresh_counters: _present_command_counters()
	travel_boost.visible = not travel_boost.text.is_empty() and defense_mode and (mode == Mode.OVERVIEW or _defense_overview_layout)
	wait_button.visible = show_actions and warzone_mode
	lattice_button.visible = show_actions and warzone_mode and lattice_mode
	var show_lattice := show_actions and warzone_mode and lattice_mode
	for control in [war_effort_bar, warzone_summary, territory_bar, warzone_mission]: control.visible = show_lattice
	warzone_hold_bar.visible = show_lattice and _warzone_holding
	var connection_warning := warzone_warning_text.text in ["Capture link severed", "Hostile supply cut"]
	warzone_warning.visible = show_lattice and not warzone_warning_text.text.is_empty() \
		and (lattice_button.button_pressed or not connection_warning)
