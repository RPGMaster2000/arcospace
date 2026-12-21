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
	for original in chart.replaced:
		check(not original.visible, "A world is not labeled in both layers")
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
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
		root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-chart-ultrawide.png")
	camera.set_overview_angles(0.0, -89.0)
	await settle()
	check(not chart.visible, "Shallow angle falls back to existing screen-facing names")
	check(map.defense_effects.home_panel.is_visible_in_tree(), "Fallback retains Homeworld's readout")
	camera.set_overview_angles(0.0, 13.0)
	var previous_mode: int = map.settings.starfront_label_mode
	map.settings.starfront_label_mode = 2
	await settle()
	check(not chart.visible, "Minimal label mode does not draw the replacement typography")
	map.settings.starfront_label_mode = previous_mode
	host.queue_free()
	await process_frame
	print("Starfront chart labels: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
