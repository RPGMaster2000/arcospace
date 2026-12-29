extends SceneTree
## Actual game capture: pass seed and developer environment index after --.
const Assault = preload("res://scenes/prototypes/planetary_assault.tscn")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const MobileQuality = preload("res://resources/planetary_valley_mobile.tres")
const Options = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")

func _initialize() -> void:
	capture.call_deferred()

func capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		push_error("A display, seed and environment index are required")
		quit(1)
		return
	var seed_id := int(args[0])
	var biome := int(args[1])
	var method := RenderingServer.get_current_rendering_method()
	var dir := "res://.godot/testlogs/biome-review"
	DirAccess.make_dir_recursive_absolute(dir)
	Prefs.set_skip_cinematics(true)
	Prefs.set_ui_motion(0)
	Prefs.set_battle_vfx(true)
	root.content_scale_size = Vector2i(1608, 720)
	root.size = Vector2i(1608, 720)
	var host = Assault.instantiate()
	host.assault_seed = seed_id
	host.environment_index = biome
	host.valley_quality = MobileQuality
	host.valley_shadow_override = Options.Shadows.BAKED
	host.mobile_engagement_view = true
	root.add_child(host)
	for frame in 3: await process_frame
	for size in [Vector2i(1608, 720), Vector2i(1280, 720)]:
		root.content_scale_size = size
		root.size = size
		for view in ["engaged", "overview"]:
			if view == "engaged":
				host._select_lane(1)
				host.tactical.focus_lane(1)
			else:
				host.tactical.show_overview()
			host.tactical.update_view(1.0)
			for frame in 2: await RenderingServer.frame_post_draw
			var path := "%s/%s-%d-%d-%dx%d-%s.png" % [dir, method, biome, seed_id, size.x, size.y, view]
			if root.get_texture().get_image().save_png(path) != OK:
				push_error("Could not save " + path)
				quit(1)
				return
	print("CAPTURE seed=", seed_id, " biome=", biome, " renderer=", method,
		" trees=", host.terrain.valley.tree_count, " rocks=", host.terrain.valley.rock_count,
		" geology=", host.terrain.valley.get_meta("geology_pieces"))
	host.free()
	quit()
