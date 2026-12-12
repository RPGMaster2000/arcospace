extends SceneTree
## Native same-process comparisons for the live Interface profiles.
const Board := preload("res://scenes/board_3d.tscn")
const Design := preload("res://scripts/ui/battle_interface_profile.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Rustjack := preload("res://ships/enemy/rustjack.tres")

var destination := "user://stage09"
var board: Control
var viewport: SubViewport
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): destination = args[0]
	DirAccess.make_dir_recursive_absolute(destination)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	Preferences.set_battle_vfx(true)
	if "--lab" in args:
		await capture_workbench()
		quit(int(failed))
		return
	board = Board.instantiate()
	board.setup_settings = {"player_ship": 0, "enemy_data": Rustjack}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	root.add_child(board)
	viewport = board.get_node("BattleView/Viewport")
	board.enemy_timer.paused = true
	var deadline := Time.get_ticks_msec() + 15000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not board.card_input_ready():
		push_error("The benchmark battle did not settle")
		quit(1)
		return
	if "--record" in args:
		await record_drift()
	else:
		await compare(args)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	await settle(4)
	quit(int(failed))


func settle(frames := 12) -> void:
	for index in frames: await process_frame


func capture(stem: String) -> void:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_webp(destination.path_join(stem + ".webp"), true, 0.88) != OK:
		push_error("Capture failed for " + stem)
		failed = true
	await process_frame


func compare(args: PackedStringArray) -> void:
	var legacy := Design.legacy()
	var revised := Design.new()
	var compact := Design.new()
	compact.compact = true
	var ridge := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(ridge, true)
	var report := FileAccess.open(destination.path_join("benchmark.csv"), FileAccess.WRITE)
	report.store_csv_line(PackedStringArray(["renderer", "pass", "camera", "output_width", "output_height",
		"view_width", "view_height", "3d_scale", "median_ms", "p95_ms", "viewport_cpu_ms", "viewport_gpu_ms",
		"visible_draws", "texture_bytes"]))
	for shot in [0, 3]:
		for mode in [
			["original", legacy, false], ["full", revised, false], ["compact", compact, false],
			["drift", revised, true], ["original_repeat", legacy, false],
		]:
			board.audition_interface(mode[1], mode[2], true)
			board.set_preview_camera(shot)
			await settle(36)
			await measure(report, mode[0], shot)
			if mode[0] in ["original", "full", "compact"]: await capture("%s-cam%d" % [mode[0], shot + 1])
	report.close()
	if "--bench-only" in args: return
	for variant in [["original", legacy], ["full", revised]]:
		board.audition_interface(variant[1], false, false)
		board.set_preview_camera(3)
		await settle()
		await effects(variant[0])
		board.set_preview_camera(0)
		board.card_focus.choose(0)
		await settle()
		await capture(variant[0] + "-inspection")
		board.card_focus.focus.dismiss(false)
		board.allocation_popup.toggle(board.hand.allocation_mode, 2.0)
		await settle()
		await capture(variant[0] + "-allocation")
		board.allocation_popup.dismiss()
		board.player_energy += 7
		board.refresh_display()
		board.hud.production_pulse("player", {"energy": 7})
		await settle(3)
		await capture(variant[0] + "-income")
		board.player_energy -= 7
		board.refresh_display()
		if variant[0] == "full":
			board._set_discard_mode(true)
			await capture("full-discard")
			board._set_discard_mode(false)
	for dimensions in [Vector2i(1680, 720), Vector2i(686, 384)]:
		root.size = dimensions
		await settle(24)
		for variant in [["original", legacy], ["compact", compact]]:
			board.audition_interface(variant[1], false, false)
			board.set_preview_camera(2)
			await settle(12)
			await capture("%s-%dx%d" % [variant[0], dimensions.x, dimensions.y])


func measure(report: FileAccess, name: String, shot: int) -> void:
	var times: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var rid := viewport.get_viewport_rid()
	var stamp := Time.get_ticks_usec()
	for index in 72:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - stamp) * 0.001)
		stamp = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	times.sort()
	cpu.sort()
	gpu.sort()
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	report.store_csv_line(PackedStringArray([RenderingServer.get_current_rendering_method(), name, str(shot + 1),
		str(root.size.x), str(root.size.y), str(viewport.size.x), str(viewport.size.y), str(viewport.scaling_3d_scale),
		"%.3f" % times[36], "%.3f" % times[68], "%.3f" % cpu[36], "%.3f" % gpu[36], str(draws),
		str(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))]))
	report.flush()


func effects(name: String) -> void:
	var discharge: Tween = board.battle_effects._play_direct_damage("player", 0.90, false, false, 1,
		{"family": &"beam", "intercept": true, "magnitude": 14})
	if discharge == null: return
	discharge.pause()
	discharge.custom_step(0.30)
	await capture(name + "-discharge")
	board.battle_effects.cancel_preview()
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var muzzle := player.global_position
	var contact: Vector3 = enemy.shield_contact_from(muzzle, enemy.global_position)
	var flash := board.create_tween()
	enemy.flash_shield(flash, contact, contact - muzzle, 16, 0.44)
	flash.pause()
	flash.custom_step(0.10)
	await capture(name + "-shield")
	flash.kill()
	enemy.clear_shield_effects()


func record_drift() -> void:
	var profile := Design.new()
	board.audition_interface(profile, true, true)
	board.set_preview_camera(3)
	board.drift_profile.horizontal_degrees = 8.0
	board.drift_profile.cycle_seconds = 34.0
	await create_timer(3.0).timeout
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	var director = board.cinematic_director
	await director.attack(director.player, director.enemy, false, false)
	await create_timer(4.0).timeout


func capture_workbench() -> void:
	var build := preload("res://scripts/build_profile.gd")
	build.unlock(build.DEVELOPER_PIN)
	var lab := preload("res://scripts/ui/combat_presentation_lab.gd").new()
	root.add_child(lab)
	lab.open_console()
	var console = lab.console
	console.inspector.custom_minimum_size.y = 610
	for node in console.inspector.find_children("*", "TabContainer", true, false):
		for index in node.get_tab_count():
			if node.get_tab_title(index) == "Interface": node.current_tab = index
	await settle(20)
	await capture("interface-lab")
	lab.queue_free()
	await settle(4)
