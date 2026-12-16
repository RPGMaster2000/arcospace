extends SceneTree
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func tap(at: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	event.pressed = false
	root.push_input(event, true)
	await process_frame
func run() -> void:
	root.content_scale_size = Vector2i(960,540)
	root.size = Vector2i(960,540)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 42042
	root.add_child(host)
	await create_timer(1.2).timeout
	var map = host.star_map
	var targets: Array[int] = []
	for i in range(host.state.encounters.size()):
		if map.markers.has(i) and map.markers[i].visible and not map.markers[i].disabled: targets.append(i)
	check(targets.size() >= 2, "Two selectable touch targets")
	if targets.size() >= 2:
		var second: int = targets[1]
		await tap(map.markers[second].get_global_rect().get_center())
		check(host.state.travel_destination == second and host.state.navigation.leg_active, "One marker touch initiates travel")
	# Empty-space and marker touches share direct navigation.
	var free_point := Vector2(-1, -1)
	var rect: Rect2 = map.get_global_rect()
	for row in range(4, 13):
		if free_point.x >= 0: break
		for col in range(4, 19):
			var candidate: Vector2 = rect.position + rect.size * Vector2(float(col) / 20.0, float(row) / 16.0)
			if map.point_is_reserved(candidate) or map.nearest_marker(candidate) >= 0 or map._point_on_object(candidate): continue
			var blocked: bool = false
			for marker in map.markers.values():
				if marker.visible and marker.hit_distance(candidate - marker.global_position) != INF: blocked = true
			if not blocked:
				free_point = candidate
				break
	check(free_point.x >= 0, "Find empty navigable space for touch regression")
	if free_point.x >= 0:
		await tap(free_point)
		check(host.state.travel_destination == host.state.FREE_DESTINATION and host.state.navigation.leg_active, "Single empty-space touch initiates free travel")
	# Synthetic two-finger samples exercise the overview gesture path without
	# relying on a particular generated arrangement of UI and PoIs.
	check(not map.defense_view.is_empty(), "Starfront has a defensive overview")
	var lens = map.camera
	lens.overview(map.settings,true)
	var before_zoom: float = lens.zoom_target
	map.touches = {0: Vector2(100,100),1: Vector2(280,100)}
	map._begin_overview_pair()
	map.touches[0] = Vector2(104,75)
	map._update_overview_pair()
	map.touches[1] = Vector2(276,125)
	map._update_overview_pair()
	check(absf(lens.overview_yaw) > 10.0 and is_equal_approx(lens.zoom_target,before_zoom) and is_zero_approx(lens.overview_tilt), "Starfront twist rotates without zooming")
	lens.set_overview_angles(0,0)
	map.touches = {0: Vector2(100,100),1: Vector2(280,100)}
	map._begin_overview_pair()
	for step in range(1,7):
		map.touches[0] = Vector2(100,100+step*6)
		map._update_overview_pair()
		map.touches[1] = Vector2(280,100+step*6)
		map._update_overview_pair()
	check(lens.overview_tilt > 5.0 and is_zero_approx(lens.overview_yaw) and is_equal_approx(lens.zoom_target,before_zoom), "Starfront parallel drag changes pitch only")
	lens.set_overview_angles(0,0)
	map.touches = {0: Vector2(100,100),1: Vector2(280,100)}
	map._begin_overview_pair()
	map.touches[0] = Vector2(76,100)
	map._update_overview_pair()
	map.touches[1] = Vector2(304,100)
	map._update_overview_pair()
	check(lens.zoom_target > before_zoom and is_zero_approx(lens.overview_yaw) and is_zero_approx(lens.overview_tilt), "Starfront pinch retains zoom")
	map._end_pinch()
	check(map.touches.is_empty() and map.overview_pair_ids.is_empty(), "Gesture cleanup releases all contacts")
	lens.set_overview_angles(1000,1000)
	check(is_equal_approx(lens.overview_yaw,lens.MAX_OVERVIEW_YAW) and lens.position.y > 0.0, "Starfront overview angles are bounded")
	host.queue_free()
	await process_frame
	print("Starfront touch gestures: %d failures" % failures)
	quit(1 if failures else 0)
