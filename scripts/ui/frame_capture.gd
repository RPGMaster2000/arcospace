extends Node
## Opt-in developer diagnostics. Samples monotonic wall-clock frame intervals,
## not simulation deltas, and never writes a file until Export is pressed.
const DevBuild = preload("res://scripts/build_profile.gd")
const WINDOW_USEC := 60_000_000
const MAX_SAMPLES := 65_536

var _recording := false
var _previous := 0
var _start := 0
var _stamps := PackedInt64Array()
var _durations := PackedFloat64Array()
var _sections := PackedStringArray()
var _head := 0
var _context: Callable
var _panel: VBoxContainer
var _toggle: Button
var _export: Button
var _summary: Label
var _graph: Graph


class Graph extends Control:
	var peaks := PackedFloat64Array()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("101a28"))
		for guide in [16.67, 33.33]:
			var y := size.y * (1.0 - float(guide) / 66.67)
			draw_line(Vector2(0, y), Vector2(size.x, y), Color("40536b"))
		for i in peaks.size():
			if peaks[i] <= 0.0: continue
			var x := size.x * (float(i) + 0.5) / peaks.size()
			var y := size.y * (1.0 - minf(peaks[i] / 66.67, 1.0))
			var ink := Color("fb8b86") if peaks[i] > 33.33 else Color("75e5ff")
			draw_line(Vector2(x, size.y), Vector2(x, y), ink, 2.0)


func configure(menu: CanvasLayer, context: Callable) -> void:
	_context = context
	set_process(false)
	_panel = VBoxContainer.new()
	_panel.name = "FrameTimingDiagnostics"
	menu.extra_settings.add_child(_panel)
	_toggle = Button.new()
	_toggle.custom_minimum_size.y = 42
	_toggle.pressed.connect(_toggle_capture)
	_panel.add_child(_toggle)
	_summary = Label.new()
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_summary)
	_graph = Graph.new()
	_graph.custom_minimum_size.y = 84
	_graph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_graph)
	_export = Button.new()
	_export.text = "Export frame timing CSV"
	_export.custom_minimum_size.y = 42
	_export.pressed.connect(_export_csv)
	_panel.add_child(_export)
	menu.developer_settings_changed.connect(_refresh_panel)
	menu.shade.visibility_changed.connect(_refresh_panel)
	_refresh_panel()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_PAUSED,
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_previous = 0


func _process(_delta: float) -> void:
	if not DevBuild.developer_tools():
		_reset()
		return
	if get_tree().paused:
		_previous = 0
		return
	var section := str(_context.call())
	if section.is_empty():
		_previous = 0
		return
	var now := Time.get_ticks_usec()
	if _previous > 0 and now > _previous:
		_append(now, (now - _previous) / 1000.0, section)
	_previous = now


func _append(now: int, duration_ms: float, section: String) -> void:
	_stamps.append(now)
	_durations.append(duration_ms)
	_sections.append(section)
	while _stamps[_head] <= now - WINDOW_USEC or _stamps.size() - _head > MAX_SAMPLES:
		_head += 1
	if _head >= 1024:
		_stamps = _stamps.slice(_head)
		_durations = _durations.slice(_head)
		_sections = _sections.slice(_head)
		_head = 0


func _reset() -> void:
	_recording = false
	_previous = 0
	_start = 0
	_head = 0
	_stamps.clear()
	_durations.clear()
	_sections.clear()
	set_process(false)


func _toggle_capture() -> void:
	if not DevBuild.developer_tools(): return
	if _recording:
		_recording = false
		_previous = 0
		set_process(false)
	else:
		_reset()
		_recording = true
		_start = Time.get_ticks_usec()
		set_process(true)
	_refresh_panel()


func _refresh_panel() -> void:
	if not is_instance_valid(_panel): return
	_panel.visible = DevBuild.developer_tools()
	if not _panel.visible:
		_reset()
		return
	_toggle.text = "Stop frame capture" if _recording else "Start frame capture"
	var count := _stamps.size() - _head
	_export.disabled = count == 0
	_graph.visible = count > 0
	if count == 0:
		_summary.text = "60-second frame timing · Start, close Settings and play, then reopen to review."
		return
	var first := _stamps[_head]
	var last := _stamps[-1]
	var peaks := PackedFloat64Array()
	peaks.resize(120)
	var total := 0.0
	var worst := 0.0
	for i in range(_head, _stamps.size()):
		var ms := _durations[i]
		var bin := clampi(int(float(_stamps[i] - (last - WINDOW_USEC)) * peaks.size() / WINDOW_USEC), 0, peaks.size() - 1)
		peaks[bin] = maxf(peaks[bin], ms)
		total += ms
		worst = maxf(worst, ms)
	_graph.peaks = peaks
	_graph.queue_redraw()
	_summary.text = "Last 60 seconds · %.1f s span · %d frames · %.1f FPS avg · %.1f ms worst\nGraph: peaks per half-second; guides at 60/30 FPS. Settings pauses capture." % [
		(last - first) / 1_000_000.0, count, 1000.0 * count / total, worst]


func _csv() -> String:
	var lines := PackedStringArray(["capture_seconds,frame_ms,section"])
	for i in range(_head, _stamps.size()):
		lines.append("%.6f,%.3f,%s" % [(_stamps[i] - _start) / 1_000_000.0, _durations[i], _sections[i]])
	return "\n".join(lines) + "\n"


func _export_csv() -> void:
	if not DevBuild.developer_tools() or _stamps.size() == _head: return
	var timestamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := "user://frame-timing-%s-%d.csv" % [timestamp, Time.get_ticks_msec()]
	var csv := _csv()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_summary.text = "Could not write frame timing CSV."
		return
	file.store_string(csv)
	file.close()
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(csv)
		_summary.text = "CSV copied to clipboard and saved locally.\n" + ProjectSettings.globalize_path(path)
	else:
		_summary.text = "CSV saved locally.\n" + ProjectSettings.globalize_path(path)
