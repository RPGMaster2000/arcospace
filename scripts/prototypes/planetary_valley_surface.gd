extends RefCounted
## Project the original Road Generator triangles and UVs onto the *actual* terrain
## triangles. Splitting at grid edges and diagonals makes offset constant even
## across steep slopes; no independent road spline can intersect the landscape.

static func _clip(poly:Array[Vector4],axis:Vector2,limit:float)->Array[Vector4]:
	var out:Array[Vector4]=[]
	if poly.is_empty(): return out
	var previous:=poly[-1]
	var pd:=axis.dot(Vector2(previous.x,previous.y))-limit
	for current in poly:
		var cd:=axis.dot(Vector2(current.x,current.y))-limit
		if (cd<=0.0)!=(pd<=0.0):
			out.append(previous.lerp(current,pd/(pd-cd)))
		if cd<=0.0: out.append(current)
		previous=current
		pd=cd
	return out

static func _write_triangle(surface:SurfaceTool,poly:Array[Vector4],field:Node3D,node:MeshInstance3D,lift:float)->int:
	var count:=0
	for k in range(1,poly.size()-1):
		var a:=poly[0];var b:=poly[k];var c:=poly[k+1]
		if absf(Vector2(b.x-a.x,b.y-a.y).cross(Vector2(c.x-a.x,c.y-a.y)))<0.000001: continue
		for p in [a,b,c]:
			var v:=Vector3(p.x,field.height_at(p.x,p.y)+lift,p.y)
			surface.set_uv(Vector2(p.z,p.w))
			surface.add_vertex(node.to_local(field.to_global(v)))
			count+=1
	return count

static func conform(field:Node3D,node:MeshInstance3D,lift:float=.055, budget = null)->void:
	var original:=node.mesh
	if original==null:return
	var result:=ArrayMesh.new()
	for si in original.get_surface_count():
		var arr:=original.surface_get_arrays(si)
		var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
		var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		var count:=ix.size() if not ix.is_empty() else verts.size()
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var written:=0
		for i in range(0,count,3):
			if budget and i % 96 == 0 and not await budget.step(): return
			var tri:Array[Vector4]=[]
			var low:=Vector2(INF,INF);var high:=-low
			for j in 3:
				var k:=ix[i+j] if not ix.is_empty() else i+j
				var v:=field.to_local(node.to_global(verts[k]))
				var tex:=uv[k] if k<uv.size() else Vector2.ZERO
				tri.append(Vector4(v.x,v.z,tex.x,tex.y))
				low=low.min(Vector2(v.x,v.z));high=high.max(Vector2(v.x,v.z))
			for z in range(floori(low.y),ceili(high.y)):
				for x in range(floori(low.x),ceili(high.x)):
					var p:=_clip(tri,Vector2(-1,0),-x)
					p=_clip(p,Vector2(1,0),x+1)
					p=_clip(p,Vector2(0,-1),-z)
					p=_clip(p,Vector2(0,1),z+1)
					if p.size()<3: continue
					# Same diagonal as the corresponding terrain grid cell.
					written+=_write_triangle(surface,_clip(p,Vector2.ONE,x+z+1),field,node,lift)
					written+=_write_triangle(surface,_clip(p,-Vector2.ONE,-x-z-1),field,node,lift)
		if written>0:
			surface.generate_normals()
			surface.set_material(original.surface_get_material(si))
			surface.commit(result)
	if result.get_surface_count()>0: node.mesh=result
