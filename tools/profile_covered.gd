extends SceneTree
## Same entry data on both revisions. Include synchronous add_child and the first paint.
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const Cover = preload("res://scripts/presentation/opening/loading_cover.gd")
var stamp := 0
var gaps: Array[float] = []

func _initialize() -> void:
	run.call_deferred()

func tick() -> void:
	var now := Time.get_ticks_usec()
	gaps.append((now - stamp) / 1000.0)
	stamp = now

func run() -> void:
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	var args := OS.get_cmdline_user_args()
	var cycles := args[0].to_int() if args else 2
	for cycle in cycles:
		for ground in [false, true]:
			var cover := Cover.mount(root, "PREPARING", "Building terrain" if ground else "Building star system")
			await cover.painted()
			var host
			if ground:
				host = load("res://scenes/prototypes/planetary_assault.tscn").instantiate()
				host.assault_seed = 44 + cycle
				host.environment_index = 9 + cycle % 4
				host.daylight_override = 2
				host.valley_quality = load("res://resources/planetary_valley_mobile.tres")
				host.valley_shadow_override = Options.Shadows.BAKED
			else:
				host = load("res://scenes/expedition.tscn").instantiate()
				host.persistence_enabled = false
				host.play_system_intro = false
				host.rules = host.rules.duplicate(true)
				host.rules.debug_seed = 1042 + cycle
				host.rules.log_rolls = false
				var state = host.State.new()
				state.start(cycle % 3, host.rules)
				host.resume_data = {"state":state}
			var staged: bool = host.has_method("prepare_covered")
			if staged: host.staged = true
			gaps.clear()
			stamp = Time.get_ticks_usec()
			var start := stamp
			process_frame.connect(tick)
			root.add_child(host)
			if staged: await host.prepare_covered()
			var built := Time.get_ticks_usec()
			if not ground: await host.prepare_map_reveal()
			await process_frame
			process_frame.disconnect(tick)
			gaps.sort()
			var data := {"cycle":cycle, "ground":ground, "frames":gaps.size(),
				"build_ms":(built-start)/1000.0, "total_ms":(stamp-start)/1000.0,
				"max":gaps[-1], "p50":gaps[ceili(.5*gaps.size())-1],
				"p95":gaps[ceili(.95*gaps.size())-1], "p99":gaps[ceili(.99*gaps.size())-1]}
			if ground:
				data.height = hash(host.terrain.valley.height_grid)
				data.mask = hash(host.daylight_controller.baked_result.image.get_data())
			print("COVER ", JSON.stringify(data))
			cover.dismiss()
			host.queue_free()
			for i in 4: await process_frame
	quit()
