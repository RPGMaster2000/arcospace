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
# Exhaust the original window independently of the block index. Compare both
# gap and grade, including equal distances at joins and the two road ends.
func check_road_index(field: Node3D) -> void:
	for lane in 3:
		var points: PackedVector3Array = field.samples[lane]
		for x in range(-85, 86, 5):
			var lo := 0
			while lo + 2 < points.size() and points[lo + 1].x < x: lo += 1
			for z in [-33, -14, -3, 0, 7, 16, 29]:
				var at := Vector2(x, z)
				var expected := Vector2(INF, 0)
				for j in range(maxi(0, lo - 22), mini(points.size() - 1, lo + 23)):
					var a := Vector2(points[j].x, points[j].z)
					var b := Vector2(points[j+1].x, points[j+1].z)
					var t := clampf((at-a).dot(b-a) / maxf((b-a).length_squared(), .0001), 0, 1)
					var gap := at.distance_to(a.lerp(b, t))
					if gap < expected.x:
						expected = Vector2(gap, lerpf(points[j].y, points[j+1].y, t) - .12)
				check(field._route_nearest(x, z, lane) == expected, "Exact road gap and grade at %s" % at)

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
	var animated_checked:=false
	for seed_id in [42,1043,57031,42]:
		var scene=spawn_map(seed_id,Environments.VALLEY_TRIAL)
		await process_frame
		await process_frame
		var field=scene.terrain.valley
		check_road_index(field)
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
				if Occlusion.ground_clearance(field,old_pose.origin)<0.0:
					reproduced_inside+=1
					var old_targets:Array[Vector3]=[]
					for side in ["player","enemy"]:
						var target:=Occlusion.formation_target(scene.groups[lane][side])
						if target.w>0.0: old_targets.append(Vector3(target.x,target.y,target.z))
					if not animated_checked and not Occlusion.sight_clear(field,old_pose.origin,old_targets):
						verify_animated_occlusion(tactical,field,old_pose,lane)
						animated_checked=true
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
	# Test the Android presentation path explicitly on desktop headless.
	root.size=Vector2i(1608,720)
	var normal=spawn_map(42,Environments.VALLEY_TRIAL)
	await process_frame
	var desktop_signature=model_signature(normal)
	check(not normal.tactical.engagement_focused and normal.tactical.zoom==1.0,"Desktop starts in original overview")
	normal.free()
	var mobile=Assault.instantiate()
	mobile.environment_index=Environments.VALLEY_TRIAL
	mobile.assault_seed=42
	mobile.mobile_engagement_view=true
	root.add_child(mobile)
	await process_frame
	await process_frame
	check(mobile.tactical.engagement_focused and mobile.tactical.engagement_lane==1 and mobile.tactical.zoom>=2.7,"Phone starts on selected central engagement")
	check(model_signature(mobile)==desktop_signature,"Mobile camera and visual scaling do not change game state, hand or RNG")
	check(mobile.groups[1].player.get_child(0).scale.x>1.45 and mobile.groups[1].enemy.get_child(0).scale.x>1.45,"Both factions have larger presentation meshes")
	for lane in 3:
		mobile.lane_buttons[lane].pressed.emit()
		mobile.tactical.update_view(1.0)
		check(mobile.selected==lane and mobile.tactical.engagement_lane==lane,"Actual lane control selects and frames its fight")
		var midpoint:Vector3=mobile.groups[lane].player.global_position.lerp(mobile.groups[lane].enemy.global_position,.5)
		var scale:Vector2=mobile.map_container.size/mobile.camera.get_viewport().get_visible_rect().size
		var point:Vector2=mobile.camera.unproject_position(midpoint)*scale
		check(point.distance_to(mobile.tactical.safe_area.get_center())<2.0,"Mobile broadside preserves exact engagement midpoint")
		for side in ["player","enemy"]:
			for i in 6:
				var unit:Node3D=mobile.groups[lane][side].get_child(i)
				if not unit.visible: continue
				var rover := unit.get_node_or_null("RoverVisual") as Node3D
				check(rover != null,"Procedural valley uses the derived rover asset instead of boxes")
				if rover != null:
					var meshes := rover.find_children("*", "MeshInstance3D", true, false)
					if rover is MeshInstance3D: meshes.append(rover)
					check(meshes.size()==1,"Rover uses a single static mesh")
					if meshes.size()==1:
						var mesh: Mesh = meshes[0].mesh
						check(mesh.get_surface_count()==1 and mesh.surface_get_array_index_len(0)/3<=1700,"One surface, bounded mobile triangle budget")
						check(mesh.get_aabb().size.x<.72 and mesh.get_aabb().size.z<.64,"Vehicle fits original formation spacing")
						var palette:StandardMaterial3D=meshes[0].material_override
						check(palette.albedo_texture.get_size()==Vector2(64,64),"Rover AO and faction paint share one bounded atlas")
						var uv:PackedVector2Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
						var y_min:=1.0;var y_max:=0.0
						for sample in uv:
							y_min=minf(y_min,sample.y);y_max=maxf(y_max,sample.y)
						check(y_max-y_min>.15 and (y_min>.5 if side=="player" else y_max<.5),"Baked cavity levels vary without spilling into the opposite faction palette")
				var projected:Vector2=mobile.camera.unproject_position(unit.global_position+Vector3.UP*.8)*scale
				check(mobile.tactical.safe_area.grow(-6).has_point(projected),"Visible unit fits playfield between persistent HUD regions")
		check(Occlusion.ground_clearance(mobile.terrain.valley,mobile.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"Close-up never penetrates terrain")
		for j in 3:
			for side in ["player","enemy"]:
				var group: Node3D = mobile.groups[j][side]
				var ribbon := group.get_node("FormationOutline") as MeshInstance3D
				check(ribbon.visible == (j==lane),"Only selected formation pair has a ground outline")
				if j == lane:
					var mesh: Mesh = ribbon.mesh
					mobile.FormationVisuals.update_outline(group, mobile.terrain.valley, true)
					check(ribbon.mesh == mesh, "Static formations reuse their projected outline")
					var unit: Node3D = group.get_child(0)
					var pose := unit.transform
					unit.position.z += 0.25
					mobile.FormationVisuals.update_outline(group, mobile.terrain.valley, true)
					check(ribbon.mesh != mesh, "Movement invalidates projected geometry")
					unit.transform = pose
					mobile.FormationVisuals.update_outline(group, mobile.terrain.valley, true)
				if j==lane and ribbon.mesh!=null:
					var points:PackedVector3Array=ribbon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
					check(not points.is_empty() and points.size()<360,"Ground-conforming ribbon has a bounded mesh")
					for point3 in points:
						var at:Vector3=mobile.terrain.valley.to_local(group.to_global(point3))
						check(absf(at.y-mobile.terrain.valley.height_at(at.x,at.z)-.095)<.003,"Outline follows actual terrain height")

	# Switch through a moving camera with normal motion. Keep the requested
	# lane in focus and never traverse the heightfield while easing.
	Prefs.set_ui_motion(1)
	mobile.lane_buttons[0].pressed.emit()
	var start:Vector3=mobile.tactical.focus
	mobile.tactical.update_view(1.0/60.0)
	check(mobile.tactical.focus.distance_to(start)>.01 and mobile.tactical.focus.distance_to(mobile.tactical.engagement_target)>.01,"Lane transition eases instead of snapping")
	for frame in 60:
		mobile.tactical.update_view(1.0/60.0)
		check(Occlusion.ground_clearance(mobile.terrain.valley,mobile.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"Normal-motion lane switch stays clear of terrain")
	check(mobile.tactical.focus.distance_to(mobile.tactical.engagement_target)<.01,"Normal-motion camera settles at true engagement midpoint")
	Prefs.set_ui_motion(0)
	mobile.lane_buttons[2].pressed.emit()
	mobile.tactical.update_view(1.0)
	mobile.overview_button.pressed.emit()
	mobile.tactical.update_view(1.0)
	check(not mobile.tactical.engagement_focused and mobile.tactical.zoom==1.0,"Overview control restores full map")
	mobile.overview_button.pressed.emit()
	mobile.tactical.update_view(1.0)
	check(mobile.tactical.engagement_focused and mobile.selected==2,"Overview control returns to selected lane without changing target")
	mobile.tactical.zoom_by(.3)
	mobile.tactical.update_view(1.0)
	check(not mobile.tactical.engagement_focused,"Pinch/zoom-out relinquishes engagement focus")
	# Optional long-lens profile on the real terrain, independent of model and picking.
	mobile.lane_buttons[1].pressed.emit()
	mobile.isometric_button.pressed.emit()
	mobile.tactical.update_view(1.0)
	check(mobile.tactical.isometric_view and is_equal_approx(mobile.camera.fov,mobile.tactical.ISO_FOV),"ISO toggle selects the near-isometric long lens")
	await process_frame
	var climate:Node3D=mobile.daylight_controller
	check(climate.lens_haze_offset>10.0 and is_equal_approx(climate.environment.fog_depth_end-climate.environment.fog_depth_begin,87.0),"Long lens shifts fog range instead of washing out foreground")
	var iso_midpoint:Vector3=mobile.groups[1].player.global_position.lerp(mobile.groups[1].enemy.global_position,.5)
	var iso_scale:Vector2=mobile.map_container.size/mobile.camera.get_viewport().get_visible_rect().size
	check((mobile.camera.unproject_position(iso_midpoint)*iso_scale).distance_to(mobile.tactical.safe_area.get_center())<2.0,"ISO camera preserves safe-area engagement midpoint")
	check(Occlusion.ground_clearance(mobile.terrain.valley,mobile.camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"ISO camera remains outside terrain")
	check(model_signature(mobile)==desktop_signature,"ISO toggle does not change model or RNG")
	mobile.overview_button.pressed.emit()
	mobile.tactical.update_view(1.0)
	check(mobile.tactical.isometric_view and not mobile.tactical.engagement_focused and mobile.tactical.zoom==1.0,"ISO has an independent map overview")
	mobile.isometric_button.pressed.emit()
	mobile.tactical.update_view(1.0)
	check(not mobile.tactical.isometric_view and is_equal_approx(mobile.camera.fov,mobile.tactical.CANYON_FOV),"ISO off restores existing camera projection")
	await process_frame
	check(is_zero_approx(climate.lens_haze_offset) and is_equal_approx(climate.environment.fog_depth_begin,33.0) and is_equal_approx(climate.environment.fog_depth_end,120.0),"Perspective restores original atmosphere")
	mobile.free()
	await process_frame
	check(animated_checked,"Animated regression exercised a previously obstructed camera")
	check(reproduced_inside>0,"Original orbit actually penetrates terrain on tested seeds (reproduced %d poses)"%reproduced_inside)
	print("Prevented camera-inside-terrain poses: ",reproduced_inside)
	print("Planetary Valley Preview: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)


# Normal motion (not just settled reduced-motion fixtures), on the actual
# procedural heightfield and formation targets used by the game.
func verify_animated_occlusion(tactical, field: Node3D, unsafe: Transform3D, lane: int) -> void:
	var camera: Camera3D=tactical.camera
	var original:Transform3D=camera.global_transform
	var cut=tactical.occlusion
	cut.reset()
	camera.global_transform=unsafe
	cut.update(camera,field,tactical.groups,lane,true,.05,false)
	check(cut.strength>.10 and cut.strength<.20,"Reveal starts with an eased quarter-duration ramp, not an abrupt linear cut")
	check(cut.land.x>0.0 or cut.land.y>0.0,"Actual buried camera triggers a terrain obstruction")
	check(cut.land.x<.20 and cut.land.y<.20,"Terrain obstruction starts feathered, not binary")
	for i in 3: cut.update(camera,field,tactical.groups,lane,true,.05,false)
	check(is_equal_approx(cut.strength,1.0),"Full reveal within 200ms")
	var blocked_land:Vector2=cut.land
	check(maxf(blocked_land.x,blocked_land.y)>.99,"Obstructed terrain eventually completely reveals the formation")
	cut.update(camera,field,tactical.groups,lane,false,.10,false)
	check(cut.strength>.85 and cut.strength<1.0,"Restoration begins gently")
	for i in 4: cut.update(camera,field,tactical.groups,lane,false,.10,false)
	check(cut.strength<.001,"Restoration completes in 500ms")
	camera.global_transform=original
	cut.reset()
	# Exercise 60 Hz corrections while the user changes yaw and pitch.
	Prefs.set_ui_motion(1)
	for angle in [-150.0,-90.0,-30.0,30.0,90.0,150.0]:
		tactical.yaw=angle
		for i in 8:
			tactical.update_view(1.0/60.0)
			check(Occlusion.ground_clearance(field,camera.global_position)>=Occlusion.CAMERA_CLEARANCE-.001,"Animated camera never traverses terrain while correcting orbit")
	Prefs.set_ui_motion(0)
	cut.reset()
