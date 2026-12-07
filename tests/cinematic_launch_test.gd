extends SceneTree
const Save = preload("res://scripts/persistence/expedition_save.gd")
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	preload("res://scripts/tutorial/tutorial_profile.gd").skip(true)
	var store = Save.new()
	store.path = "user://cinematic_launch.json"
	store.clear_run()
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	menu.showcase.advance()
	menu.showcase.skip_cinematics = true
	menu.showcase.advance()
	await menu.showcase.selection_ready
	menu.showcase.skip_cinematics = false
	menu.showcase.launch_duration = 1.6
	menu.opening_arrival_duration = 1.2
	menu.map_reveal_duration = 0.1
	menu.white_fade_duration = 0.1
	menu._select(2)
	menu._start()
	var version: int = store.revision
	menu._start()
	menu._navigate(1)
	check(menu.showcase.phase == menu.showcase.Phase.LAUNCHING and menu.selected_ship == 2 and menu.start_button.disabled, "Launch locks actions and repeated input")
	check(store.revision == version, "Only one initialized run committed")
	var serialized := Save.encode(menu.launch_data.state)
	await create_timer(0.40).timeout
	var mount: Node3D = menu.showcase.selected_model
	var door: Node3D = menu.showcase.hangar.doors[2]
	check(door.get_child(0).position.x < -2.10 and mount.position.y > 0.86, "Door motion and lift begin in the active bay")
	await menu.showcase.departure_finished
	check(menu.showcase.atmospheric_shot and mount.get_parent() == menu.showcase, "Original ship continues into the orbital shot")
	while current_scene == menu:
		await process_frame
	var expedition = current_scene
	check(expedition.state.player_ship == 2 and expedition.star_map.introducing, "Launch uses the saved ship and real map introduction")
	check(paused and not expedition._map_input_allowed(), "Map stays locked during reveal")
	check(Save.encode(expedition.state) == serialized, "Cinematic never advances authoritative expedition state")
	check(not expedition.more_hint.visible, "Map reveal never flashes the options scroll hint")
	var arrival_pose: Transform3D = expedition.star_map.camera.transform
	await create_timer(0.12, true).timeout
	check(expedition.star_map.camera.transform.is_equal_approx(arrival_pose), "Opening holds the player ship shot before the pullback")
	check(expedition.screen.overview_hud.title.modulate.a == 0.0, "Opening hold keeps the title out of the ship shot")
	await create_timer(0.48, true).timeout
	check(expedition.star_map.camera.position.distance_to(expedition.star_map.ship.position) > arrival_pose.origin.distance_to(expedition.star_map.ship.position), "Pullback progresses after the establishing shot")
	check(expedition.star_map.introducing and not expedition._map_input_allowed(), "Input remains locked during the longer pullback")
	await create_timer(0.72, true).timeout
	check(not paused and expedition.phase == expedition.Phase.OVERVIEW and not expedition.star_map.introducing,
		"Live map camera and chart restore interaction after arrival")
	check(expedition._save_and_quit(), "Return to menu")
	await process_frame
	menu = current_scene
	menu.showcase.skip_cinematics = true
	menu.showcase.advance()
	menu.showcase.advance()
	await menu.showcase.selection_ready
	menu._select(5)
	menu.continue_fade_duration = 0.02
	menu.map_reveal_duration = 0.02
	menu._continue_expedition()
	check(menu.showcase.phase == menu.showcase.Phase.LOADING, "Continue skips departure")
	await create_timer(0.2, true).timeout
	check(current_scene.state.player_ship == 2, "Continue retains saved ship despite highlighted Orion")
	current_scene.queue_free()
	await process_frame
	store.clear_run()

	menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	menu.showcase.skip_cinematics = true
	menu.showcase.advance()
	menu.showcase.advance()
	await menu.showcase.selection_ready
	menu.showcase.skip_cinematics = false
	menu.white_fade_duration = 0.02
	menu.map_reveal_duration = 0.03
	menu.start_button.pressed.emit()
	var skip_version: int = store.revision
	check(menu.skip_button.visible, "Skip is available on touch and keyboard")
	menu.skip_button.pressed.emit()
	menu.showcase.skip_departure()
	while current_scene == menu:
		await process_frame
	check(current_scene.opening_arrival_duration == 0.0 and current_scene.phase == current_scene.Phase.OVERVIEW,
		"Skipping completes the same run without replaying the arrival")
	check(current_scene.save_store.revision == skip_version, "Repeated skip does not commit another save")
	current_scene.queue_free()
	await process_frame
	check(not paused, "Skipping and closing restore pause ownership")
	store.clear_run()
	print("Cinematic launch: %d failures" % failures)
	quit(1 if failures else 0)
