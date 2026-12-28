extends SceneTree
## Offline workload probe. Run in an isolated user directory, see docs/performance.md.
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
const Fixture = preload("res://scripts/ui/semantic_audition.gd")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const ROUTES := ["hangar", "map", "battle", "valley", "journey", "orders", "formations", "shadows", "grids"]
const PRESETS := ["auto", "mobile", "power", "high"]
var output: String
var frames := 60
var cycle := 0
var rendered := false
var scale := 1.5
var preparation := 0.0
var run_seed := 0
var failed := false
var pending := false
var phase := ""
var trace := PackedStringArray()
var stamp := 0
var restore_preferences := false
var saved_preferences := PackedByteArray()

func trace_frame() -> void:
	var now := Time.get_ticks_usec()
	if stamp and not phase.is_empty():
		trace.append("%s,%.3f" % [phase, (now - stamp) / 1000.0])
	stamp = now


func _initialize() -> void:
	run.call_deferred()

func _finalize() -> void:
	if not restore_preferences: return
	var file := FileAccess.open(Prefs.PATH, FileAccess.WRITE)
	if file != null: file.store_buffer(saved_preferences)
	else: push_error("Could not restore " + Prefs.PATH)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4 or not args[0].is_absolute_path() or args[1].to_int() < 1 or args[2].to_int() < 1:
		printerr("Expected absolute output directory, sample frames, cycles, battle scale and optional scene names")
		quit(1)
		return
	for route in args.slice(4):
		if route not in ROUTES:
			fail("Unknown route " + route)
			quit(1)
			return
	output = args[0]
	frames = args[1].to_int()
	scale = args[3].to_float()
	# Use an isolated profile for repeatability. Also guard against an
	# accidental invocation with the developer's existing preferences.
	if FileAccess.file_exists(Prefs.PATH):
		var settings := FileAccess.open(Prefs.PATH, FileAccess.READ)
		if settings == null:
			fail("Cannot back up current preferences")
			quit(1)
			return
		saved_preferences = settings.get_buffer(settings.get_length())
		restore_preferences = true
	if args[3] in PRESETS:
		var quality = root.get_node("DisplayProfile").get("quality")
		if quality == null:
			fail("Profile not available on this revision")
			quit(1)
			return
		quality.select(PRESETS.find(args[3]))
		if quality.preset != PRESETS.find(args[3]):
			fail("Could not apply requested preset")
			quit(1)
			return
		scale = 0.0
	elif not args[3].is_valid_float() or scale < 0.25 or scale > 2.0:
		fail("Expected a preset or a scale between 0.25 and 2.0")
		quit(1)
		return
	rendered = DisplayServer.get_name() != "headless"
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		fail("Cannot create output directory")
		quit(1)
		return
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	Prefs.set_skip_cinematics(true)
	Prefs.set_battle_vfx(true)
	Prefs.set_ui_motion(2)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	process_frame.connect(trace_frame)
	for i in args[2].to_int():
		cycle = i
		for route in ROUTES:
			if route in ["journey", "orders", "formations", "shadows", "grids"] and route not in args: continue
			if args.size() > 4 and route not in args: continue
			var initial := get_node_count() - root.get_node("Music").get_child_count()
			trace = PackedStringArray(["phase,frame_ms"])
			phase = "launch"
			stamp = Time.get_ticks_usec()
			await call(route)
			phase = ""
			write_text(output.path_join("%02d-%s.csv" % [cycle, route]), "\n".join(trace))
			root.get_node("Music").play_track("", true)
			root.get_node("Sfx").stop_all()
			for j in 6: await process_frame
			print("RETIRED ", route, " ", cycle, " ", JSON.stringify(counters()))
			# Music lazily creates exactly one spare voice on the first crossfade.
			if root.get_node("Music").get_child_count() > 2: fail("Unexpected music voice")
			if get_node_count() - root.get_node("Music").get_child_count() != initial: fail("Retained nodes after " + route)
	quit(int(failed))

func fail(message: String) -> void:
	failed = true
	push_error(message)

func until(condition: Callable, label: String) -> bool:
	for i in 1800:
		if condition.call(): return true
		await process_frame
	fail("Did not reach " + label)
	return false

func spawn(path: String, seed_value: int) -> Node:
	run_seed = seed_value
	seed(run_seed)
	preparation = Time.get_ticks_usec()
	return load("res://scenes/" + path + ".tscn").instantiate()

func mount(host: Node) -> void:
	root.add_child(host)
	preparation = (Time.get_ticks_usec() - preparation) / 1000.0

func hangar() -> void:
	var menu = spawn("battle_setup", 31)
	mount(menu)
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu.showcase.logo.hide()
	menu.showcase.prompt.hide()
	menu.showcase.phase = menu.showcase.Phase.SHIP_SELECTION
	menu.showcase._show_hangar()
	menu._selection_ready()
	var view = menu.get_node("World/Viewport")
	await measure("drydock", view)
	menu._select(1)
	await measure("selection", view)
	# Consume the normal launch request even though we end at selection.
	if menu.expedition_prefetch is RefCounted:
		await menu.expedition_prefetch.assets_ready()
	elif menu.expedition_prefetch:
		menu.expedition_scene = ResourceLoader.load_threaded_get(menu.EXPEDITION_SCENE)
	menu.free()

func map() -> void:
	var host = spawn("expedition", 1042)
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = run_seed
	host.rules.log_rolls = false
	mount(host)
	var chart = host.star_map
	await measure("overview", chart.viewport, chart)
	var zoom: float = chart.camera.chart_fitted_overview_zoom(chart.settings) * 1.8
	chart.camera.zoom_scale = zoom
	chart.camera.zoom_target = zoom
	await measure("zoom", chart.viewport, chart)
	chart.camera.overview(chart.settings, true)
	var started := Time.get_ticks_usec()
	host._open_command_center()
	preparation = (Time.get_ticks_usec() - started) / 1000.0
	if not host.command_center.shade.visible: fail("Command Center did not open")
	await measure("command", chart.viewport)
	started = Time.get_ticks_usec()
	host.command_center.request_close()
	await until(func(): return not host.command_center.shade.visible, "Command Center close")
	preparation = (Time.get_ticks_usec() - started) / 1000.0
	await measure("command_exit", chart.viewport)
	var visited := false
	for index in host.state.encounters.size():
		var entry: Dictionary = host.state.encounter_at(index)
		if entry.get("poi") != null and not host.state.planet_occupied(index):
			started = Time.get_ticks_usec()
			host.show_poi(index)
			preparation = (Time.get_ticks_usec() - started) / 1000.0
			visited = true
			await measure("poi", chart.viewport)
			started = Time.get_ticks_usec()
			host._leave_poi()
			if host.view_kind != "system": fail("PoI did not return to chart")
			preparation = (Time.get_ticks_usec() - started) / 1000.0
			await measure("poi_exit", chart.viewport)
			break
	if not visited: fail("No accessible PoI")
	host.free()

func battle() -> void:
	var board = spawn("board_3d", 4702)
	board.setup_settings = {"player_ship": 3, "enemy_ship": 0, "modifier": 2}
	board.battle_setup = Setup.new()
	board.battle_setup.battle_seed = run_seed
	mount(board)
	board.enemy_timer.stop()
	var view = board.get_node("BattleView/Viewport")
	if scale > 0: view.scaling_3d_scale = scale
	await measure("storm", view)
	await until(func(): return not board.resolving_card and not board._presentation_locked() and board.damage_timeline.pending.is_empty(), "opening hand")
	Fixture.prepare(board, Fixture.WEAPON_CASES[3], "player", 0)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	pending = true
	fire(board)
	await measure("beam", view)
	await until(func(): return not pending, "weapon resolution")
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	board.free()

func fire(board: Node) -> void:
	if not await board._act("player", 0, false): fail("Beam command rejected")
	pending = false

func valley(orders_enabled := false) -> void:
	var host = spawn("prototypes/planetary_assault", 44)
	host.assault_seed = run_seed
	host.environment_index = 9
	host.daylight_override = 2
	host.valley_quality = load("res://resources/planetary_valley_mobile.tres")
	host.valley_shadow_override = Options.Shadows.BAKED
	mount(host)
	# The standalone preview normally randomizes only this cosmetic title.
	host.planet_name = "KAUS MEDIA II"
	host._refresh_resources()
	host.tactical.pitch = 40.0
	host.tactical.yaw = -12.0
	host.tactical.zoom = .85
	host.tactical.initialized = false
	var view = host.camera.get_viewport()
	await measure("valley", view, host)
	host._select_lane(1, true)
	await measure("lane", view)
	host.tactical.show_overview()
	await measure("return", view)
	if orders_enabled:
		for turn in 2:
			if not host.model.outcome.is_empty(): break
			var played := false
			for i in host.model.hands.player.cards.size():
				if host.model.can_use("player", i, host.selected, false):
					host._player_order(i, false)
					played = true
					break
			if not played: host._pass()
			await measure("order%d" % turn, view)
			await until(func(): return not host.busy or not host.model.outcome.is_empty(), "order resolution")
	host.free()

func orders() -> void:
	Prefs.set_skip_cinematics(false)
	await valley(true)
	Prefs.set_skip_cinematics(true)

# Two contacts on one live expedition with the handoff test’s victory fixture.
func journey() -> void:
	Prefs.set_skip_cinematics(false)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	var host = spawn("expedition", 1042)
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = run_seed
	host.rules.log_rolls = false
	mount(host)
	var chart = host.star_map
	await measure("exploration", chart.viewport)
	for encounter in 2:
		var index := 0
		if encounter:
			index = -1
			for unit in host.state.defense.units:
				if host.state.defense.available(unit) and not unit.mothership:
					index = unit.encounter
					break
			if index < 0:
				fail("Missing second contact")
				break
		var start: Vector3 = host.state.defense.unit_for(index).position + Vector3.RIGHT
		host.state.navigation.checkpoint_position([start.x, start.y, start.z])
		chart.apply_navigation_position(start)
		phase = "interception"
		chart.travel(index)
		var time := Time.get_ticks_usec()
		if not await until(func(): return is_instance_valid(host.engagement.panel), "assessment"): break
		preparation = (Time.get_ticks_usec() - time) / 1000.0
		var board = host.engagement.board
		var view = board.get_node("BattleView/Viewport")
		if scale > 0: view.scaling_3d_scale = scale
		await measure("assessment%d" % encounter, view)
		host.engagement.panel.enter.pressed.emit()
		await measure("approach%d" % encounter, view)
		if not await until(func(): return host.phase == host.Phase.BATTLE and board._ui_turn_ready, "combat"): break
		board.enemy_hull = 0
		board._check_winner()
		board.refresh_display()
		var action: Button = board.get_node("MatchResult/Panel/Continue")
		if not await until(func(): return action.is_visible_in_tree() and not action.disabled and not board._presentation_locked() and not board.battle_effects.busy, "victory"): break
		await measure("victory%d" % encounter, view)
		action.pressed.emit()
		if not await until(func(): return host.phase == host.Phase.OVERVIEW and chart.interactive, "return"): break
		await measure("restored%d" % encounter, chart.viewport)
	if not failed:
		phase = "ftl"
		if not await chart.ftl_departure(host.transition): fail("FTL interrupted")
		chart.overview()
		await host.transition.fade(0.0, 0.2)
		await process_frame
	host.queue_free()
	Prefs.set_skip_cinematics(true)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")

# Headless microbenchmarks, kept out of the timed frame samples.
func grids() -> void:
	for value in [44, 42, 1043, 57031]:
		var field = load("res://scripts/prototypes/planetary_valley_preview.gd").new()
		root.add_child(field)
		var start := Time.get_ticks_usec()
		field.build(value, value % 6)
		var elapsed := (Time.get_ticks_usec() - start) / 1000.0
		print("GRID ", value, " ", elapsed, " ", hash(field.height_grid), " ", field.tree_count, " ", field.rock_count)
		var path := output.path_join("%02d-%d.grid" % [cycle, value])
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			fail("Cannot write " + path)
		else:
			file.store_buffer(field.height_grid.to_byte_array())
			file.close()
		field.free()
		await process_frame


func formations() -> void:
	for index in [0, 9]:
		var host = spawn("prototypes/planetary_assault", 44)
		host.assault_seed = run_seed
		host.environment_index = index
		host.daylight_override = 2
		host.mobile_engagement_view = true
		host.valley_quality = load("res://resources/planetary_valley_mobile.tres")
		host.valley_shadow_override = Options.Shadows.BAKED
		mount(host)
		host._select_lane(1, true)
		for i in 180: await process_frame
		var meshes := {}
		var paints := {}
		for group in host.groups:
			for formation in [group.player] + group.defenders:
				for part in formation.find_children("*", "MeshInstance3D", true, false):
					if part.mesh: meshes[part.mesh] = true
					if part.material_override: paints[part.material_override] = true
		var start := Time.get_ticks_usec()
		for i in 1000: host._process(0.0)
		var callback := (Time.get_ticks_usec() - start) / 1000.0
		start = Time.get_ticks_usec()
		for i in 100: host._sync_world(host.model.lane_views(), false)
		var sync := (Time.get_ticks_usec() - start) / 100.0
		print("FORMATIONS ", JSON.stringify({"cycle": cycle, "environment": index, "callback_us": callback,
			"sync_us": sync, "meshes": meshes.size(), "overrides": paints.size()}))
		host.free()
		await process_frame


func shadows() -> void:
	var menu = spawn("battle_setup", 31)
	mount(menu)
	var dock = menu.showcase.hangar
	var start := Time.get_ticks_usec()
	var masks := []
	for i in dock.bays.size():
		var model = menu.showcase.models[i].get_child(0)
		var result: Dictionary = dock.HullShadow._bake(dock.bays[i], model)
		masks.append(hash(result.image.get_data()))
	print("SHADOWS ", JSON.stringify({"cycle": cycle, "bake_ms": (Time.get_ticks_usec() - start) / 1000.0, "masks": masks}))
	menu.free()


func counters() -> Dictionary:
	return {"nodes": get_node_count(), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"static_bytes": OS.get_static_memory_usage(), "vram_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"pipeline_draw": Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)}

func percentile(data: Array, fraction: float):
	if data.is_empty(): return null
	data.sort()
	return data[ceili(data.size() * fraction) - 1]

func measure(label: String, view: SubViewport, steady: Node = null) -> void:
	phase = label
	var rid := view.get_viewport_rid()
	if rendered: RenderingServer.viewport_set_measure_render_time(rid, true)
	var updating := view.render_target_update_mode != SubViewport.UPDATE_DISABLED
	var wall := []
	var gpu := []
	var cpu := []
	var warm := []
	var previous := Time.get_ticks_usec()
	for i in frames + 8:
		if rendered: await RenderingServer.frame_post_draw
		else: await process_frame
		var now := Time.get_ticks_usec()
		var elapsed := (now - previous) / 1000.0
		previous = now
		if i < 8:
			warm.append(elapsed)
			continue
		wall.append(elapsed)
		if rendered:
			var g := RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var c := RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if updating and g > 0: gpu.append(g)
			if updating and c > 0: cpu.append(c)
	var result := counters()
	var particles := 0
	for emitter in view.find_children("*", "GPUParticles3D", true, false):
		if emitter.emitting and emitter.is_visible_in_tree(): particles += emitter.amount
	result.merge({"scene": label, "cycle": cycle, "seed": run_seed, "frames": frames, "output": str(root.size),
		"requested": OS.get_cmdline_user_args()[3], "fps_cap": Engine.max_fps,
		"renderer": RenderingServer.get_current_rendering_method() if rendered else "headless",
		"adapter": RenderingServer.get_video_adapter_name(), "viewport": str(view.size), "scale": view.scaling_3d_scale, "updating": updating,
		"prepare_ms": preparation, "warm_ms": warm, "fps": frames * 1000.0 / wall.reduce(func(a,b): return a+b),
		"p50": percentile(wall,.5), "p95": percentile(wall,.95), "p99": percentile(wall,.99), "max_ms": wall.max(),
		"gpu_ms": percentile(gpu,.5), "cpu_ms": percentile(cpu,.5), "particle_capacity": particles,
		"draws": 0 if not updating else view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadows": 0 if not updating else view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"primitives": 0 if not updating else view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)})
	preparation = 0.0
	var path := output.path_join("%02d-%s" % [cycle, label])
	if rendered:
		RenderingServer.viewport_set_measure_render_time(rid, false)
		if root.get_texture().get_image().save_png(path + ".png") != OK: fail("Screenshot failed")
		stamp = Time.get_ticks_usec()
	elif steady != null:
		# Isolate the presentation callback, never advance campaign state.
		var samples := []
		for batch in 9:
			var start := Time.get_ticks_usec()
			for tick in 100: steady._process(0.0)
			samples.append((Time.get_ticks_usec() - start) / 100.0)
		result.callback_us = percentile(samples, .5)
	var json := JSON.stringify(result)
	print("PROFILE ", json)
	write_text(path + ".json", json + "\n")


func write_text(path: String, data: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		fail("Cannot write " + path)
		return
	file.store_string(data)
	file.close()
