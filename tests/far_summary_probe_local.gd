extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Host = preload("res://scenes/expedition.tscn")
func _initialize():
	call_deferred("run")
func run():
	var failures := 0
	for seed_value in [23,42,45]:
		var dimensions := Vector2i(1280,720) if seed_value == 42 else (Vector2i(804,360) if seed_value == 45 else Vector2i(1608,720))
		root.content_scale_size = dimensions
		root.size = dimensions
		var host := Host.instantiate()
		host.persistence_enabled=false
		host.play_system_intro=false
		host.rules=Rules.duplicate(true)
		host.rules.debug_seed=seed_value
		host.rules.log_rolls=false
		root.add_child(host)
		for frame in range(8): await process_frame
		var map=host.star_map
		var camera=map.camera
		if map.sector_summary.visible or map.chart_labels.footprints.size() < 1 or camera.far < map._chart_geometry_far_depth(): failures += 1
		print("DEFAULT ",seed_value," ratio=",camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)," shown ",map.sector_summary.visible," local ",map.chart_labels.footprints.size())
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-default-%s-%d.png" % [RenderingServer.get_current_rendering_method(),seed_value])
		camera.zoom_by(0.001)
		camera.zoom_scale=camera.zoom_target
		camera.overview(map.settings,true)
		for frame in range(8): await process_frame
		var summary=map.sector_summary
		if not summary.shows_integrity() or summary.required_far_depth(camera) > camera.far or camera.far < map._chart_geometry_far_depth(): failures += 1
		print("FAR ",seed_value," ratio=",camera.zoom_scale / camera.chart_fitted_overview_zoom(map.settings)," shown ",summary.visible," alpha ",summary.opacity," rim ",summary.rim," boxes ",summary.footprints," map ",map.size," far ",camera.far," required ",summary.required_far_depth(camera))
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/far-summary-%s-%d.png" % [RenderingServer.get_current_rendering_method(),seed_value])
		host.free()
		await process_frame
	print("Far summary probe: %d failures" % failures)
	quit(1 if failures else 0)
