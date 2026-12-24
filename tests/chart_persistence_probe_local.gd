extends SceneTree
const Rules = preload("res://encounters/expedition_rules.tres")
const Host = preload("res://scenes/expedition.tscn")
var checks:=0
var failures:=0
func _initialize(): call_deferred("run")
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func capture(label:String):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	root.get_texture().get_image().save_png("res://.godot/testlogs/label-hierarchy-"+label+"-"+RenderingServer.get_current_rendering_method()+".png")
func run():
	root.content_scale_size=Vector2i(1608,720)
	root.size=Vector2i(1608,720)
	for seed_value in [31,23,73]:
		var host:=Host.instantiate()
		host.persistence_enabled=false
		host.play_system_intro=false
		host.rules=Rules.duplicate(true)
		host.rules.debug_seed=seed_value
		host.rules.log_rolls=false
		root.add_child(host)
		for frame in range(8): await process_frame
		var map=host.star_map
		var chart=map.chart_labels
		var camera=map.camera
		var fitted:float=camera.chart_fitted_overview_zoom(map.settings)
		var natural_visible:=0
		var natural_labels:=0
		for planet in map.visual_data.planets:
			var body:Node3D=map.planet_nodes[planet.index]
			var center:Vector2=camera.unproject_position(body.global_position)
			if not Rect2(Vector2(24,60),map.size-Vector2(48,120)).has_point(center): continue
			natural_visible+=1
			var name:Label3D=chart.labels.get(planet.index)
			if is_instance_valid(name) and name.is_visible_in_tree(): natural_labels+=1
		check(natural_labels == natural_visible,"Opening visible planets retain all primary names")
		print("OPENING label coverage ",seed_value,": ",natural_labels,"/",natural_visible)
		await capture("opening-%d" % seed_value)
		for planet in map.visual_data.planets:
			var body:Node3D=map.planet_nodes[planet.index]
			camera.pan_offset=Vector2(body.position.x,body.position.z)
			camera.zoom_target=fitted*2.35
			camera.zoom_scale=camera.zoom_target
			camera.set_overview_angles(0,0)
			camera.overview(map.settings,true)
			for i in range(5): await process_frame
			map._process(0.35)
			var label:Label3D=chart.labels.get(planet.index)
			var shown:=is_instance_valid(label) and label.is_visible_in_tree()
			check(shown,"Centered planet retains name %d/%d %s" % [seed_value,planet.index,planet.type])
			if planet.index==0:
				check(not map.defense_effects.home_panel.visible,"Homeworld does not pop back into boxed HUD")
				await capture("home-%d" % seed_value)
			if planet.type=="gas_giant":
				await capture("gas-%d-%d" % [seed_value,planet.index])
			camera.pan_screen(camera.unproject_position(body.global_position),Vector2(map.size.x*0.12,map.size.y*0.60))
			for i in range(4): await process_frame
			map._process(0.35)
			label=chart.labels.get(planet.index)
			shown=is_instance_valid(label) and label.is_visible_in_tree()
			var center:Vector2=camera.unproject_position(body.global_position)
			var body_box:Rect2=chart._sphere_box(camera,body.global_position,float(body.get_meta("radius",planet.radius*1.5)))
			if Rect2(Vector2(24,60),map.size-Vector2(48,120)).intersects(body_box):
				check(shown,"Edge planet retains name %d/%d %s at %s" % [seed_value,planet.index,planet.type,center])
				if shown and planet.index==0: await capture("home-edge-%d" % seed_value)
				if shown and planet.type=="gas_giant": await capture("gas-edge-%d-%d" % [seed_value,planet.index])
		host.free()
		await process_frame
	print("Chart persistence probe: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
