extends RefCounted
## Reuse original imported GLTF meshes, normalized to the existing battlefield scale.
## Every part retains its authored texture/material and local transform; instancing remains bounded.
const ROOT := "res://third_party/quaternius_valley/glTF/"
const CutawayScatter = preload("res://scripts/prototypes/planetary_valley_scatter.gdshader")


static func _cutaway_material(source: StandardMaterial3D) -> ShaderMaterial:
	# The imported nature kit uses opaque or alpha-masked, double-sided PBR.
	# Keep its source atlas, normals, cutout threshold and tint on the batch.
	var mat := ShaderMaterial.new()
	mat.shader = CutawayScatter
	mat.set_shader_parameter("original_albedo", source.albedo_texture)
	mat.set_shader_parameter("base_color", source.albedo_color)
	mat.set_shader_parameter("has_normal", source.normal_enabled)
	if source.normal_enabled: mat.set_shader_parameter("original_normal", source.normal_texture)
	mat.set_shader_parameter("normal_scale", source.normal_scale)
	mat.set_shader_parameter("alpha_cutoff", source.alpha_scissor_threshold if source.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.0)
	mat.set_shader_parameter("roughness", source.roughness)
	mat.set_shader_parameter("metallic", source.metallic)
	mat.set_shader_parameter("specular", source.metallic_specular)
	if source.emission_enabled:
		mat.set_shader_parameter("emission_color", Vector3(source.emission.r, source.emission.g, source.emission.b) * source.emission_energy_multiplier)
	return mat


static func _gather(node:Node,parents:Transform3D,out:Array[Dictionary])->void:
	var at:=parents
	if node is Node3D: at=parents*(node as Node3D).transform
	if node is MeshInstance3D:
		var instance:=node as MeshInstance3D
		if instance.mesh!=null:
			var parts:Array[Material]=[]
			for i in instance.mesh.get_surface_count():
				var material:=instance.get_surface_override_material(i)
				if material==null: material=instance.mesh.surface_get_material(i)
				parts.append(material)
			out.append({"mesh":instance.mesh,"transform":at,"materials":parts})
	for child in node.get_children(): _gather(child,at,out)


static func batch(parent:Node3D,label:String,asset:String,transforms:Array[Transform3D],size:float,normalize_height:bool,tint:Color,shadows:bool,glow:=false,geology:ShaderMaterial=null)->void:
	if transforms.is_empty(): return
	var parts:Array[Dictionary]=[]
	if asset.begins_with("res://"):
		var imported:=load(asset) as Mesh
		if imported!=null:
			var materials:Array[Material]=[]
			for i in imported.get_surface_count():materials.append(imported.surface_get_material(i))
			parts.append({"mesh":imported,"transform":Transform3D.IDENTITY,"materials":materials})
	else:
		var packed:=load(ROOT+asset+".gltf") as PackedScene
		if packed!=null:
			var root:=packed.instantiate()
			_gather(root,Transform3D.IDENTITY,parts)
			root.free()
	if parts.is_empty():
		push_error("No meshes in "+asset)
		return
	var lo:=Vector3.ONE*INF
	var hi:=-Vector3.ONE*INF
	for part in parts:
		var mesh:Mesh=part.mesh
		var b:=mesh.get_aabb()
		var t:Transform3D=part.transform
		for i in 8:
			var v:=t*b.get_endpoint(i)
			lo=lo.min(v);hi=hi.max(v)
	var span:=hi-lo
	var scale:=size/maxf(span.y if normalize_height else maxf(span.x,span.z),.01)
	var center:=Vector3((lo.x+hi.x)*.5,lo.y,(lo.z+hi.z)*.5)
	var norm:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale),-center*scale)
	# Real lower vertices provide support contacts even with off-centre pivots.
	var contacts:Dictionary={}
	for p in parts:
		var mesh:Mesh=p.mesh
		var local:Transform3D=norm*p.transform
		for si in mesh.get_surface_count():
			var array:=mesh.surface_get_arrays(si)
			var verts:PackedVector3Array=array[Mesh.ARRAY_VERTEX]
			for vertex in verts:
				var v:=local*vertex
				if v.y>size*.15:continue
				var key:=Vector2i(floori(v.x/maxf(span.x*scale*.20,.015)),floori(v.z/maxf(span.z*scale*.20,.015)))
				if not contacts.has(key) or v.y<contacts[key].y:contacts[key]=v
	var grounded:Array[Transform3D]=[]
	for src in transforms:
		var t:=src
		if not normalize_height and geology==null:
			var x:=src.origin.x;var z:=src.origin.z
			var dx:float=parent.height_at(x+.3,z)-parent.height_at(x-.3,z)
			var dz:float=parent.height_at(x,z+.3)-parent.height_at(x,z-.3)
			var n:=Vector3(-dx/.6,1,-dz/.6).normalized()
			t.basis=Basis(Quaternion(Vector3.UP,n))*src.basis
		var gap:=INF
		for v in contacts.values():
			var p3:Vector3=t*Vector3(v)
			gap=minf(gap,p3.y-parent.height_at(p3.x,p3.z))
		if gap!=INF:
			if geology!=null:
				# Keep cliff strata upright, embedded into the slope rather than
				# lifting the entire mass to its highest support point.
				t.origin.y=minf(t.origin.y,t.origin.y-gap-.18)
			else: t.origin.y-=gap+.08
		grounded.append(t)
	transforms=grounded
	for i in parts.size():
		var part:=parts[i]
		var mesh:Mesh=part.mesh.duplicate()
		for si in mesh.get_surface_count():
			var material:Material=part.materials[si]
			if geology!=null:
				mesh.surface_set_material(si,geology)
			elif material is StandardMaterial3D:
				var mat:=material.duplicate() as StandardMaterial3D
				mat.albedo_color*=tint
				if glow:
					mat.emission_enabled=true
					mat.emission=Color("4e8ea3")
					mat.emission_energy_multiplier=.18
				mesh.surface_set_material(si,_cutaway_material(mat))
			elif material!=null:
				mesh.surface_set_material(si,material)
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=mesh
		mm.instance_count=transforms.size()
		var local:Transform3D=norm*part.transform
		var placements:Array[Transform3D]=[]
		for j in transforms.size():
			var placed:=transforms[j]*local
			mm.set_instance_transform(j,placed)
			placements.append(placed)
		var instance:=MultiMeshInstance3D.new()
		instance.name="%s_%s_%d"%[label,asset.get_file().get_basename(),i]
		instance.multimesh=mm
		# Keep compact source transforms for diagnostics; headless Godot has no GPU
		# MultiMesh readback and returns identity for every instance.
		instance.set_meta("grounding_transforms",placements)
		instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)

# Instance repeated opaque parts inside a single static fortification. The
# original meshes and material overrides are reused, along with their exact
# grounded transforms. Keep each base separate for frustum culling.
static func batch_fortifications(parent: Node3D) -> void:
	var groups: Dictionary = {}
	for node in parent.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or part.get_child_count() != 0 or not part.is_visible_in_tree():
			continue
		var materials: Array[Material] = []
		var opaque := true
		for i in part.mesh.get_surface_count():
			var material := part.get_active_material(i)
			if material is BaseMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				opaque = false
			materials.append(material)
		if not opaque:
			continue
		var key := [part.mesh, materials, part.cast_shadow]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key in groups:
		var parts: Array = groups[key]
		if parts.size() < 2:
			continue
		var mesh: Mesh = key[0].duplicate()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, key[1][i])
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = parts.size()
		var placements: Array[Transform3D] = []
		for i in parts.size():
			var placed: Transform3D = parent.global_transform.affine_inverse() * parts[i].global_transform
			batch.set_instance_transform(i, placed)
			placements.append(placed)
		var instance := MultiMeshInstance3D.new()
		instance.name = "FortificationBatch"
		instance.multimesh = batch
		instance.cast_shadow = key[2]
		instance.set_meta("grounding_transforms", placements)
		parent.add_child(instance, true)
		for part in parts:
			part.free()