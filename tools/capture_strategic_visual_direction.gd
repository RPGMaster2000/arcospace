extends SceneTree
## Fixed-seed native evidence using the shipping viewport and real expedition scenes.
const Host = preload("res://scenes/expedition.tscn")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Tutorials = preload("res://scripts/tutorial/tutorial_profile.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const SIZES := [Vector2i(686, 384), Vector2i(1280, 720)]
var output: String
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var label: String = arguments[0].validate_filename() if not arguments.is_empty() else "current"
	output = "res://.godot/testlogs/strategic-direction/" + label + "-" + RenderingServer.get_current_rendering_method()
	DirAccess.make_dir_recursive_absolute(output)
	Preferences.set_skip_cinematics(true)
	Preferences.set_strategic_time_overview(false)
	Preferences.set_ui_motion(0)
	Tutorials.skip(true)
	root.size = SIZES[1]
	var host := Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 19
	host.rules.log_rolls = false
	host.rules.warzone_campaign_enabled = true
	host.rules.warzone_lattice_enabled = true
	host.star_system_settings = host.star_system_settings.duplicate(true)
	host.star_system_settings.refined_world = "--original" not in arguments
	host.star_system_settings.compact_structures = "--compact" in arguments
	host.star_system_settings.departure_turn_duration = 0.1
	host.star_system_settings.departure_duration = 0.1
	host.star_system_settings.camera_duration = 0.1
	host.star_system_settings.white_fade_duration = 0.05
	root.add_child(host)
	await capture_mode(host, "starfront")
	if "--inspect" in arguments:
		var preview = host.star_map
		for index in preview.markers:
			if index >= 0 and index < host.state.encounters.size() and host.state.encounters[index].kind == "poi":
				preview._select_destination(index)
				await capture_mode(host, "selected")
				preview._select_destination(-1)
				break
	host.state.defense.complete = true
	host.state._award_system_completion()
	if not host.state.boons.pending.is_empty():
		host.state.assign_boon_resource(host.state.boons.pending.front(), "energy")
	await host._jump()
	if host.state.is_warzone():
		await capture_mode(host, "warzone")
	else:
		push_error("Fixture did not enter Warzone")
		failed = true
	host.queue_free()
	await process_frame
	print("Strategic direction captures: %d failures" % int(failed))
	quit(int(failed))


func capture_mode(host: Control, mode: String) -> void:
	var viewport: RID = host.star_map.viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for dimensions in SIZES:
		root.size = dimensions
		await create_timer(0.65).timeout
		var state := Save.encode(host.state)
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.get_size() != dimensions or image.save_webp("%s/%s-%dx%d.webp" % [output, mode, dimensions.x, dimensions.y], true, 0.9) != OK:
			push_error("Native capture failed for %s at %s" % [mode, dimensions])
			failed = true
		var timings: Array[float] = []
		var cpu: Array[float] = []
		var gpu: Array[float] = []
		for frame in 48:
			var start := Time.get_ticks_usec()
			await process_frame
			timings.append((Time.get_ticks_usec() - start) / 1000.0)
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		timings.sort()
		print("%s %s median %.2f ms p95 %.2f ms" % [mode, dimensions, timings[24], timings[45]])
		cpu.sort()
		gpu.sort()
		print("Map viewport render CPU %.3f ms / GPU %.3f ms (median)" % [cpu[24], gpu[24]])
		print("Map visible draws ", RenderingServer.viewport_get_render_info(viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if Save.encode(host.state) != state:
			push_error("Idle rendering changed authoritative state")
			failed = true
