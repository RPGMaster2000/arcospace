extends SceneTree
# Render with a display driver for the complete visual evidence set.
var failures: int = 0
var screenshots: String = "res://.godot/testlogs/cinematic"
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(screenshots + "/" + label + ".png") == OK, "Capture " + label)
	print("Cinematic capture: " + label)
func settle() -> void:
	for frame in range(4): await process_frame
# Compare actual projected hull geometry to the prior fixed wide lens.
func projected_envelope(model: Node3D, camera: Camera3D) -> Rect2:
	var envelope := Rect2()
	var first := true
	for part: MeshInstance3D in model.get_node("Body").find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null: continue
		for corner in range(8):
			var screen := camera.unproject_position(part.to_global(part.mesh.get_aabb().get_endpoint(corner)))
			envelope = Rect2(screen, Vector2.ZERO) if first else envelope.expand(screen)
			first = false
	return envelope


func compare_prior_lens(showcase: Node3D, model: Node3D, index: int) -> void:
	var camera: Camera3D = showcase.camera
	var pose := camera.transform
	var lens := camera.fov
	var revised := projected_envelope(model, camera)
	var berth: Transform3D = showcase.hangar.transform * showcase.hangar.berth_frame(index)
	camera.transform = Transform3D(Basis.IDENTITY, berth * Vector3(7.8 * 0.94, 5.45, 11.9 * 0.94)).looking_at(
		berth * Vector3(0, -0.27, 0), Vector3.UP)
	camera.fov = 43.0
	var prior := projected_envelope(model, camera)
	camera.transform = pose
	camera.fov = lens
	check(revised.get_area() >= prior.get_area() * 1.15,
		"Long-lens hull occupies at least 15% more screen area: " + str(index))
	print("Ship framing ", index, ": projected area ratio ", snappedf(revised.get_area() / maxf(prior.get_area(), 1), 0.01))


func check_tracking(showcase: Node3D, initial: Transform3D, lens: float, start: Vector3, initial_screen: Vector2) -> void:
	check(showcase.camera.position.is_equal_approx(initial.origin) and is_equal_approx(showcase.camera.fov, lens),
		"Launch keeps exactly the selected camera position and lens")
	var hull: Vector3 = showcase.selected_model.to_global(showcase._hull_bounds[showcase.selected_index].get_center())
	var screen: Vector2 = showcase.camera.unproject_position(hull)
	check(not showcase.camera.is_position_behind(hull) and screen.distance_to(initial_screen) < 1.0,
		"Rotation-only launch keeps the actual hull center at the original screen anchor")
	if not showcase.selected_model.global_position.is_equal_approx(start):
		check(not showcase.camera.basis.is_equal_approx(initial.basis), "Camera pans to follow the departing hull")


func run() -> void:
	if DisplayServer.get_name() != "headless": DirAccess.make_dir_recursive_absolute(screenshots)
	var preferences = preload("res://scripts/ui/menu_preferences.gd")
	preferences.set_skip_cinematics(false)
	preferences.set_ui_motion(1)
	root.size = Vector2i(1280, 720)
	var store = preload("res://scripts/persistence/expedition_save.gd").new()
	store.path = "user://cinematic_visual.json"
	store.clear_run()
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	# Freeze the shot before rendering or encoding a screenshot. A slow GL
	# frame must not advance the title past the intended capture phase.
	menu.showcase.phase_tween.pause()
	await capture("00-black")
	menu.showcase.phase_tween.custom_step(menu.showcase.background_fade_duration)
	await capture("01-starfield")
	menu.showcase.advance()
	await capture("02-title")
	var environment: Environment = menu.showcase.get_node("WorldEnvironment").environment
	var orbit = menu.showcase.orbit
	var title_panorama: MeshInstance3D = orbit.title_panorama
	check(environment.sky == null and is_instance_valid(title_panorama)
		and title_panorama.material_override.get_shader_parameter("panorama") == orbit.RINGED_PANORAMA
		and not orbit.planet.visible, "Both renderers reuse the ringed world panorama without a duplicate planet or sky radiance")
	check(orbit.patrol.position.z > -10.0 and orbit.patrol.position.z < -4.5,
		"Title patrol has an authored close flyby within ten units")
	check(menu.showcase.camera.unproject_position(orbit.patrol.global_position).x > root.size.x * 0.5,
		"Close patrol stays to the right of the title")
	root.size = Vector2i(1680,720)
	await settle()
	await capture("02-title-ultrawide")
	root.size = Vector2i(1280,720)
	await settle()
	menu.showcase.camera_transition_duration = 0.1
	menu.showcase.advance()
	# Advance the actual production tween, rather than awaiting a transient
	# signal which might already have fired during slow rendering.
	menu.showcase.phase_tween.pause()
	menu.showcase.phase_tween.custom_step(menu.showcase.camera_transition_duration + 0.1)
	check(menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION, "Hangar selection becomes ready")
	menu.showcase.set_process(false)
	menu.showcase._establish_drydock(0.0)
	await capture("03-orbital-drydock-overview")
	menu.showcase.select_ship(0, true)
	menu.showcase.set_process(true)
	for dimensions in [Vector2i(1280,720), Vector2i(960,540), Vector2i(1560,720), Vector2i(1680,720), Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		for index in range(6):
			menu._select(index)
			menu.showcase.select_ship(index, true)
			await settle()
			var bounds: Rect2 = root.get_visible_rect()
			for button in [menu.start_button, menu.deck_button, menu.previous_ship, menu.next_ship, menu.settings_button]:
				check(bounds.encloses(button.get_global_rect()), "Controls fit " + str(dimensions))
			check(not menu.previous_ship.get_global_rect().intersects(menu.deck_button.get_global_rect()), "Navigation avoids footer")
			check(menu.get_node("Selection/Information").get_global_rect().end.y < menu.start_button.get_global_rect().position.y, "Information and actions separated")
			var information: Control = menu.get_node("Selection/Information")
			var column: Control = information.get_node("Margin/Scroll/Column")
			for label: Label in column.find_children("*", "Label", true, false):
				check(information.get_global_rect().grow(1.0).encloses(label.get_global_rect()),
					"All identity and telemetry text fits without hidden scrolling: " + label.text + " bounds " + str(label.get_global_rect()) + " panel " + str(information.get_global_rect()))
			var selected: Node3D = menu.showcase.models[index].get_child(0)
			compare_prior_lens(menu.showcase, selected, index)
			for part in selected.get_node("Body").find_children("*", "MeshInstance3D", true, false):
				for corner in range(8):
					var point: Vector3 = part.to_global(part.mesh.get_aabb().get_endpoint(corner))
					var screen: Vector2 = menu.showcase.camera.unproject_position(point)
					check(bounds.has_point(screen) and screen.y < menu.get_node("Selection/Information").position.y, "Selected geometry fits upper showcase " + str(index))
			if index in [0, 2, 5]:
				await capture("03-fleet-%dx%d-%d" % [dimensions.x, dimensions.y,index])
	root.size = Vector2i(1280,720)
	menu._select(0)
	menu.showcase.select_ship(0, true)
	# Capture the real replacement modal at phone proportions before entering
	# the opening cinematic. No destructive action is triggered for this shot.
	root.size = Vector2i(1608,720)
	var existing = preload("res://scripts/expedition_state.gd").new()
	existing.start(0, preload("res://encounters/expedition_rules.tres"), 98765)
	check(store.save_run(existing), "Fixture save exists for replacement confirmation")
	menu.saved_run = store.load_run()
	menu._request_new()
	await settle()
	check(menu.overwrite_confirmation.visible, "Replacement confirmation appears over the drydock")
	# Verify the first presentation after the hidden modal was resized repeatedly,
	# before any subsequent viewport resize could accidentally repair stale sizing.
	var dialog = menu.overwrite_confirmation
	var modal_bounds := Rect2(Vector2.ZERO, dialog.size)
	check(modal_bounds.encloses(dialog.panel.get_global_rect()),
		"First replacement modal fits viewport after hidden resize")
	for control in [dialog.title_label, dialog.copy, dialog.cancel_button, dialog.confirm_button]:
		check(modal_bounds.encloses(control.get_global_rect()) and dialog.panel.get_global_rect().encloses(control.get_global_rect()),
			"First replacement modal content and actions are onscreen")
	await capture("03-replace-expedition-ultrawide")
	menu.overwrite_confirmation.cancel_button.pressed.emit()
	check(not menu.overwrite_confirmation.visible, "Replacement preview cancels safely")
	root.size = Vector2i(1280,720)
	await settle()
	menu.showcase.launch_duration = 1.5
	menu.opening_arrival_duration = 1.05
	menu._start()
	# The screenshot fixture samples the real launch choreography at fixed
	# times. PNG readback on software GL may take longer than the entire
	# accelerated shot; never await departure_finished after such readbacks.
	var launch: Tween = menu.showcase.phase_tween
	var launch_pose: Transform3D = menu.showcase.camera.transform
	var launch_fov: float = menu.showcase.camera.fov
	var launch_origin: Vector3 = menu.showcase.selected_model.global_position
	var launch_hull: Vector3 = menu.showcase.selected_model.to_global(menu.showcase._hull_bounds[menu.showcase.selected_index].get_center())
	var launch_screen: Vector2 = menu.showcase.camera.unproject_position(launch_hull)
	launch.pause()
	launch.custom_step(0.33)
	check_tracking(menu.showcase, launch_pose, launch_fov, launch_origin, launch_screen)
	await capture("04-clamps-releasing")
	launch.custom_step(0.38)
	check_tracking(menu.showcase, launch_pose, launch_fov, launch_origin, launch_screen)
	await capture("05-accelerating")
	launch.custom_step(0.15)
	check_tracking(menu.showcase, launch_pose, launch_fov, launch_origin, launch_screen)
	await capture("06-open-drydock-departure")
	check(menu.showcase.hangar.visible, "Final moving shot stays in the drydock")
	launch.custom_step(menu.showcase.launch_duration * 0.20)
	check(menu.showcase.phase == menu.showcase.Phase.LAUNCHING and menu.showcase.curtain.color.a < 0.01, "Longer drydock travel remains visible before fade")
	check(is_equal_approx(menu.showcase.selected_model.global_position.y, launch_origin.y), "Departure remains level")
	launch.custom_step(menu.showcase.launch_duration * 0.30)
	check(menu.showcase.phase == menu.showcase.Phase.LOADING and menu.showcase.curtain.color.a > 0.99,
		"Departure commits directly to the live scene under cover")
	var deadline := Time.get_ticks_msec() + 30000
	while is_instance_valid(menu) and current_scene == menu and Time.get_ticks_msec() < deadline:
		await process_frame
	if not is_instance_valid(current_scene) or current_scene == menu:
		check(false, "Cinematic scene handoff did not complete")
		store.clear_run()
		quit(1)
		return
	await capture("06-live-camera")
	deadline = Time.get_ticks_msec() + 30000
	while paused and Time.get_ticks_msec() < deadline:
		await process_frame
	await capture("07-star-system-map")
	check(not paused, "Cinematic finishes on unlocked map")
	current_scene.queue_free()
	await process_frame
	store.clear_run()
	print("Cinematic visual: %d failures" % failures)
	quit(1 if failures else 0)
