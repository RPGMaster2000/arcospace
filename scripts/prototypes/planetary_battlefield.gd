extends Node3D
## Authored road network, sampled by arc length. Presentation only: the model
## still owns normalized progress, health, capture and simultaneous exchanges.
const MAP_BOUNDS := Rect2(-23.0, -16.0, 46.0, 32.0)
const CHECKPOINTS := [0.25, 0.50, 0.75, 1.0]
const ROAD_WIDTHS := [3.8, 4.4, 4.0]
const ROUTES := [
	[Vector2(-19,-8), Vector2(-13,-10), Vector2(-6,-12), Vector2(1,-10), Vector2(9,-9), Vector2(19,-11)],
	[Vector2(-19,0), Vector2(-10,1), Vector2(-3,-1), Vector2(5,1.5), Vector2(12,0), Vector2(19,1)],
	[Vector2(-19,8), Vector2(-12,10), Vector2(-5,8), Vector2(3,10), Vector2(11,12), Vector2(19,9)]
]
const LANDMARK_NAMES := ["RIDGE PASS", "COMMAND ROAD", "INDUSTRIAL VALLEY"]
const ALLY := Color("65d9df")
const HOSTILE := Color("e78b78")
const ASPHALT := Color("35434a")
var curves: Array[Curve3D] = []
var road_materials: Array[StandardMaterial3D] = []
var checkpoints: Array[Array] = []
var labels: Array[Label3D] = []


static func make_curve(index: int) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.16
	var points: Array = ROUTES[index]
	for i in points.size():
		var p: Vector2 = points[i]
		var before: Vector2 = points[maxi(0, i - 1)]
		var after: Vector2 = points[mini(points.size() - 1, i + 1)]
		var tangent := (after - before) / 6.0
		curve.add_point(Vector3(p.x, 0.12, p.y), Vector3(-tangent.x,0,-tangent.y), Vector3(tangent.x,0,tangent.y))
	return curve


func build() -> void:
	_box(self, Vector3(0,-0.5,0), Vector3(58,1,44), Color("55544f"))
	for i in range(3):
		var curve := make_curve(i)
		curves.append(curve)
		var material := _material(ASPHALT)
		road_materials.append(material)
		_strip(curve, ROAD_WIDTHS[i] + 0.65, 0.025, _material(Color("68665d")))
		_strip(curve, ROAD_WIDTHS[i], 0.045, material)
		var length := curve.get_baked_length()
		for j in range(2, int(length / 1.65)):
			var d := float(j) * 1.65
			var dash := _box(self, curve.sample_baked(d) + Vector3(0,0.015,0), Vector3(0.70,0.025,0.065), Color("9caa9f"))
			dash.rotation.y = -direction(i,d).signed_angle_to(Vector3.RIGHT, Vector3.UP) * -1.0
		var beacons: Array[MeshInstance3D] = []
		for step in CHECKPOINTS:
			var d := float(step) * length
			var at := curve.sample_baked(d)
			var forward := direction(i,d)
			var side := forward.cross(Vector3.UP).normalized()
			var stripe := _box(self, at, Vector3(0.15,0.04,ROAD_WIDTHS[i]), Color("92938b"))
			stripe.rotation.y = atan2(-forward.z,forward.x)
			for sign_value in [-1,1]:
				var foot := at + side * float(sign_value) * (ROAD_WIDTHS[i] * 0.5 + 0.30)
				_box(self, foot + Vector3.UP * 0.31, Vector3(0.35,0.62,0.35), Color("2c3237"))
				var lamp := _box(self, foot + Vector3.UP * 0.72, Vector3(0.38,0.18,0.38), HOSTILE)
				beacons.append(lamp)
		checkpoints.append(beacons)
		_landmark(i, curve.sample_baked(length * 0.53))
		_gate(i, curve.sample_baked(length), HOSTILE)
		_gate(i, curve.sample_baked(0), ALLY)
		var label := Label3D.new()
		label.text = LANDMARK_NAMES[i]
		label.font_size = 30
		label.pixel_size = 0.016
		label.modulate = Color("e9e9dc")
		label.outline_size = 8
		label.rotation_degrees.x = -60.0
		label.position = curve.sample_baked(length) + Vector3(1,2.4,0)
		add_child(label)
		labels.append(label)
	_scenery()


func direction(index: int, distance: float) -> Vector3:
	var curve := curves[index]
	var a := curve.sample_baked(clampf(distance - 0.18,0,curve.get_baked_length()))
	var b := curve.sample_baked(clampf(distance + 0.18,0,curve.get_baked_length()))
	return (b-a).normalized()


func formation_distance(index: int, progress: float, enemy: bool) -> float:
	var length := curves[index].get_baked_length()
	var front := lerpf(3.0, length - 2.4, clampf(progress,0,1))
	return minf(length - 0.35, front + 4.8) if enemy else front


func place_formation(group: Node3D, index: int, distance: float) -> void:
	var curve := curves[index]
	group.position = curve.sample_baked(clampf(distance,0,curve.get_baked_length()))
	group.position.y = 0.12
	# Individual vehicles align with the local road tangent. Instruments keep
	# a separate orientation so curved roads do not rotate their readable face.
	var heading := direction(index,distance)
	for j in range(6):
		var unit := group.get_child(j) as Node3D
		var offset: Vector3 = unit.get_meta("road_offset", unit.position)
		var along := clampf(distance + offset.x, 0, curve.get_baked_length())
		var tangent := direction(index, along)
		var point := curve.sample_baked(along) + tangent.cross(Vector3.UP) * offset.z
		unit.position = point - group.position
		unit.position.y = 0
		unit.rotation.y = atan2(-tangent.z,tangent.x)


func lane_at(point: Vector3) -> int:
	if not MAP_BOUNDS.has_point(Vector2(point.x,point.z)): return -1
	var closest := -1
	var distance := INF
	for i in curves.size():
		var p := curves[i].get_closest_point(Vector3(point.x,0.12,point.z))
		var gap := p.distance_to(Vector3(point.x,0.12,point.z))
		if gap <= ROAD_WIDTHS[i] * 0.5 + 0.9 and gap < distance:
			closest = i
			distance = gap
	return closest


func sync_lane(index: int, lane: Dictionary, tint: Color) -> void:
	road_materials[index].albedo_color = tint
	for j in CHECKPOINTS.size():
		var reached := float(lane.progress) >= float(CHECKPOINTS[j]) * 100.0
		var color := ALLY if reached and lane.status != "lost" else HOSTILE
		for k in range(2):
			var material := checkpoints[index][j * 2 + k].material_override as StandardMaterial3D
			material.albedo_color = color
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = 0.7 if reached else 0.15
	labels[index].text = LANDMARK_NAMES[index] + (" · " + str(lane.status).to_upper() if not lane.status.is_empty() else "")


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _box(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	node.mesh = shape
	node.material_override = _material(tint)
	node.position = at
	parent.add_child(node)
	return node


func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, color: Color, top := -1.0) -> void:
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.bottom_radius = radius
	shape.top_radius = radius if top < 0 else top
	shape.height = height
	shape.radial_segments = 8
	node.mesh = shape
	node.material_override = _material(color)
	node.position = at
	parent.add_child(node)


func _strip(curve: Curve3D, width: float, elevation: float, material: StandardMaterial3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := curve.get_baked_points()
	var previous := PackedVector3Array()
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]).normalized()
		var lateral := tangent.cross(Vector3.UP) * width * 0.5
		var at := Vector3(points[i].x,elevation,points[i].z)
		var pair := PackedVector3Array([at-lateral,at+lateral])
		if not previous.is_empty():
			for vertex in [previous[0],pair[0],previous[1],previous[1],pair[0],pair[1]]:
				surface.set_normal(Vector3.UP)
				surface.add_vertex(vertex)
		previous = pair
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = material
	add_child(mesh)


func _gate(index: int, at: Vector3, color: Color) -> void:
	var d := direction(index, 0.0 if color == ALLY else curves[index].get_baked_length())
	var side := d.cross(Vector3.UP)
	for sign_value in [-1,1]:
		var foot := at + side * float(sign_value) * (ROAD_WIDTHS[index] * 0.5 + 0.55)
		_box(self, foot + Vector3.UP * 0.85, Vector3(0.8,1.7,0.8), Color("43494b"))
		_box(self, foot + Vector3.UP * 1.78, Vector3(0.86,0.16,0.86), color)


func _landmark(index: int, at: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	root.position = at + Vector3(0,0,-4.3 if index < 2 else 4.3)
	var concrete := Color("777b78")
	var steel := Color("424c51")
	match index:
		0: # Ridge lookout, retaining walls and communications mast.
			_box(root,Vector3(0,0.55,0),Vector3(4.0,1.1,2.4),concrete)
			_box(root,Vector3(0,1.4,0),Vector3(2.4,0.7,1.7),steel)
			_cylinder(root,Vector3(0.6,2.8,0),0.14,2.3,steel)
			_box(root,Vector3(0.6,3.8,0),Vector3(1.7,0.12,0.24),Color("b1afa1"))
		1: # Damaged fortified command installation.
			_box(root,Vector3(0,0.6,0),Vector3(3.8,1.2,2.8),concrete)
			_box(root,Vector3(-1,1.5,0),Vector3(1.6,0.6,2.1),steel)
			_box(root,Vector3(0.95,1.1,0.4),Vector3(1.0,0.8,1.0),steel)
			for i in range(4): _box(root,Vector3(-2.2+i*1.35,0.32,1.9),Vector3(0.95,0.64,0.35),concrete)
		2: # Industrial tanks, pipes and cargo stacks.
			for i in range(3): _cylinder(root,Vector3(-1.5+i*1.4,0.95,0),0.58,1.9,steel)
			_box(root,Vector3(0,1.85,0.65),Vector3(4.4,0.18,0.18),Color("a5916e"))
			for i in range(3): _box(root,Vector3(-1.5+i*1.4,0.38,1.65),Vector3(1.2,0.76,0.82),Color("846d50"))


func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 114
	# Only dress off-road terrain; the same path query governs road selection.
	for i in range(88):
		var at := Vector3(rng.randf_range(-24,24),0,rng.randf_range(-18,18))
		var nearest := INF
		for curve in curves: nearest = minf(nearest,curve.get_closest_point(Vector3(at.x,0.12,at.z)).distance_to(Vector3(at.x,0.12,at.z)))
		if nearest < 4.8: continue
		var height := rng.randf_range(0.5,2.0) if absf(at.z) < 14 else rng.randf_range(1.2,4.2)
		_cylinder(self,at+Vector3.UP*height*0.5,rng.randf_range(0.65,1.5),height,Color("68665e").lightened(rng.randf_range(-0.08,0.10)),0.1)
