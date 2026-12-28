extends SceneTree
## Isolated test user only. Startup clock starts in _initialize, after engine boot.
var stamp := 0
var gaps: Array[float] = []

func _initialize() -> void:
	stamp = Time.get_ticks_usec()
	run.call_deferred()

func tick() -> void:
	var now := Time.get_ticks_usec()
	gaps.append((now - stamp) / 1000.0)
	stamp = now

func report(phase: String) -> void:
	gaps.sort()
	print("RETURN ", JSON.stringify({"phase":phase, "frames":gaps.size(), "total":gaps.reduce(func(a,b): return a+b),
		"p50":gaps[ceili(.5*gaps.size())-1], "p95":gaps[ceili(.95*gaps.size())-1],
		"p99":gaps[ceili(.99*gaps.size())-1], "max":gaps[-1], "static_bytes":OS.get_static_memory_usage()}))
	gaps.clear()
	stamp = Time.get_ticks_usec()

func run() -> void:
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	process_frame.connect(tick)
	var store = load("res://scripts/persistence/expedition_save.gd").new()
	store.path = "user://profile-return-%d.json" % stamp
	load("res://scripts/tutorial/tutorial_profile.gd").skip(true)
	var rules = load("res://encounters/expedition_rules.tres")
	rules.debug_seed = 1042
	rules.log_rolls = false
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	menu.save_store = store
	root.add_child(menu)
	current_scene = menu
	await process_frame
	report("title")
	for i in 3:
		menu = current_scene
		menu.showcase.advance()
		menu.showcase.skip_cinematics = true
		menu.showcase.advance()
		await menu.showcase.selection_ready
		menu._select(2)
		await process_frame
		report("selection%d" % i)
		if i == 0: menu._start()
		else: menu._continue_expedition()
		for frame in 3600:
			await process_frame
			if current_scene != menu and not paused and not current_scene.has_node("SceneLoadingCover"): break
		if current_scene == menu or paused or current_scene.state.seed_used != 1042:
			push_error("Did not reach seeded expedition")
			quit(1)
			return
		report("launch" if i == 0 else "continue%d" % i)
		var host = current_scene
		if not host._save_and_quit():
			push_error("Save failed")
			quit(1)
			return
		for frame in 3600:
			await process_frame
			if current_scene != host and not current_scene.has_node("SceneLoadingCover"): break
		if current_scene == host or current_scene.saved_run.is_empty():
			push_error("Did not return to a resumable title")
			quit(1)
			return
		report("save_and_title%d" % i)
	store.clear_run()
	current_scene.queue_free()
	await process_frame
	quit()
