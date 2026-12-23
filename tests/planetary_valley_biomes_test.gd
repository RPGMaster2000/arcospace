extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Environments=preload("res://scripts/prototypes/planetary_environments.gd")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func spawn(index:int)->Control:
	var host=Assault.instantiate()
	host.environment_index=index
	host.assault_seed=42
	root.add_child(host)
	return host
func signature(scene:Control)->Array:
	return [scene.model.lane_views(),scene.model.shared.duplicate(true),scene.model.rng.state,scene.model.hands.player.cards.map(func(card):return card.card_name)]
func run():
	root.size=Vector2i(1280,720)
	Prefs.set_ui_motion(0)
	var stock:=spawn(3)
	await process_frame
	var baseline:=signature(stock)
	stock.free()
	for index in range(7,13):
		var scene:=spawn(index)
		await process_frame
		var field=scene.terrain.valley
		check(is_instance_valid(field),"Generated theme loads")
		check(field.theme_id==Environments.valley_theme(index),"Picker maps to correct planet biome")
		check(signature(scene)==baseline,"Biome never alters combat state or RNG")
		check(field.visual_curves.size()==3 and scene.terrain.checkpoints.size()==3,"Three separate route/checkpoint sets")
		var terminals:Node= field.get_node("TerminalBases")
		check(terminals.get_child_count()==2,"Shared installation retained alongside independent depot")
		for base in terminals.get_children():
			var walls:Node=base.get_node_or_null("ModularFortifications")
			check(is_instance_valid(walls) and walls.get_child_count()>8,"Every terminal has modular defensive scenery")
		check(field.rock_count>60,"Each biome scatters suitable stone")
		if field.theme_id in [0,3,5]: check(field.tree_count>50,"Suitable vegetation in life/ice biomes")
		elif field.theme_id==4:check(field.tree_count==0,"Airless moon grows no trees")
		else: check(field.tree_count<25,"Harsh biomes only sparse dead wood")
		for lane in 3:
			var curve:Curve3D=scene.terrain.curves[lane]
			for route:Curve3D in [curve,field.visual_curves[lane]]:
				var points:=route.get_baked_points()
				var valid:=true
				for i in points.size():
					valid=valid and points[i].y>=-2.001 and points[i].y<=5.501
					if i>0:
						var delta:=points[i]-points[i-1]
						valid=valid and absf(delta.y)<=.32*maxf(.001,Vector2(delta.x,delta.z).length())
				check(valid,"All biome road heights and slopes remain accessible")
			for fraction in [.18,.42,.67,.85]:
				var p:=curve.sample_baked(curve.get_baked_length()*float(fraction))
				check(scene.terrain.lane_at_ray(p+Vector3.UP*30,Vector3.DOWN)==lane,"Routes retain picking")
				check(absf(field.height_at(p.x,p.z)-(p.y-.12))<.55,"Terrain conforms to actual route")
		scene.free()
		await process_frame
	print("Planetary Valley Biomes: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
