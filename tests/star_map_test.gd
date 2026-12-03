extends SceneTree
var failures: int = 0
var checks: int = 0
var host: Control
func _initialize() -> void:
	# This regression exercises the retained exploration mode.
	var regression_rules: Resource = preload("res://encounters/expedition_rules.tres")
	regression_rules.game_mode = "exploration"
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for i in range(12): await process_frame
func run() -> void:
	host = preload("res://scenes/expedition.tscn").instantiate()
	host.use_3d_star_map = false
	host.persistence_enabled = false
	root.add_child(host)
	host.star_map_travel_duration = .02
	host.state.start(0, host.rules, 777)
	host.state.service = {"kind":"service", "poi":preload("res://encounters/trading_outpost.tres"), "title":"Trading Outpost", "completed":false}
	for dimensions in [Vector2i(1280,720), Vector2i(1680,720), Vector2i(960,540)]:
		root.size = dimensions
		host.show_system()
		await settle()
		var map: Control = host.star_map
		check(map.markers.size() == 9 + int(not host.state.service.is_empty()), "All encounters and independent service")
		check(map.size.y > 200, "Map fills available height")
		for index in map.markers:
			var button: Button = map.markers[index]
			check(map.get_global_rect().encloses(button.get_global_rect()), "Marker inside map")
			check(button.size.y >= 60 and button.size.x >= 100, "Touch target")
			for other in map.markers:
				if index != other: check(not button.get_global_rect().intersects(map.markers[other].get_global_rect()), "No marker overlap")
		check(host.scroll.get_v_scroll_bar().max_value <= host.scroll.get_v_scroll_bar().page + 1, "No map scrolling")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/star-map-%s.png" % dimensions.x)
	var sky: Control = host.star_map
	var saved_points: PackedVector2Array = sky.star_points.duplicate()
	var saved_scale: float = sky.sun_scale
	var saved_hue: float = sky.sun_hue
	check(saved_scale >= 0.75 and saved_scale <= 1.25, "Sun within 25 percent size limits")
	check(saved_hue >= 0.0 and saved_hue <= 1.0, "Sun hue uses full color range")
	check(saved_points.size() == 96, "Starfield fills all cells")
	for row in range(8):
		for column in range(12):
			var point: Vector2 = saved_points[row * 12 + column]
			check(int(point.x * 12) == column and int(point.y * 8) == row, "Star in every map cell")
	host.show_system()
	await settle()
	check(host.star_map.star_points == saved_points and host.star_map.sun_scale == saved_scale and host.star_map.sun_hue == saved_hue, "Returning to same system preserves sky")
	var map: Control = host.star_map
	var initial: Vector2 = map.ship_position
	for pressed in [true, false]:
		var event = InputEventMouseButton.new()
		event.position = map.markers[0].get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	map.travel(1)
	check(map.traveling and host.view_kind == "system", "Travel starts without opening early")
	await create_timer(.08).timeout
	check(host.map_destination == 0 and ((host.view_kind == "preview" and host.view.find_children("*","Label",true,false).any(func(label): return label.text.contains(host.state.enemy_profile(host.state.encounters[0]).ship_name))) or host.selected_encounter == 0), "Only first arrival opens correct encounter")
	host.show_system()
	await settle()
	check(host.star_map.ship_position == host.star_map.destination(0) and initial != host.star_map.ship_position, "Return retains ship location")
	host.state.encounters[0].completed = true
	host.show_system()
	check(host.star_map.markers[0].disabled, "Completed destination disabled")
	var pressure: int = host.state.pressure
	var access: bool = host.state.ftl_access
	host.star_map.travel(0)
	check(not host.star_map.traveling and host.state.pressure == pressure and host.state.ftl_access == access, "Completed destination cannot reopen or reward")
	# A free service is separate from the six progression slots and remains revisitable.
	host.state.service = {"kind":"service", "poi":preload("res://encounters/trading_outpost.tres"), "title":"Trading Outpost", "completed":false}
	host.show_system()
	# Isolate service arrival from the independently tested Chasedown event.
	host.star_map.intercept_travel = Callable()
	host.star_map.travel(-2)
	var deadline := Time.get_ticks_msec() + 2000
	while host.selected_encounter != -2 and Time.get_ticks_msec() < deadline:
		await process_frame
	check(host.selected_encounter == -2 and host.state.pressure == pressure and host.state.ftl_access == access, "Service arrival grants no access or pressure")
	host.show_system()
	check(not host.star_map.markers[-2].disabled and host.state.encounters.size() == 9, "Service remains independent and revisitable")
	host.star_map.travel(1)
	host.state.ftl_access = true
	host.state._award_system_completion()
	if not host.state.boons.pending.is_empty():
		check(host.state.assign_boon_resource(host.state.boons.pending.front(), "energy"), "Assign the System 1 boon before map travel")
	host._jump()
	await create_timer(.08).timeout
	check(not host.state.ftl_access and host.map_destination == -1 and host.view_kind == "system", "Transition cancels old travel, discards carryover and resets map")
	check(host.star_map.sun_hue != saved_hue and host.star_map.star_points != saved_points, "Next system gets a different sky")
	# Mandatory Boss gating is still owned by expedition state.
	while host.state.system_number < 6:
		host.state.ftl_access = true
		host._jump()
	check(host.state.mandatory_boss_pending(), "System six retains mandatory Boss")
	host.state.ftl_access = true
	host._jump()
	check(host.state.system_number == 6, "Map cannot bypass Boss")
	host.use_star_map = false
	host.show_system()
	check(is_instance_valid(host.grid) and host.grid.get_child_count() == 9 and host.star_map == null, "Toggle restores nine-tile grid")
	host.use_star_map = true
	host.start_expedition()
	check(host.map_destination == -1 and not host.state.ftl_access, "New expedition resets position and FTL")
	host.queue_free()
	await process_frame
	print("Star map: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
