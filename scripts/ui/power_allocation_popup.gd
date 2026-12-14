extends CanvasLayer
## A shallow flyout with fixed hit areas; the visible icon plates unfold inside them.
signal mode_selected(mode: String)
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const MODES = ["balanced", "offense", "defense", "systems"]
const NAMES = ["Balanced", "Offense", "Defense", "Systems"]
const HINTS = ["Normal draw weights", "Attacks draw at %s× weight",
	"Protection draws at %s× weight", "Resource cards draw at %s× weight"]
const MODE_COLORS := [Color("#bcc9d5"), Color("#ef9683"), Color("#78cafa"), Color("#89d8a4")]
const CONFIRMATIONS := ["Normal card distribution", "Attack card draws favored",
	"Protection card draws favored", "Resource card draws favored"]
const TARGET := 48.0
const DETAIL_WIDTH := 218.0

var shade: Control
var panel: Control
var choices: Array[Button] = []
var detail: PanelContainer
var _title: Label
var _hint: Label
var _anchor: Button
var _main_icon: Control
var _plates: Array[Panel] = []
var _hold: Timer
var _pressed := -1
var _held := false
var _active := 0
var _multiplier := 1.0
var _step := TARGET
var _confirmation: PanelContainer
var _confirmation_label: Label
var _confirmation_timer: Timer


func _ready() -> void:
	layer = 130
	shade = Control.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.hide()
	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.hide()
	_hold = Timer.new()
	_hold.one_shot = true
	add_child(_hold)
	_hold.timeout.connect(_show_detail)
	var transparent := StyleBoxEmpty.new()
	for index in MODES.size():
		var button := Button.new()
		button.size = Vector2.ONE * TARGET
		button.accessibility_name = NAMES[index]
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for key in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
			button.add_theme_stylebox_override(key, transparent)
		button.add_theme_stylebox_override("focus", Holo.frame("focus", Holo.DEFAULT.friendly))
		panel.add_child(button)
		choices.append(button)
		var plate := Panel.new()
		plate.size = button.size
		plate.modulate.a = 0.0
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(plate)
		_plates.append(plate)
		_add_icon(plate).kind = MODES[index]
		button.button_down.connect(_start_hold.bind(index))
		button.button_up.connect(_release_hold)
		button.mouse_entered.connect(_paint.bind(index))
		button.mouse_exited.connect(_paint.bind(index))
		button.pressed.connect(_choose.bind(index))
	detail = PanelContainer.new()
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var detail_style := Holo.frame("compact", Holo.DEFAULT.friendly)
	detail_style.content_margin_top = 5
	detail_style.content_margin_bottom = 5
	detail.add_theme_stylebox_override("panel", detail_style)
	panel.add_child(detail)
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 1)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(copy)
	_title = _detail_line(copy, 14, Holo.DEFAULT.friendly)
	_hint = _detail_line(copy, 12, Holo.DEFAULT.text)
	detail.hide()
	_confirmation = PanelContainer.new()
	_confirmation.name = "AllocationConfirmation"
	_confirmation.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_confirmation)
	_confirmation_label = _detail_line(_confirmation, 14, Holo.DEFAULT.text)
	_confirmation_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirmation.hide()
	_confirmation_timer = Timer.new()
	_confirmation_timer.one_shot = true
	add_child(_confirmation_timer)
	_confirmation_timer.timeout.connect(_confirmation.hide)
	Motion.Preferences.events.ui_motion_changed.connect(_motion_changed)


func bind_anchor(button: Button) -> void:
	_anchor = button
	_main_icon = _add_icon(button)
	_main_icon.launcher = true
	_main_icon.glyph_scale = 0.72
	_main_icon.offset_left = 5
	_main_icon.offset_right = -11


func set_mode(mode: String) -> void:
	_active = maxi(0, MODES.find(mode))
	_main_icon.kind = MODES[_active]
	_main_icon.ink = MODE_COLORS[_active]
	_anchor.accessibility_name = "Power Allocation · " + NAMES[_active]
	_anchor.tooltip_text = _anchor.accessibility_name + "\nHold an allocation icon for details."
	for index in choices.size(): _paint(index)


## Include the optional hold-description panel in the reserved horizontal lane.
func expanded_width() -> float:
	return (TARGET + Holo.DEFAULT.related_gap) * MODES.size() - Holo.DEFAULT.related_gap + Holo.DEFAULT.spacing + DETAIL_WIDTH


var dock_floor := -1.0
var vertical := false
var vertical_left := 0.0
var vertical_right := INF


func fit() -> void:
	_step = TARGET + Holo.DEFAULT.related_gap
	var launcher := _anchor.get_global_rect()
	if _confirmation.visible: _fit_confirmation()
	panel.position = Vector2(launcher.end.x + Holo.DEFAULT.related_gap, launcher.position.y)
	if dock_floor >= 0.0:
		panel.position = Vector2(launcher.position.x, minf(launcher.position.y - TARGET - 8.0, dock_floor - TARGET))
	if vertical:
		var height := _step * choices.size() - Holo.DEFAULT.related_gap
		var left := clampf(launcher.get_center().x - TARGET * 0.5, vertical_left, maxf(vertical_left, vertical_right - TARGET))
		panel.position = Vector2(left, launcher.position.y - Holo.DEFAULT.related_gap - height)
		panel.size = Vector2(TARGET, height)
		for index in choices.size():
			choices[index].position = Vector2(0, (choices.size() - 1 - index) * _step)
		detail.position = Vector2(TARGET + Holo.DEFAULT.spacing, 0)
		detail.size = Vector2(DETAIL_WIDTH, TARGET)
		return
	panel.size = Vector2(_step * choices.size() - Holo.DEFAULT.related_gap, TARGET)
	for index in choices.size():
		choices[index].position = Vector2(index * _step, 0)
	detail.position = Vector2(panel.size.x + Holo.DEFAULT.spacing, 0)
	detail.size = Vector2(DETAIL_WIDTH, TARGET)


func toggle(mode: String, multiplier: float) -> void:
	if shade.visible:
		dismiss()
		return
	_confirmation.hide()
	_confirmation_timer.stop()
	set_mode(mode)
	_multiplier = multiplier
	shade.show()
	panel.show()
	_anchor.set_pressed_no_signal(true)
	_main_icon.vertical_launcher = vertical
	_main_icon.expanded = true
	for index in choices.size(): _paint(index)
	_slide(true)


func dismiss() -> void:
	if not shade.visible: return
	_hold.stop()
	_pressed = -1
	_held = false
	detail.hide()
	shade.hide()
	_anchor.set_pressed_no_signal(false)
	_main_icon.expanded = false
	var focus := get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus) and panel.is_ancestor_of(focus):
		if _anchor.is_visible_in_tree() and not _anchor.disabled: _anchor.grab_focus()
	_slide(false)


func _slide(opening: bool) -> void:
	Motion.stop(self, &"allocation")
	var seconds := Motion.duration(Holo.DEFAULT.allocation_slide_seconds)
	if not opening: seconds *= 0.65
	var tween: Tween
	if seconds > 0.0:
		tween = Motion.start(self, &"allocation").set_parallel()
		if not opening: tween.finished.connect(panel.hide)
	for index in choices.size():
		var button := choices[index]
		button.disabled = not opening
		var plate := _plates[index]
		var offset := _anchor.get_global_rect().get_center() - button.get_global_rect().get_center()
		var folded := offset if vertical else Vector2(offset.x, 0)
		var target := Vector2.ZERO if opening else folded
		if tween == null:
			plate.position = target
			plate.modulate.a = 1.0 if opening else 0.0
			continue
		if opening and is_zero_approx(plate.modulate.a): plate.position = folded
		var delay := index * 0.015 if opening else 0.0
		tween.tween_property(plate, "position", target, seconds).set_delay(delay)
		tween.tween_property(plate, "modulate:a", 1.0 if opening else 0.0, seconds * 0.7).set_delay(delay)
	if not opening and tween == null: panel.hide()


func _motion_changed(profile: int) -> void:
	if profile == 0 and panel.visible: _slide(shade.visible)


func _add_icon(target: Control) -> Control:
	var icon := Glyph.new()
	icon.name = "ModeGlyph"
	icon.allocation_icons = true
	icon.ink = Holo.DEFAULT.text
	target.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 12
	icon.offset_top = 12
	icon.offset_right = -12
	icon.offset_bottom = -12
	return icon


func _detail_line(parent: Control, pixels: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", Holo.DEFAULT.font)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _paint(index: int) -> void:
	var button := choices[index]
	var selected := index == _active
	var accent: Color = MODE_COLORS[index]
	var state := "selected" if selected else ("hover" if button.is_hovered() else "normal")
	var plate := _plates[index]
	if plate.get_meta("allocation_paint_state", "") == state: return
	plate.set_meta("allocation_paint_state", state)
	var frame := Holo.frame("tab", accent, state)
	frame.bg_color = Holo.DEFAULT.surface_depth.lerp(accent, 0.43 if selected else (0.32 if state == "hover" else 0.24))
	frame.border_color = Color(accent, 0.98 if selected else 0.75)
	plate.add_theme_stylebox_override("panel", frame)
	plate.get_node("ModeGlyph").ink = accent.lightened(0.35)
	button.accessibility_description = "Selected allocation" if selected else ""


func _start_hold(index: int) -> void:
	if not shade.visible: return
	_pressed = index
	_held = false
	_hold.start(Holo.DEFAULT.allocation_hold_seconds)


func _release_hold() -> void:
	_hold.stop()
	_pressed = -1


func _show_detail() -> void:
	if _pressed < 0 or not shade.visible: return
	_held = true
	_title.text = NAMES[_pressed]
	_hint.text = HINTS[_pressed] if _pressed == 0 else HINTS[_pressed] % str(_multiplier)
	if vertical: detail.position.y = choices[_pressed].position.y
	detail.show()
	Motion.reveal(detail, Holo.DEFAULT.selection_seconds)


func _choose(index: int) -> void:
	if not shade.visible or _held: return
	dismiss()
	mode_selected.emit(MODES[index])
	if _active == index: _show_confirmation(index)


func _show_confirmation(index: int) -> void:
	var accent: Color = MODE_COLORS[index]
	var frame := Holo.frame("compact", accent)
	frame.bg_color = Holo.DEFAULT.surface_depth.lerp(accent, 0.17)
	frame.border_color = Color(accent, 0.85)
	frame.set_content_margin_all(9.0)
	_confirmation.add_theme_stylebox_override("panel", frame)
	_confirmation_label.text = CONFIRMATIONS[index]
	_confirmation_label.add_theme_color_override("font_color", accent.lightened(0.35))
	_confirmation.size = _confirmation.get_combined_minimum_size()
	_fit_confirmation()
	_confirmation.show()
	_confirmation_timer.start(2.0)


func _fit_confirmation() -> void:
	var area := get_viewport().get_visible_rect()
	var anchor := _anchor.get_global_rect()
	_confirmation.position = Vector2(
		clampf(anchor.get_center().x - _confirmation.size.x * 0.5, area.position.x + 8.0,
			maxf(area.position.x + 8.0, area.end.x - _confirmation.size.x - 8.0)),
		maxf(area.position.y + 8.0, anchor.position.y - _confirmation.size.y - 8.0))


func _input(event: InputEvent) -> void:
	if shade == null or not shade.visible: return
	if event.is_action_pressed("ui_cancel"):
		dismiss()
		get_viewport().set_input_as_handled()
		return
	if _pressed >= 0 and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		if not choices[_pressed].get_global_rect().has_point(event.position):
			_release_hold()
	var pointer_down: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	if not pointer_down: return
	var point: Vector2 = event.position
	if _anchor.get_global_rect().has_point(point) or panel.get_global_rect().has_point(point): return
	if detail.visible and detail.get_global_rect().has_point(point): return
	dismiss()
	get_viewport().set_input_as_handled()
