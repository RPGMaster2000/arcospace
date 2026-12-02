extends "res://scripts/ui/info_overlay.gd"

signal acknowledged
signal save_quit_requested

var continue_button: Button
var save_quit_button: Button


func _ready() -> void:
	super._ready()
	layer = 190
	close.hide()
	var actions := HBoxContainer.new()
	extra.add_child(actions)
	save_quit_button = _action(actions, "Save & Quit", save_quit_requested.emit)
	continue_button = _action(actions, "Continue Expedition", acknowledged.emit)


func present(allow_save: bool) -> void:
	if shade.visible: return
	show_text("[b]Playtest Milestone Reached[/b]\n\nYou’ve completed Starfront Defense and Warzone, the two main modes in this playtest.\n\nYour expedition can continue. Later Homeworld Defense scenarios are still being balanced.\n\nThanks for playing!")
	save_quit_button.visible = allow_save
	extra.show()
	continue_button.grab_focus()
	_fit()


func _action(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Presentation.action(button)
	parent.add_child(button)
	button.pressed.connect(action)
	return button


func _request_dismiss() -> void:
	# Back must not acknowledge or leave the expedition.
	pass
