extends RefCounted
## Local footing bounds from the original imported model, including its pivots.
static func _bounds(node:Node,parents:Transform3D,points:Array[Vector3])->void:
	var current:=parents
	if node is Node3D: current=parents*(node as Node3D).transform
	if node is MeshInstance3D and node.mesh!=null:
		var box:AABB=node.mesh.get_aabb()
		for i in 8:points.append(current*box.get_endpoint(i))
	for child in node.get_children():_bounds(child,current,points)

static func bounds(node:Node3D)->AABB:
	var points:Array[Vector3]=[]
	_bounds(node,Transform3D.IDENTITY,points)
	if points.is_empty():return AABB(node.position,Vector3.ZERO)
	var box:=AABB(points[0],Vector3.ZERO)
	for p in points:box=box.expand(p)
	return box

static func normalize_bottom(node:Node3D,target_y:float)->void:
	var bottom:=bounds(node).position.y
	node.position.y+=target_y-bottom

const SurfaceMaterials=preload("res://scripts/prototypes/planetary_valley_materials.gd")
const SurfaceFit = preload("res://scripts/prototypes/planetary_valley_surface.gd")

static func terrain_range(field:Node3D,center:Vector3,extent:Vector2,yaw:float)->Vector2:
	# Extrema of an oriented rectangle against the exact piecewise planar terrain.
	# Includes cell diagonals, not only corners (which can miss a hill underneath).
	var orientation:=Basis(Vector3.UP,yaw)
	var quad:Array[Vector4]=[]
	var low:=Vector2(INF,INF);var high:=-low
	for corner in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		var at:=center+orientation*Vector3(corner.x*extent.x,0,corner.y*extent.y)
		quad.append(Vector4(at.x,at.z,0,0))
		low=low.min(Vector2(at.x,at.z));high=high.max(Vector2(at.x,at.z))
	var result:=Vector2(INF,-INF)
	for z in range(floori(low.y),ceili(high.y)):
		for x in range(floori(low.x),ceili(high.x)):
			var poly:=SurfaceFit._clip(quad,Vector2(-1,0),-x)
			poly=SurfaceFit._clip(poly,Vector2(1,0),x+1)
			poly=SurfaceFit._clip(poly,Vector2(0,-1),-z)
			poly=SurfaceFit._clip(poly,Vector2(0,1),z+1)
			for side in [SurfaceFit._clip(poly,Vector2.ONE,x+z+1),SurfaceFit._clip(poly,-Vector2.ONE,-x-z-1)]:
				for v in side:
					var h:float=field.height_at(v.x,v.y)
					result.x=minf(result.x,h);result.y=maxf(result.y,h)
	if result.x==INF:
		var h:float=field.height_at(center.x,center.z)
		return Vector2(h,h)
	return result

static func foot(parent:Node3D,field:Node3D,center:Vector3,extent:Vector2,yaw:float,top:float)->void:
	var bottom:=minf(top-.22,terrain_range(field,center,extent,yaw).x-.10)
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(extent.x,top-bottom,extent.y)
	var mat:=SurfaceMaterials.material(Color("555951"),null,0.0,.95,true)
	# Let buried footing sides blend with the biome while retaining the
	# engineered top and exact original support geometry.
	mat.set_shader_parameter("foundation_side",Color(field.landscape.rock_prop).darkened(.13))
	mat.set_shader_parameter("foundation_blend",.75)
	var n:=MeshInstance3D.new()
	n.name="GroundedFooting"
	n.mesh=mesh;n.material_override=mat
	n.position=Vector3(center.x,(top+bottom)*.5,center.z)
	n.rotation.y=yaw
	n.set_meta("valley_grounding",true)
	parent.add_child(n)

static func footing_top(field:Node3D,center:Vector3,extent:Vector2,yaw:float)->float:
	return terrain_range(field,center,extent,yaw).y+.045
