extends Node3D
## Six radial berths share the same fixtures, but have independent clamps and lamps.
const HullShadow = preload("res://scripts/presentation/opening/docked_hull_shadow.gd")
const Assembly = preload("res://scripts/presentation/world/industrial_assembly.gd")
const Station = preload("res://scripts/presentation/world/station_presentation.gd")
const PANELS = preload("res://resources/presentation/materials/industrial_panels.tres")
const EXPOSED = preload("res://resources/presentation/materials/exposed_metal.tres")
const PLATES = preload("res://third_party/quaternius_canyon/Platform_3Plates.gltf")
const PIPES = preload("res://third_party/quaternius_canyon/Column_Pipes.gltf")
const BERTHS := 6
const BERTH_RADIUS := 25.0
const HUB_RADIUS := 20.0
const RAIL_X := 5.3
const CLAMP_X := 3.75

var compact := OS.has_feature("android")
var revised := true
var carriages: Array[Node3D] = []
var clamps: Array[Node3D] = []
var docking_lights: Array[StandardMaterial3D] = []
var bays: Array[Node3D] = []
var drones: Array[Node3D] = []
var hull_shadows: Array[MeshInstance3D] = []
var active_bay := 0
var _seconds := 0.0
var _panels: BaseMaterial3D
var _exposed: BaseMaterial3D
var _dark := Station.metal(Color("293342"), 0.72)
var _gold := Station.metal(Color("bc8150"), 0.49)
var _ice := _lamp(Color("7cc7ef"), 1.0)
var _warm := _lamp(Color("ffad63"), 1.0)
var _key: SpotLight3D
var _fill: OmniLight3D


func berth_frame(index: int) -> Transform3D:
	var frame := Basis(Vector3.UP, TAU * float(index) / BERTHS)
	return Transform3D(frame, frame.z * BERTH_RADIUS)


func build(count: int) -> void:
	if not bays.is_empty(): return
	_panels = PANELS.duplicate()
	_panels.albedo_color = Color("8795a4")
	_exposed = EXPOSED.duplicate()
	_exposed.albedo_color = Color("a6adbb")
	# Use smoother structural steel against the small, detailed service panels.
	# Keeping the deck darker makes the selected hull the visual subject.
	if compact:
		_panels.normal_enabled = false
		_exposed.normal_enabled = false
	_build_sky()
	_build_hub()
	for index in mini(count, BERTHS):
		_build_berth(index)
	_key = SpotLight3D.new()
	_key.name = "ServiceKey"
	_key.light_color = Color("ffd8b1")
	_key.light_energy = 5.25
	_key.spot_range = 30.0
	_key.spot_angle = 50.0
	add_child(_key)
	_fill = OmniLight3D.new()
	_fill.name = "OrbitalBounce"
	_fill.light_color = Color("9cbffc")
	_fill.light_energy = 2.65
	_fill.omni_range = 31.0
	add_child(_fill)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-39, -33, 0)
	sun.light_color = Color("d0dcff")
	sun.light_energy = 1.15
	add_child(sun)
	select(0)
	_update_traffic()


func _build_sky() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var space := ShaderMaterial.new()
	space.shader = preload("res://shaders/opening_sky_compatibility.gdshader")
	var sky := _mesh("DrydockStarfield", quad, space, Vector3.ZERO)
	sky.extra_cull_margin = 400.0
	var sphere := SphereMesh.new()
	sphere.radius = 58.0
	sphere.height = 116.0
	sphere.radial_segments = 72 if compact else 96
	sphere.rings = 36 if compact else 48
	var planet := ShaderMaterial.new()
	planet.shader = preload("res://shaders/opening_world.gdshader")
	planet.set_shader_parameter("light_direction", Vector3(-0.4, 0.74, 0.47))
	planet.set_shader_parameter("sea", Color("203c63"))
	planet.set_shader_parameter("land", Color("42615a"))
	var world := _mesh("PlanetBelow", sphere, planet, Vector3(0, -89, 0))
	world.material_overlay = preload("res://resources/presentation/permanent_planet_rim.tres")


func _build_hub() -> void:
	for level in [
		[20.0, 20.0, 4.2, -2.1, _dark],
		[18.0, 20.0, 0.62, 0.32, _exposed],
		[15.5, 17.0, 2.25, 1.45, _dark],
		[9.0, 11.0, 3.6, 5.1, _panels],
		[4.2, 5.6, 2.8, 8.0, _exposed],
	]:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = BERTHS
		cylinder.rings = 0
		cylinder.top_radius = level[0]
		cylinder.bottom_radius = level[1]
		cylinder.height = level[2]
		_mesh("HexagonalHub", cylinder, level[4], Vector3(0, level[3], 0)).rotate_y(PI / 6.0)
	# Recessed service windows and corner braces break the blank hex wall.
	# Each side uses one grouped mesh per material, shared by all berths.
	var windows := Assembly.new()
	for i in BERTHS:
		var frame := berth_frame(i).basis
		var face_z := 17.42
		var yaw := Vector3(0, TAU * float(i) / BERTHS, 0)
		windows.box(frame * Vector3(0, 0.88, 16.0), Vector3(11.9, 0.80, 2.7), _dark, yaw)
		for x in [-4.7, -3.2, -1.7, 1.7, 3.2, 4.7]:
			var center := frame * Vector3(x, 0.88, face_z)
			windows.box(center, Vector3(0.94, 0.44, 0.10), _panels, yaw)
			windows.box(center + frame.z * 0.07, Vector3(0.70, 0.21, 0.04), _warm, yaw)
	windows.mount(self, "ServiceConcourse")
	var spine := Assembly.new()
	spine.between(Vector3(0, 8.5, 0), Vector3(0, 14.0, 0), 0.42, 0.42, _exposed)
	spine.box(Vector3(0, 14.0, 0), Vector3(0.7, 0.18, 0.7), _warm)
	spine.mount(self, "TrafficMast")


func _build_berth(index: int) -> void:
	var bay := Node3D.new()
	bay.name = "Bay%02d" % (index + 1)
	bay.transform = berth_frame(index)
	add_child(bay)
	bays.append(bay)
	var structure := Assembly.new()
	var indicator := _lamp(Color("78c4ec"), 0.3)
	docking_lights.append(indicator)
	# Outboard rails, not a room: the top and fly-out remain open.
	structure.box(Vector3(0, -0.91, -6.9), Vector3(12.8, 1.45, 4.7), _panels)
	structure.box(Vector3(0, -0.60, -0.7), Vector3(8.7, 0.75, 12.7), _panels)
	structure.box(Vector3(0, -0.17, 0), Vector3(5.9, 0.18, 10.0), _exposed)
	structure.box(Vector3(0, -2.1, -6.3), Vector3(9.4, 1.0, 4.6), _dark)
	for side in [-1.0, 1.0]:
		var x := float(side) * RAIL_X
		structure.box(Vector3(x, -0.18, 0.25), Vector3(1.05, 0.66, 20), _panels)
		structure.box(Vector3(x, 0.24, 0.5), Vector3(0.16, 0.12, 17), indicator)
		# Open service gantries frame the ship instead of towering over it.
		structure.box(Vector3(x, 0.94, -6.4), Vector3(1.05, 2.4, 1.05), _exposed)
		structure.box(Vector3(x, 2.17, -6.4), Vector3(0.86, 0.10, 0.85), _warm)
		structure.box(Vector3(x, 0.58, 8.45), Vector3(0.68, 1.10, 0.95), _exposed)
		structure.box(Vector3(x, 1.18, 8.45), Vector3(0.54, 0.11, 0.77), _warm)
		structure.between(Vector3(x, -1.87, -7.5), Vector3(x, -0.4, 7.1), 0.34, 0.32, _gold)
		for z in [-6.0, -2.6, 1.0, 4.6]:
			structure.box(Vector3(x, -0.73, z), Vector3(1.6, 0.48, 0.8), _exposed)
			structure.box(Vector3(x, 0.30, z), Vector3(0.72, 0.065, 0.27), _gold)
		structure.kit(PLATES, Transform3D(Basis.IDENTITY.scaled(Vector3(1.25, 0.56, 1.3)), Vector3(x, -1.2, -3.8)))
		if not compact or side < 0:
			# This kit has multiple textured surfaces; keep its authored mesh.
			var pipes := PIPES.instantiate() as Node3D
			pipes.position = Vector3(x * 1.10, -0.45, -6.4)
			pipes.scale = Vector3(0.52, 1.06, 0.52)
			bay.add_child(pipes)
		Station._add_kit(structure, Station.POD, Vector3(x * 1.25, -0.8, -6.0), Vector3(1.55, 1.6, 2.3), _gold)
		if revised and not compact:
			Station._add_kit(structure, Station.PIPE, Vector3(x, -1.35, -4.1), Vector3.ONE * 2.1, _exposed, PI * side / 2.0)
			Station._add_kit(structure, Station.PANEL, Vector3(x * 1.13, 0.55, -4.0), Vector3.ONE * 1.3, _panels)
	structure.mount(bay, "ServiceGantry", false, true)
	var clamp_group := Node3D.new()
	clamp_group.name = "DockingClamps"
	bay.add_child(clamp_group)
	clamps.append(clamp_group)
	for side in [-1.0, 1.0]:
		var clamp_arm := Assembly.new()
		var arm := Node3D.new()
		arm.position.x = CLAMP_X * side
		clamp_group.add_child(arm)
		clamp_arm.box(Vector3(0, 0.37, 0.0), Vector3(1.0, 0.72, 2.5), _panels)
		clamp_arm.box(Vector3(0, 0.74, 0.0), Vector3(0.65, 0.12, 1.85), _gold)
		clamp_arm.box(Vector3(-side * 0.36, 0.48, 0.0), Vector3(0.17, 0.2, 1.6), _warm)
		clamp_arm.mount(arm, "Vise", false, true)
	var crane := Assembly.new()
	crane.box(Vector3(0, 0, 0), Vector3(0.48, 1.1, 0.67), _exposed)
	crane.box(Vector3(0, -0.44, 0.20), Vector3(0.36, 0.10, 0.38), _ice)
	var carriage := crane.mount(bay, "ServiceCarriage")
	carriage.position = Vector3(-RAIL_X - 0.22, 1.05, -4.2)
	carriages.append(carriage)
	var sign := Label3D.new()
	sign.name = "BerthNumber"
	sign.font = preload("res://assets/fonts/ui/display_font.tres")
	sign.text = "BERTH %02d" % (index + 1)
	sign.font_size = 82
	sign.pixel_size = 0.009
	sign.outline_size = 0
	sign.modulate = Color("afd0eb")
	sign.position = Vector3(-3.2, 0.75, -7.2)
	bay.add_child(sign)
	_add_drone(bay, index)


func _add_drone(bay: Node3D, index: int) -> void:
	var drone := Assembly.new()
	Station._add_kit(drone, Station.POD, Vector3.ZERO, Vector3(0.72, 0.45, 0.60), _gold)
	drone.box(Vector3(0, 0.03, 0), Vector3(0.95, 0.17, 0.29), _panels)
	for side in [-1.0, 1.0]:
		drone.box(Vector3(side * 0.48, 0, 0), Vector3(0.17, 0.21, 0.38), _exposed)
		drone.box(Vector3(side * 0.48, 0, -0.20), Vector3(0.075, 0.08, 0.055), _ice)
	drone.box(Vector3(0, 0.10, 0.32), Vector3(0.11, 0.09, 0.06), _warm)
	drones.append(drone.mount(bay, "ServiceDrone%02d" % (index + 1), false, true))


func add_hull_shadow(index: int, model: Node3D) -> void:
	hull_shadows.append(HullShadow.mount(bays[index], model))
	HullShadow.set_alpha(hull_shadows[index], HullShadow.ACTIVE_ALPHA if index == active_bay else HullShadow.INACTIVE_ALPHA)


func depart_shadow(amount: float) -> void:
	if active_bay < hull_shadows.size():
		HullShadow.set_alpha(hull_shadows[active_bay], HullShadow.ACTIVE_ALPHA * (1.0 - clampf(amount, 0.0, 1.0)))


func select(index: int) -> void:
	active_bay = index
	var frame := berth_frame(index)
	_key.position = frame * Vector3(2.4, 7.5, 4.0)
	_key.look_at(to_global(frame * Vector3(0, 0.55, -0.8)))
	_fill.position = frame * Vector3(-4.6, 3.8, 0)
	for i in docking_lights.size():
		docking_lights[i].emission_energy_multiplier = 1.38 if i == index else 0.34
	for i in hull_shadows.size():
		HullShadow.set_alpha(hull_shadows[i], HullShadow.ACTIVE_ALPHA if i == index else HullShadow.INACTIVE_ALPHA)


func idle(delta: float) -> void:
	_seconds = fmod(_seconds + delta, TAU * 12.0)
	carriages[active_bay].position.z = -4.2 + sin(_seconds * 0.5) * 1.2
	_update_traffic()


func launch_open(amount: float) -> void:
	var pair := clamps[active_bay]
	pair.get_child(0).position.x = -CLAMP_X - amount * 0.98
	pair.get_child(1).position.x = CLAMP_X + amount * 0.98
	var light := docking_lights[active_bay]
	light.albedo_color = Color("f6ae66").lerp(Color("b7f4e4"), amount)
	light.emission = light.albedo_color
	light.emission_energy_multiplier = 1.0 + amount * 0.42
	carriages[active_bay].position.z = lerpf(-4.2, -7.0, amount)


func _update_traffic() -> void:
	for index in drones.size():
		var a := _seconds * 0.5 + float(index) * 1.47
		# Work outside the launch lane. Only the small decorative drones move.
		var side := 1.0 if index % 2 == 0 else -1.0
		var drone := drones[index]
		drone.position = Vector3(side * (7.5 + cos(a) * 1.12), 1.2 + sin(a + 0.45) * 0.85, sin(a) * 6.8)
		drone.rotation = Vector3(-0.08 * sin(a), atan2(-side * sin(a) * 1.12, cos(a) * 6.8), side * 0.25 * sin(a))


func _mesh(title: String, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


static func _lamp(color: Color, energy: float) -> StandardMaterial3D:
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = color
	lamp.emission_enabled = true
	lamp.emission = color
	lamp.emission_energy_multiplier = energy
	return lamp
