extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Climate=preload("res://scripts/prototypes/planetary_valley_atmosphere.gd")
const Themes=preload("res://scripts/prototypes/planetary_valley_themes.gd")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func signature(scene:Control)->Array:
	return [scene.model.lane_views(),scene.model.shared.duplicate(true),scene.model.rng.state,scene.model.hands.player.cards.map(func(card):return card.card_name)]
func make(index:int)->Control:
	var host=Assault.instantiate()
	host.environment_index=index;host.assault_seed=42
	root.add_child(host)
	return host
func run():
	root.size=Vector2i(1280,720)
	Prefs.set_skip_cinematics(true);Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
	var phases:Dictionary={}
	for i in range(1,35):
		var a:=Climate.seeded_phase(i)
		check(a==Climate.seeded_phase(i) and a in [0,1,2],"Deterministic bounded daylight")
		phases[a]=true
	check(phases.size()==3,"All day phases are reachable")
	for index in range(7,13):
		var scene:=make(index)
		await process_frame
		var field:Node3D=scene.terrain.valley
		var c:Node3D=scene.daylight_controller
		var before:=signature(scene)
		var grid:PackedFloat32Array=field.height_grid.duplicate()
		var base_nodes:int=c.get_child_count()
		check(c.phase==Climate.seeded_phase(42),"Seeded default")
		check(is_instance_valid(scene.daylight_button),"Local prototype can cycle daylight")
		var prior:int=c.phase
		scene.daylight_button.pressed.emit()
		check(c.phase==(prior+1)%3 and signature(scene)==before,"Actual UI control cycles daylight")
		var dirs:Array[Vector3]=[]
		for i in 3:
			scene.set_daylight(i)
			dirs.append(c.sun.rotation_degrees)
			check(c.phase==i and scene.daylight_button.text.ends_with(Climate.NAMES[i].to_upper()),"Live daylight control")
			check(signature(scene)==before and field.height_grid==grid and c.get_child_count()==base_nodes,"No model, RNG, terrain or effect count change")
			check(not c.environment.volumetric_fog_enabled,"No expensive volumetrics")
			check(c.environment.ambient_light_energy>.2 and c.sun.light_energy>.5,"Readable lighting floor")
			check(c.environment.fog_enabled==(c.biome!=4),"Airless moon has no atmosphere")
		check(absf(dirs[0].y-dirs[2].y)>90.0 and dirs[1].x<dirs[0].x-20.0,"Real changing sun direction and elevation")
		var count:=0
		for e in c.emitters:
			count+=e.amount
			check(not e.emitting and not e.visible,"Reduced Motion stops local particles")
		check(count<=180 and c.mist_materials.size()<=6,"Strict mobile effect budget")
		for m in c.mist_materials:check(m.get_shader_parameter("motion")==0.0,"Reduced Motion stops mist animation")
		if c.biome==4:
			check(c.emitters.is_empty() and c.mist_materials.is_empty(),"No weather on moon")
		else:
			Prefs.set_ui_motion(1)
			for e in c.emitters:check(e.emitting and e.visible,"Motion toggle enables environmental particles")
			Prefs.set_battle_vfx(false)
			for e in c.emitters:check(not e.emitting and not e.visible,"VFX toggle disables particles")
			for n in c.get_children():
				if n is MeshInstance3D:check(not n.visible,"VFX toggle disables mist sheets")
			Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
		scene.free();await process_frame
	var stock:=make(3)
	await process_frame
	check(not is_instance_valid(stock.daylight_controller) and not is_instance_valid(stock.daylight_button),"Original battle remains unchanged")
	stock.free()
	print("Planetary Valley Atmosphere: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
