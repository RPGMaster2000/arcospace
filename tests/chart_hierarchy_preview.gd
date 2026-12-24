extends SceneTree
const Rules = preload("res://encounters/expedition_rules.tres")
const Chart = preload("res://scripts/presentation/star_system/chart_labels.gd")
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	root.content_scale_size = Vector2i(1608,720)
	root.size = Vector2i(1608,720)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = Rules.duplicate(true)
	host.rules.debug_seed = 31
	host.rules.log_rolls = false
	root.add_child(host)
	for i in range(12): await process_frame
	var map = host.star_map
	var camera = map.camera
	var chart = map.chart_labels
	var fitted: float = camera.chart_fitted_overview_zoom(map.settings)
	var snapshot: Dictionary = host.state.defense.snapshot()
	print("FITTED ",fitted," size ",map.size)
	var numbered: Array = map.visual_data.planets.filter(func(p): return int(p.index) != 0)
	numbered.sort_custom(func(a, b): return int(a.index) < int(b.index) if is_equal_approx(float(a.distance), float(b.distance)) else float(a.distance) < float(b.distance))
	for i in numbered.size():
		check(numbered[i].name == str(map.visual_data.name).to_upper()+" "+Chart.roman_number(i+1), "Contiguous Roman numbers in orbital order")
	print("PLANET NUMBERS ", numbered.map(func(p): return p.name))
	check(Chart.holo_edge_opacity(Vector2(160.8,360), Vector2(1608,720)) > 0.999,"Central 80 percent is fully opaque")
	check(Chart.holo_edge_opacity(Vector2(80.4,360), Vector2(1608,720)) > 0.49 and Chart.holo_edge_opacity(Vector2(80.4,360), Vector2(1608,720)) < 0.51,"Edge fades smoothly")
	var stable := {}
	for view in [[0.78,"overview"], [1.12,"middle"], [2.05,"close"]]:
		camera.zoom_scale = fitted * view[0]
		camera.zoom_target = camera.zoom_scale
		camera.pan_offset = Vector2.ZERO
		camera.overview(map.settings,true)
		if view[1] == "close":
			for body in map.planet_nodes.values():
				if not body.has_meta("chart_planet_site"): continue
				var site: Dictionary = body.get_meta("chart_planet_site")
				var post: Dictionary = map.defense_view.get("invasion",{}).get("planets",{}).get(str(site.encounter),{})
				if not post.is_empty() and not post.get("liberated",false): continue
				camera.pan_offset = Vector2(body.position.x,body.position.z)*0.82
				camera.overview(map.settings,true)
				break
		for i in range(24):
			map._process(0.06)
			await process_frame
		var names := 0
		var sites := 0
		for key in chart.labels:
			var label: Label3D = chart.labels[key]
			if not label.is_visible_in_tree(): continue
			names += 1
			check(label.global_basis.is_equal_approx(Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP)), "Fixed map basis")
			if stable.has(key): check(label.global_position.is_equal_approx(stable[key]), "Planet anchor remains fixed through zoom and pan")
			stable[key] = label.global_position
			check(label.modulate.a <= 0.851, "Celestial titles are capped at 85 percent opacity")
		for index in map.markers:
			var marker = map.markers[index]
			if marker.combat_contact: continue
			var occupied: bool = marker.get_meta("chart_occupied",false)
			if not occupied and marker.is_visible_in_tree(): sites += 1
			if occupied: check(not marker.planet_name.is_visible_in_tree(), "Occupied planet does not expose a site name")
		print(view[1]," names=",names," visible sites=",sites," summary=",map.sector_summary.visible)
		if view[1] == "overview":
			check(names == 0 and sites == 0 and map.sector_summary.visible, "Overview shows summary without local names or services")
		else:
			check(names == map.planet_nodes.size(),"Every celestial name retained independently of camera position")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://test-results/preview")
			root.get_texture().get_image().save_png("res://test-results/preview/chart-"+str(view[1])+".png")
	# External OFL serif samples are fetched and checksum-verified only by
	# this disposable preview workflow, not included in the release build.
	if DisplayServer.get_name() != "headless":
		for option in [["cinzel", "Cinzel.ttf", 690, 540], ["source-serif", "SourceSerif4.ttf", 700, 550]]:
			var font: FontFile = load("res://assets/fonts/ui/preview-serif/"+str(option[1]))
			check(is_instance_valid(font), "Imported licensed serif sample")
			if not is_instance_valid(font): continue
			var headline := FontVariation.new()
			headline.base_font = font
			headline.variation_opentype = {2003265652: int(option[2])}
			headline.spacing_glyph = 1
			var subline := FontVariation.new()
			subline.base_font = font
			subline.variation_opentype = {2003265652: int(option[3])}
			chart.planet_name_face = headline
			chart.planet_subtitle_face = subline
			for i in range(8):
				map._process(0.06)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://test-results/preview/font-"+str(option[0])+".png")
	check(snapshot == host.state.defense.snapshot(),"Preview preserves strategic state")
	print("HIERARCHY PREVIEW failures=",failures)
	quit(1 if failures else 0)
