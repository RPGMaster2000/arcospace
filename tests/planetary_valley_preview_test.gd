extends SceneTree
const Assault = preload("res://scenes/prototypes/planetary_assault.tscn")
const Environments = preload("res://scripts/prototypes/planetary_environments.gd")
const Occlusion = preload("res://scripts/prototypes/planetary_camera_occlusion.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
var checks:=0
var failures:=0
func _initialize(): run.call_deferred()
func check(ok:bool, message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func spawn_map(seed_id:int,index:int):
	var scene=Assault.instantiate()
	scene.environment_index=index
	scene.assault_seed=seed_id
	root.add_child(scene)
	return scene
func model_signature(scene:Control)->Array:
	return [scene.model.lane_views(),scene.model.shared.duplicate(true),scene.model.rng.state,scene.model.hands.player.cards.map(func(card):return card.card_name)]
func run():
	root.size=Vector2i(1280,720)
	Prefs.set_ui_motion(0)
	var stock=spawn_map(42,3)
	await process_frame
	var baseline=model_signature(stock)
	stock.free()
	var original:=PackedVector3Array()
	var grid:=PackedFloat32Array()
	var reproduced_inside:=0
	for seed_id in [42,1043,57031,42]:
		var scene=spawn_map(seed_id,Environments.VALLEY_TRIAL)
		await process_frame
		await process_frame
		var field=scene.terrain.valley
		check(is_instance_valid(field),"Valley trial is a separate generated map")
		check(scene.terrain.curves.size()==3 and scene.terrain.checkpoints.size()==3,"Three routes and checkpoint arrays")
		check(field.tree_count>200 and field.rock_count>60,"Bounded scatter generated trees and stone")
		check(field.road_manager.get_child(0).get_segments().size()==field.road_segments and field.road_segments>15,"Road Generator produced extended connected segments")
		check(field.get_node("TerminalBases").get_child_count()==(2 if field.shared_terminal else 3),"Seed has distinct terminal bases or a shared campus")
		for lane in 3:
			var curve:Curve3D=scene.terrain.curves[lane]
			check(curve.get_baked_length()>41 and scene.terrain.checkpoints[lane].size()==3,"Lane has three checkpoints and adequate visual length")
			check(field.visual_curves[lane].get_baked_length()>curve.get_baked_length()+28 and field.visual_curves[lane].get_point_position(0).x<-75,"Visual access road extends far beyond combat start")
			for route:Curve3D in [curve,field.visual_curves[lane]]:
				var samples:=route.get_baked_points()
				var low_y:=INF
				var high_y:=-INF
				var maximum_grade:=0.0
				for i in samples.size():
					low_y=minf(low_y,samples[i].y)
					high_y=maxf(high_y,samples[i].y)
					if i>0:
						var delta:=samples[i]-samples[i-1]
						maximum_grade=maxf(maximum_grade,absf(delta.y)/maxf(.001,Vector2(delta.x,delta.z).length()))
				check(low_y>=-2.001 and high_y<=5.501 and maximum_grade<=.32, "Seed %d lane %d accessible road range %.2f..%.2f grade %.2f"%[seed_id,lane,low_y,high_y,maximum_grade])
			var endpoint:=curve.sample_baked(curve.get_baked_length())
			scene.tactical.engagement_focused=false
			scene.tactical.pan_offset=Vector2(endpoint.x+2.0,endpoint.z)
			scene.tactical.update_view(1.0)
			check(Vector2(scene.tactical.focus.x,scene.tactical.focus.z).distance_to(Vector2(endpoint.x,endpoint.z))<.05,"Manual camera can center terminal for each seeded lane")
			scene.tactical.focus_lane(lane)
			scene.tactical.update_view(1.0)
			var midpoint:Vector3=scene.groups[lane].player.global_position.lerp(scene.groups[lane].enemy.global_position,.5)
			var screen_point:Vector2=scene.camera.unproject_position(midpoint)*scene.map_container.size/scene.camera.get_viewport().get_visible_rect().size
			check(screen_point.distance_to(scene.tactical.safe_area.get_center())<2.0,"First confrontation remains centered in visible area across seeded elevation")
			# Reproduce the phone symptom using the original close-orbit pose
			# on the real heightfield. Every yaw must keep the actual lens safe.
			var tactical=scene.tactical
			tactical.zoom=2.8
			tactical.pitch=16.0
			tactical.update_view(1.0)
			var distance:=minf(scene.camera.size*.91/(2.0*tan(deg_to_rad(19.0))),62.0/tactical.displayed_zoom)
			for angle in [-150.0,-90.0,-30.0,30.0,90.0,150.0]:
				var old_pose:=Occlusion.orbit_pose(tactical.focus,angle,16.0,distance,tactical.safe_area.get_center()-tactical.size*.5,tactical.size.y,38.0)
				if Occlusion.ground_clearance(field,old_pose.origin)<0.0: reproduced_inside+=1
				tactical.yaw=angle
				tactical.update_view(1.0)
				check(Occlusion.ground_clearance(field,scene.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"Actual close-up camera stays above seed %d lane %d yaw %f" % [seed_id,lane,angle])
				var centered: Vector2=scene.camera.unproject_position(midpoint)*scene.map_container.size/scene.camera.get_viewport().get_visible_rect().size
				check(centered.distance_to(tactical.safe_area.get_center())<2.0,"Safety correction preserves exact engagement framing")
			var cut=tactical.occlusion
			var from:=scene.camera.global_position as Vector3
			for target in [cut.ally,cut.enemy]:
				var at:=Vector3(target.x,target.y,target.z)
				var axis:=(at-from).normalized()
				var center:=from.lerp(at,.50)
				var side:=axis.cross(Vector3.UP).normalized()
				var sight_targets:Array[Vector3]=[at]
				if Occlusion.sight_clear(field,from,sight_targets):
					check((cut.land.x if target==cut.ally else cut.land.y)==0.0,"Unobstructed road never receives a terrain cutaway")
				check(target.w>0.0 and cut.strength==1.0 and Occlusion.aperture(center,from,target)>.99,"Selected formation has a fully clear foreground aperture")
				check(Occlusion.aperture(at+axis*2.0,from,target)==0.0 and Occlusion.aperture(center+side*5.0,from,target)==0.0,"Behind-target and unrelated scenery remain opaque")
			tactical.reset_view()
			tactical.update_view(1.0)
			check(tactical.occlusion.strength==0.0,"Overview restores intact terrain immediately with reduced motion")

			for fraction in [.14,.28,.46,.57,.72,.88]:
				var p:=curve.sample_baked(curve.get_baked_length()*float(fraction))
				check(absf(field.height_at(p.x,p.z)-(p.y-.12))<.5,"Sculpted terrain follows route")
				check(scene.terrain.lane_at_ray(p+Vector3.UP*30,Vector3.DOWN)==lane,"Raised path is pickable")
		if seed_id==42:
			check(model_signature(scene)==baseline,"Landscape generation does not change initial rules, hand or battle RNG")
			if original.is_empty():
				original=scene.terrain.curves[0].get_baked_points()
				grid=field.height_grid.duplicate()
			else:
				check(original==scene.terrain.curves[0].get_baked_points() and grid==field.height_grid,"Same seed reproduces map exactly")
		else:
			check(original!=scene.terrain.curves[0].get_baked_points() and grid!=field.height_grid,"Different seed changes the terrain and route")
		scene.free()
		await process_frame
	check(reproduced_inside>0,"Original orbit actually penetrates terrain on tested seeds (reproduced %d poses)"%reproduced_inside)
	print("Prevented camera-inside-terrain poses: ",reproduced_inside)
	print("Planetary Valley Preview: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
