extends RefCounted
## Weathered material treatment limited to the procedural valley prototype.
const SurfaceShader=preload("res://scripts/prototypes/planetary_valley_structure.gdshader")
const PlatesColor=preload("res://third_party/ambientcg/metalplates017a/panel_colour.webp")
const PlatesNormal=preload("res://third_party/ambientcg/metalplates017a/panel_normal.webp")
const PlatesOrm=preload("res://third_party/ambientcg/metalplates017a/panel_orm.webp")
const StoneColor=preload("res://third_party/valley_polyhaven/rocky_trail_diff.jpg")
const StoneNormal=preload("res://third_party/valley_polyhaven/rocky_trail_normal.jpg")

static func material(color:Color,source:Texture2D=null,metal:float=.30,rough:float=.76,concrete:=false)->ShaderMaterial:
	var out:=ShaderMaterial.new()
	out.shader=SurfaceShader
	out.set_shader_parameter("base_color",color)
	if source!=null:out.set_shader_parameter("original_albedo",source)
	out.set_shader_parameter("detail_color",StoneColor if concrete else PlatesColor)
	out.set_shader_parameter("detail_normal",StoneNormal if concrete else PlatesNormal)
	out.set_shader_parameter("detail_orm",PlatesOrm)
	out.set_shader_parameter("metal",metal)
	out.set_shader_parameter("rough",rough)
	out.set_shader_parameter("concrete",1.0 if concrete else 0.0)
	out.set_shader_parameter("weather",.46 if concrete else .29)
	out.set_shader_parameter("detail_scale",.83 if concrete else .49)
	return out

static func _weathered(source:BaseMaterial3D)->Material:
	# Leave alpha, decals and emissive signal lights with their authored shaders.
	if source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.emission_enabled:
		return source
	var color:=source.albedo_color
	var tint:=Color(.76,.80,.82) if source.albedo_texture!=null else Color(.82,.85,.85)
	color*=tint
	color.a=1.0
	return material(color,source.albedo_texture,maxf(.19,source.metallic),clampf(source.roughness,.64,.91),source.albedo_texture==null)

static func restyle(node:Node,cache:Dictionary={})->void:
	if node is MeshInstance3D and node.mesh!=null:
		if node.material_override is BaseMaterial3D:
			var mat:BaseMaterial3D=node.material_override
			if not cache.has(mat):cache[mat]=_weathered(mat)
			node.material_override=cache[mat]
		elif node.material_override==null:
			for i in node.mesh.get_surface_count():
				var source:Material=node.get_active_material(i)
				if source is BaseMaterial3D:
					if not cache.has(source):cache[source]=_weathered(source)
					node.set_surface_override_material(i,cache[source])
	for child in node.get_children():restyle(child,cache)
