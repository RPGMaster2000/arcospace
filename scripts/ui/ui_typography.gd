extends Node

func _enter_tree() -> void:
	# Load at game startup, after the editor has imported the bundled typefaces.
	ThemeDB.get_default_theme().default_font = load("res://assets/fonts/emoji_ui.tres")
