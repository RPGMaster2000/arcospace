extends "res://tools/capture_developer_workbench.gd"
## Native captures and same-process A/B samples for Stage 06.
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Ganymede = preload("res://ships/player/ganymede.tres")
const Dreadnought = preload("res://ships/enemy/sentinel_dreadnought.tres")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://spacecraft-propulsion"
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	Build.unlock(Build.DEVELOPER_PIN)
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Benchmark battle failed to settle")
		quit(1)
		return
	lab.console.chrome.hide()
	var director = board.cinematic_director
	var ships: Array = [director.player, director.enemy]
	for ship in ships:
		ship.set_process(false)
		ship.position = ship.rest_position
		ship.body.basis = ship._rest_body_basis
		ship.shield.basis = ship._rest_shield_basis
	var viewport: SubViewport = board.battle_camera.get_viewport()
	var rid := viewport.get_viewport_rid()
	if "--compact" in args:
		board.environment_look.apply(board.environment_look.profile, true)
		viewport.scaling_3d_scale = 1.5
		for ship in ships: ship.propulsion.compact = true
	RenderingServer.viewport_set_measure_render_time(rid, true)
	print("Native renderer ", RenderingServer.get_current_rendering_method(), " | ",
		RenderingServer.get_video_adapter_name(), " | viewport ", viewport.size, " × ", viewport.scaling_3d_scale)
	var labels := ["legacy-shell", "reactive-legacy-engine", "reactive-idle", "boost", "shield", "combined"]
	for camera in [0, 3]:
		board.set_preview_camera(camera)
		var camera_name := "classic" if camera == 0 else "shoulder"
		for pass_index in [0, 1, 2, 3, 4, 5, 2, 1, 0]:
			var label: String = camera_name + "-" + labels[pass_index]
			var timeline := prepare_pass(board, ships, pass_index)
			for frame in 5: await process_frame
			if "--captures" in args:
				await capture(label)
				if camera == 3 and pass_index in [1, 2, 3]:
					await capture_view(viewport, label + "-clean")
			await measure(label, viewport, ships)
			timeline.kill()
			for ship in ships:
				ship.clear_shield_effects()
				ship.propulsion.stop_audio()
			board.battle_effects.cancel_preview()
		await investigate_passes(camera_name, viewport, ships)
	if "--captures" in args:
		await capture_departure(board)
		await capture_timeline(lab)
	lab.free()
	await process_frame
	quit(int(failed))


func prepare_pass(board: Node, ships: Array, pass_index: int) -> Tween:
	for index in 2:
		var ship = ships[index]
		ship.persistent_shield_preview = pass_index == 0
		ship.propulsion.legacy_preview = pass_index < 2
		var boost := pass_index in [3, 5] and index == 0
		var state := Propulsion.Mode.ACCELERATE if boost else Propulsion.Mode.IDLE
		ship.set_propulsion(state, 0.94 if boost else -1.0, 1.0 if boost else 0.0, true)
	var timeline := create_tween()
	timeline.pause()
	if pass_index in [4, 5]:
		var target = ships[0]
		contact(timeline, target, -0.65, 16, 0.36)
		timeline.custom_step(0.06)
	if pass_index == 5:
		board.battle_effects.preview_vfx = true
		var shot: Tween = board.battle_effects._play_direct_damage("enemy", 1.0, false, false)
		shot.pause()
		shot.custom_step(0.24)
	return timeline


func contact(timeline: Tween, ship: Node3D, flank: float, magnitude: int, duration: float) -> void:
	var origin: Vector3 = ship.shield.to_global(Vector3(1.0, 0.48, flank) * 4.0)
	var point: Vector3 = ship.shield_contact_from(origin, ship.shield.global_position)
	ship.flash_shield(timeline, point, point - origin, magnitude, duration,
		Color.TRANSPARENT, 1.0, ship.propulsion.compact)


func measure(label: String, viewport: SubViewport, ships: Array) -> void:
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var rid := viewport.get_viewport_rid()
	await RenderingServer.frame_post_draw
	var start := Time.get_ticks_usec()
	for frame in 30:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - start) / 1000.0)
		start = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	frames.sort()
	cpu.sort()
	gpu.sort()
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var visible_effects := 0
	var effect_nodes := 0
	var allocated_effect_materials := 0
	var audio_voices := 0
	for ship in ships:
		visible_effects += int(ship.shield.visible)
		for nozzle in ship.propulsion.nozzles:
			visible_effects += int(nozzle.jet.visible)
		for patch in ship.shield_contacts.patches:
			visible_effects += int(patch.visible)
		var surfaces: int = 1 + ship.propulsion.nozzles.size() + ship.shield_contacts.patches.size()
		effect_nodes += surfaces
		allocated_effect_materials += surfaces
		audio_voices += int(ship.propulsion.audio != null and ship.propulsion.audio.playing)
	var sfx := root.get_node("Sfx")
	var one_shot_voices: int = sfx.players.filter(func(voice): return voice.playing).size()
	print(JSON.stringify({"fixture": label, "median_ms": snappedf((frames[14] + frames[15]) * 0.5, 0.01),
		"p95_ms": snappedf(frames[28], 0.01), "cpu_ms": snappedf(cpu[15], 0.01),
		"gpu_ms": snappedf(gpu[15], 0.01), "draws": draws, "visible_ship_effects": visible_effects,
		"ship_effect_nodes": effect_nodes, "ship_effect_materials": allocated_effect_materials,
		"engine_voices": audio_voices, "one_shot_voices": one_shot_voices,
		"texture_mib": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.01)}))


func investigate_passes(camera_name: String, viewport: SubViewport, ships: Array) -> void:
	var overlays := {}
	var passes := {}
	var lights := {}
	for ship in ships:
		ship.persistent_shield_preview = false
		ship.propulsion.legacy_preview = false
		ship.set_propulsion(Propulsion.Mode.IDLE, -1.0, 0.0, true)
		for mesh in ship.hull_meshes():
			if mesh.material_overlay != null: overlays[mesh] = mesh.material_overlay
			if mesh.material_override != null and mesh.material_override.next_pass != null:
				passes[mesh.material_override] = mesh.material_override.next_pass
		for light in ship.find_children("HullAccent*", "SpotLight3D", true, false):
			lights[light] = light.visible
	for label in ["reference", "rim-off", "ship-passes-off", "spotlights-off", "reference-repeat"]:
		for mesh in overlays: mesh.material_overlay = null if label == "rim-off" else overlays[mesh]
		for material in passes: material.next_pass = null if label == "ship-passes-off" else passes[material]
		for light in lights: light.visible = false if label == "spotlights-off" else lights[light]
		for frame in 5: await process_frame
		await measure(camera_name + "-diagnostic-" + label, viewport, ships)


func capture_departure(board: Node) -> void:
	board.set_preview_camera(0)
	board.cinematic_director.player.set_process(true)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	var director = board.cinematic_director
	director.departure(board.victory_transition)
	var captured := []
	while director.active:
		var beat: String = director.stage
		if beat in ["engine_charge", "engine_boost", "fade_to_white"] and not captured.has(beat):
			captured.append(beat)
			await capture_view(board.battle_camera.get_viewport(), "departure-" + beat)
		await process_frame
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")


func capture_timeline(lab: Lab) -> void:
	lab.console._close()
	await process_frame
	var stage := lab.stage
	var shots := stage.CameraShots
	var ship := stage.ship_for("player")
	ship.set_process(false)
	stage.audition_camera(shots.cinematic[2], false, false)
	for frame in 5: await process_frame
	var view := lab._stage_viewport
	for entry in [[Propulsion.Mode.IDLE, 0.14, "idle"], [Propulsion.Mode.ACCELERATE, 0.55, "spool"],
			[Propulsion.Mode.ACCELERATE, 0.94, "thrust"], [Propulsion.Mode.FTL_CHARGE, 0.76, "ftl-charge"],
			[Propulsion.Mode.FTL_DEPART, 1.0, "ftl-departure"], [Propulsion.Mode.DECELERATE, 0.28, "settle"]]:
		ship.set_propulsion(entry[0], entry[1], 0.0, true)
		await capture_view(view, "rear-" + entry[2])
	stage.audition_camera(shots.cinematic[4], true, false)
	var defender := stage.ship_for("enemy")
	var surface: MeshInstance3D = defender.shield
	var source := surface.global_position + surface.global_position.direction_to(stage.camera.global_position) * 10.0
	var point: Vector3 = defender.shield_contact_from(source, surface.global_position)
	for fixture in [["normal", 4], ["heavy", 18]]:
		var timeline := create_tween()
		timeline.pause()
		defender.flash_shield(timeline, point, point - source, fixture[1], 0.32)
		await capture_view(view, fixture[0] + "-contact")
		timeline.custom_step(0.11)
		await capture_view(view, fixture[0] + "-expansion")
		timeline.custom_step(0.13)
		await capture_view(view, fixture[0] + "-fade")
		timeline.kill()
		defender.clear_shield_effects()
	var shatter: Resource = defender.visual_settings.shield_shatter
	var seek: Callable = defender.begin_shield_shatter(shatter)
	defender.set_shield_strength(0)
	seek.call(shatter.shatter_burst_start * 0.63)
	await capture_view(view, "collapse-fracture")
	seek.call(shatter.shatter_burst_start + 0.08)
	await capture_view(view, "collapse-fragments")
	seek.call(shatter.shatter_total_duration)
	defender.set_shield_strength(12)
	var restore := create_tween()
	restore.pause()
	defender.animate_shield(restore, 0.5, true)
	restore.custom_step(0.15)
	await capture_view(view, "restoration-sweep")
	restore.custom_step(0.4)
	await capture_view(view, "restoration-settled")
	stage.profiles[0] = Ganymede
	stage.profiles[1] = Dreadnought
	stage.rebuild()
	stage.select_environment(1)
	for side in ["player", "enemy"]:
		var model := stage.ship_for(side)
		model.set_process(false)
		model.set_propulsion(Propulsion.Mode.ACCELERATE, 0.9, 0.0, true)
		stage.audition_camera(shots.cinematic[2], side == "enemy", false)
		for frame in 5: await process_frame
		await capture_view(view, "orbit-" + side)
	stage.audition_camera(shots.gameplay[1], false, false)
	for frame in 5: await process_frame
	await capture_view(view, "orbit-confrontation")
	lab._settings.show()
	for tab in ["Engines", "Shields"]:
		lab._settings.current_tab = lab._settings.get_node(tab).get_index()
		for frame in 5: await process_frame
		await capture("workbench-" + tab.to_lower())
