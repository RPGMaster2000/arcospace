extends "res://tools/capture_developer_workbench.gd"
## Same-viewport comparisons for the production hangar, station geometry and
## environment binding. The companion strategic probe captures the actual maps.

const Preview := preload("res://scripts/presentation/world/world_preview.gd")
const Endeavour := preload("res://ships/player/endeavour.tres")
const Aureline := preload("res://resources/presentation/environments/aureline_orbit.tres")
const OrbitField := preload("res://scenes/battlefield_planetary_orbit.tscn")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://world-presentation"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	Build.unlock(Build.DEVELOPER_PIN)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	if "--battle-only" in args:
		await battle_and_lab()
		quit(int(failed))
		return
	var container := SubViewportContainer.new()
	root.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	var view := SubViewport.new()
	view.own_world_3d = true
	container.add_child(view)
	var preview := Preview.new()
	preview.ship_profile = Endeavour
	view.add_child(preview)
	print("Native renderer ", RenderingServer.get_current_rendering_method(), " | ", RenderingServer.get_video_adapter_name())
	for variant in ["original", "revised", "compact", "revised"]:
		for case in [0, 1, 2, 3, 5]:
			if variant == "original" and case == 5: continue
			preview.show_case(case, {"revised": variant != "original", "compact": variant == "compact", "motion": false})
			for frame in 8: await process_frame
			var title: String = "%s-%s" % [variant, Preview.Views[case].to_lower().replace(" ", "-")]
			await measure(title, view, preview.content)
			await capture_view(view, title)
	preview.show_case(5, {"revised": true, "motion": false, "sky": 3})
	await capture_view(view, "kenney-orbital-ring")
	preview.show_case(2, {"revised": true, "motion": true, "angle": 1})
	preview.play_travel(false)
	preview._playback.pause()
	preview._playback.custom_step(0.55)
	await capture_view(view, "station-approach")
	preview._playback.custom_step(0.75)
	await capture_view(view, "station-docking")
	if "--audit-sources" in args:
		await source_models(preview, view)
	container.queue_free()
	await process_frame
	await battle_and_lab()
	quit(int(failed))


func battle_and_lab() -> void:
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	lab.console.start_scenario(lab.console.configuration, {}, OrbitField)
	lab.console.chrome.hide()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 20000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Aureline production board did not settle")
		failed = true
		lab.queue_free()
		return
	var view: SubViewport = board.battle_camera.get_viewport()
	var old := Aureline.duplicate() as Resource
	old.scenery = null
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]:
		ship.set_process(false)
	for variant in ["original", "revised", "compact"]:
		board.environment_look.apply(old if variant == "original" else Aureline, variant == "compact")
		for frame in 8: await process_frame
		await capture_view(view, "aureline-" + variant)
		if variant == "revised": await capture("aureline-full-hud")
	lab.console.queue_free()
	await process_frame
	lab._settings.show()
	var world: Control = lab._settings.get_node("World")
	lab._settings.current_tab = world.get_index()
	var buttons := world.find_children("*", "Button", true, false)
	for button in buttons:
		if button.text == "Preview World":
			button.pressed.emit()
			break
	await capture("world-workbench")
	lab.queue_free()
	await process_frame


func source_models(preview: Preview, view: SubViewport) -> void:
	for basename in ["spaceship", "vanguard", "spaceship_-_cb1"]:
		var source := ProjectSettings.globalize_path("res://test-results/stage08-source/%s.glb" % basename)
		if not FileAccess.file_exists(source): continue
		preview.show_case(2, {"revised": true, "motion": false, "planet": false})
		preview.content.get_child(0).hide()
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(source, state) != OK: continue
		var ship := document.generate_scene(state) as Node3D
		var frame := Node3D.new()
		preview.content.add_child(frame)
		frame.add_child(ship)
		var bounds := AABB()
		var meshes := ship.find_children("*", "MeshInstance3D", true, false)
		for mesh: MeshInstance3D in meshes:
			var part := (ship.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
			bounds = part if not bounds.has_volume() else bounds.merge(part)
		if bounds.has_volume():
			frame.scale = Vector3.ONE * (3.4 / maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z)))
			ship.position = -bounds.get_center()
		print("Source model ", basename, " | Mesh instances ", meshes.size(), " | bounds ", bounds)
		await capture_view(view, "source-" + basename)


func measure(title: String, view: SubViewport, group: Node3D) -> void:
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for frame in 36:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	frames.sort()
	cpu.sort()
	gpu.sort()
	var geometry := group.find_children("*", "GeometryInstance3D", true, false)
	var mats: Dictionary = {}
	var batches := 0
	for part: GeometryInstance3D in geometry:
		if part.material_override != null: mats[part.material_override] = true
		if part is MultiMeshInstance3D: batches += 1
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	print("world sample ", JSON.stringify({"fixture": title, "median_ms": frames[18],
		"p95_ms": frames[34], "cpu_ms": cpu[18], "gpu_ms": gpu[18], "draws": draws,
		"geometry_nodes": geometry.size(), "batches": batches, "materials": mats.size(),
		"texture_bytes": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)}))
