extends SceneTree
## Native matched encounters, HUD states and projected hull occupancy.
const Board := preload("res://scenes/board_3d.tscn")
const Design := preload("res://scripts/ui/battle_interface_profile.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Spatial := preload("res://scripts/ui/holographic/spatial_anchor.gd")
const CameraFraming := preload("res://scripts/presentation/cameras/camera_framing.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1536, 688),
	Vector2i(1560, 720), Vector2i(1680, 720), Vector2i(2560, 1080), Vector2i(686, 384)]
var board: Control
var output: String
var samples: FileAccess
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://interface-convergence"
	var thunderbolt := "thunderbolt" in args
	var planet := "--planet" in args
	var revised := "revised" in args
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Preferences.set_battle_vfx(true)
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	DirAccess.make_dir_recursive_absolute(output)
	root.size = SIZES[0]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--lab" in args:
		await capture_workbench()
		quit(int(failed))
		return
	board = Board.instantiate()
	board.setup_settings = {"player_ship": 0 if planet else (1 if thunderbolt else 4),
		"enemy_data": preload("res://ships/enemy/rustjack.tres") if (thunderbolt or planet) else preload("res://ships/enemy/marauder.tres")}
	board.normal_battlefield = (preload("res://scenes/battlefield_planetary_orbit.tscn") if planet
		else preload("res://scenes/battlefield_3d.tscn"))
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	var profile := Design.stage09b() if "--stage09b" in args else Design.new()
	profile.exo_card_titles = "--exo-titles" in args
	profile.compact_callouts = "--strip" in args
	if "aerospace" in profile: profile.set("aerospace", revised)
	board.interface_design = profile
	root.add_child(board)
	board.enemy_timer.paused = true
	var deadline := Time.get_ticks_msec() + 20000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("The matched encounter failed to settle")
		quit(1)
		return
	print(board.player_ship_data.ship_name, " vs ", board.enemy_ship_data.ship_name)
	if planet and "--bright" in args: restore_bright_planet()
	var view := board.get_node("BattleView/Viewport") as SubViewport
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	if "--benchmark" in args:
		await benchmark(view)
	elif "--polish-benchmark" in args:
		await polish_benchmark(view)
	elif "--polish-motion" in args:
		await polish_motion(profile)
	elif "--states" in args:
		await capture_states(revised)
		if profile.tactical_polish: await shield_states()
	elif "--record" in args:
		board.audition_interface(profile, true, true)
		board.set_preview_camera(4 if revised else 3)
		board.drift_profile.horizontal_degrees = 7.0
		board.drift_profile.cycle_seconds = 34.0
		await create_timer(6.0).timeout
		OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
		await board.cinematic_director.attack(board.cinematic_director.player, board.cinematic_director.enemy, false, false)
		await create_timer(4.0).timeout
	else:
		samples = FileAccess.open(output.path_join("measurements.csv"), FileAccess.WRITE)
		write_header()
		for dimensions in SIZES:
			if "--quick" in args and dimensions not in [SIZES[0], SIZES[2]]: continue
			root.size = dimensions
			await settle(8)
			for shot in ([0, 3, 4] if revised else [0, 3]):
				if not board.set_preview_camera(shot):
					push_error("Camera unavailable " + str(shot))
					failed = true
					continue
				await settle(14)
				var stem := "%dx%d-cam%d" % [dimensions.x, dimensions.y, shot + 1]
				await capture(stem)
				await measure(view, shot)
		if "--quick" not in args:
			await capture_states(revised)
			if profile.tactical_polish: await shield_states()
		samples.close()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	await settle(5)
	quit(int(failed))


func settle(frames: int) -> void:
	for index in frames: await process_frame


func capture(stem: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_webp(output.path_join(stem + ".webp"), true, 0.88) != OK:
		failed = true
		push_error("Could not save " + stem)
	await process_frame


func write_header() -> void:
	samples.store_line("renderer,width,height,shot,player_width,enemy_width,median_ms,p95_ms,gpu_ms,draws,treatment,cpu_ms,scale_3d,peak_draws,texture_mib")


func benchmark(view: SubViewport) -> void:
	samples = FileAccess.open(output.path_join("benchmark.csv"), FileAccess.WRITE)
	write_header()
	for dimensions in [SIZES[0], SIZES[5]]:
		root.size = dimensions
		await settle(12)
		for shot in [0, 3]:
			for treatment in ["09", "09B", "09B", "09", "09B drift"]:
				var profile := Design.new()
				profile.aerospace = treatment != "09"
				board.audition_interface(profile, treatment == "09B drift", treatment == "09B drift")
				board.set_preview_camera(shot)
				await settle(12)
				await measure(view, shot, treatment, 60)
	samples.close()


func polish_benchmark(view: SubViewport) -> void:
	samples = FileAccess.open(output.path_join("benchmark.csv"), FileAccess.WRITE)
	write_header()
	for dimensions in [SIZES[0], SIZES[5]]:
		root.size = dimensions
		await settle(12)
		for treatment in ["09B", "09C", "09C", "09B", "09C sweep"]:
			var profile := Design.stage09b() if treatment == "09B" else Design.new()
			board.audition_interface(profile, false, true)
			board.set_preview_camera(4)
			var emitter: Node3D = board.cinematic_director.player.shield_identity
			if is_instance_valid(emitter):
				emitter.cancel_transient()
				emitter._age = 0.0
				if treatment == "09C sweep": emitter._remaining = emitter.SWEEP_SECONDS
			await settle(8)
			await measure(view, 4, treatment, 48)
	samples.close()


func restore_bright_planet() -> void:
	var planet: MeshInstance3D = board.environment_look.planet()
	if not is_instance_valid(planet): return
	var material := planet.material_override.duplicate() as ShaderMaterial
	material.set_shader_parameter("sun_direction", Vector3(-0.49, 0.67, 0.55))
	material.set_shader_parameter("terminator", Vector2(-0.23, 0.78))
	material.set_shader_parameter("night_fill", Color(0.12, 0.19, 0.35))
	material.set_shader_parameter("night_rim", 0.17)
	planet.material_override = material


func measure(view: SubViewport, shot: int, treatment := "", frames := 36) -> void:
	var rid := view.get_viewport_rid()
	var frame_ms: Array[float] = []
	var gpu_ms: Array[float] = []
	var cpu_ms: Array[float] = []
	var peak_draws := 0
	var start := Time.get_ticks_usec()
	for index in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - start) * 0.001)
		start = now
		gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		peak_draws = maxi(peak_draws, RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	frame_ms.sort()
	gpu_ms.sort()
	cpu_ms.sort()
	var middle := floori(frames * 0.5)
	var p95 := ceili(frames * 0.95) - 1
	var lens: Camera3D = board.battle_camera
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(view.size))
	var occupancy: Array[float] = []
	for ship: Node3D in [board.cinematic_director.player, board.cinematic_director.enemy]:
		var hull := Spatial.projected_bounds(lens, ship, ship.measure_hull(), viewport_rect)
		occupancy.append(hull.size.x / viewport_rect.size.x)
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var texture_mib := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	samples.store_line("%s,%d,%d,%d,%.4f,%.4f,%.3f,%.3f,%.3f,%d,%s,%.3f,%.2f,%d,%.2f" % [
		RenderingServer.get_current_rendering_method(), root.size.x, root.size.y, shot + 1,
		occupancy[0], occupancy[1], frame_ms[middle], frame_ms[p95], gpu_ms[middle], draws,
		treatment, cpu_ms[middle], view.scaling_3d_scale, peak_draws, texture_mib])
	samples.flush()


func capture_states(revised: bool) -> void:
	root.size = SIZES[2]
	await settle(12)
	board.set_preview_camera(4 if revised else 3)
	board.ftl.charge = maxi(1, roundi(float(board.ftl.charge_target) * 0.40))
	board.refresh_display()
	await settle(30)
	await capture("emp")
	board.ftl.charge = board.ftl.charge_target
	board.refresh_display()
	await settle(35)
	await capture("emp-ready")
	board.ftl.charge = maxi(1, roundi(float(board.ftl.charge_target) * 0.40))
	board.refresh_display()
	board.card_focus.choose(0)
	await settle(15)
	await capture("card")
	board.card_focus.focus.dismiss(false)
	board._set_discard_mode(true)
	await capture("discard")
	board._set_discard_mode(false)
	board.allocation_popup.toggle(board.hand.allocation_mode, 2.0)
	await settle(20)
	await capture("allocation")
	board.allocation_popup.dismiss()
	var shot: Tween = board.battle_effects._play_direct_damage("player", 0.90, false, false, 1,
		{"family": &"beam", "intercept": true, "magnitude": 14})
	if shot == null: return
	shot.pause()
	shot.custom_step(0.30)
	await capture("combat")
	board.battle_effects.cancel_preview()
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var muzzle := player.global_position
	var contact: Vector3 = enemy.shield_contact_from(muzzle, enemy.global_position)
	var flash := board.create_tween()
	enemy.flash_shield(flash, contact, contact - muzzle, 16, 0.44)
	flash.pause()
	flash.custom_step(0.10)
	await capture("shield")
	flash.kill()
	enemy.clear_shield_effects()


func capture_workbench() -> void:
	root.size = Vector2i(1560, 900)
	var build := preload("res://scripts/build_profile.gd")
	build.unlock(build.DEVELOPER_PIN)
	var lab := preload("res://scripts/ui/combat_presentation_lab.gd").new()
	root.add_child(lab)
	lab.open_console()
	var console = lab.console
	console.inspector.custom_minimum_size.y = 768
	for node in console.inspector.find_children("*", "TabContainer", true, false):
		for index in node.get_tab_count():
			if node.get_tab_title(index) == "Interface": node.current_tab = index
	await settle(20)
	await capture("interface-lab")
	lab.queue_free()
	await settle(5)


func shield_states() -> void:
	var player: Node3D = board.cinematic_director.player
	var emitter: Node3D = player.shield_identity
	if not is_instance_valid(emitter): return
	await capture("boons-unavailable")
	board.hud.update_boons({"resource_overdrive": "energy"}, true, false)
	await capture("boons-available")
	board.hud.update_boons({}, false, false)
	emitter._remaining = 0.52
	await capture("shield-sweep")
	var shield_points: int = board.player_shields
	board.player_shields = 0
	board.refresh_display()
	await settle(5)
	await capture("shield-depleted")
	board.player_shields = shield_points
	board.refresh_display()
	player.animate_shield(board.create_tween(), 0.62, true)
	await settle(8)
	await capture("shield-restored")
	var long_card := preload("res://cards/53_capacitor_overload.tres")
	board.hand.cards[0] = long_card
	board.refresh_display()
	await settle(8)
	await capture("long-card")


func polish_motion(profile: Resource) -> void:
	board.audition_interface(profile, true, true)
	board.set_preview_camera(4)
	var ship: Node3D = board.cinematic_director.player
	var setup_time := create_timer(2.0)
	await setup_time.timeout
	board.card_focus.choose(0)
	await create_timer(2.0).timeout
	board.card_focus.focus.dismiss(false)
	var emitter: Node3D = ship.shield_identity
	emitter._age = 7.8
	await create_timer(1.7).timeout
	var director: Node = board.cinematic_director
	director._begin("shield_identity_detail", false)
	var bounds: AABB = ship.measure_hull()
	var pose := CameraFraming.radius_pose(ship.to_global(bounds.get_center()),
		ship.global_basis.orthonormalized(), bounds.size.length() * 0.5,
		Vector3(-0.57, 0.82, 1.0), 33.0, 0.89)
	director._set_camera(pose, 33.0)
	await create_timer(1.2).timeout
	var points: int = board.player_shields
	board.player_shields = 0
	board.refresh_display()
	await create_timer(2.4).timeout
	board.player_shields = points
	board.refresh_display()
	ship.animate_shield(board.create_tween(), 0.7, true)
	await create_timer(2.0).timeout
	director.cancel()
	await create_timer(2.0).timeout
