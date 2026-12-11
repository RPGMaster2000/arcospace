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
