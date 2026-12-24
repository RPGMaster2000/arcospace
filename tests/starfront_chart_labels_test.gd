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
	var base_bearing: Vector3 = map.settings.overview_position - map.settings.overview_target
	var raised: Vector3 = camera.design_overview_offset(map.settings)
	var base_pitch := rad_to_deg(asin(base_bearing.normalized().y))
	var raised_pitch := rad_to_deg(asin(raised.normalized().y))
	check(is_equal_approx(raised_pitch - base_pitch, 5.0) and is_equal_approx(raised.length(),base_bearing.length()),
		"Modern chart default pitch is raised five degrees without changing orbit distance")
	var sky_basis: Basis = map.background.sky.material_override.get_shader_parameter("sky_world_to_art")
	check((sky_basis * raised).is_equal_approx(base_bearing), "Sky sampling compensates for the raised default pitch")
	map._fit_stellar_depth()
	check(camera.far >= map._chart_geometry_far_depth(), "The default chart far plane contains the complete navigable geometry")
	var strategic_before: Dictionary = host.state.defense.snapshot()
	chart.update(map, 1.0)
	check(chart.visible and chart.footprints.size() >= 2, "Crowded seed presents small map-plane names")
	var pois: Array = map.markers.keys().filter(func(index): return map.markers[index].has_meta("chart_poi_title"))
	check(not pois.is_empty(), "Static points of interest opt in to map-plane lettering")
	check(pois.all(func(index): return not map.markers[index].planet_name.is_visible_in_tree()),
		"Charted points of interest never use a duplicate floating name")
	check(not chart.labels.keys().any(func(key): return key <= -9000 and chart.labels[key].is_visible_in_tree()),
		"System overview keeps ordinary points of interest as symbols")
	check(chart.poi_name_opacity("trading_outpost", false, false, 1.0, 0.0) == 1.0
		and chart.poi_name_opacity("derelict_starship", false, false, 1.0, 0.0) == 0.0
		and chart.poi_name_opacity("derelict_starship", false, false, 1.0, 1.0) == 1.0
		and chart.poi_name_opacity("derelict_starship", false, true, 0.0, 0.0) == 1.0,
		"Regional services, local minor sites and selected objects follow distinct priorities")
	var center_alpha: float = chart.screen_name_opacity(map.size * 0.5, map.size)
	var edge_alpha: float = chart.screen_name_opacity(map.size * Vector2(0.10, 0.5), map.size)
	var quarter_alpha: float = chart.screen_name_opacity(map.size * Vector2(0.25, 0.5), map.size)
	var transition_alpha: float = chart.screen_name_opacity(map.size * Vector2(0.31, 0.5), map.size)
	check(is_equal_approx(center_alpha, 1.0) and is_equal_approx(edge_alpha, quarter_alpha)
		and is_equal_approx(edge_alpha, center_alpha) and is_equal_approx(transition_alpha, center_alpha),
		"Clear labels retain the same opacity across the screen while panning")
	check(chart.planet_edge_opacity(map.size * 0.5,map.size) == 1.0 and chart.planet_edge_opacity(Vector2(0,map.size.y*0.5),map.size) > 0.65 and chart.planet_edge_opacity(Vector2(0,map.size.y*0.5),map.size) < 1.0, "Primary titles softly fade at the viewport edge without vanishing")
	check(chart.label_world_pixel_size(1) > 0.025 and chart.label_world_pixel_size(1) <= 0.028, "Celestial titles are deliberately larger in world space, not dynamically resized")
	var saved_reservations: Array[Rect2] = chart._reserved.duplicate()
	var saved_usable: Rect2 = chart._usable
	var home_ring := Rect2(100, 100, 80, 80)
	var nearby_name := Rect2(183, 120, 80, 20)
	chart._reserved.assign([home_ring])
	chart._usable = Rect2(0, 0, 400, 400)
	check(is_equal_approx(chart._clearance_opacity(nearby_name, Rect2(), home_ring), 1.0),
		"Proximity to a label's own ring never dims otherwise clear text")
	check(is_zero_approx(chart._clearance_opacity(Rect2(175, 120, 80, 20), Rect2(), home_ring)),
		"Own body still rejects overlapping labels")
	chart._reserved.append(Rect2(266, 120, 30, 20))
	check(is_equal_approx(chart._clearance_opacity(nearby_name, Rect2(), home_ring), 1.0),
		"A clear name three pixels from an unrelated body is no longer faint")
	chart._reserved[1] = Rect2(263.5, 120, 30, 20)
	check(chart._clearance_opacity(nearby_name, Rect2(), home_ring) < 0.5,
		"Actual near-collision still fades crowded text")
	check(is_zero_approx(chart._clearance_opacity(Rect2(264, 120, 80, 20), Rect2(), home_ring)),
		"Actual intersection remains excluded")
	chart._reserved.assign(saved_reservations)
	chart._usable = saved_usable
	for key in chart.labels:
		if key > -9000 or not chart.labels[key].is_visible_in_tree(): continue
		var label: Label3D = chart.labels[key]
		check(is_equal_approx(label.pixel_size, chart.label_world_pixel_size(key))
			and chart.label_world_pixel_size(key) < chart.label_world_pixel_size(1),
			"PoI uses its exact smaller fixed world size")
	check(chart.poi_ink("spatial_anomaly") == chart.ANOMALY and chart.poi_ink("trading_outpost") == chart.FRIENDLY
		and chart.poi_ink("derelict_starship") == chart.NEUTRAL, "PoI typography has semantic colors")
	check(chart.STATUS_SCALE < chart.TYPE_SCALE and chart.STATUS_OUTLINE < chart.NAME_OUTLINE,
		"Secondary text is subordinate in size and outline")
	var occupied := 0
	for key in chart.labels:
		var label: Label3D = chart.labels[key]
		if not label.visible: continue
		check(label.global_basis.z.is_equal_approx(Vector3.UP), "Names lie flat on the system plane")
		check(label.font == chart.label_face(key) and label.outline_size == chart.NAME_OUTLINE and label.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "Chart name retains its role-specific bundled font, subtle outline and flat orientation")
		var data: Array = map.visual_data.planets.filter(func(planet): return planet.index == key)
		if data.is_empty(): continue
		var post: Dictionary = map.defense_view.get("invasion", {}).get("planets", {}).get(str(data[0].encounter), {})
		if not post.is_empty() and not post.get("liberated", false):
			occupied += 1
			check(Color(label.modulate, 1.0).is_equal_approx(chart.INK) and label.text == str(post.name).to_upper(),
				"Occupation preserves the silver celestial name without a redundant prefix")
			var status: Label3D = chart.status_labels.get(key)
			if is_instance_valid(status) and status.visible:
				check(Color(status.modulate, 1.0).is_equal_approx(chart.ENEMY) and status.text == "OCCUPIED",
					"Visible occupation status is crimson")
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
	var fitted: float = camera.chart_fitted_overview_zoom(map.settings)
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
	check(map.sector_summary.shows_integrity() != map.defense_effects.home_panel.is_visible_in_tree(),
		"Far zoom shows exactly one integrity readout, using outer telemetry when it fits")
	check(is_zero_approx(map.feedback.direction_caption.modulate.a),
		"Far zoom fades the YOU caption without hiding its arrow")
	map._select_destination(original_selection)
	await verify_sector_summary(host, map, fitted)
	set_zoom(map, fitted * 0.91)
	var fading := 0
	for label: Label3D in chart.labels.values():
		if not label.is_visible_in_tree(): continue
		fading += 1
		check(label.modulate.a > 0.0 and label.modulate.a < 1.0 and is_equal_approx(label.modulate.a, label.outline_modulate.a),
			"Text and outline fade together before the far cutoff")
	check(fading > 0 and not has_legacy_planet_name(map), "The fade never swaps to old planet labels")
	check(not map.sector_summary.visible, "Summary disappears before individual labels return")
	set_zoom(map, fitted * 1.10)
	check(chart.detail == 1 and not chart.footprints.is_empty(), "Overview restores short map-plane names")
	set_zoom(map, fitted * 1.32)
	check(chart.detail == 2, "Regional view reveals relevant services and classification")
	check(chart.labels.keys().any(func(key): return key <= -9000 and chart.labels[key].is_visible_in_tree()),
		"Regional points of interest use the same diegetic renderer")
	for key in chart.labels:
		var label: Label3D = chart.labels[key]
		if key > -9000 or not label.is_visible_in_tree(): continue
		var tag := label.get_node_or_null("PoiTag") as MeshInstance3D
		check(label.font == chart.PoiFace and label.font != chart.NameFace and is_instance_valid(tag),
			"Visible PoI uses condensed Rajdhani and its own restrained frame")
		if is_instance_valid(tag):
			check(tag.global_basis.z.is_equal_approx(Vector3.UP) and tag.mesh is QuadMesh
				and is_equal_approx(tag.material_override.get_shader_parameter("tint").a, label.modulate.a),
				"Frame lies on the same map plane and shares the label fade")
			var frame_width: float = chart.PoiFace.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, chart.FONT_SIZE).x \
				+ 2.0 * chart.TAG_PAD_X
			check(is_equal_approx(tag.mesh.size.x, frame_width * label.pixel_size),
				"Frame fits the exact role-specific text width, within the reserved outline")

	set_zoom(map, fitted * 1.17)
	check(chart.detail == 2, "Regional detail survives threshold jitter")
	set_zoom(map, fitted * 1.70)
	check(chart.detail == 3, "Close zoom requests context")
	check(has_status(chart),
		"Close zoom displays a second line when a safe chart slot fits")
	for key in chart.status_labels:
		var label: Label3D = chart.status_labels[key]
		if label.is_visible_in_tree():
			check(is_equal_approx(label.pixel_size, chart.label_world_pixel_size(key, true)),
				"Close detail keeps its exact fixed world size too")
			var name: Label3D = chart.labels[key]
			var right: Vector3 = camera.global_basis.x
			right.y = 0.0
			right = right.normalized()
			var name_box: Rect2 = chart._projected_box(name.text, camera, right,
				camera.unproject_position(name.global_position), name.pixel_size, false, key)
			var desc_box: Rect2 = chart._projected_box(label.text, camera, right,
				camera.unproject_position(label.global_position), label.pixel_size, true)
			var gap: float = desc_box.position.y - name_box.end.y
			check(gap >= 0.0 and gap <= 1.5, "Visible subtitle fits closely below the outlined name (gap %.2fpx)" % gap)
	check(chart.PoiText.subtitle("trading_outpost",false) == "TRADE SERVICES" and chart.PoiText.planet_subtitle("gas_giant") == "GAS GIANT", "Close details reveal concise useful tags")
	set_zoom(map, fitted * 1.54)
	check(chart.detail == 3, "Close context survives zoom jitter")
	set_zoom(map, fitted * 1.43)
	check(chart.detail == 2, "Pulling out restores regional names")
	verify_zoom_sweep(map, chart, fitted)
	await verify_planet_sites(map, chart, fitted)
	await verify_primary_persistence(map,chart,fitted)
	# Exercise the planned station-only Homeworld layout without changing game state.
	var purchase: Node = map.defense_effects.home_panel.find_child("DefensiveConstruction", true, false)
	if is_instance_valid(purchase): purchase.hide()
	var home: Vector3 = map.planet_nodes[0].position
	var prev_pan: Vector2 = camera.pan_offset
	camera.pan_offset = Vector2(home.x, home.z) * 0.79
	chart._anchor_slots.clear()
	set_zoom(map, fitted * 1.53)
	chart.update(map, 1.0)
	map.defense_effects._place_homeworld()
	check(chart.shows_homeworld(), "Chart Homeworld can show its name and integrity together")
	if chart.shows_homeworld():
		check(not map.defense_effects.home_panel.visible and chart.status_labels[0].font == chart.StatusFace
			and chart.status_labels[0].text.contains("100 / 100"), "One live integrity label uses Barlow and replaces the panel")
	map.defense_effects.set_display_integrity(73)
	chart.update(map, 1.0)
	if chart.shows_homeworld():
		check(chart.status_labels[0].text.contains("73 / 100"), "Chart reflects the displayed damage animation value")
	map.defense_effects.clear_display_integrity()
	set_zoom(map, fitted * 0.80)
	map.defense_effects._place_homeworld()
	check(not chart.shows_homeworld() and not map.defense_effects.home_panel.visible,
		"Far summary never substitutes a boxed Homeworld readout")
	if is_instance_valid(purchase): purchase.show()
	camera.pan_offset = prev_pan
	verify_contrast()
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
	check(chart.visible and not has_legacy_planet_name(map),
		"Shallow angle retains diegetic planet names without switching layers")
	check(not map.defense_effects.home_panel.is_visible_in_tree(), "Modern chart never substitutes the boxed Homeworld readout")
	camera.set_overview_angles(0.0, 13.0)
	var previous_mode: int = map.settings.starfront_label_mode
	map.settings.starfront_label_mode = 2
	await settle()
	check(not chart.visible and not has_legacy_planet_name(map),
		"Minimal mode does not revive the old planet names")
	map.settings.starfront_label_mode = previous_mode
	host.queue_free()
	await process_frame
	for seed_value in [23, 73]:
		await verify_variant_layout(seed_value)
	print("Starfront chart labels: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify_sector_summary(host, map, fitted: float) -> void:
	var summary = map.sector_summary
	var camera = map.camera
	var old_pan: Vector2 = camera.pan_offset
	camera.pan_offset = Vector2.ZERO
	camera.zoom_by(0.001)
	set_zoom(map, camera.zoom_target)
	check(summary.shows_integrity() and summary.footprints.size() == 3, "Actual minimum zoom shows all three strategic readouts")
	check(summary.required_far_depth(camera) <= camera.far, "Camera depth includes every actual summary glyph")
	check(not map.chart_labels.visible and not map.defense_effects.home_panel.visible,
		"Uncluttered far chart replaces local text and Homeworld fallback")
	var nums: Array = summary.snapshot_values(map.defense_view)
	check(summary.values[0].text == "%d%%" % nums[0] and summary.values[1].text == "%02d" % nums[1]
		and summary.values[2].text == "%02d" % nums[2], "Text reflects the actual snapshot")
	for i in summary.values.size():
		check(summary.values[i].pixel_size > map.chart_labels.label_world_pixel_size(-1) and summary.values[i].billboard == BaseMaterial3D.BILLBOARD_DISABLED
			and summary.values[i].global_basis.z.is_equal_approx(Vector3.UP), "Summary values are larger and flat on the map plane")
		if i >= summary.footprints.size(): continue
		var box: Rect2 = summary.footprints[i]
		check(not box.intersects(summary.rim) and Rect2(Vector2.ZERO, map.size).encloses(box), "Strategic text sits outside the outer orbit")
		for hud: Rect2 in map.hud_regions:
			check(not box.intersects(Rect2(hud.position - map.global_position,hud.size)), "Summary leaves HUD unobstructed")
		for j in range(i):
			check(not box.intersects(summary.footprints[j]), "Summary groups do not overlap")
	var before: Dictionary = host.state.defense.snapshot()
	map.defense_effects.set_display_integrity(73)
	summary.update(map,1.0)
	check(summary.values[0].text == "73%", "Summary tracks displayed integrity animation")
	map.defense_effects.clear_display_integrity()
	var sample := {"integrity": 60, "maximum_integrity": 150, "invasion":{"planets":{"a":{"liberated":false},"b":{"liberated":true}}},
		"revealed":false,"units":[{"status":"active","mothership":true},{"status":"active"},{"status":"reserve"},{"status":"neutralized"}]}
	check(summary.snapshot_values(sample) == [40,1,1], "Summary excludes liberated planets, reserves, defeated and unrevealed enemies")
	sample.revealed = true
	check(summary.snapshot_values(sample) == [40,1,2], "Revealed active mothership contributes to fleet count")
	check(host.state.defense.snapshot() == before, "Sector summary never mutates strategic state")
	summary.update(map,1.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
		root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-sector-summary-ultrawide.png")
	var mode: int = map.settings.starfront_label_mode
	map.settings.starfront_label_mode = 2
	set_zoom(map,camera.zoom_target)
	check(not summary.visible, "Minimal labels preference hides the strategic summary")
	map.settings.starfront_label_mode = mode
	camera.pan_offset = old_pan
	set_zoom(map,fitted * 0.80)


func has_status(chart) -> bool:
	var statuses: Variant = chart.get("status_labels")
	if statuses is Dictionary:
		return statuses.values().any(func(label): return label.is_visible_in_tree() and label.modulate.a > 0.1)
	return chart.labels.values().any(func(label): return label.visible and "\n" in label.text)


func name_samples(map, chart) -> Dictionary:
	var samples := {}
	for key in chart.labels:
		var name: Label3D = chart.labels[key]
		if not name.is_visible_in_tree() or name.modulate.a < 0.2: continue
		var point: Vector2 = map.camera.unproject_position(name.global_position)
		var adjacent: Vector2 = map.camera.unproject_position(
			name.global_position + name.global_basis.x * name.pixel_size * 10.0)
		var body: Node3D = map.objects.get(-100) if key == -1 else map.planet_nodes.get(key)
		if chart.is_site_key(key):
			body = map.objects.get(key - chart.SITE_KEY_BASE)
		elif key <= -9000:
			body = map.objects.get(key - chart.POI_KEY_BASE)
		if not is_instance_valid(body):
			check(false, "Each visible chart name maps to a real body")
			continue
		var center: Vector2 = map.camera.unproject_position(body.global_position)
		samples[key] = {"size": point.distance_to(adjacent) / 10.0, "world_size": name.pixel_size, "slot": chart._anchor_slots.get(key,-1), "name": name.text, "offset": point - center}
	return samples


func verify_zoom_sweep(map, chart, fitted: float) -> void:
	set_zoom(map, fitted * 1.10)
	var previous := name_samples(map, chart)
	var common := 0
	var max_world_change := 0.0
	var constant_geometry := true
	var grew := 0
	var prev_ratio := 1.10
	var changed_slot := false
	var max_offset_step := 0.0
	var changed_name := false
	for ratio: float in [1.13, 1.18, 1.26, 1.34, 1.43, 1.51, 1.58, 1.64, 1.67, 1.72,
			1.69, 1.64, 1.58, 1.51, 1.45, 1.34, 1.25, 1.16, 1.10]:
		set_zoom(map, fitted * ratio, 1.0 / 120.0)
		var current := name_samples(map, chart)
		for group: Dictionary in [chart.labels, chart.status_labels]:
			var secondary: bool = group == chart.status_labels
			for key in group:
				var label: Label3D = group[key]
				constant_geometry = constant_geometry and is_equal_approx(label.pixel_size, chart.label_world_pixel_size(key, secondary)) \
					and label.font_size == chart.FONT_SIZE and label.global_basis.get_scale().is_equal_approx(Vector3.ONE)
		for key in current:
			if not previous.has(key): continue
			common += 1
			var before: Dictionary = previous[key]
			var after: Dictionary = current[key]
			max_world_change = maxf(max_world_change, absf(float(before.world_size) - float(after.world_size)))
			if ratio > prev_ratio and after.size > before.size: grew += 1
			changed_slot = changed_slot or before.slot != after.slot
			max_offset_step = maxf(max_offset_step, before.offset.distance_to(after.offset))
			changed_name = changed_name or before.name != after.name
		previous = current
		prev_ratio = ratio
	print("Chart zoom sweep: %d paired samples; %.6f world size step; %d growing samples; %.2fpx relative anchor step; reflow=%s" % [common, max_world_change, grew, max_offset_step, changed_name])
	check(common >= 15, "A pinch in and out follows enough persistent map names")
	check(is_zero_approx(max_world_change), "Fixed world-space sizes never change through pinch: %.6f" % max_world_change)
	check(grew > 0, "Zooming in naturally increases projected label size without a cap")
	check(constant_geometry, "Every cached name and status keeps authored pixel size, font size and unit basis across the full zoom sweep")
	check(not changed_slot, "Persistent visible names keep the same anchor slot during pinch")
	check(not changed_name, "Close detail never replaces or recenters the title text")


func has_legacy_planet_name(map) -> bool:
	for planet in map.planet_nodes.values():
		if planet.get_node("OverviewName").is_visible_in_tree(): return true
	for index in map.markers:
		if map.visual_data.assignments.has(index) and map.markers[index].planet_name.is_visible_in_tree():
			return true
	return false


func set_zoom(map, value: float, frame_delta := 0.1) -> void:
	map.camera.zoom_scale = value
	map.camera.zoom_target = value
	map.camera.set_overview_angles(0.0, 13.0)
	map._process(frame_delta)


func verify_contrast() -> void:
	var grade = preload("res://scripts/presentation/star_system/poi_contrast.gd")
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.5, 0.4, 0.3)
	material.emission_enabled = true
	material.emission_energy_multiplier = 1.0
	var result: Material = grade._graded(material, {}, 1.0)
	check(result != material and result.albedo_color.r < material.albedo_color.r
		and result.emission_energy_multiplier > material.emission_energy_multiplier,
		"Local PoI material lowers body midtones and lifts highlights without editing the shared source")
	var unlit := StandardMaterial3D.new()
	unlit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	check(grade._graded(unlit, {}, 1.0) == unlit, "Unlit dark geometry keeps its original material")

# Exercise production generated systems, not synthetic text only. Each view
# checks the actual painter's flat transforms, reservations and HUD clearance.
func verify_variant_layout(seed_value: int) -> void:
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = Rules.duplicate(true)
	host.rules.debug_seed = seed_value
	host.rules.log_rolls = false
	root.add_child(host)
	await settle()
	var map = host.star_map
	var camera = map.camera
	var chart = map.chart_labels
	var fitted: float = camera.chart_fitted_overview_zoom(map.settings)
	var before: Dictionary = host.state.defense.snapshot()
	for view in [[1.05, 0.0, 13.0], [1.32, 19.0, 8.0], [1.70, -17.0, 18.0]]:
		camera.zoom_scale = fitted * view[0]
		camera.zoom_target = camera.zoom_scale
		camera.set_overview_angles(view[1], view[2])
		map._process(0.0)
		var camera_pose: Transform3D = camera.global_transform
		chart.update(map, 1.0)
		check(camera.global_transform.is_equal_approx(camera_pose), "Chart placement never modifies the camera")
		for i in chart.footprints.size():
			var box: Rect2 = chart.footprints[i]
			check(chart._usable.encloses(box), "Seed %d: name stays in the usable map" % seed_value)
			for j in range(i):
				check(not box.intersects(chart.footprints[j]), "Seed %d: names do not overlap" % seed_value)
			for hud: Rect2 in map.hud_regions:
				check(not box.intersects(Rect2(hud.position - map.global_position, hud.size)), "Seed %d: name clears HUD" % seed_value)
		for key in chart.labels:
			var label: Label3D = chart.labels[key]
			if not label.is_visible_in_tree(): continue
			check(label.global_basis.z.is_equal_approx(Vector3.UP), "Variant label remains on the plane")
			check(is_equal_approx(label.pixel_size, chart.label_world_pixel_size(key)),
				"Variant label size stays fixed")
			if label.modulate.a > 0.95:
				check(label.outline_modulate.a > 0.95, "Visible names and outlines share contrast")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-chart-seed-%d-zoom-%d.png" % [seed_value, roundi(float(view[0]) * 100)])
	check(host.state.defense.snapshot() == before, "Variant chart never mutates strategic state")
	host.queue_free()
	await process_frame


func verify_primary_persistence(map, chart, fitted: float) -> void:
	var camera = map.camera
	var old_pan: Vector2 = camera.pan_offset
	for planet in map.visual_data.planets:
		if planet.index != 0 and planet.type != "gas_giant" and planet.index != 1: continue
		var body: Node3D = map.planet_nodes[planet.index]
		camera.pan_offset = Vector2(body.position.x,body.position.z)
		set_zoom(map,fitted * 2.35)
		chart.update(map,0.35)
		check(chart.labels.has(planet.index) and chart.labels[planet.index].is_visible_in_tree(),
			"Centered celestial subject retains its primary world-plane title")
		if planet.index == 0:
			check(not map.defense_effects.home_panel.visible, "Homeworld stays a primary diegetic name even at close zoom")
		camera.pan_screen(camera.unproject_position(body.global_position),Vector2(map.size.x * 0.12,map.size.y * 0.60))
		map._process(0.35)
		check(chart.labels.has(planet.index) and chart.labels[planet.index].is_visible_in_tree(),
			"Panning a visible celestial body near the edge retains its name")
	camera.pan_offset = old_pan
	set_zoom(map,fitted * 1.53)


func verify_planet_sites(map, chart, fitted: float) -> void:
	var camera = map.camera
	var saved_pan: Vector2 = camera.pan_offset
	var saved_zoom: float = camera.zoom_target
	var seen := 0
	var visible := 0
	var visible_descriptors := 0
	var captured := false
	for planet in map.visual_data.planets:
		var root_node: Node3D = map.planet_nodes[planet.index]
		if not root_node.has_meta("chart_planet_site"): continue
		seen += 1
		var site: Dictionary = root_node.get_meta("chart_planet_site")
		var seed_value: int = map.run_seed if map.run_seed != 0 else map.configured_seed
		var twin: Dictionary = chart.Site.from_seed(seed_value, map.system_number,
			planet.encounter, site.kind, planet.type == "gas_giant")
		check(site == twin and is_equal_approx(site.direction.length(), 1.0), "Planet site is deterministic and geographic")
		check(site.orbital == (planet.type == "gas_giant") and site.radius_factor > 1.0,
			"Planet site sits above the surface or in a gas giant's orbit")
		check(map.visual_data.assignments.has(planet.encounter)
			and not map.markers[planet.encounter].has_meta("chart_poi_title"),
			"Planet-backed site retains one celestial primary name, not a duplicate stand-alone tag")
		var surface: Node3D = root_node.get_node("Surface")
		var at: Vector3 = chart.Site.world_point(surface, planet.radius, site)
		var outward: Vector3 = (surface.global_basis.inverse().transposed() * Vector3(site.direction)).normalized()
		check(is_equal_approx(chart.Site.facing_alpha(surface, site, at, at + outward * 10.0), 1.0)
			and is_zero_approx(chart.Site.facing_alpha(surface, site, at, at - outward * 10.0)),
			"Front site is visible; the exact same far-side site is hidden")
		var key: int = chart.SITE_KEY_BASE + int(planet.encounter)
		camera.pan_offset = Vector2(root_node.position.x, root_node.position.z) * 0.79
		chart._anchor_slots.clear()
		set_zoom(map, fitted * 1.10)
		check(not chart.site_markers.has(key) or not chart.site_markers[key].is_visible_in_tree(),
			"Service site marker stays hidden in overview")
		set_zoom(map, fitted * 1.70)
		chart.update(map, 1.0)
		check(chart.site_markers.values().filter(func(dot): return dot.is_visible_in_tree()).size() <= chart.MAX_LOCAL_SITES,
			"Close view shows at most one localized site, leaving ordinary titles intact")
		if chart.site_markers.has(key) and chart.site_markers[key].is_visible_in_tree():
			visible += 1
			var dot: MeshInstance3D = chart.site_markers[key]
			check(dot.global_position.is_equal_approx(chart.Site.world_point(surface, planet.radius, site)),
				"Visible local site marker uses the exact seeded surface position")
			if chart.labels.has(key) and chart.labels[key].is_visible_in_tree():
				var label: Label3D = chart.labels[key]
				check(label.font == chart.PoiFace and is_equal_approx(label.pixel_size, chart.label_world_pixel_size(key))
					and label.global_basis.z.is_equal_approx(Vector3.UP) and not label.has_node("PoiTag"),
					"Local site descriptor is smaller, condensed, fixed and flat, without another tag")
				if label.modulate.a > 0.30:
					visible_descriptors += 1
					if not captured and DisplayServer.get_name() != "headless":
						await RenderingServer.frame_post_draw
						if label.is_visible_in_tree() and label.modulate.a > 0.30 and dot.is_visible_in_tree():
							DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
							root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-chart-planet-site.png")
							captured = true
		check(root_node.get_meta("chart_planet_site") == twin, "Pan and zoom never regenerate site coordinates")
	check(seen > 0, "Production Starfront planet-backed encounters expose site metadata")
	check(visible > 0, "At least one actual localized service site appears in a close view")
	check(visible_descriptors > 0, "At least one actual centered close view shows both the seeded dot and a legible service descriptor")
	print("Planet site close views: %d dots, %d legible descriptors" % [visible, visible_descriptors])
	if DisplayServer.get_name() != "headless":
		check(captured, "Captured the actual centered close view with the site descriptor visible")
	camera.pan_offset = saved_pan
	chart._anchor_slots.clear()
	set_zoom(map, saved_zoom)
