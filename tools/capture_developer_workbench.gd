extends SceneTree
# Native visual/performance probe for the standard Endeavour benchmark.
const Build = preload("res://scripts/build_profile.gd")
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
var output: String
var failed := false


func _initialize() -> void:
	run.call_deferred()


func capture(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_webp(output + "-" + name + ".webp", true, 0.88) != OK:
		push_error("Failed to capture %s" % name)
		failed = true
	else:
		print("Captured ", output + "-" + name + ".webp")


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	output = arguments[0] if not arguments.is_empty() else "user://developer-benchmark"
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Build.unlock(Build.DEVELOPER_PIN)
	root.size = Vector2i(1280, 720)
	if "--lighting" in arguments:
		await run_lighting(arguments)
		return
	var lab := Lab.new()
	root.add_child(lab)
	lab._settings.show()
	for frame in 7: await process_frame
	await capture("playground")
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready():
		push_error("Benchmark battle failed to settle")
		quit(1)
		return
	var frames: Array[float] = []
	var viewport_rid: RID = board.get_node("BattleView/Viewport").get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	lab.console.chrome.hide()
	await capture("benchmark")
	var start := Time.get_ticks_usec()
	for frame in 24:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - start) / 1000.0)
		start = now
	frames.sort()
	print("Workstation metrics %s median %.2f ms p95 %.2f ms viewport CPU %.2f ms draws %d" % [
		RenderingServer.get_current_rendering_method(), frames[12], frames[22],
		RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid),
		RenderingServer.viewport_get_render_info(viewport_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
	lab.console.chrome.show()
	await capture("console")
	lab.console.chrome.hide()
	board.battle_effects.preview_vfx = true
	board.battle_effects.preview_weapon("player", 1.1, false, false)
	await create_timer(0.30).timeout
	await capture("beam")
	lab.free()
	await process_frame
	quit(int(failed))


# Run both passes in the same process, with identical ship and camera transforms.
func run_lighting(arguments: PackedStringArray) -> void:
	var lab := Lab.new()
	root.add_child(lab)
	var stage := lab.stage
	var original = null
	var cinematic = stage.default_lighting
	stage.ship_for("player").set_process(false)
	stage.ship_for("enemy").set_process(false)
	stage.select_lighting(original)
	await lighting_frame("before-stage")
	stage.select_lighting(cinematic)
	await lighting_frame("after-stage")
	for side: String in ["player", "enemy"]:
		stage.ship_for(side).set_shield_strength(0)
	var detail := stage.ship_for("player").position
	stage.camera.position = detail + Vector3(-1.6, 2.0, 5.2)
	stage.camera.look_at(detail)
	stage.select_lighting(original)
	await lighting_frame("before-close")
	stage.select_lighting(cinematic)
	await lighting_frame("after-close")
	if "--candidates" in arguments:
		var profile = cinematic.duplicate()
		for texture: Texture2D in Lab.HDRIS.slice(1):
			profile.panorama = texture
			stage.select_lighting(profile)
			await lighting_frame(texture.resource_path.get_file().get_basename())
		profile.panorama = cinematic.panorama
		profile.key_shadows = true
		stage.select_lighting(profile)
		await lighting_frame("key-shadows")
		stage.select_lighting(cinematic)
	stage.view_from(0)
	lab._settings.current_tab = 1
	lab._settings.show()
	await lighting_frame("lighting-controls")
	stage.select_lighting(original)
	lab.open_console()
	var board = lab.console.board
	var deadline := Time.get_ticks_msec() + 90000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	if not board.card_input_ready() or board.lighting_rig == null:
		push_error("Deep-space benchmark did not initialize")
		quit(1)
		return
	lab.console.chrome.hide()
	var viewport := board.get_node("BattleView/Viewport") as SubViewport
	RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]: ship.set_process(false)
	for pass_name in ["before", "after"]:
		board.set_lighting_profile(original if pass_name == "before" else cinematic)
		await lighting_frame(pass_name + "-combat")
		await time_lighting(pass_name, viewport)
		board.battle_effects.preview_vfx = true
		var shot: Tween = board.battle_effects._play_direct_damage("player", 1.1, false, false)
		shot.pause()
		shot.custom_step(0.35)
		await capture(pass_name + "-beam")
		board.battle_effects.cancel_preview()
	board.set_lighting_profile(original)
	await process_frame
	lab.free()
	await process_frame
	quit(int(failed))


func lighting_frame(name: String) -> void:
	for frame in 8: await process_frame
	await capture(name)


func time_lighting(pass_name: String, viewport: SubViewport) -> void:
	var frames: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var rid := viewport.get_viewport_rid()
	var start := Time.get_ticks_usec()
	for frame in 32:
		await process_frame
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
	print("Lighting metrics %s %s %.2f ms median %.2f ms p95 %.2f ms CPU %.2f ms GPU %d draws %s × %.1f" % [
		RenderingServer.get_current_rendering_method(), pass_name, frames[16], frames[30],
		cpu[16], gpu[16], draws, str(viewport.size), viewport.scaling_3d_scale])
