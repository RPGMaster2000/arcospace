extends SceneTree
# Offline travel/zoom workload. Use an isolated user directory and --fixed-fps 60.
const Timing = preload("res://scripts/ui/frame_capture.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Quality = preload("res://scripts/presentation/graphics_quality.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")

func _initialize() -> void: run.call_deferred()

# Route the synthetic finger pair through the same viewport and map gesture
# arbitration as native touch. No Android event batching or display pacing.
func touch_pair(distance: float, pressed: Variant = null) -> void:
	for finger in 2:
		var event: InputEvent = InputEventScreenDrag.new() if pressed == null else InputEventScreenTouch.new()
		event.index = finger
		event.position = Vector2(root.size) * 0.5 + Vector2((finger - 0.5) * distance, 0)
		if pressed != null: event.pressed = pressed
		root.push_input(event, true)


func report(label: String, frames: Array[float], view: SubViewport, cpu: Array, gpu: Array, draws: Array,
		total_draws: Array, dispatch_ms: float, checkpoints: Array) -> void:
	var worst_sample := frames.find(frames.max()) + 1
	frames.sort()
	cpu.sort()
	gpu.sort()
	draws.sort()
	total_draws.sort()
	print(JSON.stringify({"phase": label, "frames": frames.size(), "dispatch_ms": dispatch_ms,
		"over_33_ms": frames.filter(func(ms): return ms > 33.0).size(),
		"over_60_ms": frames.filter(func(ms): return ms > 60.0).size(),
		"checkpoints": checkpoints,
		"p50_ms": frames[ceili(frames.size() * 0.5) - 1],
		"p95_ms": frames[ceili(frames.size() * 0.95) - 1],
		"p99_ms": frames[ceili(frames.size() * 0.99) - 1],
		"render_cpu_ms": cpu[cpu.size() >> 1] if cpu else null,
		"render_gpu_ms": gpu[gpu.size() >> 1] if gpu else null,
		"worst_sample": worst_sample,
		"total_draws": total_draws[total_draws.size() >> 1] if total_draws else null,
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
	var pinch := "pinch" in args
	var short := "short" in args
	if pinch:
		root.get_node("DisplayProfile").quality.select(Quality.Preset.MOBILE)
		Prefs.set_highlight_glow(true)
		Prefs.set_stellar_shafts(false)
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
	print("SEED ", host.state.seed_used, " pinch=", pinch, " graphics=", root.get_node("DisplayProfile").quality.preset,
		" glow=", Prefs.highlight_glow(), " shafts=", Prefs.stellar_shafts())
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
		var total_draws := []
		var moving: bool = phase.begins_with("travel")
		var samples: Array[float] = []
		var dispatch_ms := 0.0
		var checkpoints := []
		var zooming: bool = phase in ["zoom", "travel_zoom"]
		var span := 240.0
		if moving:
			var bounds := Layout.bounds(host.state.layout_expansion)
			var start: Vector3 = chart.ship.position
			var edge := bounds.end - Vector2.ONE * 3.0 if start.x < bounds.get_center().x else bounds.position + Vector2.ONE * 3.0
			print("ROUTE ", start, " to ", edge)
			var dispatch := Time.get_ticks_usec()
			chart.travel_to_position(Vector3(edge.x, 0, edge.y))
			dispatch_ms = (Time.get_ticks_usec() - dispatch) / 1000.0
			record_checkpoint(checkpoints, 0, dispatch_ms)
		if pinch and zooming:
			touch_pair(span, true)
			if not chart.pinching:
				push_error("Touch pair did not reach chart")
				quit(1)
				return
		var initial_zoom: float = chart.camera.zoom_target
		var zoom_min := INF
		var zoom_max := -INF
		var limit := 240 if phase == "stationary" else (480 if phase == "zoom" else 1800)
		# Short rendered smoke on software Vulkan covers two sweeps and
		# dispatch only. Use the full route to measure later checkpoints.
		if short: limit = 16 if phase == "stationary" else 48
		var started := Time.get_ticks_usec()
		for i in limit:
			if moving and host.phase != host.Phase.TRAVELING: break
			if zooming:
				var target := nominal * (1.25 + 0.5 * sin(float(i) * (TAU / 24.0 if short else 0.065)))
				if pinch:
					span = 240.0 * target / initial_zoom
					touch_pair(span)
				else:
					chart.camera.zoom_by(target / chart.camera.zoom_target)
				zoom_min = minf(zoom_min, chart.camera.zoom_target / nominal)
				zoom_max = maxf(zoom_max, chart.camera.zoom_target / nominal)
			await process_frame
			var now := Time.get_ticks_usec()
			samples.append((now - started) / 1000.0)
			if moving: record_checkpoint(checkpoints, i + 1, samples[-1])
			started = now
			if rendered:
				var c := RenderingServer.viewport_get_measured_render_time_cpu(rid)
				var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if c > 0: cpu.append(c)
				if g > 0: gpu.append(g)
				total_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				draws.append(chart.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if pinch and zooming:
			touch_pair(span, false)
			print("ZOOM TARGET ", zoom_min, " to ", zoom_max)
			if is_equal_approx(zoom_min, zoom_max):
				push_error("Pinch did not change camera zoom")
				quit(1)
				return
		if samples.is_empty():
			push_error("Missing workload: " + phase)
			Timing._work_enabled = false
			quit(1)
			return
		report(phase, samples, chart.viewport, cpu, gpu, draws, total_draws, dispatch_ms, checkpoints)
	if rendered: RenderingServer.viewport_set_measure_render_time(rid, false)
	Timing._work_enabled = false
	# Let a real interception finish attaching its assessment before retiring.
	var settled := [host.Phase.OVERVIEW, host.Phase.DESTINATION]
	if short: settled.append(host.Phase.TRAVELING)
	for i in 480:
		if host.phase in settled: break
		await process_frame
	if host.phase not in settled:
		push_error("Travel did not settle into overview or assessment.")
		quit(1)
		return
	host.queue_free()
	await process_frame
	store.clear_run()
	quit()

# Scopes nest inside navigation. Sample 0 is dispatch, outside the percentiles.
func record_checkpoint(events: Array, sample: int, elapsed: float) -> void:
	var record: Dictionary = Timing._work.get("checkpoint_save", {})
	var previous: Dictionary = events.back() if not events.is_empty() else {}
	if record.get("calls", 0) <= previous.get("calls", 0): return
	events.append({"sample": sample, "interval_ms": elapsed, "calls": record.calls,
		"save_ms": (record.total_usec - previous.get("total_usec", 0)) / 1000.0, "total_usec": record.total_usec})
