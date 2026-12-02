extends VBoxContainer

signal unlocked
signal cancelled

const Build = preload("res://scripts/build_profile.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")

var entry: LineEdit
var feedback: Label


func _ready() -> void:
	add_theme_constant_override("separation", Holo.DEFAULT.related_gap)
	var heading := Label.new()
	heading.text = "Developer access"
	heading.add_theme_font_size_override("font_size", Holo.DEFAULT.heading_size)
	add_child(heading)
	entry = LineEdit.new()
	entry.placeholder_text = "Four-digit PIN"
	entry.accessibility_name = "Developer PIN"
	entry.max_length = 4
	entry.secret = true
	entry.virtual_keyboard_enabled = false
	entry.custom_minimum_size.y = Holo.DEFAULT.touch_height
	entry.text_changed.connect(_digits_only)
	entry.text_submitted.connect(func(_value): submit())
	add_child(entry)
	var keys := GridContainer.new()
	keys.columns = 5
	add_child(keys)
	for digit in 10:
		var key := _button(str(digit))
		keys.add_child(key)
		key.pressed.connect(func():
			if entry.text.length() < entry.max_length:
				entry.text += key.text
				entry.caret_column = entry.text.length())
	feedback = Label.new()
	feedback.add_theme_color_override("font_color", Holo.DEFAULT.hostile)
	add_child(feedback)
	var actions := HBoxContainer.new()
	add_child(actions)
	var back := _button("Cancel")
	var erase := _button("Delete")
	var confirm := _button("Unlock")
	for button in [back, erase, confirm]: actions.add_child(button)
	back.pressed.connect(cancelled.emit)
	erase.pressed.connect(func():
		entry.text = entry.text.left(-1)
		entry.caret_column = entry.text.length())
	confirm.pressed.connect(submit)


func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(48, Holo.DEFAULT.touch_height)
	Style.action(button)
	return button


func begin() -> void:
	entry.clear()
	feedback.text = ""
	show()
	entry.grab_focus()


func submit() -> void:
	if not is_visible_in_tree(): return
	if Build.unlock(entry.text):
		entry.clear()
		unlocked.emit()
	else:
		entry.clear()
		feedback.text = "Incorrect PIN. Try again."
		entry.grab_focus()


func _digits_only(value: String) -> void:
	var digits := ""
	for character in value:
		if character >= "0" and character <= "9": digits += character
	if digits != value:
		entry.text = digits
		entry.caret_column = digits.length()
