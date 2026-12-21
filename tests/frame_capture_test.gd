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
	check(not capture.is_processing(), "Locked capture cannot be started")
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
	DevBuild.lock()
	menu.developer_settings_changed.emit()
	check(not capture._panel.visible and not capture.is_processing() and capture._stamps.is_empty(), "Relocking stops and clears capture")
	capture.queue_free()
	menu.queue_free()
	await process_frame
	print("Frame capture: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
