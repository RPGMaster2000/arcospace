extends SceneTree
const Assault = preload("res://scenes/prototypes/planetary_assault.tscn")
const Environments = preload("res://scripts/prototypes/planetary_environments.gd")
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
	for seed_id in [42,1043,57031,42]:
		var scene=spawn_map(seed_id,Environments.VALLEY_TRIAL)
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
	print("Planetary Valley Preview: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
