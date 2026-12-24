extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Host = preload("res://scenes/expedition.tscn")
var checks := 0
var failures := 0
func _initialize():
	call_deferred("run")
func check(ok: bool, message: String):
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run():
	var method := RenderingServer.get_current_rendering_method()
	root.size = Vector2i(1608,720)
	root.content_scale_size = Vector2i(1608,720)
	var dir := "res://.godot/testlogs/space-storms"
	DirAccess.make_dir_recursive_absolute(dir)
	for seed_value in [2261618097, 4020646252, 948284076, 23]:
		var rules := Rules.duplicate(true)
		rules.log_rolls = false
		var state := State.new()
		state.start(0,rules,seed_value,{},State.SkillProgress.GRID)
		var fronts: Array = state.environmental_instances.filter(func(item):return item.type=="SPACE_STORM")
		check(not fronts.is_empty(), "Ordinary fixture actually generates storms")
		var host := Host.instantiate()
		host.persistence_enabled = false
		host.play_system_intro = false
		host.rules = rules
		host.resume_data = {"state":state,"battle":{}}
		root.add_child(host)
		for frame in range(8): await process_frame
		var map = host.star_map
		map.fit_overview()
		for frame in range(8): await process_frame
		var visuals: Array = map.visual_root.get_children().filter(func(node):return node.has_meta("storm_appearance"))
		check(visuals.size()==fronts.size(),"All committed storms rendered")
		for visual in visuals:
			visual._sync_motion(0)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var with_storm := root.get_texture().get_image()
			with_storm.save_png("%s/opening-%s-%d.png" % [dir,method,seed_value])
			for visual in visuals: visual.hide()
			for i in 2: await process_frame
			await RenderingServer.frame_post_draw
			var without_storm := root.get_texture().get_image()
			without_storm.save_png("%s/clear-%s-%d.png" % [dir,method,seed_value])
			for visual in visuals: visual.show()
			var front: Dictionary = fronts[0]
			var center := State.Defense.point(front.position)
			var radius: float = maxf(front.region.axes[0],front.region.axes[2])
			var distance := clampf(radius * 2.4, 14.0, 38.0)
			map.camera.frame(center + Vector3(0.30, 0.59, 0.75).normalized() * distance, center, 0.0, &"destination")
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/close-%s-%d.png" % [dir,method,seed_value])
		print("OPENING visibility seed ",seed_value," fronts ",fronts.size()," visual roots ",visuals.size())
		host.free()
		await process_frame
	print("Opening storm visibility: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
