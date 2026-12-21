extends SceneTree
const Rules = preload("res://encounters/expedition_rules.tres")
var checks := 0
var failures := 0


func _initialize() -> void: call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for i in range(5): await process_frame


func run() -> void:
	root.content_scale_size = Vector2i(1608, 720)
	root.size = Vector2i(1608, 720)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = Rules.duplicate(true)
	host.rules.debug_seed = 31
	host.rules.log_rolls = false
	root.add_child(host)
	await settle()
	var map = host.star_map
	var camera = map.camera
	var chart = map.chart_labels
	if not is_instance_valid(chart):
		check(false, "Current Starfront mounts its map-plane chart")
		quit(1)
		return
	camera.set_overview_angles(0.0, 13.0)
	var hits := {}
	for index in map.markers:
		var marker = map.markers[index]
		if marker.is_visible_in_tree():
			var center: Vector2 = marker.get_global_rect().get_center()
			hits[center] = map.nearest_marker(center)
	var strategic_before: Dictionary = host.state.defense.snapshot()
	chart.update(map, 1.0)
	check(chart.visible and chart.footprints.size() >= 2, "Crowded seed presents small map-plane names")
	var occupied := 0
	for label: Label3D in chart.labels.values():
		if not label.visible: continue
		check(label.global_basis.z.is_equal_approx(Vector3.UP), "Names lie flat on the system plane")
		if label.text.begins_with("!"):
			occupied += 1
			check(label.modulate.r > label.modulate.b, "Occupied label uses a warm tint and ownership glyph")
	check(occupied > 0, "At least one occupied planet has a chart label at landscape overview")
	check(not has_legacy_planet_name(map), "Nearby planets never draw a screen-facing name")
	for i in range(chart.footprints.size()):
		var rect: Rect2 = chart.footprints[i]
		check(Rect2(Vector2.ZERO, map.size).encloses(rect), "Chart label stays inside the map")
		for j in range(i):
			check(not rect.intersects(chart.footprints[j]), "Map-plane names do not overlap one another")
		for reserved: Rect2 in map.hud_regions:
			check(not rect.intersects(Rect2(reserved.position-map.global_position,reserved.size)), "Map-plane text clears HUD")
	for at in hits:
		check(map.nearest_marker(at) == hits[at], "The input hit target is unchanged")
	check(host.state.defense.snapshot() == strategic_before, "Painting names never mutates the strategic state")
	var original_zoom: float = camera.zoom_target
	var fitted: float = camera.fitted_overview_zoom(map.settings)
	var original_mode: int = map.settings.starfront_label_mode
	map.settings.starfront_label_mode = 1
	var original_selection: int = map.selected_index
	var worlds: Array = map.markers.keys().filter(func(index): return map.visual_data.assignments.has(index))
	check(not worlds.is_empty(), "Fixture includes a selectable planet")
	if not worlds.is_empty(): map._select_destination(worlds.front())
	set_zoom(map, fitted * 0.80)
	check(chart.detail == 0 and chart.footprints.is_empty() and not chart.visible,
		"Far zoom suppresses all chart text, even the selected planet")
	check(not map.markers.values().any(func(marker): return marker.planet_name.is_visible_in_tree()),
		"Far zoom suppresses normal PoI, planet, and hostile names")
	check(map.markers.values().any(func(marker): return marker.is_visible_in_tree()),
		"Far zoom keeps usable map icons")
	check(map.defense_effects.home_panel.is_visible_in_tree(), "Far zoom keeps Homeworld integrity HUD")
	check(is_zero_approx(map.feedback.direction_caption.modulate.a),
		"Far zoom fades the YOU caption without hiding its arrow")
	map._select_destination(original_selection)
	set_zoom(map, fitted * 0.91)
	var fading := 0
	for label: Label3D in chart.labels.values():
		if not label.is_visible_in_tree(): continue
		fading += 1
		check(label.modulate.a > 0.0 and label.modulate.a < 1.0 and is_equal_approx(label.modulate.a, label.outline_modulate.a),
			"Text and outline fade together before the far cutoff")
	check(fading > 0 and not has_legacy_planet_name(map), "The fade never swaps to old planet labels")
	set_zoom(map, fitted * 1.10)
	check(chart.detail == 1 and not chart.footprints.is_empty(), "Mid zoom restores short map-plane names")
	set_zoom(map, fitted * 1.70)
	check(chart.detail == 2, "Close zoom requests context")
	check(chart.labels.values().any(func(label): return label.visible and "\n" in label.text),
		"Close zoom displays a second line when a safe chart slot fits")
	set_zoom(map, fitted * 1.54)
	check(chart.detail == 2, "Close context survives zoom jitter")
	set_zoom(map, fitted * 1.43)
	check(chart.detail == 1, "Pulling out restores compact names")
	map.settings.starfront_label_mode = 0
	set_zoom(map, fitted * 0.80)
	check(chart.detail == 0 and not chart.visible and not has_legacy_planet_name(map),
		"Full preference never overrides the far text cutoff")
	map.settings.starfront_label_mode = original_mode
	set_zoom(map, original_zoom)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
		root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-chart-ultrawide.png")
	camera.set_overview_angles(0.0, -89.0)
	await settle()
	check(not chart.visible and not has_legacy_planet_name(map),
		"Shallow angle hides unreadable chart typography without switching layers")
	check(map.defense_effects.home_panel.is_visible_in_tree(), "Fallback retains Homeworld's readout")
	camera.set_overview_angles(0.0, 13.0)
	var previous_mode: int = map.settings.starfront_label_mode
	map.settings.starfront_label_mode = 2
	await settle()
	check(not chart.visible and not has_legacy_planet_name(map),
		"Minimal mode does not revive the old planet names")
	map.settings.starfront_label_mode = previous_mode
	host.queue_free()
	await process_frame
	print("Starfront chart labels: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func has_legacy_planet_name(map) -> bool:
	for planet in map.planet_nodes.values():
		if planet.get_node("OverviewName").is_visible_in_tree(): return true
	for index in map.markers:
		if map.visual_data.assignments.has(index) and map.markers[index].planet_name.is_visible_in_tree():
			return true
	return false


func set_zoom(map, value: float) -> void:
	map.camera.zoom_scale = value
	map.camera.zoom_target = value
	map.camera.set_overview_angles(0.0, 13.0)
	map._process(0.1)
