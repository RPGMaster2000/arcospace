extends SceneTree
## Optional local desktop render workload probe, separate from CI assertions.
## -- full | mobile | baked | ablation (the last isolates one cost at a time).
const Assault = preload("res://scenes/prototypes/planetary_assault.tscn")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")

func _initialize() -> void:
	run.call_deferred()

func measure(host: Control, label: String) -> void:
	var viewport: SubViewport = host.camera.get_viewport()
	var rid := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for i in 12:
		await RenderingServer.frame_post_draw
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for i in 24:
		await RenderingServer.frame_post_draw
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
	gpu.sort()
	cpu.sort()
	var c: Node3D = host.daylight_controller
	var instances := 0
	var batches := 0
	for part in host.terrain.valley.get_children():
		if part is MultiMeshInstance3D and part.visible:
			var mm: MultiMesh = part.multimesh
			instances += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
			batches += mm.mesh.get_surface_count()
	var particles := 0
	for e in c.emitters:
		if e.emitting: particles += e.amount
	var mist := 0
	for part in c.get_children():
		if part is MeshInstance3D and part.visible: mist += 1
	print("VALLEY_PROFILE ", JSON.stringify({
		"picker": host.environment_index, "variant": label,
		"scale": viewport.scaling_3d_scale, "viewport": str(viewport.size),
		"gpu_median_ms": gpu[12], "gpu_p10_ms": gpu[2], "gpu_p90_ms": gpu[21], "cpu_median_ms": cpu[12],
		"visible_draws": viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"shadow_draws": viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"visible_primitives_reported": viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"shadow_primitives_reported": viewport.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
		"scatter_instances": instances, "scatter_surfaces": batches, "mist_sheets": mist, "emitting_particles": particles}))

func run() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		push_error("Use a rendered desktop Godot session for this workload probe.")
		quit(1)
		return
	root.content_scale_size = Vector2i(960, 540)
	root.size = Vector2i(960, 540)
	Prefs.set_skip_cinematics(true)
	Prefs.set_battle_vfx(true)
	Prefs.set_ui_motion(1)
	var args := OS.get_cmdline_user_args()
	var variant := args[0] if not args.is_empty() else "full"
	print("VALLEY_PROFILE renderer=", RenderingServer.get_current_rendering_method(), " device=", RenderingServer.get_video_adapter_name())
	if variant not in ["full", "mobile", "baked", "ablation"]:
		push_error("Expected full, mobile, baked or ablation.")
		quit(1)
		return
	var indices := [7, 10] if variant == "ablation" else [7, 8, 9, 10, 11, 12]
	for index in indices:
		var host = Assault.instantiate()
		host.assault_seed = 44
		host.environment_index = index
		host.daylight_override = 2
		if variant in ["mobile", "baked"]: host.valley_quality = load("res://resources/planetary_valley_mobile.tres")
		host.valley_shadow_override = Options.Shadows.BAKED if variant == "baked" else Options.Shadows.REALTIME
		root.add_child(host)
		await process_frame
		host.tactical.pitch = 40.0
		host.tactical.yaw = -12.0
		host.tactical.zoom = .85
		host.tactical.initialized = false
		await measure(host, variant)
		if variant == "ablation":
			var ground: MeshInstance3D = host.terrain.valley.get_node("SculptedLiteTerrain")
			ground.material_override.set_shader_parameter("efficient_sampling", true)
			await measure(host, "terrain_sampling")
			ground.material_override.set_shader_parameter("efficient_sampling", false)
			host.daylight_controller.sun.shadow_enabled = false
			await measure(host, "no_shadows")
			host.daylight_controller.sun.shadow_enabled = true
			var scatter := []
			for part in host.terrain.valley.get_children():
				if part is MultiMeshInstance3D:
					part.hide()
					scatter.append(part)
			await measure(host, "no_scatter")
			for part in scatter: part.show()
			Prefs.set_battle_vfx(false)
			await measure(host, "no_weather")
			Prefs.set_battle_vfx(true)
			host.camera.get_viewport().scaling_3d_scale = .9
			await measure(host, "scale_only")
		host.free()
		await process_frame
	quit()
