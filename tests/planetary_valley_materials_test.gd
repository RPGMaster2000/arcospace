extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Themes=preload("res://scripts/prototypes/planetary_valley_themes.gd")
const Environments=preload("res://scripts/prototypes/planetary_environments.gd")
const TerrainShader=preload("res://scripts/prototypes/planetary_valley_terrain.gdshader")
const StructureShader=preload("res://scripts/prototypes/planetary_valley_structure.gdshader")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func count_structure_materials(node:Node)->Vector2i:
	var result:=Vector2i.ZERO
	if node is MeshInstance3D and node.mesh!=null:
		for i in node.mesh.get_surface_count():
			var m:Material=node.get_active_material(i)
			if m is ShaderMaterial and m.shader==StructureShader:
				result.x+=1
				if m.get_shader_parameter("original_albedo") is Texture2D:result.y+=1
	for child in node.get_children():result+=count_structure_materials(child)
	return result
func run():
	root.size=Vector2i(1280,720)
	# Exact matching normal texture resources exist; the fallback is not used.
	for theme in range(6):
		var profile:=Themes.profile(theme)
		for key in ["ground","rock","trail"]:
			var n:=Themes.normal_for(profile,key)
			check(n!=null and n.resource_path.ends_with(str(profile[key])+"_normal.jpg"),"Matching publisher normal map, "+str(profile[key]))
			if n!=null:check(n.get_width()<=512 and n.get_height()<=512,"Bounded normal map size")
		check(float(profile.normal_strength)>.1 and float(profile.normal_strength)<.65,"Controlled normal intensity")
	for index in [7,8,9,10,11,12]:
		var scene=Assault.instantiate()
		scene.environment_index=index;scene.assault_seed=42
		root.add_child(scene)
		await process_frame
		var field:Node3D=scene.terrain.valley
		var ground:MeshInstance3D=field.get_node("SculptedLiteTerrain")
		var mat:=ground.material_override as ShaderMaterial
		check(mat!=null and mat.shader==TerrainShader,"Terrain uses the preview PBR shader")
		for pair in [["grass_normal","ground"],["rock_normal","rock"],["trail_normal","trail"]]:
			var tex:Texture2D=mat.get_shader_parameter(pair[0])
			check(tex!=null and tex.resource_path.ends_with(str(field.landscape[pair[1]])+"_normal.jpg"),"Material binds correct normal map")
		check(field.road_mats[1].normal_enabled and is_instance_valid(field.road_mats[1].normal_texture),"Original road material has subtle micro-normal detail")
		var count:=count_structure_materials(field.get_node("TerminalBases"))
		check(count.x>30 and count.y>8,"Weathered architecture preserves imported source atlases")
		scene.free()
		await process_frame
	var stock=Assault.instantiate()
	stock.environment_index=3;stock.assault_seed=42
	root.add_child(stock);await process_frame
	check(not is_instance_valid(stock.terrain.valley),"Ordinary gameplay keeps original map")
	check(count_structure_materials(stock.terrain)==Vector2i.ZERO,"Original scene materials are not replaced")
	stock.free()
	print("Planetary Valley Materials: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
