extends SceneTree
const Assault=preload("res://scenes/prototypes/planetary_assault.tscn")
const Ground=preload("res://scripts/prototypes/planetary_valley_grounding.gd")
const Prefs=preload("res://scripts/ui/menu_preferences.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(message)

func sample_road(field:Node3D,road:MeshInstance3D)->Vector2:
	var clearance:=Vector2(INF,-INF)
	for si in road.mesh.get_surface_count():
		var arr:=road.mesh.surface_get_arrays(si)
		var points:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
		var count:=points.size() if ix.is_empty() else ix.size()
		for i in range(0,count,3):
			var face:Array[Vector3]=[]
			for j in 3:
				face.append(field.to_local(road.to_global(points[i+j if ix.is_empty() else ix[i+j]])))
			for p in [face[0],face[1],face[2],(face[0]+face[1]+face[2])/3.0,face[0].lerp(face[1],.5),face[1].lerp(face[2],.5),face[2].lerp(face[0],.5)]:
				var gap:float=p.y-field.height_at(p.x,p.z)
				clearance=Vector2(minf(clearance.x,gap),maxf(clearance.y,gap))
	return clearance

func check_footings(field:Node3D,node:Node)->int:
	var count:=0
	if node.has_meta("valley_grounding"):
		count+=1
		var footing:=node as MeshInstance3D
		var box:=footing.mesh as BoxMesh
		var center:=field.to_local(footing.global_position)
		var bx:=footing.global_basis.x
		var yaw:=atan2(-bx.z,bx.x)
		var h:=Ground.terrain_range(field,center,Vector2(box.size.x,box.size.z),yaw)
		var top:=center.y+box.size.y*.5
		var bottom:=center.y-box.size.y*.5
		check(bottom<=h.x+.002,"Footing base reaches every part of terrain")
		check(top>=h.y-.002,"Footing top is not buried by terrain")
	for c in node.get_children():count+=check_footings(field,c)
	return count

func check_scatter(field:Node3D):
	var groups:Dictionary={}
	for node in field.get_children():
		if node is MultiMeshInstance3D:
			var group:String=str(node.name).rsplit("_",true,1)[0]
			if not groups.has(group):groups[group]=[]
			groups[group].append(node)
	for group in groups:
		var list:Array=groups[group]
		var count:int=list[0].multimesh.instance_count
		for i in [0,count/3,count*2/3,count-1]:
			var gap:=INF
			for node in list:
				var mm:MultiMesh=node.multimesh
				var placements:Array=node.get_meta("grounding_transforms")
				var t:Transform3D=placements[int(i)]
				if DisplayServer.get_name()!="headless":
					check(t.is_equal_approx(mm.get_instance_transform(int(i))),"Rendered instance receives its real ground transform")
				for si in mm.mesh.get_surface_count():
					var vs:PackedVector3Array=mm.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
					for v in vs:
						var p:Vector3=t*v
						gap=minf(gap,p.y-field.height_at(p.x,p.z))
			check(gap<=.002,"Imported asset has actual contact: %s gap %.4f"%[group,gap])

func check_geology(field: Node3D) -> void:
	var count := 0
	var exposed := 0
	var batches := 0
	for node in field.get_children():
		if not node is MultiMeshInstance3D or not str(node.name).begins_with("GeologyOutcrop"): continue
		batches+=1
		var mesh: Mesh = node.multimesh.mesh
		var bounds := mesh.get_aabb()
		for pose in node.get_meta("grounding_transforms"):
			var box: AABB = pose * bounds
			count+=1
			var low := INF
			var high := -INF
			for surface in mesh.get_surface_count():
				for vertex in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					var v: Vector3 = pose*vertex
					var gap: float = v.y-field.height_at(v.x,v.z)
					low=minf(low,gap);high=maxf(high,gap)
			check(low<-.12,"Geology mass is deliberately embedded, not floating")
			exposed+=int(high>.6)
			# Test the actual rotated footprint rather than the enclosing
			# world AABB (whose empty corners can overlap a curved lane).
			for x in [0.0,.5,1.0]:
				for z in [0.0,.5,1.0]:
					var local := Vector3(lerpf(bounds.position.x,bounds.end.x,x),bounds.position.y,lerpf(bounds.position.z,bounds.end.z,z))
					var p: Vector3 = pose*local
					check(field._road_gap(p.x,p.z)>3.65,"Outcrop projected footprint stays outside physical road: "+str(node.name))
		check(mesh.surface_get_material(0) is ShaderMaterial,"Outcrops use stratified licensed cliff material")
	check(batches<=5 and count==field.get_meta("geology_pieces") and count<=88,"Outcrops are bounded to five instanced batches")
	check(count>=12 and exposed>=count*.75,"Seed has recognizable exposed rock mass")
	check(field.get_meta("geology_scan_count")>=4 and field.get_meta("geology_scan_count")<=18,"Scanned cliff faces present and bounded")
	check(field.get_meta("geology_near_clusters")>=4,"Rock ledges dress the visible banks near roads")
	print("GEOLOGY pieces=",count," exposed=",exposed," clusters=",field.get_meta("geology_clusters"))


func run():
	root.size=Vector2i(1280,720)
	Prefs.set_ui_motion(0)
	for pair in [[42,7],[43,8],[44,9],[45,10],[46,11],[47,12]]:
		var scene=Assault.instantiate()
		scene.environment_index=pair[1];scene.assault_seed=pair[0]
		root.add_child(scene)
		await process_frame
		var field:Node3D=scene.terrain.valley
		check(field.road_meshes.size()>=17,"Real Road Generator and track meshes")
		var delta:=Vector2(INF,-INF)
		for road in field.road_meshes:
			var d:=sample_road(field,road)
			delta=Vector2(minf(delta.x,d.x),maxf(delta.y,d.y))
			check(d.x>.039 and d.y<.066,"Every triangle lies on same terrain planes, %.4f..%.4f"%[d.x,d.y])
		check(check_footings(field,scene.terrain)>=25,"Base, gate and checkpoint footings exist")
		check(field.roadside_plans.size()==9,"All nine incidental roadside asset footprints are planned before terrain")
		var worst:=0.0
		var supported:=0
		for plan in field.roadside_plans:
			if plan.get("skip",false):continue
			supported+=1
			if plan.arch:
				for foot in plan.feet:
					var range_y:=Ground.terrain_range(field,foot,Vector2(.65,.85),plan.yaw)
					worst=maxf(worst,range_y.y-range_y.x)
			else:
				var range_y:=Ground.terrain_range(field,plan.center,plan.extent,plan.yaw)
				worst=maxf(worst,range_y.y-range_y.x)
		print("Roadside planned support relief: ",worst," sites ",supported)
		check(supported>=5,"Optional decor retains sufficient variety without encroaching on lanes")
		check(worst<.85,"Graded incidental asset footprints avoid steep exposed plinths")
		for node in field.get_children():
			if node is MultiMeshInstance3D and str(node.name).begins_with("FoundationRocks"):
				check(node.multimesh.instance_count<=36,"Foundation seam dressing remains bounded")
				for placement in node.get_meta("grounding_transforms"):
					var origin:Vector3=placement.origin
					check(field._road_gap(origin.x,origin.z)>5.7,"Natural seam assets stay away from combat lanes")

		check_geology(field)
		check_scatter(field)
		for lane in 3:
			var curve:Curve3D=field.curves[lane]
			for frac in [.17,.42,.67,.85]:
				var p:=curve.sample_baked(curve.get_baked_length()*float(frac))
				check(scene.terrain.lane_at_ray(p+Vector3.UP*30,Vector3.DOWN)==lane,"Actual lane retains picking")
		print("GROUNDING seed=",pair[0]," biome=",pair[1]," surface offset=",delta)
		scene.free()
		await process_frame
	print("Planetary Valley Grounding: %d checks, %d failures"%[checks,failures])
	quit(1 if failures>0 else 0)
