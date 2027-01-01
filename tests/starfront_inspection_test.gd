extends SceneTree
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)
func mouse(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)
func run() -> void:
	root.content_scale_size = Vector2i(1280,720)
	root.size = Vector2i(1280,720)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 42042
	root.add_child(host)
	await create_timer(1.2).timeout
	var map = host.star_map
	var poi := -1
	for i in range(3, host.state.encounters.size()):
		if host.state.encounters[i].kind == "poi" and map.markers[i].visible:
			poi = i
			break
	check(poi >= 0, "Visible PoI for touch inspection")
	var gesture_point: Vector2 = map.markers[poi].get_global_rect().get_center()
	touch(gesture_point, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = gesture_point + Vector2(30, 10)
	drag.relative = Vector2(30, 10)
	root.push_input(drag, true)
	await create_timer(0.5).timeout
	check(not host.inspecting and host.state.travel_destination == -1, "A drag over a marker cancels the hold without travelling")
	touch(drag.position, false)
	await create_timer(0.4).timeout
	gesture_point = map.markers[poi].get_global_rect().get_center()
	touch(gesture_point, true)
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.position = gesture_point + Vector2(60, 0)
	second.pressed = true
	root.push_input(second, true)
	await create_timer(0.5).timeout
	check(not host.inspecting and host.state.travel_destination == -1, "A pinch cancels the hold without travelling")
	second.pressed = false
	root.push_input(second, true)
	touch(gesture_point, false)
	await create_timer(1.0).timeout
	var pos: Vector3 = map.ship.position
	var camera: Vector3 = map.camera.position
	var enemy: Vector3 = host.state.defense.units[0].position
	var before: Dictionary = host.state.defense.snapshot()
	var at: Vector2 = map.markers[poi].get_global_rect().get_center()
	touch(at, true)
	await create_timer(0.55).timeout
	check(host.inspecting and host.selected_encounter == poi, "Long touch opens the existing PoI preview")
	var inventory_button: Button = host.screen.overview_hud.inventory_button
	check(inventory_button.is_visible_in_tree() and inventory_button.disabled, "Read-only PoI inspection retains the disabled inventory launcher")
	var post: Dictionary = host.state.planetary_post(poi)
	if not post.is_empty():
		check(host.title.text == map.planet_display_name(poi,post.name), "Long touch identifies the occupied planet in its preview")
		check(not host.view.find_children("*", "Button", true, false).any(
			func(button): return button.text == "Engage Liberation"), "Read-only planet preview does not offer an assault")
	check(map.ship.position == pos and map.camera.position == camera and host.state.defense.units[0].position == enemy, "Inspection keeps ship, camera and strategic time fixed")
	check(host.approach_buttons.all(func(button): return button.disabled), "PoI actions are read-only")
	check(host.return_button.is_visible_in_tree() and not host.return_button.disabled,
		"Read-only PoI inspection retains an explicit Back action")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
		root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-v11-inspect.png")
	check(host.state.defense.snapshot() == before, "Opening and holding an inspection adds no strategic penalty")
	touch(at, false)
	await create_timer(0.7).timeout
	check(host.state.travel_destination == -1 and not host.state.encounters[poi].completed, "Long-touch release neither travels nor resolves")
	# The full optical dossier occupies both model and sidebar. Find a real
	# exposed map margin rather than using coordinates inside its frame.
	var outside := Vector2(-1, -1)
	var bounds: Rect2 = map.get_global_rect().grow(-8.0)
	var panel: Rect2 = host.screen.focus_backing.get_global_rect()
	for y in range(ceili(bounds.position.y), floori(bounds.end.y), 8):
		for x in range(ceili(bounds.position.x), floori(bounds.end.x), 8):
			var candidate := Vector2(x, y)
			if not panel.has_point(candidate) and not map.point_is_reserved(candidate) and map.nearest_marker(candidate) == -1 and not map._point_on_object(candidate):
				outside = candidate
				break
		if outside.x >= 0: break
	check(outside.x >= 0, "Inspection has a genuine exposed map margin")
	if outside.x >= 0:
		touch(outside, true)
		await process_frame
		touch(outside, false)
		await create_timer(1.0).timeout
	check(not host.inspecting and host.phase == host.Phase.OVERVIEW, "Tapping outside dismisses inspection")
	check(inventory_button.is_visible_in_tree() and not inventory_button.disabled, "Returning to the chart enables the existing inventory launcher")
	# The Trading Outpost must also have a discoverable exit while inspected.
	var service: int = host.state.SERVICE_INDEX
	if host.state.can_visit(service):
		var station_before: Dictionary = host.state.defense.snapshot()
		host._inspect_marker(service)
		await create_timer(0.7).timeout
		check(host.inspecting and host.return_button.is_visible_in_tree() and not host.return_button.disabled,
			"Station inspection shows an enabled Back button")
		check(map.point_is_reserved(host.return_button.get_global_rect().get_center()), "Map reserves the Back hit target")
		var back_point: Vector2 = host.return_button.get_global_rect().get_center()
		touch(back_point, true)
		await process_frame
		touch(back_point, false)
		await create_timer(0.7).timeout
		check(not host.inspecting and host.phase == host.Phase.OVERVIEW and host.state.defense.snapshot() == station_before,
			"Touch Back exits the station without spending time or resolving an encounter")
	var hostile: int = 0 if map.markers[0].visible else 1
	host.state.encounters[hostile].enemy_data = preload("res://ships/enemy/siege_monitor.tres")
	at = map.markers[hostile].get_global_rect().get_center()
	pos = map.ship.position
	camera = map.camera.position
	mouse(at, true)
	await create_timer(0.55).timeout
	check(host.inspecting and host.view_kind == "preview", "Mouse hold opens enemy inspection without contact")
	var hud: Control = host.screen.overview_hud
	check(inventory_button.is_visible_in_tree() and inventory_button.disabled, "Enemy inspection retains the disabled inventory launcher")
	check(hud._defense_overview_layout and hud.panels[4].is_visible_in_tree()
		and hud.objective_panel.is_visible_in_tree(), "Read-only enemy inspection keeps the tactical command dock")
	var enter: Node = host.screen.find_child("CombatEntry", true, false)
	check(enter == null and not host.return_button.visible, "Enemy inspection omits combat action and hides Back")
	check(map.ship.position == pos and map.camera.position == camera, "Enemy inspection does not change camera or ship")
	mouse(at, false)
	await create_timer(0.7).timeout
	check(host.state.defense.contact < 0 and not is_instance_valid(host.battle), "Hold release cannot start combat")
	var abilities: Button = host.view.find_child("EnemyAbilities", true, false)
	check(is_instance_valid(abilities) and abilities.is_visible_in_tree() and not abilities.disabled,
		"Enemy abilities remain inspectable before committing to travel")
	if is_instance_valid(abilities) and abilities.is_visible_in_tree():
		var inspect_before: Dictionary = host.state.defense.snapshot()
		var target := abilities.get_global_rect().get_center()
		mouse(target, true)
		await process_frame
		mouse(target, false)
		await process_frame
		var overlay = abilities.get_parent()._overlay
		check(overlay.shade.visible and overlay.body.text.contains("Enemy abilities") and host.inspecting,
			"The read-only ability button opens the overlay without leaving inspection")
		check(host.state.defense.snapshot() == inspect_before, "Reading abilities does not advance the defense")
		overlay.dismiss()

	host.queue_free()
	await process_frame
	print("Starfront v1.1 inspection: %d failures" % failures)
	quit(1 if failures else 0)
