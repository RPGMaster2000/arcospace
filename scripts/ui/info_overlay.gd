extends CanvasLayer

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Present shared descriptions and legends with optional controller-owned footer actions.
# Shared modal for descriptions/legend; an optional footer hosts controller-owned actions.
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
var shade: ColorRect
var panel: PanelContainer
var body: RichTextLabel
var extra: VBoxContainer
var close: Button
var previous_focus: Control
var _column: VBoxContainer
var _safe: Rect2
## Long strategic reports use a bounded, stable scroll region instead of measuring
## wrapped rich text and resizing the dialog in response to every body resize.
var stable_report_layout := false
var major_transition := false
const Layout = preload("res://scripts/ui/battle_layout.gd")


func _ready() -> void:
	layer = 120
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, .8)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Holo.frame("dialog"))
	shade.add_child(panel)
	_column = VBoxContainer.new()
	panel.add_child(_column)
	close = Button.new()
	close.text = "Close"
	close.custom_minimum_size.y = 48
	Presentation.action(close)
	close.pressed.connect(_request_dismiss)
	_column.add_child(close)
	var scroll = preload("res://scripts/ui/encounter_scroll.gd").new()
	scroll.explicit_touch_drag = true
	scroll.kinetic_touch_drag = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(scroll)
	if stable_report_layout:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	body = RichTextLabel.new()
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.meta_clicked.connect(func(section): show_reference(str(section)))
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_override("normal_font", Presentation.UI_FONT)
	var bold_font = FontVariation.new()
	bold_font.base_font = ThemeDB.fallback_font
	bold_font.variation_embolden = 0.7
	bold_font.fallbacks = [Presentation.EMOJI_FONT]
	body.add_theme_font_override("bold_font", bold_font)
	body.add_theme_font_size_override("normal_font_size", 22)
	body.add_theme_font_size_override("bold_font_size", 22)
	scroll.add_child(body)
	if not stable_report_layout: body.resized.connect(_fit_height.call_deferred)
	extra = VBoxContainer.new()
	_column.add_child(extra)
	extra.hide()
	if not stable_report_layout: extra.minimum_size_changed.connect(_fit_height.call_deferred)
	shade.resized.connect(_fit)
	_fit()
	shade.hide()


func _fit() -> void:
	_safe = Layout.safe_bounds(shade.size, Layout.safe_insets(shade)).grow(-24)
	if stable_report_layout:
		panel.size = Vector2(minf(760.0, _safe.size.x), minf(560.0, _safe.size.y))
		panel.position = _safe.get_center() - panel.size * 0.5
	else:
		panel.size.x = minf(760, _safe.size.x)
		_fit_height.call_deferred()


func _fit_height() -> void:
	if stable_report_layout or not shade.visible: return
	var padding := panel.get_theme_stylebox("panel").get_minimum_size().y
	var content_height := _column.get_combined_minimum_size().y + body.get_content_height() + padding + 8
	panel.size.y = clampf(content_height, minf(120, _safe.size.y), _safe.size.y)
	panel.position = _safe.get_center() - panel.size * 0.5


func show_text(value: String) -> void:
	extra.hide()
	var opening := not shade.visible
	if opening:
		previous_focus = get_viewport().gui_get_focus_owner()
	body.text = value
	body.get_parent().scroll_vertical = 0
	if opening or HoloMotion.window_closing(shade):
		HoloMotion.open_window(shade, major_transition or stable_report_layout)
		Holo.audio(Holo.DEFAULT.panel_sound, self)
	if close.is_visible_in_tree(): close.grab_focus()
	_fit()


func show_legend() -> void:
	show_reference()


func show_reference(section: String = "") -> void:
	show_text(preload("res://scripts/ui/game_reference.gd").text(body.get_theme_default_font(), section))


func _request_dismiss() -> void:
	HoloMotion.close_window(shade, dismiss, major_transition or stable_report_layout)


func dismiss() -> void:
	HoloMotion.reset_window(shade)
	extra.hide()
	shade.hide()
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()


func _input(event: InputEvent) -> void:
	if HoloMotion.window_closing(shade):
		get_viewport().set_input_as_handled()
		return
	if shade.visible and event is InputEventKey and event.keycode == KEY_TAB:
		if event.pressed:
			var controls: Array[Control] = []
			if close.is_visible_in_tree(): controls.append(close)
			for control in extra.find_children("*", "Control", true, false):
				if control.is_visible_in_tree() and control.focus_mode == Control.FOCUS_ALL:
					if not control is BaseButton or not control.disabled:
						controls.append(control)
			if controls.is_empty(): return
			var active := controls.find(get_viewport().gui_get_focus_owner())
			controls[posmod(active + (-1 if event.shift_pressed else 1), controls.size())].grab_focus()
		get_viewport().set_input_as_handled()
	if shade.visible and event.is_action_pressed("ui_cancel"):
		_request_dismiss()
		get_viewport().set_input_as_handled()
