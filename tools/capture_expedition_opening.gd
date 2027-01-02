extends SceneTree
## Use Movie Maker to capture the real menu and expedition continuously with audio.
const Scene = preload("res://scenes/battle_setup.tscn")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Tutorial = preload("res://scripts/tutorial/tutorial_profile.gd")
var output: String
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var compact := "--compact" in args
	output = "res://.godot/testlogs/opening-" + RenderingServer.get_current_rendering_method() + ("-compact" if compact else "")
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(686, 384) if compact else Vector2i(1280, 720)
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	Preferences.set_strategic_time_overview(false)
	Tutorial.skip(false)
	var menu = Scene.instantiate()
	menu.save_store = Save.new()
	menu.save_store.path = "user://capture_opening.json"
	menu.save_store.clear_run()
	root.add_child(menu)
	current_scene = menu
	await create_timer(2.48).timeout
	await frame("01-title")
	menu._reveal_title_menu()
	while menu.title_reveal_running: await process_frame
	await frame("01-title-actions")
	click(menu.new_game_button)
	await menu.showcase.selection_ready
	await create_timer(0.65).timeout
	await frame("02-hangar")
	press(KEY_RIGHT)
	await create_timer(0.65).timeout
	await frame("03-next-bay")
	press(KEY_LEFT)
	await create_timer(0.62).timeout
	click(menu.start_button)
	await create_timer(1.65).timeout
	await frame("04-launch-doors")
	await create_timer(2.46).timeout
	await frame("05-departure")
	await create_timer(2.97).timeout
	await frame("06-ascent")
	while current_scene == menu:
		await process_frame
	await create_timer(1.0, true).timeout
	await frame("07-system-arrival")
	await create_timer(5.85, true).timeout
	await frame("08-strategic-map")
	var host = current_scene
	if host.phase != host.Phase.OVERVIEW or host.state.player_ship != 0:
		push_error("Recording did not complete as the Endeavour")
		failed = true
	await create_timer(0.45).timeout
	host.queue_free()
	await process_frame
	print("Opening capture: %d failures" % int(failed))
	quit(int(failed))


func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event)


func click(button: Button) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func frame(label: String) -> void:
	print("OPENING ", label, " frame ", Engine.get_process_frames())
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_webp(output + "/" + label + ".webp", true, 0.94) != OK:
		push_error("Opening capture failed: " + label)
		failed = true
