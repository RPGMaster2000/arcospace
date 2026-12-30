extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Climate=preload("res://scripts/prototypes/planetary_valley_atmosphere.gd")
const Themes=preload("res://scripts/prototypes/planetary_valley_themes.gd")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
const MobileQuality=preload("res://resources/planetary_valley_mobile.tres")
const Options=preload("res://scripts/prototypes/planetary_valley_launch_options.gd")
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
func make(index:int,quality:Resource=null,shadows:int=Options.Shadows.REALTIME,light:int=-1)->Control:
	var host=Assault.instantiate()
	host.environment_index=index;host.assault_seed=42
	host.valley_quality=quality
	host.valley_shadow_override=shadows
	host.daylight_override=light
	root.add_child(host)
	return host
# Compare actual transforms of every opaque fortification mesh before and
# after batching, including nonuniform scales and imported local offsets.
func fortification_parts(field:Node3D)->Array[Transform3D]:
	var result:Array[Transform3D]=[]
	for base in field.get_node("TerminalBases").get_children():
		var walls:Node3D=base.get_node("ModularFortifications")
		for part in walls.find_children("*","MeshInstance3D",true,false):
			if part.is_visible_in_tree() and part.mesh!=null:result.append(part.global_transform)
		for part in walls.find_children("*","MultiMeshInstance3D",true,false):
			for placed in part.get_meta("grounding_transforms"):
				result.append(part.global_transform*placed)
	return result

func same_parts(expected:Array[Transform3D],actual:Array[Transform3D])->bool:
	if expected.size()!=actual.size():return false
	var remaining:=actual.duplicate()
	for t in expected:
		var index:=remaining.find_custom(func(candidate):return t.is_equal_approx(candidate))
		if index<0:return false
		remaining.remove_at(index)
	return remaining.is_empty()

func scatter_transforms(field:Node3D)->Dictionary:
	var result:Dictionary={}
	for part in field.get_children():
		if part is MultiMeshInstance3D:result[part.name]=part.get_meta("grounding_transforms")
	return result

func run():
	root.size=Vector2i(1280,720)
	Prefs.set_skip_cinematics(true);Prefs.set_battle_vfx(true);Prefs.set_ui_motion(0)
	var phases:Dictionary={}
	for i in range(1,35):
		var a:=Climate.seeded_phase(i)
		check(a==Climate.seeded_phase(i) and a in [0,1,2],"Deterministic bounded daylight")
		phases[a]=true
	check(phases.size()==3,"All day phases are reachable")
	for seed_value in [1,42,12345]:
		for theme in 6:
			var base:Dictionary=Themes.profile(theme)
			var morning:=Climate.recipe(seed_value,theme,base,0)
			var day:=Climate.recipe(seed_value,theme,base,1)
			var dusk:=Climate.recipe(seed_value,theme,base,2)
			check(morning.phase==0 and day.phase==1 and dusk.phase==2,"Each seed and biome supports all three choices")
			check(day.pitch < -60.0 and day.pitch > -72.0 and morning.yaw < day.yaw and day.yaw < dusk.yaw,"Post-noon day is angled, not overhead; ordered sun bearings")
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
		scene.tactical.update_view(0.0)
		var screen_right:Vector3=scene.camera.global_basis.x
		screen_right.y=0.0
		screen_right=screen_right.normalized()
		for i in 3:
			scene.set_daylight(i)
			dirs.append(c.sun.rotation_degrees)
			if i in [0,2]:
				var bearing:Vector3=c.sun.global_basis.z
				bearing.y=0.0
				var expected_side:float=-1.0 if i==0 else 1.0
				check(bearing.normalized().dot(screen_right)*expected_side>.97,"Dawn and dusk illuminate from the initial screen left and right")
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
		var before_scatter:=scatter_transforms(field)
		var before_parts:=fortification_parts(field)
		var before_routes:Array=field.curves.map(func(curve):return curve.get_baked_points())
		scene.free();await process_frame
		var mobile_scene:=make(index,MobileQuality)
		await process_frame
		var mobile_field:Node3D=mobile_scene.terrain.valley
		var mobile_c:Node3D=mobile_scene.daylight_controller
		check(signature(mobile_scene)==before and mobile_field.height_grid==grid,"Mobile preset preserves model, RNG and exact terrain grid")
		check(mobile_field.curves.map(func(curve):return curve.get_baked_points())==before_routes,"Mobile preset preserves lane geometry")
		check(scatter_transforms(mobile_field)==before_scatter,"Mobile scatter preserves all seeded transforms")
		check(same_parts(before_parts,fortification_parts(mobile_field)),"Batching preserves all grounded fortification mesh transforms")
		for part in mobile_field.get_children():
			if part is MultiMeshInstance3D:
				check(part.multimesh.visible_instance_count==maxi(1,roundi(part.multimesh.instance_count*MobileQuality.scatter_density)),"Mobile scatter density uses same instanced geometry")
		var mobile_viewport:SubViewport=mobile_scene.camera.get_viewport()
		check(is_equal_approx(mobile_viewport.scaling_3d_scale,MobileQuality.render_scale),"Only the battle's 3D viewport is scaled")
		var quality = root.get_node("DisplayProfile").quality
		var previous_scale: int = quality.resolution_percent
		var original_size := mobile_viewport.size
		for percent in [50, 150]:
			quality.select_resolution(percent)
			check(is_equal_approx(mobile_viewport.scaling_3d_scale, percent / 100.0) and mobile_viewport.size == original_size
				and signature(mobile_scene) == before, "Manual global resolution reaches actual ground terrain without changing gameplay")
		quality.select_resolution(0)
		check(is_equal_approx(mobile_viewport.scaling_3d_scale, MobileQuality.render_scale), "Auto recovers authored ground budget")
		quality.select_resolution(previous_scale)
		check(is_equal_approx(mobile_c.sun.directional_shadow_max_distance,MobileQuality.shadow_distance) and mobile_c.sun.directional_shadow_mode==DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,"Mobile retains two bounded shadow cascades")
		check(mobile_field.get_node("SculptedLiteTerrain").material_override.get_shader_parameter("efficient_sampling"),"Mobile terrain omits negligible texture layers")
		check(mobile_c.mist_materials.size()==(0 if mobile_c.biome==4 else roundi(6*MobileQuality.atmosphere_density)),"Mobile mist budget")
		for e in mobile_c.emitters:
			check(e.amount==roundi([55,45,38,28,0,35][mobile_c.biome]*MobileQuality.atmosphere_density) and e.fixed_fps==16,"Mobile weather budget")
			check(not e.emitting and not e.visible,"Mobile respects Reduced Motion")
		mobile_scene.set_daylight(2)
		check(is_equal_approx(mobile_c.sun.directional_shadow_max_distance,MobileQuality.shadow_distance),"Daylight cycle preserves quality budget")
		mobile_scene.free();await process_frame
		if index==9:
			var baked:=make(index,MobileQuality,Options.Shadows.BAKED,1)
			await process_frame
			var b:Node3D=baked.daylight_controller
			var baked_field:Node3D=baked.terrain.valley
			check(b.phase==1 and b.phase_locked and not is_instance_valid(baked.daylight_button),"Baked day locks lighting and hides live selector")
			check(not b.sun.shadow_enabled and not baked._valley_shadow_atlas_override,"No realtime shadow map or global atlas override")
			check(b.baked_result.casters>0 and b.baked_result.shaded_pixels>0,"Generated terrain and actual static assets produce a populated mask")
			check(b.baked_result.checkpoint_casters>0,"Actual sibling checkpoint and roadside meshes contribute to the static mask")
			check(baked_field.get_node("SculptedLiteTerrain").material_override.get_shader_parameter("baked_shadow_enabled"),"Actual terrain uses baked shading")
			check(signature(baked)==before and baked_field.height_grid==grid and scatter_transforms(baked_field)==before_scatter,"Baking never mutates terrain, scatter, model or RNG")
			var image:PackedByteArray=b.baked_result.image.get_data()
			var rotation:Vector3=b.sun.rotation_degrees
			baked.set_daylight(2);b.set_phase(0)
			check(b.phase==1 and b.sun.rotation_degrees==rotation and b.baked_result.image.get_data()==image,"Neither live API nor direct phase call rebakes lighting")
			for group in baked.groups:
				check(group.player.has_node("BakedContactShadows"),"Moving formation has a contact-shadow batch")
			baked.free();await process_frame
	var stock:=make(3,MobileQuality)
	await process_frame
	check(not is_instance_valid(stock.daylight_controller) and not is_instance_valid(stock.daylight_button),"Original battle remains unchanged")
	check(is_equal_approx(stock.camera.get_viewport().scaling_3d_scale,1.0),"Stock presets ignore valley quality")
	stock.free()
	print("Planetary Valley Atmosphere: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
