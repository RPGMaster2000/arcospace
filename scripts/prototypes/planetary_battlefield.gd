extends Node3D
## Authored road network, installations and engagement positions.
const Valley = preload("res://scripts/prototypes/planetary_valley_preview.gd")
const SurfaceMaterials=preload("res://scripts/prototypes/planetary_valley_materials.gd")
const Grounding = preload("res://scripts/prototypes/planetary_valley_grounding.gd")
const Copper = preload("res://scripts/prototypes/planetary_canyon_routes.gd")
const ValleyPanel = preload("res://third_party/kenney_station_details/structure-panel.glb")
const ValleyContainer = preload("res://third_party/kenney_station_details/container-wide.glb")
const ValleyWindow = preload("res://third_party/kenney_station_details/wall-window.glb")
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const MAP_BOUNDS := Rect2(-23.0, -16.0, 46.0, 32.0)
const CHECKPOINT_SITES := [0.28, 0.57, 0.88]
const ENGAGEMENT_GAP := 5.2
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
var palette := preload("res://scripts/prototypes/planetary_environments.gd").palette(0)
var curves: Array[Curve3D] = []
var road_materials: Array[StandardMaterial3D] = []
var checkpoints: Array[Array] = []
var labels: Array[Label3D] = []
var copper_routes := false
var valley: Node3D
var pick_faces: Array[PackedVector3Array] = []


static func make_curve(index: int, canyon_trial := false) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 0.16
	var points: Array = []
	if canyon_trial:
		points = Copper.POINTS[index]
	else:
		for p: Vector2 in ROUTES[index]:
			points.append(Vector3(p.x, 0.12, p.y))
	for i in points.size():
		var p: Vector3 = points[i]
		var before: Vector3 = points[maxi(0, i - 1)]
		var after: Vector3 = points[mini(points.size() - 1, i + 1)]
		var tangent := (after - before) / 6.0
		curve.add_point(p, -tangent, tangent)
	return curve


func build(canyon_trial := false, valley_trial := false, field_seed := 42, theme := 3, budget = null) -> void:
	copper_routes = canyon_trial
	if valley_trial:
		valley = Valley.new()
		valley.name = "TemperateValley"
		add_child(valley)
		await valley.build(field_seed,theme,budget)
		if budget and not await budget.step(): return
		curves.assign(valley.curves)
		road_materials.assign(valley.road_mats)
	if canyon_trial:
		var canyon := preload("res://scripts/prototypes/planetary_canyon.gd").new()
		canyon.name = "LiteTerrainCanyon"
		add_child(canyon)
		canyon.build()
	if not valley_trial: _box(self, Vector3(0,-0.5,0), Vector3(58,1,44), palette.ground)
	for i in range(3):
		var curve := curves[i] if valley_trial else make_curve(i, canyon_trial)
		var width: float = ROAD_WIDTHS[i]
		if not valley_trial:
			curves.append(curve)
			var material := _material(Copper.SURFACES[i] if canyon_trial else palette.road)
			road_materials.append(material)
			_strip(curve, width + 0.65, 0.025, _material(Copper.EDGES[i] if canyon_trial else palette.shoulder))
			_strip(curve, width, 0.045, material)
		else:
			pick_faces.append(_route_faces(curve, width + 1.8, 0.20))
			if budget and not await budget.step(): return
			_decorate_valley_route(i, curve)
		if canyon_trial:
			pick_faces.append(_route_faces(curve, width + 1.8, 0.045))
			if i != 1:
				_build_route_shoulders(curve, width + .65, Copper.EDGES[i])
			Copper.decorate(self, i, curve, width)
		var length := curve.get_baked_length()
		if not valley_trial and (not canyon_trial or i == 1):
			for j in range(2, int(length / 1.65)):
				var d := float(j) * 1.65
				var dash := _box(self, curve.sample_baked(d) + Vector3(0,0.015,0), Vector3(0.70,0.025,0.065), Color("9caa9f"))
				var tangent := direction(i,d)
				dash.rotation.y = atan2(-tangent.z,tangent.x)
		var sites: Array[Dictionary] = []
		for j in CHECKPOINT_SITES.size():
			sites.append(_build_checkpoint(i, j))
			if budget and not await budget.step(): return
		checkpoints.append(sites)
		_gate(i, curve.sample_baked(0), ALLY)
		var label := Label3D.new()
		label.text = _landmark_name(i)
		label.font_size = 30
		label.pixel_size = 0.016
		label.modulate = Color("e9e9dc")
		label.outline_size = 8
		label.rotation_degrees.x = -60.0
		label.position = curve.sample_baked(length) + Vector3(1,2.4,0)
		add_child(label)
		labels.append(label)
	if not valley_trial:
		_scenery()
		var weather=preload("res://scripts/prototypes/planetary_weather.gd").new()
		add_child(weather)
		weather.configure(palette)


func direction(index: int, distance: float) -> Vector3:
	var curve := curves[index]
	var a := curve.sample_baked(clampf(distance - 0.18,0,curve.get_baked_length()))
	var b := curve.sample_baked(clampf(distance + 0.18,0,curve.get_baked_length()))
	return (b-a).normalized()


func checkpoint_distance(index: int, checkpoint: int) -> float:
	return curves[index].get_baked_length() * float(CHECKPOINT_SITES[checkpoint])


func engagement_distance(index: int, conquered: int) -> float:
	if conquered == CHECKPOINT_SITES.size(): return checkpoint_distance(index, conquered - 1)
	return checkpoint_distance(index, conquered) - ENGAGEMENT_GAP


func place_formation(group: Node3D, index: int, distance: float) -> void:
	var curve := curves[index]
	group.position = curve.sample_baked(clampf(distance,0,curve.get_baked_length()))
	# Individual vehicles align with the local road tangent. Instruments keep
	# a separate orientation so curved roads do not rotate their readable face.
	for j in range(6):
		var unit := group.get_child(j) as Node3D
		var offset: Vector3 = unit.get_meta("road_offset", unit.position)
		var along := clampf(distance + offset.x, 0, curve.get_baked_length())
		var tangent := direction(index, along)
		var point := curve.sample_baked(along) + tangent.cross(Vector3.UP) * offset.z
		if is_instance_valid(valley):point.y=valley.height_at(point.x,point.z)+.11
		unit.position = point - group.position
		unit.rotation.y = atan2(-tangent.z,tangent.x)
	if is_instance_valid(valley) and group.has_node("BakedContactShadows"):
		preload("res://scripts/prototypes/planetary_valley_baked_shadows.gd").move_contacts(group, valley)
	if is_instance_valid(valley) and bool(group.get_meta("outline_enabled", false)):
		preload("res://scripts/prototypes/planetary_formation_visuals.gd").update_outline(group, valley, true)


func lane_at(point: Vector3) -> int:
	if not is_instance_valid(valley) and not MAP_BOUNDS.has_point(Vector2(point.x,point.z)): return -1
	var closest := -1
	var distance := INF
	for i in curves.size():
		var p := curves[i].get_closest_point(point if copper_routes or is_instance_valid(valley) else Vector3(point.x,0.12,point.z))
		var gap := Vector2(p.x,p.z).distance_to(Vector2(point.x,point.z))
		if gap <= ROAD_WIDTHS[i] * 0.5 + 0.9 and gap < distance:
			closest = i
			distance = gap
	return closest


func sync_lane(index: int, lane: Dictionary, tint: Color) -> void:
	road_materials[index].albedo_color = tint
	if copper_routes:
		road_materials[index].albedo_color = Copper.SURFACES[index] if tint == palette.road else Copper.SURFACES[index].lerp(tint, .43)
	if is_instance_valid(valley):
		var base: Color = Valley.PATH_COLOURS[index]
		if index == 1:
			road_materials[index].albedo_color = base if tint == palette.road else base.lerp(tint,.16)
		else:
			var rut:=Color(.34,.32,.25,.42)
			var ink:=rut if tint==palette.road else rut.lerp(tint,.14)
			ink.a=.42
			road_materials[index].albedo_color=ink
	for j in checkpoints[index].size():
		var site: Dictionary = checkpoints[index][j]
		var state := Model.checkpoint_state(lane, j)
		var destroyed := state == "conquered"
		site.structure.visible = not destroyed
		site.wreck.visible = destroyed
		for lamp in site.lamps:
			var material := lamp.material_override as StandardMaterial3D
			material.albedo_color = Color("353639") if destroyed else HOSTILE
			material.emission_enabled = state == "active"
			material.emission = HOSTILE
			material.emission_energy_multiplier = 0.9
	labels[index].text = _landmark_name(index) + (" · " + str(lane.status).to_upper() if not lane.status.is_empty() else "")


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


func _landmark_name(index: int) -> String:
	if is_instance_valid(valley): return ["RIDGE OUTPOST", "VALLEY ROAD", "FOREST APPROACH"][index]
	return Copper.NAMES[index] if copper_routes else LANDMARK_NAMES[index]


# Use the actual raised route surfaces, not the flat floor, for orbit-camera picking.
func lane_at_ray(origin: Vector3, direction_vector: Vector3) -> int:
	if not copper_routes and not is_instance_valid(valley):
		var hit: Variant = Plane(Vector3.UP, 0).intersects_ray(origin, direction_vector)
		return lane_at(hit) if hit is Vector3 else -1
	var closest := -1
	var depth := INF
	for lane in pick_faces.size():
		var faces := pick_faces[lane]
		for k in range(0, faces.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(origin, direction_vector, faces[k], faces[k+1], faces[k+2])
			if hit is Vector3 and origin.distance_squared_to(hit) < depth:
				closest = lane
				depth = origin.distance_squared_to(hit)
	return closest


func _route_faces(curve: Curve3D, width: float, elevation: float) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var points := curve.get_baked_points()
	var previous := PackedVector3Array()
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]).normalized()
		var lateral := tangent.cross(Vector3.UP).normalized() * width * 0.5
		var at := points[i] + Vector3.UP * (elevation - 0.12)
		var pair := PackedVector3Array([at-lateral,at+lateral])
		if not previous.is_empty():
			faces.append_array(PackedVector3Array([previous[0],pair[0],previous[1],previous[1],pair[0],pair[1]]))
		previous = pair
	return faces


func _strip(curve: Curve3D, width: float, elevation: float, material: StandardMaterial3D) -> void:
	_surface(_route_faces(curve, width, elevation), material)


func _surface(faces: PackedVector3Array, material: StandardMaterial3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for vertex in faces:
		surface.add_vertex(vertex)
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	add_child(node)


func _build_route_shoulders(curve: Curve3D, width: float, color: Color) -> void:
	var points := curve.get_baked_points()
	var faces := PackedVector3Array()
	for sign_value in [-1, 1]:
		var previous := PackedVector3Array()
		for i in points.size():
			var side := (points[mini(i+1,points.size()-1)] - points[maxi(i-1,0)]).cross(Vector3.UP).normalized() * float(sign_value)
			var top := points[i] + side * width * .5 - Vector3.UP * .098
			var foot := top + side * (.55 + maxf(top.y, 0.0) * .55)
			foot.y = -0.02
			var pair := PackedVector3Array([top, foot])
			if not previous.is_empty():
				var quad := PackedVector3Array([previous[0],pair[0],previous[1],previous[1],pair[0],pair[1]])
				if sign_value == 1: quad.reverse()
				faces.append_array(quad)
			previous = pair
	_surface(faces, _material(color))


func _gate(index: int, at: Vector3, color: Color) -> void:
	var d := direction(index, 0.0 if color == ALLY else curves[index].get_baked_length())
	var side := d.cross(Vector3.UP)
	for sign_value in [-1,1]:
		var foot: Vector3 = at + (side.normalized() if is_instance_valid(valley) else side) * float(sign_value) * (float(ROAD_WIDTHS[index]) * 0.5 + 0.55)
		if is_instance_valid(valley):
			foot.y=Grounding.footing_top(valley,foot,Vector2(.9,.9),0.0)
			Grounding.foot(self,valley,foot,Vector2(.9,.9),0.0,foot.y)
		_box(self, foot + Vector3.UP * 0.85, Vector3(0.8,1.7,0.8), Color("43494b"))
		_box(self, foot + Vector3.UP * 1.78, Vector3(0.86,0.16,0.86), color)


func _build_checkpoint(index: int, checkpoint: int) -> Dictionary:
	var distance := checkpoint_distance(index, checkpoint)
	var at := curves[index].sample_baked(distance)
	var forward := direction(index, distance)
	var root := Node3D.new()
	add_child(root)
	root.position = at
	if is_instance_valid(valley):root.position.y=valley.height_at(at.x,at.z)+.07
	root.rotation.y = atan2(-forward.z, forward.x)
	_box(root, Vector3.ZERO, Vector3(0.15, 0.04, ROAD_WIDTHS[index]), Color("92938b"))
	var lamps: Array[MeshInstance3D] = []
	for sign_value in [-1, 1]:
		var foot := Vector3(0, 0, float(sign_value) * (float(ROAD_WIDTHS[index]) * 0.5 + 0.30))
		if is_instance_valid(valley):
			var world:=root.transform*foot
			world.y=Grounding.footing_top(valley,world,Vector2(.55,.55),root.rotation.y)
			Grounding.foot(self,valley,world,Vector2(.55,.55),root.rotation.y,world.y)
			foot.y=world.y-root.position.y
		_box(root, foot + Vector3.UP * 0.31, Vector3(0.42, 0.62, 0.42), Color("2c3237"))
		lamps.append(_box(root, foot + Vector3.UP * 0.72, Vector3(0.45, 0.18, 0.45), HOSTILE))
	var structure := Node3D.new()
	structure.position.z = -4.1 if index < 2 else 4.1
	var has_pad := true
	if copper_routes: structure.position.y = minf(0.0, .12 - at.y)
	if is_instance_valid(valley):
		var pad_index := index*CHECKPOINT_SITES.size()+checkpoint
		has_pad = valley.checkpoint_pad_valid[pad_index]
		if has_pad:
			var pad:Vector3=valley.pads[pad_index]
			var extent:Vector2=valley.checkpoint_pad_extents[pad_index]-Vector2(.1,.2)
			pad.y=Grounding.footing_top(valley,pad,extent,root.rotation.y)
			Grounding.foot(self,valley,pad,extent,root.rotation.y,pad.y,true)
			structure.position=root.transform.affine_inverse()*pad
	root.add_child(structure)
	var wreck := Node3D.new()
	wreck.position = structure.position
	root.add_child(wreck)
	if not has_pad:
		wreck.hide()
		return {"structure": structure, "wreck": wreck, "lamps": lamps}
	_box(wreck, Vector3(0, 0.2, 0), Vector3(3.6, 0.4, 2.1), Color("313335"))
	var debris := _box(wreck, Vector3(-0.2, 0.45, 0.1), Vector3(2.6, 0.42, 1.2), Color("555049"))
	debris.rotation = Vector3(0.18, 0.45, -0.22)
	# Stage silhouettes grow along the road while keeping the shoulders clear.
	# Set the scale before validating any imported facade bounds.
	structure.scale.x = 0.78 + 0.16 * checkpoint
	structure.scale.y = structure.scale.x
	_build_landmark(index, structure)
	if is_instance_valid(valley):
		if index < 2:
			# Facing the adjacent road, a pair of existing modular wall/window
			# sections flank a recessed entrance. All three sit within the
			# checkpoint's pre-graded support footprint.
			var facade := Node3D.new()
			facade.name = "EntranceFacade"
			structure.add_child(facade)
			var facing := -1.0 if structure.position.z > 0.0 else 1.0
			for x in [-1.12, 1.12]:
				var window := ValleyWindow.instantiate() as Node3D
				window.name = "EntranceWindow"
				window.position = Vector3(x, 0, facing * (1.24 if index == 0 else 1.44))
				if facing < 0.0: window.rotation.y = PI
				window.scale = Vector3(1.05, 1.05, .65)
				Grounding.normalize_bottom(window, 0.0)
				facade.add_child(window, true)
			var door_z := facing * (1.25 if index == 0 else 1.45)
			_box(facade, Vector3(0, .48, door_z), Vector3(.70, .96, .12), Color("253138"))
			_box(facade, Vector3(0, 1.02, door_z + facing * .07), Vector3(.78, .08, .10), Color("9baeb0"))
		# Distinct equipment silhouettes by lane rather than the same prop
		# repeated at every site. Reuse the already imported terminal assets.
		var prop_scene:PackedScene=[Copper.PIPES,ValleyPanel,ValleyContainer][index]
		var prop := prop_scene.instantiate() as Node3D
		prop.name = ["RelayEquipment","CommandEquipment","RefineryEquipment"][index]
		prop.position = Vector3(1.7,0,-.7)
		prop.scale = [Vector3(.65,.58,.65),Vector3(.70,.58,.70),Vector3(.56,.56,.56)][index]
		Grounding.normalize_bottom(prop,0.0)
		structure.add_child(prop)
		var wall := Copper.WALL.instantiate() as Node3D
		wall.position = Vector3(-1.6,0,-1.2)
		wall.scale = Vector3(.65,.42,.65)
		Grounding.normalize_bottom(wall,0.0)
		structure.add_child(wall)
		# Modular flank barricades are part of the checkpoint's visual structure.
		for side in [-1,1]:
			var barricade:=Copper.WALL.instantiate() as Node3D
			barricade.position=Vector3(float(side)*2.1,0,1.05)
			barricade.rotation.y=float(side)*.35
			barricade.scale=Vector3(.51,.42,.66)
			Grounding.normalize_bottom(barricade,0.0)
			structure.add_child(barricade,true)
		Grounding.fit_children_to_footprint(structure, valley.checkpoint_pad_extents[index*CHECKPOINT_SITES.size()+checkpoint]-Vector2(.1,.2))
		var facade := structure.get_node_or_null("EntranceFacade") as Node3D
		if facade != null and not _facade_clear(facade, structure):
			facade.free()
	if is_instance_valid(valley):
		SurfaceMaterials.restyle(structure)
		SurfaceMaterials.restyle(wreck)
	wreck.hide()
	return {"structure": structure, "wreck": wreck, "lamps": lamps}


func _facade_clear(facade: Node3D, structure: Node3D) -> bool:
	# Adjacent routes can converge near a shared installation. Validate the
	# transformed assembly, including its doorway, against every road and
	# the rendered terrain; omit decorative modules at unsuitable sites.
	var box := Grounding.bounds(facade)
	for x in [0.0, .5, 1.0]:
		for z in [0.0, .5, 1.0]:
			var local := Vector3(lerpf(box.position.x, box.end.x, x), box.position.y, lerpf(box.position.z, box.end.z, z))
			var p := valley.to_local(structure.to_global(local))
			if valley._road_gap(p.x, p.z) <= 2.25 or p.y < valley.height_at(p.x, p.z) - .04:
				return false
	return true


func _build_landmark(index: int, root: Node3D) -> void:
	var concrete := Color("777b78")
	var steel := Color("424c51")
	# The elevated camera reads roof silhouettes first. Color the existing
	# upper surfaces by structure identity, keeping the underlying hostile
	# gate lights and combat telemetry unchanged.
	var top_ink:=steel
	if is_instance_valid(valley):
		top_ink=[Color("8297a4"),Color("b1a184"),Color("b9a17c")][index]
	match index:
		0: # Ridge lookout, retaining walls and communications mast.
			_box(root,Vector3(0,0.55,0),Vector3(4.0,1.1,2.4),concrete)
			_box(root,Vector3(0,1.4,0),Vector3(2.4,0.7,1.7),top_ink)
			_cylinder(root,Vector3(0.6,2.8,0),0.14,2.3,steel)
			_box(root,Vector3(0.6,3.8,0),Vector3(1.7,0.12,0.24),Color("b1afa1"))
		1: # Damaged fortified command installation.
			_box(root,Vector3(0,0.6,0),Vector3(3.8,1.2,2.8),concrete)
			_box(root,Vector3(-1,1.5,0),Vector3(1.6,0.6,2.1),top_ink)
			_box(root,Vector3(0.95,1.1,0.4),Vector3(1.0,0.8,1.0),steel)
			for i in range(4): _box(root,Vector3(-2.2+i*1.35,0.32,1.9),Vector3(0.95,0.64,0.35),concrete)
		2: # Industrial tanks, pipes and cargo stacks.
			for i in range(3): _cylinder(root,Vector3(-1.5+i*1.4,0.95,0),0.58,1.9,top_ink)
			_box(root,Vector3(0,1.85,0.65),Vector3(4.4,0.18,0.18),Color("a5916e"))
			for i in range(3): _box(root,Vector3(-1.5+i*1.4,0.38,1.65),Vector3(1.2,0.76,0.82),Color("846d50"))


func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 114
	# Only dress off-road terrain; the same path query governs road selection.
	for i in range(88):
		var at := Vector3(rng.randf_range(-24,24),0,rng.randf_range(-18,18))
		var nearest := INF
		for curve in curves:
			var point := curve.get_closest_point(Vector3(at.x,0.12,at.z))
			nearest = minf(nearest, Vector2(at.x,at.z).distance_to(Vector2(point.x,point.z)))
		if nearest < 4.8: continue
		var height := rng.randf_range(0.5,2.0) if absf(at.z) < 14 else rng.randf_range(1.2,4.2)
		var radius := rng.randf_range(0.65, 1.5)
		var rock: Color = palette.rock.lightened(rng.randf_range(-0.08, 0.10))
		match palette.decoration:
			"dune": _cylinder(self, at + Vector3.UP * 0.28, radius * 2.0, 0.56, rock, radius * 0.65)
			"lava":
				_cylinder(self, at + Vector3.UP * height * 0.5, radius, height, rock, 0.1)
				var fissure := _box(self, at + Vector3.UP * 0.03, Vector3(radius * 1.8, 0.06, 0.15), palette.accent)
				fissure.rotation.y = rng.randf_range(0, TAU)
				fissure.material_override.emission_enabled = true
				fissure.material_override.emission = palette.accent
			"vegetation":
				_cylinder(self, at + Vector3.UP * 0.6, 0.16, 1.2, rock)
				_cylinder(self, at + Vector3.UP * 1.4, radius * 0.6, 1.8, palette.accent, 0.13)
			"crater":
				_cylinder(self, at + Vector3.UP * 0.05, radius * 1.5, 0.10, rock, radius * 1.5)
				_cylinder(self, at + Vector3.UP * 0.11, radius, 0.03, palette.accent)
			"crystal":
				var crystal := _box(self, at + Vector3.UP * height * 0.5, Vector3(0.45, height, 0.45), palette.accent)
				crystal.rotation.z = 0.25
				crystal.material_override.emission_enabled = true
				crystal.material_override.emission = palette.accent
			_: _cylinder(self, at + Vector3.UP * height * 0.5, radius, height, rock, 0.1)


func _decorate_valley_route(index: int, _curve: Curve3D) -> void:
	for k in 3:
		var plan:Dictionary=valley.roadside_plans[index*3+k]
		if plan.get("skip",false):continue
		if plan.arch:
			var arch:=Copper.ARCH.instantiate() as Node3D
			arch.position=plan.position
			arch.rotation.y=plan.yaw
			arch.scale=Vector3(1.35,.72,1.05)
			var extent:=Vector2(.65,.85)
			var top:float=-INF
			for foot in plan.feet:top=maxf(top,Grounding.footing_top(valley,foot,extent,plan.yaw))
			Grounding.normalize_bottom(arch,top)
			for foot in plan.feet:Grounding.foot(self,valley,foot,extent,plan.yaw,top)
			SurfaceMaterials.restyle(arch)
			add_child(arch)
		else:
			var prop:Node3D=(Copper.PIPES if index==0 else Copper.WALL).instantiate()
			prop.position=plan.position
			prop.rotation.y=plan.yaw
			prop.scale=Vector3(.75,.65,.85)
			var top:=Grounding.footing_top(valley,plan.center,plan.extent,plan.yaw)
			Grounding.normalize_bottom(prop,top)
			Grounding.foot(self,valley,plan.center,plan.extent,plan.yaw,top)
			SurfaceMaterials.restyle(prop)
			add_child(prop)
