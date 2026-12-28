extends "res://scripts/ui/info_overlay.gd"

signal acknowledged
signal save_quit_requested

var continue_button: Button
var save_quit_button: Button
var starfront_ending := false


func _ready() -> void:
	super._ready()
	major_transition = true
	layer = 190
	close.hide()
	var actions := HBoxContainer.new()
	extra.add_child(actions)
	save_quit_button = _action(actions, "Save & Quit", save_quit_requested.emit)
	continue_button = _action(actions, "Continue Expedition", acknowledged.emit)


func present(allow_save: bool) -> void:
	if shade.visible: return
	starfront_ending = false
	shade.color = Color(0, 0, 0, .8)
	save_quit_button.text = "Save & Quit"
	continue_button.show()
	show_text("[b]Playtest Milestone Reached[/b]\n\nYou’ve completed Starfront Defense and Warzone, the two main modes in this playtest.\n\nYour expedition can continue. Later Homeworld Defense scenarios are still being balanced.\n\nThanks for playing!")
	save_quit_button.visible = allow_save
	extra.show()
	continue_button.grab_focus()
	_fit()


func present_starfront(state: Resource) -> void:
	if shade.visible and starfront_ending: return
	starfront_ending = true
	# The white FTL curtain reveals a clean ending instead of the next system.
	shade.color = Color("#080e1b")
	show_text("[center][font_size=32][b]STARFRONT SECURED[/b][/font_size]\n\n" +
		"Homeworld integrity: %d / %d\nBattles won: %d\nSalvage remaining: %d\n\n" % [
			state.defense.integrity, state.defense.tuning.base_integrity, state.battles_won, state.salvage] +
		"[font_size=26][b]Thanks for testing Arcospace.[/b][/font_size]\n" +
		"Continue Expedition reopens these results.\nChoose New Expedition to play again.[/center]")
	continue_button.hide()
	save_quit_button.text = "Return to Title"
	save_quit_button.show()
	extra.show()
	save_quit_button.grab_focus()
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
