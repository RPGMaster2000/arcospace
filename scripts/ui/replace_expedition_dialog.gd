extends Control
## Checkpoint decisions share the same readable holographic layout.
## Cancel is the safe keyboard default; callers own the actual save transaction.
signal confirmed
signal canceled

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Responsive = preload("res://scripts/ui/responsive_metrics.gd")
const Layout = preload("res://scripts/ui/battle_layout.gd")

var panel: PanelContainer
var cancel_button: Button
var confirm_button: Button
var title_label: Label
var eyebrow: Label
var copy: Label
var _return_focus: Control
var _save_quit_mode := false


func _ready() -> void:
	name = "ReplaceExpedition"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.012, 0.023, 0.039, 0.76)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	panel.name = "Panel"
	var frame := Holo.frame("dialog", Holo.DEFAULT.warning)
	frame.frame_texture = null
	frame.background_texture = null
	frame.ornament = null
	frame.bg_color = Color(0.055, 0.105, 0.16, 0.98)
	frame.details = 1
	frame.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	panel.add_child(column)
	eyebrow = Label.new()
	eyebrow.text = "NEW EXPEDITION  /  SAVE CHECKPOINT"
	eyebrow.add_theme_font_override("font", Typography.face(Typography.Command))
	eyebrow.add_theme_color_override("font_color", Holo.DEFAULT.warning)
	eyebrow.add_theme_font_size_override("font_size", 16)
	column.add_child(eyebrow)
	title_label = Label.new()
	title_label.text = "REPLACE SAVED EXPEDITION?"
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_override("font", Holo.DISPLAY_FONT)
	title_label.add_theme_color_override("font_color", Holo.DEFAULT.text)
	column.add_child(title_label)
	copy = Label.new()
	copy.text = "Starting a new expedition will permanently replace your existing save and its progress. Cancel to continue your current expedition."
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_theme_font_override("font", Presentation.UI_FONT)
	copy.add_theme_color_override("font_color", Holo.DEFAULT.text)
	column.add_child(copy)
	var rule := HSeparator.new()
	column.add_child(rule)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	cancel_button = Button.new()
	cancel_button.name = "Cancel"
	cancel_button.text = "CANCEL"
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Holo.action(cancel_button, Color.TRANSPARENT, true, Holo.STRATEGIC)
	actions.add_child(cancel_button)
	confirm_button = Button.new()
	confirm_button.name = "Replace"
	confirm_button.text = "REPLACE EXPEDITION"
	confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Holo.action(confirm_button, Holo.DEFAULT.warning, false, Holo.STRATEGIC)
	actions.add_child(confirm_button)
	for pair in [[cancel_button, confirm_button], [confirm_button, cancel_button]]:
		var button: Button = pair[0]
		var other: Button = pair[1]
		var path := button.get_path_to(other)
		button.focus_neighbor_left = path
		button.focus_neighbor_right = path
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
		button.focus_next = path
		button.focus_previous = path
	cancel_button.pressed.connect(_cancel)
	confirm_button.pressed.connect(_confirm)
	resized.connect(_fit)
	# A hidden Container has not laid out its wrapped labels. Their minimum
	# height can initially be thousands of pixels at a one-pixel width.
	# Recenter after the actual visible layout has updated that minimum.
	panel.minimum_size_changed.connect(_center, CONNECT_DEFERRED)
	hide()


# Reuse the proven replacement dialog layout without duplicating its safe-area,
# touch/focus handling or deferred first-open layout.
func present_save_quit(quit_game: bool) -> void:
	if visible: return
	_save_quit_mode = true
	name = "SaveQuitConfirmation"
	eyebrow.text = "EXPEDITION  /  SAVE CHECKPOINT"
	title_label.text = "SAVE & QUIT GAME?" if quit_game else "SAVE & RETURN TO TITLE?"
	copy.text = "Your current battle will restart when you continue."
	confirm_button.text = "SAVE & QUIT"
	present()
	Motion.open_window(self)


func cancel() -> void:
	_cancel()


func present() -> void:
	if visible: return
	_return_focus = get_viewport().gui_get_focus_owner()
	show()
	_fit()
	cancel_button.grab_focus()


func _fit() -> void:
	if panel == null or not is_visible_in_tree(): return
	var metrics = Responsive.from_control(self)
	var bounds := Layout.safe_bounds(size, Layout.safe_insets(self)).grow(-14.0)
	title_label.add_theme_font_size_override("font_size", metrics.font_pixels(26, 13))
	copy.add_theme_font_size_override("font_size", metrics.font_pixels(20, 13))
	for button in [cancel_button, confirm_button]:
		button.add_theme_font_override("font", Typography.face(Typography.Command))
		button.add_theme_font_size_override("font_size", metrics.font_pixels(19, 13))
		button.custom_minimum_size.y = metrics.action_height(48.0)
	panel.size.x = minf(670.0, bounds.size.x)
	# Container minimum height depends on the wrapped body after its width
	# changes, so measure again on the next deferred layout pass as well.
	_center()
	_center.call_deferred()


func _center() -> void:
	if not is_inside_tree() or not is_visible_in_tree() or panel == null: return
	var bounds := Layout.safe_bounds(size, Layout.safe_insets(self)).grow(-14.0)
	panel.size.y = panel.get_combined_minimum_size().y
	panel.position = bounds.get_center() - panel.size * 0.5


func _cancel() -> void:
	if not visible: return
	_close()
	canceled.emit()


func _confirm() -> void:
	if not visible: return
	_close()
	confirmed.emit()


func _close() -> void:
	Motion.reset_window(self)
	hide()
	if is_instance_valid(_return_focus) and _return_focus.is_visible_in_tree():
		_return_focus.grab_focus()
	_return_focus = null


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_cancel()


func _notification(what: int) -> void:
	# In Settings, BackInput dispatches one Escape to the topmost modal.
	# Handling the notification as well would cancel both modal and Settings.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible and not _save_quit_mode:
		_cancel()
