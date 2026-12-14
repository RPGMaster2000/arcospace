extends Button

const BuildProfile = preload("res://scripts/build_profile.gd")
# RESPONSIBILITY: Battle utility navigation. Settings retains audio, pause and exit ownership.
signal main_menu_requested
signal developer_one_hit_kill_changed(enabled: bool)
signal focus_demo_requested
var developer_one_hit_kill_available := false
var developer_one_hit_kill_enabled := false
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
@export var menu_width: float = 300.0
## TUNE: Open toward the viewscreen so the resource column stays readable.
@export var popup_indent: float = 124.0
var _lethal_hit: CheckButton
var menu: CanvasLayer
var popup: ColorRect
var panel: PanelContainer
var settings_option: Button
var info_option: Button
var close_button: Button
var information: CanvasLayer
var popup_top := 0.0
var opens_upwards := false


func _ready() -> void:
	name = "BattleMenu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(48, 48)
	tooltip_text = "Battle Menu"
	Style.action(self)
	menu = preload("res://scripts/ui/settings_menu.gd").new()
	add_child(menu)
	menu.main_menu_requested.connect(func(): main_menu_requested.emit())
	information = preload("res://scripts/ui/info_overlay.gd").new()
	add_child(information)
	var navigation := CanvasLayer.new()
	navigation.layer = 210
	add_child(navigation)
	popup = ColorRect.new()
	popup.color = Color(0, 0, 0, 0.25)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	navigation.add_child(popup)
	popup.gui_input.connect(
		func(event):
			if (
				(
					event is InputEventMouseButton
					and event.button_index == MOUSE_BUTTON_LEFT
					and event.pressed
				)
				or (event is InputEventScreenTouch and event.pressed)
			):
				_request_dismiss()
	)
	panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", Style.style(Style.COLORS.special))
	popup.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	settings_option = _entry(column, "Settings", menu.present)
	info_option = _entry(column, "GAME REFERENCE", information.show_legend)
	var focus_demo := _entry(column, "DEV: Guided Focus", focus_demo_requested.emit)
	focus_demo.hide()
	if developer_one_hit_kill_available:
		var lethal_hit := CheckButton.new()
		_lethal_hit = lethal_hit
		lethal_hit.visible = BuildProfile.developer_tools()
		lethal_hit.name = "DeveloperOneHitKill"
		lethal_hit.text = "DEV: One-Hit Kill"
		lethal_hit.custom_minimum_size = Vector2(menu_width, 56)
		lethal_hit.add_theme_font_size_override("font_size", 21)
		lethal_hit.set_pressed_no_signal(developer_one_hit_kill_enabled)
		lethal_hit.toggled.connect(func(enabled: bool):
			if BuildProfile.developer_tools(): developer_one_hit_kill_changed.emit(enabled))
		Style.action(lethal_hit)
		column.add_child(lethal_hit)
	close_button = _entry(column, "Close", _request_dismiss, false)
	pressed.connect(
		func():
			if is_instance_valid(_lethal_hit): _lethal_hit.visible = BuildProfile.developer_tools()
			focus_demo.visible = BuildProfile.developer_tools()
			panel.position = global_position + Vector2(popup_indent, size.y + 8)
			if opens_upwards:
				panel.position = Vector2(global_position.x, global_position.y - panel.get_combined_minimum_size().y - 10.0)
			panel.position.y = maxf(panel.position.y, popup_top)
			panel.size.x = menu_width
			Motion.open_window(popup)
			settings_option.grab_focus()
	)
	popup.hide()


func _request_dismiss() -> void:
	Motion.close_window(popup, dismiss)


func dismiss() -> void:
	Motion.reset_window(popup)
	popup.hide()
	grab_focus()


func _input(event: InputEvent) -> void:
	if Motion.window_closing(popup):
		get_viewport().set_input_as_handled()
		return
	if popup.visible and event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()


func _entry(column: VBoxContainer, caption: String, action: Callable, navigate: bool = true) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(menu_width, 56)
	button.add_theme_font_size_override("font_size", 21)
	Style.action(button)
	column.add_child(button)
	button.pressed.connect(
		func():
			if Motion.window_closing(popup): return
			if navigate: dismiss()
			action.call()
	)
	return button


func _draw() -> void:
	var center := size * 0.5
	var steel := has_meta(&"command_key_styles")
	var ink := Color("#dceaf5") if steel else Color("a9e7ff")
	if steel: center.y -= 4.0
	for y in [-7, 0, 7]:
		draw_line(center + Vector2(-10, y), center + Vector2(10, y), ink, 3, true)
	if steel:
		var hinge := Vector2(center.x, size.y - 12.0)
		draw_polyline(PackedVector2Array([hinge + Vector2(-4, 2), hinge + Vector2(0, -2), hinge + Vector2(4, 2)]), ink, 1.2, true)
