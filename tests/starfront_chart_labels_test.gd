extends SceneTree
const Rules = preload("res://encounters/expedition_rules.tres")
const Chart = preload("res://scripts/presentation/star_system/chart_labels.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
var checks := 0
var failures := 0
var sites_shown_total := 0


func _initialize() -> void: call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for i in range(5): await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	root.get_texture().get_image().save_png("res://.godot/testlogs/"+name+".png")


func set_zoom(map, value: float, frame_delta := 0.1) -> void:
	map.camera.zoom_scale = value
	map.camera.zoom_target = value
	map.camera.overview(map.settings, true)
	map._process(frame_delta)


func settle_map(map) -> void:
	for i in range(14): map._process(0.1)


func verify_fade() -> void:
	# The full inner 80% is opaque. The outer tenth of each axis is
	# a continuous quintic ramp rather than a hard switch.
	var dimensions := Vector2(1608,720)
	for x in [0.1,0.2,0.5,0.8,0.9]:
		for y in [0.1,0.5,0.9]:
			check(is_equal_approx(Chart.holo_edge_opacity(dimensions*Vector2(x,y),dimensions),1.0), "Central eighty percent retains all contrast")
	var prior := 0.0
	for i in range(101):
		var alpha := Chart.holo_edge_opacity(dimensions*Vector2(i/1000.0,0.5),dimensions)
		check(alpha >= prior-0.00001 and alpha-prior < 0.025, "Holographic screen-edge fade remains smooth and monotonic")
		prior = alpha
	check(is_zero_approx(Chart.holo_edge_opacity(Vector2(0,360),dimensions)), "At the screen edge a PoI is transparent")
	for i in range(101):
		var ratio := 0.82+i*0.0016
		var alpha := Chart.zoom_name_opacity(ratio)
		check(alpha >= 0.0 and alpha <= 1.0 and is_equal_approx(Chart.planet_edge_opacity(dimensions*Vector2(0.01,0.5),dimensions),1.0), "Planet zoom fade never depends on screen position")
	for key in [0,1,7]:
		for secondary in [false,true]:
			var previous := 0.060 * (0.40 if secondary else 0.64) * (1.13 if key == 0 else 1.0)
			check(is_equal_approx(Chart.label_world_pixel_size(key, secondary), previous * 0.70), "Every planet title and type, including Homeworld, is exactly 30% smaller")
	check(Chart.roman_number(4) == "IV" and Chart.roman_number(9) == "IX" and Chart.roman_number(14) == "XIV", "Roman numbering works beyond the first few planets")


func verify_names(map, chart, ratio: float, prior: Dictionary) -> void:
	var visible := 0
	var status_count := 0
	var alpha := Chart.zoom_name_opacity(ratio)*0.85
	for planet in map.visual_data.planets:
		var key: int = planet.index
		var body: Node3D = map.planet_nodes[key]
		var label: Label3D = chart.labels.get(key)
		if not is_instance_valid(label):
			check(false, "Each actual celestial body has one title")
			continue
		if label.is_visible_in_tree(): visible += 1
		check(label.text == planet.name.to_upper(), "Planet title uses its astronomical name")
		check(label.global_basis.is_equal_approx(Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)), "Planet titles remain flat in a fixed map direction")
		check(label.global_position.x > body.global_position.x and is_equal_approx(label.global_position.z,body.global_position.z), "Title stays immediately to the world-right of its planet")
		check(is_equal_approx(label.pixel_size,Chart.label_world_pixel_size(key)) and label.font_size == Chart.FONT_SIZE, "No resizing or reprojection of glyph geometry")
		check(label.font == chart.planet_name_face and label.font.base_font == Chart.StatusFace.base_font, "Selected Barlow family uses its own chart variation")
		check(is_equal_approx(label.modulate.a,alpha) and is_equal_approx(label.outline_modulate.a,alpha), "All clear celestial titles share the same 85-percent zoom-only opacity")
		var status: Label3D = chart.status_labels[key]
		if status.is_visible_in_tree(): status_count += 1
		check((status.text.begins_with("INTEGRITY ") if key == 0 else status.text == Chart.PoiText.planet_subtitle(planet.type)) and status.font == chart.planet_subtitle_face, "Homeworld shows live integrity and other planets show type in the same family")
		check(is_equal_approx(status.global_position.x,label.global_position.x) and status.global_position.z > label.global_position.z, "Subtitle stays directly beneath its own title")
		check(is_equal_approx(status.pixel_size,Chart.label_world_pixel_size(key,true)) and status.global_basis == label.global_basis, "Subtitle has an authored fixed size and flat basis")
		if prior.has(key):
			check(prior[key].is_equal_approx(label.global_transform), "Pan, pinch and tilt cannot move or rotate an authored celestial name")
		else: prior[key] = label.global_transform
	check(visible == map.planet_nodes.size() and chart.labels.size() == visible, "Every planet keeps its name, with no projected or duplicate PoI labels")
	check(status_count == (map.planet_nodes.size() if ratio >= Chart.CLOSE_FADE_END else 1), "Close zoom alone reveals full planet classifications")


func verify_holograms(map, chart, far: bool, minimal := false) -> void:
	var ordinary := 0
	var hostile := 0
	for index in map.markers:
		var marker = map.markers[index]
		if not marker.is_visible_in_tree(): continue
		var post: Dictionary = map.defense_view.get("invasion", {}).get("planets", {}).get(str(index),{})
		var occupied: bool = not post.is_empty() and not post.get("liberated",false)
		if marker.combat_contact:
			hostile += 1
			check(marker.modulate.a == 1.0, "Threat markers are never dimmed by the service fade")
		elif occupied:
			check(marker.get_meta("chart_occupied",false) and not marker.planet_name.is_visible_in_tree(), "Occupied marker reveals no service title")
		else:
			ordinary += 1
			if not minimal:
				var ratio: float = map.camera.zoom_scale / map.camera.chart_fitted_overview_zoom(map.settings)
				check(marker.planet_name.is_visible_in_tree() == (Chart.poi_name_opacity(ratio) > 0.001), "Ordinary services reveal names only at closer zoom")
			else: check(not marker.planet_name.is_visible_in_tree(), "Minimal preference hides text without removing service targets")
			check(marker.modulate.a <= 1.0 and marker.modulate.a >= 0.0, "Hologram and all its children share bounded opacity")
			if marker.modulate.a >= 0.15:
				var target: Vector2 = marker.get_global_rect().get_center()
				if not map.markers.values().any(func(other): return other != marker and other.visible and other.get_global_rect().grow(12).has_point(target)) and not marker.disabled and not marker.unavailable and not map.point_is_reserved(target) and not map._player_locator_hit(target) and not map.edge_contacts.hit(target-map.global_position):
					check(map.nearest_marker(target)==index, "Visible selectable service icon is still an actual input target")
	if far:
		check(ordinary == 0 and hostile > 0, "Far overview keeps threats, not ordinary service markers")
	else:
		check(ordinary > 0, "Regional view shows ordinary services")


# This is the exact seed and camera used by the close Tusizuo screenshot
# that had names behind adjacent worlds and the star.
func verify_tusizuo_close_clearance(map, chart) -> void:
	var camera = map.camera
	var screen := Rect2(Vector2.ZERO,map.size)
	var names := {}
	for key in chart.labels:
		var label: Label3D = chart.labels[key]
		if label.visible: names[key] = chart._fixed_label_box(camera,label).intersection(screen)
	for key in names:
		var bounds: Rect2 = names[key]
		if not bounds.has_area(): continue
		var star: Node3D = map.objects[-100]
		var star_box: Rect2 = chart._sphere_box(camera,star.global_position,map._stellar_radius)
		check(bounds.intersection(star_box).get_area() < bounds.get_area()*0.10, "Tusizuo close title clears the actual projected stellar core")
		for other in names:
			if key == other: continue
			check(bounds.intersection(names[other]).get_area() < bounds.get_area()*0.10, "Tusizuo close name clears neighboring name")
			var body: Node3D = map.planet_nodes[other]
			var body_box: Rect2 = chart._sphere_box(camera,body.global_position,float(body.get_meta("radius",1.0)))
			check(bounds.intersection(body_box).get_area() < bounds.get_area()*0.10, "Tusizuo close name clears neighboring planet")


func check_crowded_contacts(map) -> void:
	var contacts: Array = map.markers.values().filter(func(marker): return marker.visible and marker.combat_contact and not marker.planet_name.text.is_empty())
	check(contacts.size() >= 2, "Two live combat contacts available")
	if contacts.size() < 2: return
	var a = contacts[0]
	var b = contacts[1]
	var original := [a.position, b.position]
	# Recreate the 88115 opening projection without changing any world anchors.
	a.position = map.size * Vector2(0.42, 0.3)
	b.position = a.position + Vector2(54, -8)
	map._space_environment_markers(1.0, 0.0)
	check(a.planet_name.visible and b.planet_name.visible and not a.planet_name.get_global_rect().grow(4).intersects(b.planet_name.get_global_rect()),
		"Close horizontal contacts use separate name plates")
	check(b.position == a.position + Vector2(54, -8), "Spacing names never moves hit targets")
	a.position = original[0]
	b.position = original[1]
	map._process(0.1)


func verify_fixed_marker_projections(map) -> void:
	var camera = map.camera
	var ratio: float = camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)
	var blend := Chart.zoom_name_opacity(ratio)
	for index in map.markers:
		var marker = map.markers[index]
		if not marker.is_visible_in_tree() or index == preload("res://scripts/expedition/evacuation_convoy.gd").MARKER: continue
		var body: Node3D = map.objects[index]
		var point := body.global_position
		var radius: float = body.get_meta("radius", 0.65)
		var pin := point + Vector3.UP * radius
		if not marker.get_meta("chart_occupied", false) and body.has_meta("chart_planet_site"):
			var site: Dictionary = body.get_meta("chart_planet_site")
			point = Chart.Site.map_point(body, site)
			pin = point + Vector3((-1.0 if site.direction.x < 0.0 else 1.0)*(radius*0.70+0.65),0.4,-radius*0.70-0.5)
		var lift := Vector2.ZERO if marker.lattice_tag else Vector2(map.settings.label_offset.x,-absf(map.settings.label_offset.y))
		var ground: Vector2 = camera.unproject_position(Vector3(point.x,0,point.z))
		var expected: Vector2 = ground.lerp(camera.unproject_position(pin)+lift,blend)
		check((marker.position + marker.icon_center).distance_to(expected) < 0.05, "Pan and zoom retain the exact authored marker projection")
		var endpoint: Vector2 = ground.lerp(camera.unproject_position(point), blend)
		check((marker.position + marker.anchor_point).distance_to(endpoint) < 0.05, "Leader terminates at the site; far contacts sit directly on the plane")

func verify_sites(map, chart, fitted: float) -> void:
	var camera = map.camera
	var old_pan: Vector2 = camera.pan_offset
	var seen := 0
	var eligible := 0
	var shown := 0
	for planet in map.visual_data.planets:
		var body: Node3D = map.planet_nodes[planet.index]
		if not body.has_meta("chart_planet_site"): continue
		seen += 1
		var site: Dictionary = body.get_meta("chart_planet_site")
		var seed_value: int = map.run_seed if map.run_seed != 0 else map.configured_seed
		var twin := Chart.Site.from_seed(seed_value,map.system_number,planet.encounter,site.kind,planet.type=="gas_giant")
		check(site == twin and is_equal_approx(site.direction.length(),1.0), "Geographic service location is independently seeded and stable")
		check(site.orbital == (planet.type == "gas_giant") and site.radius_factor > 1.0, "Gas service is orbital while rocky sites sit on the surface")
		var at := Chart.Site.map_point(body,site)
		var post: Dictionary = map.defense_view.get("invasion",{}).get("planets",{}).get(str(planet.encounter),{})
		if not post.is_empty() and not post.get("liberated",false): continue
		eligible += 1
		camera.pan_offset = Vector2(body.position.x,body.position.z)
		set_zoom(map,fitted*2.15)
		settle_map(map)
		var marker = map.markers[planet.encounter]
		check(marker.get_meta("chart_site_world",Vector3.INF).is_equal_approx(at), "Live marker projects the real seeded site, not the planet center")
		check(not marker.get_meta("chart_occupied",false) and marker.planet_name.text != planet.name, "Planet identity and site identity are separate")
		if marker.is_visible_in_tree():
			shown += 1
			check(marker.planet_name.is_visible_in_tree(), "Centered accessible site uses its holographic name: %s index %d mode %d" % [marker.planet_name.text,planet.encounter,map.settings.starfront_label_mode])
			check((marker.global_position+marker.anchor_point).distance_to(camera.unproject_position(at)+map.global_position) < 2.0, "Actual leader points to the seeded local site")
			if shown == 1: await capture("starfront-chart-planet-site")
		check(body.get_meta("chart_planet_site")==twin, "Pan and zoom do not regenerate sites")
	check(seen>0,"Real generated worlds contain independently seeded local sites")
	print("Site seed ",map.run_seed," eligible ",eligible," visible ",shown)
	sites_shown_total += shown
	camera.pan_offset = old_pan
	set_zoom(map,fitted*1.1)


func run() -> void:
	root.content_scale_size = Vector2i(1608,720)
	root.size = Vector2i(1608,720)
	verify_fade()
	verify_contrast()
	for seed_value in [31,23,73]:
		var host = preload("res://scenes/expedition.tscn").instantiate()
		host.persistence_enabled = false
		host.play_system_intro = false
		host.rules = Rules.duplicate(true)
		host.rules.debug_seed = seed_value
		host.rules.log_rolls = false
		root.add_child(host)
		await settle()
		var map = host.star_map
		if seed_value == 31:
			host._open_command_center()
			check(host.command_center.shade.visible and map.report_suspended and map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
				"Command Center parks the covered strategic viewport")
			host.screen.system_details_overlay.shade.show()
			host.command_center.dismiss()
			check(map.report_suspended, "Closing one overlay preserves report suspension")
			host.screen.system_details_overlay.shade.hide()
			check(not map.report_suspended and map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Last dismissal restores rendering")
		var camera = map.camera
		var chart = map.chart_labels
		check(is_instance_valid(chart),"Modern chart mounts")
		if not is_instance_valid(chart): continue
		var fitted: float = camera.chart_fitted_overview_zoom(map.settings)
		if seed_value == 31: check_crowded_contacts(map)
		var before: Dictionary = host.state.defense.snapshot()
		var base_bearing: Vector3 = map.settings.overview_position-map.settings.overview_target
		var raised: Vector3 = camera.design_overview_offset(map.settings)
		check(is_equal_approx(rad_to_deg(asin(raised.normalized().y)-asin(base_bearing.normalized().y)),8.0), "Modern overview pitch is raised three more degrees")
		var sky: Basis = map.background.sky.material_override.get_shader_parameter("sky_world_to_art")
		check((sky*raised).is_equal_approx(base_bearing), "Sky sampling still compensates for the raised pitch")
		map._fit_stellar_depth()
		check(camera.far>=map._chart_geometry_far_depth(),"Camera depth includes chart geometry")
		var planet_names := {}
		check(map.visual_data.name == Names.system_name(host.state.seed_used,host.state.system_number)
			and host.state.system_name == map.visual_data.name
			and host.screen.overview_hud.system_name == map.visual_data.name,"Sun alone names the new system and its HUD")
		var name_order := Names.planet_names(host.state.seed_used,host.state.system_number)
		var primary := Chart._celestial_face(0.55,0)
		var placement := preload("res://scripts/presentation/star_system/chart_placement.gd").new(map.visual_data.name)
		for body in map.visual_data.planets:
			if body.index == 0:
				check(body.name == "HOMEWORLD","Homeworld retains its special identity")
				continue
			check(name_order.has(body.name) and body.name != map.visual_data.name and not planet_names.has(body.name),
				"Planet names are distinct seeded astronomical names, never the sun's name or a Roman suffix")
			planet_names[body.name] = true
			var width := (primary.get_string_size(body.name.to_upper(),HORIZONTAL_ALIGNMENT_LEFT,-1,Chart.FONT_SIZE).x
				+ Chart.NAME_OUTLINE * 2) * Chart.label_world_pixel_size(body.index)
			check(width <= placement.regular_size.x - 0.60, "Compact new name fits the existing reserved chart footprint")
			var post: Dictionary = host.state.planetary_post(body.encounter)
			if not post.is_empty():
				check(post.name == body.name and map.planet_display_name(body.encounter,"") == body.name,
					"The chart, occupation ledger, and assault display use the same planet name")
		set_zoom(map,fitted*0.78)
		settle_map(map)
		check(chart.detail==Chart.Detail.FAR and not chart.visible and map.sector_summary.visible,"Extreme far view replaces chart text with three live statistics")
		verify_holograms(map,chart,true)
		# Hidden, settled service holograms must not show/hide on every map
		# update. This also covers the far-zoom drawing and layout churn.
		var visibility_events := [0]
		var count_visibility := func(): visibility_events[0] += 1
		var hidden_services: Array = []
		for marker in map.markers.values():
			if not marker.combat_contact and not marker.visible:
				hidden_services.append(marker)
				marker.visibility_changed.connect(count_visibility)
		settle_map(map)
		for marker in hidden_services: marker.visibility_changed.disconnect(count_visibility)
		check(not hidden_services.is_empty() and visibility_events[0] == 0,
			"Fully faded services stay hidden without repeated visibility invalidation (%d)" % visibility_events[0])
		verify_fixed_marker_projections(map)
		await verify_sector_summary(host,map,fitted)
		set_zoom(map,fitted*1.12)
		settle_map(map)
		var prior := {}
		verify_names(map,chart,1.12,prior)
		verify_holograms(map,chart,false)
		# Projected service leaders already replace their legacy world rings.
		# A settled visible service must not attach and detach a hidden ring
		# from the rendering server on every map update.
		var ring_events := [0]
		var count_ring := func(): ring_events[0] += 1
		var service_rings: Array = []
		for index in map.markers:
			if not map.markers[index].combat_contact and map.markers[index].visible and not map.markers[index].completed:
				var ring = map.selection_rings[index]
				service_rings.append(ring)
				ring.visibility_changed.connect(count_ring)
		settle_map(map)
		for ring in service_rings:
			ring.visibility_changed.disconnect(count_ring)
			check(not ring.visible, "Modern service keeps its world selection ring hidden")
		check(not service_rings.is_empty() and ring_events[0] == 0, "Modern services do not repeatedly show/hide legacy rings (%d)" % ring_events[0])
		verify_fixed_marker_projections(map)
		var home := chart.status_labels[0] as Label3D
		map.defense_effects.set_display_integrity(73)
		chart.update(map, 1.0)
		check(home.text == "INTEGRITY 73%", "Homeworld label tracks displayed integrity in middle zoom")
		map.defense_effects.clear_display_integrity()
		check(not map.sector_summary.visible,"Middle view has no perimeter telemetry")
		await capture("starfront-chart-seed-%d-middle"%seed_value)
		if seed_value==31: await capture("starfront-chart-ultrawide")
		for view in [[1.82,19.0,8.0],[1.10,-17.0,18.0],[2.05,0.0,13.0]]:
			camera.set_overview_angles(view[1],view[2])
			camera.pan_offset = Vector2(3.0,-2.0)
			set_zoom(map,fitted*float(view[0]),1.0/120.0)
			settle_map(map)
			verify_names(map,chart,float(view[0]),prior)
			verify_fixed_marker_projections(map)
			if seed_value == 31 and is_equal_approx(float(view[0]),2.05): verify_tusizuo_close_clearance(map,chart)
			check(not map.defense_effects.home_panel.visible,"Homeworld never falls back to a floating name")
			await capture("starfront-chart-seed-%d-zoom-%d"%[seed_value,roundi(float(view[0])*100)])
		# A complete up/down pinch across the tier threshold retains exact world transforms.
		for ratio in [1.13,1.31,1.49,1.58,1.64,1.67,1.80,1.67,1.64,1.58,1.43,1.20,1.10]:
			set_zoom(map,fitted*ratio,1.0/120.0)
			for key in chart.labels:
				check(chart.labels[key].global_transform.is_equal_approx(prior[key]),"Continuous pinch never reflows a planet title")
				check(is_equal_approx(chart.labels[key].pixel_size,Chart.label_world_pixel_size(key)),"Continuous pinch preserves world size")
		await verify_sites(map,chart,fitted)
		var original_mode: int = map.settings.starfront_label_mode
		map.settings.starfront_label_mode = 2
		camera.pan_offset = Vector2.ZERO
		camera.set_overview_angles(0.0,13.0)
		set_zoom(map,fitted*1.12)
		settle_map(map)
		check(not chart.visible,"Minimal preference removes celestial text")
		verify_holograms(map,chart,false,true)
		map.settings.starfront_label_mode = original_mode
		check(host.state.defense.snapshot() == before,"Chart changes never mutate the strategic state")
		host.queue_free()
		await process_frame
	check(sites_shown_total>0,"Accessible sites actually appear with their leader in the three generated systems")
	print("Starfront chart labels: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)


func verify_sector_summary(host, map, fitted: float) -> void:
	var summary = map.sector_summary
	var camera = map.camera
	var old_pan: Vector2 = camera.pan_offset
	camera.pan_offset = Vector2.ZERO
	camera.zoom_by(0.001)
	set_zoom(map, camera.zoom_target)
	check(summary.shows_integrity() and summary.footprints.size() == 3, "Actual minimum zoom shows all three strategic readouts")
	check(absf(summary.footprints[0].get_center().y - map.size.y * 0.5) < 30.0 and absf((summary.footprints[1].get_center().y + summary.footprints[2].get_center().y) * 0.5 - map.size.y * 0.5) < 30.0, "Stats retain a centered vertical composition")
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
	if DisplayServer.get_name() != "headless" and map.run_seed == 31:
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
