extends "res://tests/defense_poi_presentation_test.gd"
## Capture the real interaction fixture at two landscape aspect ratios.
var capture_host: Node

func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			capture_directory = argument.trim_prefix("--capture-dir=")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--poi="):
			await _capture_one(argument.trim_prefix("--poi="))
			return
	if "--outpost" not in OS.get_cmdline_user_args():
		await super.run()
		return
	DirAccess.make_dir_recursive_absolute(capture_directory)
	var state := _current_starfront()
	state.navigation_origin = state.SERVICE_INDEX
	state.salvage = 100
	state.hull = maxi(1, state.hull_capacity() - 5)
	var host := host_for(state)
	capture_host = host
	for frame in range(12): await process_frame
	host.show_outpost(true)
	for frame in range(30): await process_frame
	await create_timer(1.3).timeout
	check(is_instance_valid(host.outpost_screen), "Outpost services mounted")
	check(is_instance_valid(host.screen.port_visit), "Outpost arrival mounted")
	await capture("trading-outpost")
	if "--confirmation" in OS.get_cmdline_user_args():
		host.outpost_screen.select_service(0)
		host.outpost_screen.selector.value = 2
		for frame in range(12): await process_frame
		await capture("trading-outpost-confirmation")
	host.free()
	quit(int(failures > 0))


func _capture_one(id: String) -> void:
	DirAccess.make_dir_recursive_absolute(capture_directory)
	var state := _current_starfront()
	var index := -1
	for slot in state.encounters.size():
		if state.encounters[slot].kind == "poi" and not state.planet_occupied(slot):
			index = slot
			break
	if index < 0:
		quit(1)
		return
	var poi: Resource = load("res://encounters/%s.tres" % id)
	state.encounters[index].poi = poi
	state.encounters[index].title = poi.title
	state.navigation_origin = index
	var host := host_for(state)
	capture_host = host
	for frame in range(12): await process_frame
	host.map_destination = index
	host.show_poi(index)
	while host.screen.focus_transition: await process_frame
	await create_timer(0.7).timeout
	for frame in range(12): await process_frame
	await capture(id)
	if "--confirmation" in OS.get_cmdline_user_args() and not host.approach_buttons.is_empty():
		host.approach_buttons[0].pressed.emit()
		for frame in range(12): await process_frame
		await capture(id + "-confirmation")
	host.free()
	quit(int(failures > 0))


func _current_starfront() -> Resource:
	var state := State.new()
	var rules: Resource = Rules.duplicate(true)
	rules.game_mode = "defense"
	rules.log_rolls = false
	state.start(0, rules, 1042, {}, State.SkillProgress.GRID)
	return state

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var previous := root.size
	for dimensions in [Vector2i(804, 360), Vector2i(1608, 720), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		root.size = dimensions
		for frame in range(8): await process_frame
		if is_instance_valid(capture_host) and is_instance_valid(capture_host.outpost_screen):
			var metrics = preload("res://scripts/ui/responsive_metrics.gd").measure(root.get_visible_rect().size, Vector2(root.size))
			for tile in capture_host.outpost_screen.buttons:
				if tile.is_visible_in_tree():
					check(tile.size.y * metrics.scale >= 39.0, "Service tile remains touch-sized")
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%dx%d-%s.png" % [capture_directory, label, dimensions.x, dimensions.y, RenderingServer.get_current_rendering_method()]
		check(root.get_texture().get_image().save_png(path) == OK, "Production capture saved")
	root.size = previous
	for frame in range(4): await process_frame
