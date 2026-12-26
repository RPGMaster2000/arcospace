extends SceneTree
# Offline travel/zoom workload. Use an isolated user directory and --fixed-fps 60.
const Timing = preload("res://scripts/ui/frame_capture.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")

func _initialize() -> void: run.call_deferred()

func report(label: String, frames: Array[float]) -> void:
	frames.sort()
	print(JSON.stringify({"phase": label, "frames": frames.size(),
		"p50_ms": frames[ceili(frames.size() * 0.5) - 1],
		"p95_ms": frames[ceili(frames.size() * 0.95) - 1],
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
	for phase in ["stationary", "zoom", "travel"]:
		var samples: Array[float] = []
		if phase == "travel":
			var bounds := Layout.bounds(host.state.layout_expansion)
			var start: Vector3 = chart.ship.position
			var edge := bounds.end - Vector2.ONE * 3.0 if start.x < bounds.get_center().x else bounds.position + Vector2.ONE * 3.0
			chart.travel_to_position(Vector3(edge.x, 0, edge.y))
		var limit := 240 if phase == "stationary" else (480 if phase == "zoom" else 1800)
		for i in limit:
			if phase == "travel" and host.phase != host.Phase.TRAVELING: break
			if phase != "stationary":
				chart.camera.zoom_by(nominal * (1.25 + 0.5 * sin(float(i) * 0.065)) / chart.camera.zoom_target)
			var started := Time.get_ticks_usec()
			await process_frame
			samples.append((Time.get_ticks_usec() - started) / 1000.0)
		if samples.is_empty():
			push_error("Missing workload: " + phase)
			Timing._work_enabled = false
			quit(1)
			return
		report(phase, samples)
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
