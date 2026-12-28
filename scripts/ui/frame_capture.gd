extends Node
## Opt-in developer diagnostics. Samples monotonic wall-clock frame intervals,
## not simulation deltas, and never writes a file until Export is pressed.
const DevBuild = preload("res://scripts/build_profile.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const WINDOW_USEC := 60_000_000
const MAX_SAMPLES := 65_536

var _recording := false
var _previous := 0
var _start := 0
var _stamps := PackedInt64Array()
var _durations := PackedFloat64Array()
var _sections := PackedStringArray()
var _frame_ids := PackedInt64Array()
var _head := 0
var _context: Callable
var _panel: VBoxContainer
var _toggle: Button
var _export: Button
var _summary: Label
var _graph: Graph
var _json: Button
var _samples: Array[Dictionary] = []
var _next_sample := 0
var _view: SubViewport
var _timing := false
var _section := ""

# Main-thread work counters, sampled with the same half-second windows as
# viewport timing. Named scopes can nest (e.g. save inside navigation), so
# their totals are descriptive rather than additive. Disabled by default.
static var _work_enabled := false
static var _work: Dictionary = {}


static func begin_work() -> int:
	return Time.get_ticks_usec() if _work_enabled else -1


static func end_work(name: String, started: int) -> void:
	if started < 0 or not _work_enabled: return
	var elapsed := maxi(0, Time.get_ticks_usec() - started)
	var record: Dictionary = _work.get(name, {"calls": 0, "total_usec": 0, "max_usec": 0})
	record.calls += 1
	record.total_usec += elapsed
	if elapsed >= record.max_usec:
		record.max_usec = elapsed
		record.peak_frame = Engine.get_process_frames()
	_work[name] = record


static func take_work() -> Dictionary:
	var result := _work
	_work = {}
	return result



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


func _ready() -> void:
	# Only an active loading cover may record through a simulation pause.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


# A single recording survives scene changes. Build tools only for the open
# settings panel and never keep the old scene or its viewport alive.
func configure(menu: CanvasLayer, context := Callable()) -> void:
	_context = context
	if is_instance_valid(_panel):
		if _panel.get_parent() != menu.extra_settings:
			_panel.reparent(menu.extra_settings, false)
		_refresh_panel()
		return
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
	_json = Button.new()
	_json.text = "Export performance JSON"
	_json.custom_minimum_size.y = 42
	_json.pressed.connect(_export_json)
	_panel.add_child(_json)
	if context.is_valid():
		menu.developer_settings_changed.connect(_refresh_panel)
		menu.shade.visibility_changed.connect(_refresh_panel)
	_refresh_panel()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_PAUSED,
		NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_previous = 0
		if _recording: take_work()


func _process(_delta: float) -> void:
	if not DevBuild.developer_tools():
		_reset()
		return
	var cover := get_tree().get_first_node_in_group(&"scene_loading_covers") as CanvasLayer
	var loading := is_instance_valid(cover) and cover.visible
	if get_tree().paused and not loading:
		_previous = 0
		take_work()
		return
	var scene := get_tree().current_scene
	var section := str(_context.call()) if _context.is_valid() else "transition"
	if loading:
		section = "loading"
	elif is_instance_valid(scene) and scene.has_method("profile_section"):
		section = scene.profile_section()
	if section.is_empty():
		_previous = 0
		take_work()
		return
	var now := Time.get_ticks_usec()
	if _previous > 0 and now > _previous:
		_append(now, (now - _previous) / 1000.0, section)
	_previous = now
	if now >= _next_sample or section != _section:
		_next_sample = now + 500_000
		_section = section
		_sample(null if loading else scene, now, section)


func _release_view() -> void:
	if _timing and is_instance_valid(_view):
		RenderingServer.viewport_set_measure_render_time(_view.get_viewport_rid(), false)
	_timing = false
	_view = null


func _exit_tree() -> void:
	if _recording:
		_work_enabled = false
		take_work()
	_release_view()


func _sample(scene: Node, now: int, section: String) -> void:
	var target: Dictionary = {}
	if is_instance_valid(scene) and scene.has_method("profile_target"):
		target = scene.profile_target()
	var quality = get_node("/root/DisplayProfile").quality
	var view: SubViewport = target.get("viewport")
	var current := is_instance_valid(view) and view.render_target_update_mode != SubViewport.UPDATE_DISABLED
	var record := {
		"frame": Engine.get_process_frames(), "seconds": (now - _start) / 1e6, "section": section, "seed": target.get("seed"),
		"scene": scene.scene_file_path if is_instance_valid(scene) else "",
		"output": str(get_window().size), "canvas": str(get_window().get_visible_rect().size),
		"vfx": Prefs.battle_vfx(), "motion": Prefs.ui_motion(), "stellar_shafts": Prefs.stellar_shafts(),
		"glow": Prefs.highlight_glow(), "shields": Prefs.shield_fields(),
		"profile": quality.TITLES[quality.preset], "fps_cap": Engine.max_fps, "adaptive": quality.adaptive,
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"pipeline_draw": Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW),
		"static_bytes": OS.get_static_memory_usage(), "vram_bytes": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),
		"nodes": get_tree().get_node_count(), "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"render_cpu_ms": null, "render_gpu_ms": null, "updating": current,
		"script_work": take_work()
	}
	for key in ["map_zoom_ratio", "map_pinching", "map_traveling"]:
		if target.has(key): record[key] = target[key]
	if current:
		record.viewport = str(view.size)
		record.scale_3d = view.scaling_3d_scale
		record.shadows = view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	if not current or view != _view:
		_release_view()
		if current and DisplayServer.get_name() != "headless":
			_view = view
			_timing = true
			RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	elif _timing:
		var rid := view.get_viewport_rid()
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if cpu > 0.0: record.render_cpu_ms = cpu
		if gpu > 0.0: record.render_gpu_ms = gpu
	_samples.append(record)
	while _samples[0].seconds <= record.seconds - 60.0 or _samples.size() > 512:
		_samples.pop_front()


func _append(now: int, duration_ms: float, section: String) -> void:
	_stamps.append(now)
	_frame_ids.append(Engine.get_process_frames())
	_durations.append(duration_ms)
	_sections.append(section)
	while _stamps[_head] <= now - WINDOW_USEC or _stamps.size() - _head > MAX_SAMPLES:
		_head += 1
	if _head >= 1024:
		_stamps = _stamps.slice(_head)
		_frame_ids = _frame_ids.slice(_head)
		_durations = _durations.slice(_head)
		_sections = _sections.slice(_head)
		_head = 0


func lock() -> void:
	_reset()
	_refresh_panel()


func _reset() -> void:
	_work_enabled = false
	take_work()
	_release_view()
	_samples.clear()
	_next_sample = 0
	_section = ""
	_recording = false
	_previous = 0
	_start = 0
	_head = 0
	_stamps.clear()
	_frame_ids.clear()
	_durations.clear()
	_sections.clear()
	set_process(false)


func _toggle_capture() -> void:
	if not DevBuild.developer_tools(): return
	if _recording:
		_work_enabled = false
		take_work()
		_release_view()
		_recording = false
		_previous = 0
		set_process(false)
	else:
		_reset()
		_recording = true
		_work_enabled = true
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
	_json.disabled = count == 0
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
	var stats := _percentiles()
	_summary.text = "%.1f s · %d frames · %.1f FPS · %.1f ms worst\np50 / p95 / p99 · %.1f / %.1f / %.1f ms\nHalf-second peaks with 60 and 30 FPS guides. Settings pauses capture." % [
		(last - first) / 1_000_000.0, count, 1000.0 * count / total, worst, stats.p50, stats.p95, stats.p99]


func _percentiles() -> Dictionary:
	var sorted := _durations.slice(_head)
	sorted.sort()
	return {"p50": sorted[ceili(sorted.size() * .50) - 1], "p95": sorted[ceili(sorted.size() * .95) - 1],
		"p99": sorted[ceili(sorted.size() * .99) - 1], "worst": sorted[-1]}


func _report() -> String:
	# The interval ends at the recorder's process callback. Work later in
	# that engine frame can therefore be reflected in the next interval.
	var slow := []
	for i in range(_head, _stamps.size()):
		if _durations[i] > 1000.0 / 30.0:
			slow.append({"end_frame": _frame_ids[i], "seconds": (_stamps[i] - _start) / 1e6,
				"ms": _durations[i], "section": _sections[i]})
	return JSON.stringify({"build": DevBuild.identification(),
		"slow_intervals": slow,
		"engine": Engine.get_version_info().string,
		"android_pacing_requested": ProjectSettings.get_setting_with_override("display/window/frame_pacing/android/enable_frame_pacing"),
		"swappy_mode_requested": ProjectSettings.get_setting_with_override("display/window/frame_pacing/android/swappy_mode"),
		"refresh_hz": DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else null,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "frame_ms": _percentiles(), "samples": _samples,
		"frames_csv": _csv()})


func _csv() -> String:
	var lines := PackedStringArray(["capture_seconds,frame_ms,section"])
	for i in range(_head, _stamps.size()):
		lines.append("%.6f,%.3f,%s" % [(_stamps[i] - _start) / 1_000_000.0, _durations[i], _sections[i]])
	return "\n".join(lines) + "\n"


func _export_csv() -> void:
	if not DevBuild.developer_tools() or _stamps.size() == _head: return
	_save("csv", _csv())


func _export_json() -> void:
	if not DevBuild.developer_tools() or _stamps.size() == _head: return
	_save("json", _report())


func _save(extension: String, data: String) -> void:
	var timestamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := "user://frame-timing-%s-%d.%s" % [timestamp, Time.get_ticks_msec(), extension]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_summary.text = "Could not write frame timing file."
		return
	file.store_string(data)
	file.close()
	var message := extension.to_upper() + " saved locally."
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(data)
		message = extension.to_upper() + " copied and saved locally."
	_summary.text = message + "\n" + ProjectSettings.globalize_path(path)
