extends SceneTree

const Capture = preload("res://scripts/ui/frame_capture.gd")
const DevBuild = preload("res://scripts/build_profile.gd")
var checks := 0
var failures := 0


class MockSettings extends CanvasLayer:
	signal developer_settings_changed
	var extra_settings := VBoxContainer.new()
	var shade := Control.new()

	func _ready() -> void:
		add_child(shade)
		shade.add_child(extra_settings)


class SampleScene extends Node:
	var view := SubViewport.new()

	func _ready() -> void:
		view.size = Vector2i(640, 360)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)

	func profile_section() -> String:
		return "assessment"

	func profile_target() -> Dictionary:
		return {"viewport": view, "seed": 4702}


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	DevBuild.lock()
	var menu := MockSettings.new()
	root.add_child(menu)
	var capture := Capture.new()
	root.add_child(capture)
	capture.configure(menu, func(): return "travel")
	check(not capture._panel.visible and not capture.is_processing(), "Locked build does not expose or run diagnostics")
	capture._toggle_capture()
	check(not capture.is_processing() and Capture.begin_work() == -1, "Locked capture cannot be started and scope timestamps are disabled")
	DevBuild.unlock(DevBuild.DEVELOPER_PIN)
	menu.developer_settings_changed.emit()
	check(capture._panel.visible and capture._export.disabled, "Unlock exposes opted-out controls")
	capture._toggle_capture()
	check(capture.is_processing() and capture._recording, "Capture is opt-in")
	capture._notification(Node.NOTIFICATION_PAUSED)
	check(capture._previous == 0, "Pause resets timestamp so settings time is excluded")
	capture._toggle_capture()
	capture._start = 1_000_000
	capture._append(1_000_000, 16.67, "map")
	capture._append(60_999_999, 44.25, "point_of_interest")
	capture._append(61_000_000, 8.33, "travel")
	capture._refresh_panel()
	var lines := capture._csv().strip_edges().split("\n")
	check(lines.size() == 3 and lines[0] == "capture_seconds,frame_ms,section", "CSV header and rolling 60-second cut")
	check(lines[1].ends_with(",44.250,point_of_interest") and lines[2].ends_with(",8.330,travel"), "Export includes slow frame and scene context")
	check(not capture._export.disabled and capture._graph.peaks[119] == 44.25, "Graph bins retain peaks instead of smoothing stutters")
	var report: Dictionary = JSON.parse_string(capture._report())
	check(report.frame_ms.p50 == 8.33 and report.frame_ms.p95 == 44.25 and report.frame_ms.p99 == 44.25, "Nearest-rank stats respect rolling window")
	check(report.frame_ms.worst == 44.25 and report.android_pacing_requested and report.swappy_mode_requested in [0.0, 2.0],
		"Capture distinguishes the requested Android pacing mode and worst interval")
	check(report.frames_csv == capture._csv(), "JSON preserves individual intervals")
	check(report.slow_intervals.size() == 1 and report.slow_intervals[0].ms == 44.25
		and report.slow_intervals[0].has("end_frame"), "Slow intervals have frame IDs for matching scope peaks")
	var probe = root.get_node("DisplayProfile").capture
	check(not probe.is_processing(), "Process-wide recording is opt-in")
	var sample := SampleScene.new()
	root.add_child(sample)
	current_scene = sample
	probe.configure(menu)
	probe._toggle_capture()
	# Synthetic known work verifies the same counter path used by navigation,
	# save and HUD layout without relying on machine speed.
	Capture.end_work("navigation", Time.get_ticks_usec() - 1500)
	Capture.end_work("navigation", Time.get_ticks_usec() - 500)
	for i in 4: await process_frame
	var other := MockSettings.new()
	root.add_child(other)
	probe.configure(other)
	var captured: Dictionary = JSON.parse_string(probe._report())
	check(captured.samples.size() == 1 and captured.samples[0].has("profile") and captured.samples[0].has("draws")
		and captured.samples[0].render_gpu_ms == null, "Counters sampled at bounded cadence without invented GPU time")
	check(probe._recording and probe._panel.get_parent() == other.extra_settings, "Recorder follows settings across owners")
	var first: Dictionary = captured.samples[0]
	check(first.script_work.navigation.calls == 2 and first.script_work.navigation.total_usec >= 2000
		and first.script_work.navigation.max_usec >= 1500 and first.script_work.navigation.has("peak_frame"),
		"Script work windows preserve counts, time and worst scope")
	check(Capture.take_work().is_empty(), "Reading a window retires its work counters")
	check(first.section == "assessment" and first.seed == 4702 and first.updating and first.viewport == "(640, 360)",
		"Scene supplies a seeded view without retaining it in the report")
	sample.view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	probe._sample(sample, Time.get_ticks_usec(), "paused")
	check(not probe._samples[-1].updating and probe._view == null and probe._samples[-1].render_cpu_ms == null,
		"Parked targets release timing and cannot report stale costs")
	current_scene = null
	sample.free()
	for i in 2: await process_frame
	check(probe._samples[-1].section == "transition", "Can record between scenes after target disposal")
	paused = true
	var before: int = probe._stamps.size()
	for i in 3: await process_frame
	check(probe._stamps.size() == before, "Ordinary Settings pauses still exclude time")
	var cover := preload("res://scripts/presentation/opening/loading_cover.gd").mount(root, "TEST", "Building chart")
	for i in 3: await process_frame
	check(probe._stamps.size() > before and probe._sections[-1] == "loading"
		and not probe._samples[-1].updating, "Paused covered launch reports intervals without stale viewport costs")
	cover.dismiss()
	paused = false
	DevBuild.lock()
	probe.lock()
	check(not probe._recording and probe._samples.is_empty() and not probe._panel.visible and Capture.begin_work() == -1, "Relock clears shared diagnostics")
	other.queue_free()
	menu.developer_settings_changed.emit()
	check(not capture._panel.visible and not capture.is_processing() and capture._stamps.is_empty(), "Relocking stops and clears capture")
	capture.queue_free()
	menu.queue_free()
	await process_frame
	print("Frame capture: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
