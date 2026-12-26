extends "res://tests/defense_poi_presentation_test.gd"
## Capture the real interaction fixture at two landscape aspect ratios.

func run() -> void:
	if "--outpost" not in OS.get_cmdline_user_args():
		await super.run()
		return
	DirAccess.make_dir_recursive_absolute(capture_directory)
	var state := fresh()
	state.navigation_origin = state.SERVICE_INDEX
	state.salvage = 100
	state.hull = maxi(1, state.hull_capacity() - 5)
	var host := host_for(state)
	for frame in range(12): await process_frame
	host.show_outpost(true)
	for frame in range(30): await process_frame
	check(is_instance_valid(host.outpost_screen), "Outpost services mounted")
	check(is_instance_valid(host.screen.port_visit), "Outpost arrival mounted")
	await capture("trading-outpost")
	host.free()
	quit(int(failures > 0))

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	var previous := root.size
	for dimensions in [Vector2i(1280, 720), Vector2i(1680, 720)]:
		root.size = dimensions
		for frame in range(8): await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%dx%d-%s.png" % [capture_directory, label, dimensions.x, dimensions.y, RenderingServer.get_current_rendering_method()]
		check(root.get_texture().get_image().save_png(path) == OK, "Production capture saved")
	root.size = previous
	for frame in range(4): await process_frame
