extends RefCounted
## Native counters shared by the production route and existing Workbench probes.

const STEADY_FRAMES := 120
const WARM_FRAMES := 36
const MIB := 1048576.0
const DRAW := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE

var tree: SceneTree
var file: FileAccess


func _init(host: SceneTree, path: String, fixture: Dictionary) -> void:
	tree = host
	file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write benchmark measurements: " + path)
		return
	write("fixture", fixture.merged({
		"godot": Engine.get_version_info().string,
		"os": OS.get_name(),
		"processor": OS.get_processor_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"adapter_api": RenderingServer.get_video_adapter_api_version(),
		"vsync": DisplayServer.window_get_vsync_mode(),
		"engine_max_fps": Engine.max_fps,
		"window": [tree.root.size.x, tree.root.size.y],
	}))


func frames(label: String, view: Viewport, count := STEADY_FRAMES, warmup := WARM_FRAMES, effects: Node = null) -> void:
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for index in warmup: await tree.process_frame
	var intervals := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var process := PackedFloat64Array()
	var peak_draws := 0
	var peak_primitives := 0
	var peak_fx := 0
	var peak_voices := 0
	var peak_tweens := 0
	var before := memory()
	var then := Time.get_ticks_usec()
	for index in count:
		await tree.process_frame
		if not is_instance_valid(view): return
		var now := Time.get_ticks_usec()
		intervals.append((now - then) / 1000.0)
		then = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		peak_draws = maxi(peak_draws, RenderingServer.viewport_get_render_info(rid, DRAW,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		peak_primitives = maxi(peak_primitives, RenderingServer.viewport_get_render_info(rid, DRAW,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		peak_tweens = maxi(peak_tweens, tree.get_processed_tweens().size())
		peak_voices = maxi(peak_voices, voices())
		if is_instance_valid(effects): peak_fx = maxi(peak_fx, tracked_effects(effects))
	write("frames", {
		"case": label, "frames": count, "warm_frames": warmup,
		"viewport": [view.size.x, view.size.y] if view is SubViewport else [tree.root.size.x, tree.root.size.y],
		"scale": view.scaling_3d_scale,
		"median_ms": percentile(intervals, 0.5), "p95_ms": percentile(intervals, 0.95),
		"p99_ms": percentile(intervals, 0.99), "process_median_ms": percentile(process, 0.5),
		"viewport_cpu_ms": percentile(cpu, 0.5), "viewport_gpu_ms": percentile(gpu, 0.5),
		"draws_peak": peak_draws, "primitives_peak": peak_primitives, "tweens_peak": peak_tweens,
		"tracked_effects_peak": peak_fx if is_instance_valid(effects) else null,
		"sfx_voices_peak": peak_voices, "before": before, "after": memory(),
	})


func cpu_case(label: String, work: Callable, iterations := 100, rounds := 5) -> void:
	for index in 12: work.call()
	var times := PackedFloat64Array()
	for round_index in rounds:
		var then := Time.get_ticks_usec()
		for index in iterations: work.call()
		times.append(float(Time.get_ticks_usec() - then) / iterations)
	write("cpu", {"case": label, "iterations": iterations, "rounds": rounds,
		"us_per_call": percentile(times, 0.5), "samples_us_per_call": Array(times)})


func mark(label: String, duration_ms := -1.0, context := {}) -> void:
	write("checkpoint", {"case": label, "elapsed_ms": duration_ms, "memory": memory(),
		"sfx_voices": voices(), "tweens": tree.get_processed_tweens().size()}.merged(context))


func write(kind: String, data: Dictionary) -> void:
	if file == null: return
	data["kind"] = kind
	file.store_line(JSON.stringify(data))
	file.flush()


static func percentile(values: PackedFloat64Array, fraction: float) -> float:
	values.sort()
	return values[clampi(ceili(values.size() * fraction) - 1, 0, values.size() - 1)]


static func memory() -> Dictionary:
	return {
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"static_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / MIB,
		"texture_mib": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / MIB,
	}


func voices() -> int:
	var active := 0
	var sfx := tree.root.get_node_or_null("Sfx")
	if sfx != null:
		for player in sfx.players: active += int(player.playing)
	return active


static func tracked_effects(effects: Node) -> int:
	var ids := {}
	for list: Array in [effects.temporary_nodes, effects.imported_nodes]:
		for node in list:
			if is_instance_valid(node): ids[node.get_instance_id()] = true
	return ids.size()
