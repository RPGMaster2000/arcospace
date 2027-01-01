extends SceneTree
const Save = preload("res://scripts/persistence/expedition_save.gd")
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
# Exercise the actual opening camera path independently of frame scheduling.
# Off-center arrival positions must not leave the frame during the close dolly,
# and the final pose must exactly agree with ordinary overview framing.
func test_pullback_path() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280,720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var camera := preload("res://scripts/presentation/star_system/map_camera.gd").new()
	viewport.add_child(camera)
	camera.fov = 22.0
	camera.current = true
	var final_target := Vector3.ZERO
	var final_offset := Vector3(0,78,112)
	var center := Vector2(viewport.size) * 0.5
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	for ship_at in [Vector3(26,0,-18), Vector3(-26,0,18)]:
		var close: Transform3D = camera.ship_view(ship_at)
		var start_offset: Vector3 = close.origin - ship_at
		var final_pose := Transform3D(Basis.IDENTITY, final_target + final_offset).looking_at(final_target, Vector3.UP)
		camera.transform = final_pose
		var final_displacement := camera.unproject_position(ship_at).distance_to(center)
		check(bounds.has_point(camera.unproject_position(ship_at)), "Fixture ship is in the overview")
		for step in range(21):
			var progress := step / 20.0
			camera._opening_pullback(progress, ship_at, final_target, start_offset, final_offset)
			var screen_position: Vector2 = camera.unproject_position(ship_at)
			check(not camera.is_position_behind(ship_at) and bounds.has_point(screen_position), "Off-center ship stays visible throughout opening pullback")
			if step == 0:
				check(camera.transform.is_equal_approx(close), "Pullback starts from the exact establishing shot")
			if step == 10:
				check(screen_position.distance_to(center) <= final_displacement * 0.65 + 2.0, "Mid-pullback does not rush toward the system center")
			if step == 20:
				check(camera.transform.is_equal_approx(final_pose), "Pullback ends at the exact overview pose")
	viewport.free()

# A fade shorter than a frame must still publish the covered scene for a
# complete ownership boundary. Reproduces the slow Mobile frame race without
# depending on the software renderer's speed.
func test_reveal_ownership() -> void:
	# Match the real prepared-map continuation: start within process_frame.
	await process_frame
	var destination := Node.new()
	root.add_child(destination)
	paused = true
	preload("res://scripts/presentation/opening/cinematic_transition.gd").release_scene(destination, Color.BLACK, 0.000001, false)
	await process_frame
	check(paused, "Even a sub-frame reveal keeps the first ownership boundary locked")
	for frame in 4:
		if not paused: break
		await process_frame
	check(not paused, "Short reveal releases its pause ownership")
	destination.free()

func run() -> void:
	await test_reveal_ownership()
	test_pullback_path()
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
	var parked_model: Node3D = menu.showcase.models[2].get_child(0)
	var authored_scale: Vector3 = parked_model.get_meta("hangar_original_scale")
	check(parked_model.scale.is_equal_approx(authored_scale * menu.showcase.HANGAR_SHIP_SCALE), "Selected ship is enlarged before launch")
	var launch_start: Vector3 = menu.showcase.selected_model.global_position
	menu._start()
	var departure_camera: Transform3D = menu.showcase.camera.transform
	var departure_fov: float = menu.showcase.camera.fov
	var version: int = store.revision
	menu._start()
	menu._navigate(1)
	check(menu.showcase.phase == menu.showcase.Phase.LAUNCHING and menu.selected_ship == 2 and menu.start_button.disabled, "Launch locks actions and repeated input")
	check(store.revision == version, "Only one initialized run committed")
	var serialized := Save.encode(menu.launch_data.state)
	# A SceneTreeTimer is processed before Tweens. On a slow rendered
	# frame it can wake while the actual launch tween is still at engine start.
	# Sample the real authored tween at the same 0.40s, then let it run normally.
	var launch_tween: Tween = menu.showcase.phase_tween
	launch_tween.pause()
	launch_tween.custom_step(0.40)
	launch_tween.play()
	var mount: Node3D = menu.showcase.selected_model
	var clamps: Node3D = menu.showcase.hangar.clamps[2]
	check(clamps.get_child(0).position.x < -menu.showcase.hangar.CLAMP_X and is_equal_approx(mount.global_position.y, launch_start.y) and mount.global_position.distance_to(launch_start) > 0.03, "Clamps release and level forward motion begins in the active berth")
	await menu.showcase.departure_finished
	var expected_end: Vector3 = launch_start + menu.showcase.hangar.berth_frame(2).basis * Vector3(0, 0, 39.3)
	check(mount.global_position.is_equal_approx(expected_end), "Doubled forward travel reaches the exact endpoint before handoff")
	check(menu.showcase.camera.position.is_equal_approx(departure_camera.origin) and is_equal_approx(menu.showcase.camera.fov, departure_fov)
		and not menu.showcase.camera.basis.is_equal_approx(departure_camera.basis), "Faster launch pans from the same stationary camera and lens")
	check(menu.showcase.hangar.visible and mount.get_parent() == menu.showcase.get_node("Fleet"),
		"Drydock departure hands off without a second orbital shot")
	check(menu.showcase.curtain.color.a > 0.99 and parked_model.scale.is_equal_approx(authored_scale * menu.showcase.HANGAR_SHIP_SCALE),
		"Direct handoff stays covered and does not rescale the departing showcase hull")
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
	# Observe the real arrival completion instead of racing independent timers
	# against the HUD tween on a slow renderer. The suite timeout still catches a stall.
	if expedition.star_map.introducing:
		await expedition.screen.overview_hud.settled
	await process_frame
	check(not paused and expedition.phase == expedition.Phase.OVERVIEW and not expedition.star_map.introducing
		and expedition.star_map.interactive and expedition._map_input_allowed(),
		"Live map camera and chart restore interaction after arrival")
	if is_instance_valid(expedition.star_map.chart_labels):
		for frame in range(3): await process_frame
		var map = expedition.star_map
		check(map.camera.zoom_target / map.camera.chart_fitted_overview_zoom(map.settings) >= map.ChartLabels.ZOOM_LABELS_FULL
			and not map.sector_summary.visible, "Actual post-cinematic chart is regional without side-summary ghosting")
	check(expedition._save_and_quit(), "Return to menu")
	while current_scene == expedition: await process_frame
	while current_scene.has_node("SceneLoadingCover"): await process_frame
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
	while current_scene == menu: await process_frame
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
	var skip_map = current_scene.star_map
	if is_instance_valid(skip_map.chart_labels):
		# Inspect immediately upon scene ownership, not a few visible frames
		# later: the first revealed chart must already be in the regional band.
		var skipped_zoom: float = skip_map.camera.zoom_target
		var skipped_pose: Transform3D = skip_map.camera.global_transform
		check(skipped_zoom / skip_map.camera.chart_fitted_overview_zoom(skip_map.settings) >= skip_map.ChartLabels.ZOOM_LABELS_FULL,
			"Skipping launch lands inside the regional zoom band")
		check(skip_map.chart_labels.is_visible_in_tree() and not skip_map.sector_summary.visible,
			"First revealed skipped chart has prepared names and no sector stats")
		# Replay the real framing code for this same seed and viewport: the two
		# ways to enter must converge, not merely happen to use similar zoom.
		skip_map.fit_overview()
		skip_map.begin_introduction(1.0)
		skip_map.finish_introduction()
		check(is_equal_approx(skipped_zoom, skip_map.camera.zoom_target)
			and skipped_pose.is_equal_approx(skip_map.camera.global_transform),
			"Skipping matches the animated launch's exact final camera on the same system")
	current_scene.queue_free()
	await process_frame
	check(not paused, "Skipping and closing restore pause ownership")
	store.clear_run()
	print("Cinematic launch: %d failures" % failures)
	quit(1 if failures else 0)
