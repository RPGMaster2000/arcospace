extends SceneTree
## Native Starfront comparisons using seed 19 and the shipping viewport.
## -- <output-directory> [--extended]
const Host = preload("res://scenes/expedition.tscn")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Tutorials = preload("res://scripts/tutorial/tutorial_profile.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Measurements := preload("res://tools/presentation_measurements.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1536, 717), Vector2i(960, 540), Vector2i(800, 450), Vector2i(686, 384)]
var output: String
var failed := false
var profile: Measurements


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	output = arguments[0] if not arguments.is_empty() else "user://stage09d"
	DirAccess.make_dir_recursive_absolute(output)
	Preferences.set_skip_cinematics(true)
	Preferences.set_strategic_time_overview(false)
	Preferences.set_ui_motion(0)
	Tutorials.skip(true)
	root.size = SIZES[0]
	if "--profile" in arguments:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		profile = Measurements.new(self, output.path_join("profile.jsonl"), {"fixture": "starfront-controls", "seed": 19})
		if profile.file == null:
			quit(1)
			return
	var host := Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 19
	host.rules.log_rolls = false
	host.rules.warzone_campaign_enabled = true
	host.rules.warzone_lattice_enabled = true
	host.star_system_settings = host.star_system_settings.duplicate(true)
	host.star_system_settings.departure_turn_duration = 0.1
	host.star_system_settings.departure_duration = 0.1
	host.star_system_settings.camera_duration = 0.1
	host.star_system_settings.white_fade_duration = 0.05
	root.add_child(host)
	await capture_mode(host, "starfront", [SIZES[0]] if profile != null else SIZES)
	root.size = SIZES[0]
	await create_timer(0.3).timeout
	var map = host.star_map
	for index in map.markers:
		if index >= 0 and index < host.state.encounters.size() and host.state.encounters[index].kind == "poi":
			map._select_destination(index)
			await capture_mode(host, "poi", [SIZES[0]])
			map._select_destination(-1)
			break
	for index in map.markers:
		if index >= 0 and index < host.state.encounters.size() and host.state.encounters[index].kind == "battle" and map.markers[index].visible:
			map._select_destination(index)
			await capture_mode(host, "contact", [SIZES[0]])
			map._select_destination(-1)
			break
	if is_instance_valid(map.defense_effects.construction):
		map.defense_effects.construction.button.pressed.emit()
		await capture_mode(host, "defenses", [SIZES[0]])
		map.defense_effects.construction.popup.hide()
	if "--extended" in arguments: await extended_states(host)
	root.get_node("Music").play_track("", true)
	host.queue_free()
	for frame in 8: await process_frame
	print("Stage 09D captures: %d failures" % int(failed))
	quit(int(failed))


func extended_states(host: Control) -> void:
	var map = host.star_map
	host._show_system_details()
	await capture_mode(host, "homeworld-details", [SIZES[0]])
	host.screen.system_details_overlay.dismiss()
	host._inspect_marker(0)
	await capture_mode(host, "enemy-briefing", [SIZES[0]])
	host._dismiss_inspection()
	map = host.star_map
	for index in map.markers:
		if index >= 0 and index < host.state.encounters.size() and host.state.encounters[index].kind == "poi":
			host._inspect_marker(index)
			await capture_mode(host, "poi-inspection", [SIZES[0]])
			host._dismiss_inspection()
			break
	map = host.star_map
	map.travel_to_position(map.ship.position + Vector3(5, 0, 0))
	await capture_mode(host, "travel", [SIZES[0]], false)
	host.state.cancel_travel()
	map.cancel_presentation()
	host.show_system()
	host.state.defense.pressure = host.state.defense.tuning.pressure_maximum * 0.81
	host._refresh_defense_hud()
	await capture_mode(host, "pressure", [SIZES[0]])
	# Isolated snapshots exercise legal actions without requiring a full campaign.
	host.state.defense.complete = true
	host.show_system()
	await capture_mode(host, "ftl-ready", [SIZES[0]])
	host.state.defense.complete = false
	host.state.defense.contact = 0
	host.show_battle_preview(0)
	await capture_mode(host, "encounter", [SIZES[0]])
	await host._enter_battle(0)
	if not is_instance_valid(host.battle):
		push_error("Fixture did not transition into battle")
		failed = true
		return
	await create_timer(0.7).timeout
	await save_frame("battle", SIZES[0])
	if profile != null: profile.mark("starfront-battle-mounted")


func save_frame(mode: String, dimensions: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != dimensions or image.save_webp("%s/%s-%dx%d.webp" % [output, mode, dimensions.x, dimensions.y], true, 0.9) != OK:
		push_error("Native capture failed for %s at %s" % [mode, dimensions])
		failed = true


func capture_mode(host: Control, mode: String, dimensions_to_capture := SIZES, check_idle := true) -> void:
	var viewport: RID = host.star_map.viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for dimensions in dimensions_to_capture:
		root.size = dimensions
		await create_timer(0.65).timeout
		var state := Save.encode(host.state)
		await save_frame(mode, dimensions)
		if profile != null:
			await profile.frames(mode, host.star_map.viewport, Measurements.STEADY_FRAMES if check_idle else 48,
				Measurements.WARM_FRAMES if check_idle else 0)
			if check_idle and Save.encode(host.state) != state:
				push_error("Idle rendering changed authoritative state")
				failed = true
			continue
		var timings: Array[float] = []
		var cpu: Array[float] = []
		var gpu: Array[float] = []
		for frame in 8:
			var start := Time.get_ticks_usec()
			await process_frame
			timings.append((Time.get_ticks_usec() - start) / 1000.0)
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		timings.sort()
		print("%s %s median %.2f ms p95 %.2f ms" % [mode, dimensions, timings[4], timings[7]])
		cpu.sort()
		gpu.sort()
		print("Map viewport render CPU %.3f ms / GPU %.3f ms (median)" % [cpu[4], gpu[4]])
		print("Map visible draws ", RenderingServer.viewport_get_render_info(viewport,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if check_idle and Save.encode(host.state) != state:
			push_error("Idle rendering changed authoritative state")
			failed = true
