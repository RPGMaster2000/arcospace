extends SceneTree
# Offline travel/zoom workload. Use an isolated user directory and --fixed-fps 60.
const Timing = preload("res://scripts/ui/frame_capture.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")

func _initialize() -> void: run.call_deferred()

func report(label: String, frames: Array[float], view: SubViewport, cpu: Array, gpu: Array, draws: Array, dispatch_ms: float) -> void:
	frames.sort()
	cpu.sort()
	gpu.sort()
	draws.sort()
	print(JSON.stringify({"phase": label, "frames": frames.size(), "dispatch_ms": dispatch_ms,
		"p50_ms": frames[ceili(frames.size() * 0.5) - 1],
		"p95_ms": frames[ceili(frames.size() * 0.95) - 1],
		"p99_ms": frames[ceili(frames.size() * 0.99) - 1],
		"render_cpu_ms": cpu[cpu.size() >> 1] if cpu else null,
		"render_gpu_ms": gpu[gpu.size() >> 1] if gpu else null,
		"draws": draws[draws.size() >> 1] if draws else null,
		"viewport": str(view.size), "adapter": RenderingServer.get_video_adapter_name(),
		"static_bytes": OS.get_static_memory_usage(),
		"vram_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"pipeline_draw": Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
		"max_ms": frames[-1], "script_work": Timing.take_work()}))

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_valid_int():
		printerr("Supply a system seed; use an isolated user directory.")
		quit(1)
		return
	root.size = Vector2i(1608, 720)
	root.content_scale_size = root.size
	Prefs.set_skip_cinematics(true)
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = args[0].to_int()
	host.rules.log_rolls = false
	# Exercise real checked writes without ever touching the ordinary save.
	var store = host.persistence.store
	store.path = "user://profile-starfront-%d.json" % Time.get_ticks_usec()
	root.add_child(host)
	for i in 12: await process_frame
	var chart = host.star_map
	var nominal: float = chart.camera.chart_fitted_overview_zoom(chart.settings)
	print("SEED ", host.state.seed_used)
	Timing._work_enabled = true
	Timing.take_work()
	var rendered := DisplayServer.get_name() != "headless"
	var rid: RID = chart.viewport.get_viewport_rid()
	if rendered: RenderingServer.viewport_set_measure_render_time(rid, true)
	var moving_only := "travel-only" in args
	for phase in ["stationary", "zoom", "travel" if moving_only else "travel_zoom"]:
		var cpu := []
		var gpu := []
		var draws := []
		var moving: bool = phase.begins_with("travel")
		var samples: Array[float] = []
		var dispatch_ms := 0.0
		if moving:
			var bounds := Layout.bounds(host.state.layout_expansion)
			var start: Vector3 = chart.ship.position
			var edge := bounds.end - Vector2.ONE * 3.0 if start.x < bounds.get_center().x else bounds.position + Vector2.ONE * 3.0
			var dispatch := Time.get_ticks_usec()
			chart.travel_to_position(Vector3(edge.x, 0, edge.y))
			dispatch_ms = (Time.get_ticks_usec() - dispatch) / 1000.0
		var limit := 240 if phase == "stationary" else (480 if phase == "zoom" else 1800)
		var started := Time.get_ticks_usec()
		for i in limit:
			if moving and host.phase != host.Phase.TRAVELING: break
			if phase in ["zoom", "travel_zoom"]:
				chart.camera.zoom_by(nominal * (1.25 + 0.5 * sin(float(i) * 0.065)) / chart.camera.zoom_target)
			await process_frame
			var now := Time.get_ticks_usec()
			samples.append((now - started) / 1000.0)
			started = now
			if rendered:
				var c := RenderingServer.viewport_get_measured_render_time_cpu(rid)
				var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if c > 0: cpu.append(c)
				if g > 0: gpu.append(g)
				draws.append(chart.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if samples.is_empty():
			push_error("Missing workload: " + phase)
			Timing._work_enabled = false
			quit(1)
			return
		report(phase, samples, chart.viewport, cpu, gpu, draws, dispatch_ms)
	if rendered: RenderingServer.viewport_set_measure_render_time(rid, false)
	Timing._work_enabled = false
	# Let a real interception finish attaching its assessment before retiring.
	for i in 480:
		if host.phase in [host.Phase.OVERVIEW, host.Phase.DESTINATION]: break
		await process_frame
	if host.phase not in [host.Phase.OVERVIEW, host.Phase.DESTINATION]:
		push_error("Travel did not settle into overview or assessment.")
		quit(1)
		return
	host.queue_free()
	await process_frame
	store.clear_run()
	quit()
