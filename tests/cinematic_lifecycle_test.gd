extends SceneTree
const Save = preload("res://scripts/persistence/expedition_save.gd")
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void:
	# This regression exercises the retained exploration mode.
	var regression_rules: Resource = preload("res://encounters/expedition_rules.tres")
	regression_rules.game_mode = "exploration"
	call_deferred("run")
func run() -> void:
	var store = Save.new()
	store.path = "user://cinematic_lifecycle.json"
	var state = preload("res://scripts/expedition_state.gd").new()
	state.start(3, preload("res://encounters/expedition_rules.tres"), 98765)
	check(store.save_run(state), "Existing run saved")
	var original: String = FileAccess.get_file_as_string(store.path)
	for phase in [0, 1, 2]:
		var menu = load("res://scenes/battle_setup.tscn").instantiate()
		menu.save_store = store
		root.add_child(menu)
		current_scene = menu
		if phase >= 1: menu.showcase.advance()
		if phase == 2: menu.showcase.advance()
		root.size = Vector2i(1560,720)
		await process_frame
		menu.queue_free()
		await process_frame
		await process_frame
		check(FileAccess.get_file_as_string(store.path) == original, "Closing intro/camera cannot overwrite run")
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	menu.showcase.skip_cinematics = true
	menu.showcase.advance()
	menu.showcase.advance()
	await menu.showcase.selection_ready
	await process_frame
	menu._request_new()
	check(menu.overwrite_confirmation.visible, "Existing run always asks")
	var dialog: Control = menu.overwrite_confirmation as Control
	check(dialog != null, "Replacement prompt is an in-scene Holo modal, not a gray system window")
	if dialog != null:
		for frame in 4: await process_frame
		var first_bounds := Rect2(Vector2.ZERO, dialog.size)
		check(first_bounds.encloses(dialog.panel.get_global_rect()), "Replacement modal fits on first opening without a resize")
		for control in [dialog.title_label, dialog.copy, dialog.cancel_button, dialog.confirm_button]:
			check(first_bounds.encloses(control.get_global_rect()), "First-open replacement content is visible")
		for dimensions in [Vector2i(686, 384), Vector2i(804, 360), Vector2i(2048, 917)]:
			root.size = dimensions
			await process_frame
			await process_frame
			var panel := dialog.get_node("Panel") as PanelContainer
			check(Rect2(Vector2.ZERO, dialog.size).encloses(panel.get_global_rect()),
				"Replacement modal fits the shipping landscape viewport")
			check(dialog.cancel_button.get_global_rect().end.x < dialog.confirm_button.get_global_rect().position.x,
				"Cancel and replacement actions do not overlap")
			check(root.gui_get_focus_owner() == dialog.cancel_button,
				"Cancel is the safe default focus")
			check(FileAccess.get_file_as_string(store.path) == original,
				"Showing and resizing the modal never overwrites the active expedition")
		var escape := InputEventKey.new()
		escape.keycode = KEY_ESCAPE
		escape.pressed = true
		root.push_input(escape)
		check(not dialog.visible, "Escape cancels without replacing the save")
	else:
		menu.overwrite_confirmation.canceled.emit()
		menu.overwrite_confirmation.hide()
	menu._navigate(1)
	check(FileAccess.get_file_as_string(store.path) == original, "Cancel and fleet browsing preserve save")
	menu.continue_fade_duration = 0.001
	menu.map_reveal_duration = 2.0
	menu.showcase.skip_cinematics = false
	menu._continue_expedition()
	for frame in range(8): await process_frame
	check(current_scene != menu and paused, "Destination locked during reveal")
	current_scene.queue_free()
	await process_frame
	check(not paused, "Exiting during reveal restores pause ownership")
	store.clear_run()
	print("Cinematic lifecycle: %d failures" % failures)
	quit(1 if failures else 0)
