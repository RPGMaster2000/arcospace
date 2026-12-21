extends CanvasLayer
## A side-mounted color suite. The live image is left visible, without a dimmer.
const GradeCurve = preload("res://scripts/presentation/cinematic_grade_curve.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")

var opened := false
var _service: Node
var _root: Control
var _blocker: Control
var _drawer: PanelContainer
var _shortcut: Button
var _enable: CheckButton
var _compare: CheckButton
var _pin: CheckButton
var _slot: OptionButton
var _notice: Label
var _sliders := {}
var _readouts := {}
var _was_paused := false
var _capturing := false

func _ready() -> void:
	layer = 245
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.resized.connect(_fit)
	_blocker = Control.new()
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_blocker)
	_blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_drawer = PanelContainer.new()
	_drawer.add_theme_stylebox_override("panel", Holo.frame("dialog"))
	_blocker.add_child(_drawer)
	var shell := MarginContainer.new()
	for edge in ["top", "bottom", "left", "right"]:
		shell.add_theme_constant_override("margin_" + edge, 12)
	_drawer.add_child(shell)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	shell.add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title := Label.new()
	title.text = "CINEMATIC GRADE"
	title.add_theme_font_size_override("font_size", 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_button(heading, "Close", close)
	var bar := HBoxContainer.new()
	body.add_child(bar)
	_enable = CheckButton.new()
	_enable.text = "Grade on"
	_enable.custom_minimum_size.y = 42
	_enable.toggled.connect(func(value: bool): _service.set_enabled(value))
	bar.add_child(_enable)
	_compare = CheckButton.new()
	_compare.text = "Original"
	_compare.tooltip_text = "Temporarily compare with the ungraded scene."
	_compare.custom_minimum_size.y = 42
	_compare.toggled.connect(func(value: bool): _service.compare_original(value))
	bar.add_child(_compare)
	var presets := HBoxContainer.new()
	body.add_child(presets)
	_slot = OptionButton.new()
	_slot.accessibility_name = "Grade preset"
	_slot.custom_minimum_size.y = 42
	_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	presets.add_child(_slot)
	_slot.item_selected.connect(func(index: int):
		_service.load_slot(index)
		_sync()
		_notice.text = "Preset loaded")
	_button(presets, "Save", _save)
	_button(presets, "Reset", _reset)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.use_hidden_tabs_for_min_size = false
	body.add_child(tabs)
	for sequence in GradeCurve.GROUPS:
		var scroller := ScrollContainer.new()
		scroller.name = sequence[0]
		scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroller.follow_focus = true
		tabs.add_child(scroller)
		var knobs := VBoxContainer.new()
		knobs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		knobs.add_theme_constant_override("separation", 2)
		scroller.add_child(knobs)
		for spec in sequence[1]:
			if spec[0] == "sky_glow":
				var section := Label.new()
				section.text = "STARFRONT ATMOSPHERE"
				section.add_theme_color_override("font_color", Color("9ab9cd"))
				knobs.add_child(section)
			_add_control(knobs, spec)
	# Keep 5 touch tabs readable even at reduced landscape width.
	tabs.set_tab_title(1, "Lift")
	tabs.set_tab_title(2, "Gamma")
	tabs.set_tab_title(3, "Gain")
	tabs.set_tab_title(4, "Sky")
	var actions := HBoxContainer.new()
	body.add_child(actions)
	_button(actions, "Copy grade", _copy)
	_button(actions, "Paste grade", _paste)
	_button(actions, "Capture A/B", _capture)
	_pin = CheckButton.new()
	_pin.text = "Show Grade shortcut in every scene"
	_pin.custom_minimum_size.y = 40
	_pin.toggled.connect(func(value: bool): _service.shortcut_enabled = value)
	body.add_child(_pin)
	_notice = Label.new()
	_notice.text = "Saved grades are local. HUD is not graded."
	_notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice.add_theme_color_override("font_color", Color("9ab9cd"))
	body.add_child(_notice)
	_shortcut = _button(_root, "Grade", func(): get_parent().open_panel())
	_shortcut.custom_minimum_size = Vector2(70, 42)
	_shortcut.hide()
	_blocker.hide()
	_fit()

func _button(parent: Control, label: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size.y = 42
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _add_control(parent: VBoxContainer, spec: Array) -> void:
	var id: String = spec[0]
	var row := HBoxContainer.new()
	parent.add_child(row)
	var title := Label.new()
	title.text = spec[1]
	title.custom_minimum_size.x = 130
	row.add_child(title)
	var knob := HSlider.new()
	knob.accessibility_name = spec[1]
	knob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	knob.custom_minimum_size = Vector2(75, 43)
	knob.min_value = spec[2]
	knob.max_value = spec[3]
	knob.step = 0.01
	row.add_child(knob)
	var readout := Label.new()
	readout.custom_minimum_size.x = 49
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(readout)
	_sliders[id] = knob
	_readouts[id] = readout
	knob.value_changed.connect(func(value: float):
		var next: Dictionary = _service.grade.duplicate()
		next[id] = value
		_service.set_grade(next)
		readout.text = "%.2f" % value)

func present(service: Node) -> void:
	if opened or _capturing: return
	_service = service
	if _slot.item_count == 0:
		for label: String in _service.SLOT_NAMES: _slot.add_item(label)
	_was_paused = get_tree().paused
	get_tree().paused = true
	opened = true
	_blocker.show()
	_shortcut.hide()
	_compare.set_pressed_no_signal(false)
	_service.compare_original(false)
	_sync()
	_fit()
	_enable.grab_focus()

func close() -> void:
	if not opened or _capturing: return
	opened = false
	_service.compare_original(false)
	_blocker.hide()
	get_tree().paused = _was_paused

func set_shortcut_visible(value: bool) -> void:
	_shortcut.visible = value and not opened

func _input(event: InputEvent) -> void:
	if opened and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()

func _fit() -> void:
	if not is_instance_valid(_drawer): return
	var safe := Layout.safe_bounds(_root.size, Layout.safe_insets(_root)).grow(-10)
	_drawer.size = Vector2(minf(448.0, safe.size.x), safe.size.y)
	_drawer.position = Vector2(safe.end.x - _drawer.size.x, safe.position.y)
	if is_instance_valid(_shortcut):
		_shortcut.position = Vector2(safe.end.x - _shortcut.size.x, safe.position.y + safe.size.y * 0.48)

func _sync() -> void:
	for id: String in _sliders:
		var value: float = _service.grade[id]
		_sliders[id].set_value_no_signal(value)
		_readouts[id].text = "%.2f" % value
	_enable.set_pressed_no_signal(_service.enabled)
	_pin.set_pressed_no_signal(_service.shortcut_enabled)
	_slot.select(_service.slot)

func _save() -> void:
	_notice.text = "Preset saved locally" if _service.save_slot() == OK else "Could not save this preset"

func _reset() -> void:
	_service.set_grade(GradeCurve.sanitized())
	_sync()
	_notice.text = "Reset to neutral. Save to keep."

func _copy() -> void:
	DisplayServer.clipboard_set(JSON.stringify({"version": 1, "enabled": _service.enabled, "grade": _service.grade}))
	_notice.text = "Grade copied as JSON"

func _paste() -> void:
	var raw := DisplayServer.clipboard_get()
	var payload: Variant = JSON.parse_string(raw) if raw.length() <= 8192 else null
	if not payload is Dictionary or payload.get("version") != 1 or not payload.get("grade") is Dictionary:
		_notice.text = "Clipboard does not contain an Arcospace grade"
		return
	_service.set_grade(payload.grade)
	_service.set_enabled(payload.get("enabled") == true)
	_sync()
	_notice.text = "Grade pasted. Save to keep."

func _capture() -> void:
	if _capturing: return
	if DisplayServer.get_name() == "headless":
		_notice.text = "Capture needs a running renderer"
		return
	_capturing = true
	_blocker.hide()
	var folder := "user://grade_captures"
	var error := DirAccess.make_dir_recursive_absolute(folder)
	var stem := "%s/arcospace-grade-%d-%d" % [folder, int(Time.get_unix_time_from_system()), Time.get_ticks_msec()]
	if error == OK:
		_service.compare_original(true)
		await RenderingServer.frame_post_draw
		var before := get_viewport().get_texture().get_image()
		_service.compare_original(false)
		await RenderingServer.frame_post_draw
		var after := get_viewport().get_texture().get_image()
		if before == null or after == null or before.is_empty() or after.is_empty():
			error = ERR_CANT_CREATE
		else:
			error = before.save_png(stem + "-before.png")
			if error == OK: error = after.save_png(stem + "-after.png")
	_service.compare_original(_compare.button_pressed)
	_blocker.show()
	_capturing = false
	_notice.text = "A/B PNGs saved: grade_captures/" if error == OK else "Could not save A/B PNGs"
	if error == OK: _notice.tooltip_text = ProjectSettings.globalize_path(folder)
