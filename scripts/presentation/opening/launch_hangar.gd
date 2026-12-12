extends Node3D
## Repeated launch cells share geometry and material resources. A ship profile owns its model.
const BAY_SPACING := 11.6
const DOOR_Z := 14.0
const DECK := preload("res://shaders/launch_deck.gdshader")
const OPEN_SKY := preload("res://shaders/launch_sky.gdshader")
const Assembly = preload("res://scripts/presentation/world/industrial_assembly.gd")
const Station = preload("res://scripts/presentation/world/station_presentation.gd")
const PANELS := preload("res://resources/presentation/materials/industrial_panels.tres")
var dust: MultiMeshInstance3D
@export var revised := true
var compact := OS.has_feature("android")

var doors: Array[Node3D] = []
var carriages: Array[Node3D] = []
var docking_lights: Array[StandardMaterial3D] = []
var service_details: Array[Node3D] = []
var pitch := 0.0
var active_bay := 0
var _meshes: Dictionary = {}
var _static_batches: Dictionary = {}
var _steel := _metal(Color("3f4c55"), 0.52)
var _dark := _metal(Color("202b34"), 0.77)
var _pale := _metal(Color("697985"), 0.46)
var _rubber := _metal(Color("121b23"), 0.91)
var _amber := _metal(Color("92784e"), 0.71)
var _lamp := _lit(Color("c1e1ef"), 1.15)
var _guide := _lit(Color("60acc1"), 0.65)
var _sign_font: Font = preload("res://assets/fonts/ui/display_font.tres")


func build(count: int) -> void:
	if not doors.is_empty(): return
	var span := BAY_SPACING * count
	var center := (span - BAY_SPACING) * 0.5
	var deck := ShaderMaterial.new()
	deck.shader = DECK
	deck.set_shader_parameter("service_lanes", revised)
	_box(self, Vector3(center, -0.22, -1.5), Vector3(span, 0.42, 34), deck)
	_box(self, Vector3(center, 10.1, -1.0), Vector3(span, 0.45, 33.5), _dark)
	_box(self, Vector3(center, 8.18, DOOR_Z + 0.59), Vector3(span, 3.42, 0.72), _steel)
	_box(self, Vector3(center, 6.72, DOOR_Z - 0.12), Vector3(span, 0.12, 0.20), _dark)
	_box(self, Vector3(center, 4.8, -15.75), Vector3(span, 10.0, 0.6), _dark)
	_box(self, Vector3(-BAY_SPACING * 0.5, 4.8, -1), Vector3(0.55, 10, 32), _dark)
	_box(self, Vector3(span - BAY_SPACING * 0.5, 4.8, -1), Vector3(0.55, 10, 32), _dark)
	for bay in range(count):
		_build_bay(bay)
	for parent: Node3D in _static_batches:
		_static_batches[parent].mount(parent, "StructuralSteel", true)
	_static_batches.clear()
	if revised: _fit_perimeter_walls(span)
	var view := QuadMesh.new()
	view.size = Vector2(span + 80.0, 40.0)
	var panorama := MeshInstance3D.new()
	panorama.mesh = view
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = OPEN_SKY
	panorama.material_override = atmosphere
	panorama.position = Vector3(center, 9.0, 45.0)
	panorama.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(panorama)
	var fill := SpotLight3D.new()
	fill.name = "ServiceKey"
	fill.light_color = Color("ffd4aa") if revised else Color("f5e1c4")
	fill.light_energy = 5.1 if revised else 4.0
	fill.spot_range = 18.0
	fill.spot_angle = 52.0
	fill.shadow_enabled = not compact
	fill.shadow_bias = 0.17
	fill.shadow_normal_bias = 0.95
	add_child(fill)
	var cool := OmniLight3D.new()
	cool.name = "OverheadFill"
	cool.light_color = Color("a2c9f3") if revised else Color("aac9e0")
	cool.light_energy = 2.15 if revised else 1.65
	cool.omni_range = 20.0
	add_child(cool)
	_make_dust()
	select(0)


func _build_bay(index: int) -> void:
	var bay := Node3D.new()
	bay.name = "Bay%02d" % (index + 1)
	bay.position.x = bay_center(index)
	add_child(bay)
	_box(bay, Vector3(0, 0.09, 0), Vector3(8.7, 0.22, 10.9), _steel)
	_box(bay, Vector3(0, 0.21, 0), Vector3(7.7, 0.06, 9.5), _dark)
	_box(bay, Vector3(0, 0.30, 0), Vector3(3.80, 0.14, 4.15), _steel)
	_box(bay, Vector3(0, 0.38, 0), Vector3(3.32, 0.046, 3.53), _rubber)
	for side in [-1, 1]:
		_box(bay, Vector3(side * 1.38, 0.51, 0), Vector3(0.42, 0.34, 1.64), _steel)
		_box(bay, Vector3(side * 1.62, 0.43, 0), Vector3(0.055, 0.05, 2.9), _lamp)
		_box(bay, Vector3(side * 2.02, 0.377, 1.30), Vector3(0.04, 0.035, 0.52), _amber)
		_box(bay, Vector3(side * 2.02, 0.377, -1.30), Vector3(0.04, 0.035, 0.52), _amber)
	for side in [-1, 1]:
		var x := float(side)
		_box(bay, Vector3(x * 4.03, 0.22, 0), Vector3(0.22, 0.12, 9.9), _pale)
		_box(bay, Vector3(x * 3.78, 0.205, 0), Vector3(0.085, 0.05, 9.4), _guide)
		_box(bay, Vector3(x * 3.2, 0.04, 9.35), Vector3(0.065, 0.05, 7.7), _guide)
		_box(bay, Vector3(x * 4.8, 3.05, -5.7), Vector3(0.85, 6.15, 1.05), _steel)
		_box(bay, Vector3(x * 4.8, 6.3, -0.7), Vector3(0.54, 0.4, 17.5), _pale)
		_box(bay, Vector3(x * 4.8, 6.05, -0.7), Vector3(0.19, 0.05, 13.2), _lamp)
		_box(bay, Vector3(x * 4.48, 3.03, DOOR_Z), Vector3(0.64, 6.15, 1.16), _pale)
		for segment in range(6):
			_box(bay, Vector3(x * 3.5, 0.252, -3.2 + segment * 0.40), Vector3(0.27, 0.022, 0.20), _amber)
	for side in [-1, 1]:
		_box(bay, Vector3(side * 5.29, 3.1, DOOR_Z + 0.74), Vector3(1.05, 6.22, 0.65), _dark)
	_box(bay, Vector3(0, 6.1, DOOR_Z), Vector3(9.7, 0.93, 1.0), _steel)
	_box(bay, Vector3(0, 6.33, -5.7), Vector3(10.3, 0.58, 0.9), _steel)
	_box(bay, Vector3(0, 4.9, -9.4), Vector3(10.9, 0.23, 1.55), _steel)
	_box(bay, Vector3(0, 4.65, -8.67), Vector3(9.8, 0.04, 0.08), _lamp)
	for pillar in range(5):
		_box(bay, Vector3(-4.4 + pillar * 2.2, 5.42, -8.65), Vector3(0.08, 0.94, 0.08), _pale)
	_box(bay, Vector3(0, 5.91, -8.65), Vector3(10.2, 0.07, 0.08), _pale)
	_box(bay, Vector3(0, 0.63, -9.0), Vector3(6.3, 1.15, 1.70), _rubber)
	_box(bay, Vector3(0, 1.31, -8.97), Vector3(6.5, 0.18, 1.86), _steel)
	for rack in range(4):
		var x := -2.80 + 1.8 * rack
		_box(bay, Vector3(x, 0.85, -8.06), Vector3(1.63, 0.57, 0.12), _steel)
		_box(bay, Vector3(x + 0.49, 0.92, -7.98), Vector3(0.28, 0.04, 0.025), _guide)
	_box(bay, Vector3(-4.77, 0.6, -2.0), Vector3(1.0, 1.2, 2.25), _dark)
	_box(bay, Vector3(-4.77, 1.22, -2.0), Vector3(1.0, 0.08, 1.85), _amber)
	for shelf in range(3):
		_box(bay, Vector3(4.64, 1.55 + 0.44 * shelf, -4.5), Vector3(0.64, 0.28, 1.28), _pale)
	var overhead := Node3D.new()
	overhead.position = Vector3(0, 5.34, -4.1)
	bay.add_child(overhead)
	_box(overhead, Vector3.ZERO, Vector3(9.2, 0.37, 0.44), _steel)
	_box(overhead, Vector3(-2.2, -0.29, 0), Vector3(0.90, 0.32, 0.83), _amber)
	_box(overhead, Vector3(-2.2, -0.71, 0), Vector3(0.085, 0.71, 0.085), _pale)
	_box(overhead, Vector3(-2.2, -1.12, 0), Vector3(0.28, 0.17, 0.28), _dark)
	_box(overhead, Vector3(1.35, -0.19, 0.08), Vector3(3.75, 0.05, 0.15), _lamp)
	carriages.append(overhead)
	var berth := Label3D.new()
	berth.font = _sign_font
	berth.text = "%02d" % (index + 1)
	berth.font_size = 82
	berth.pixel_size = 0.012
	berth.outline_size = 0
	berth.modulate = Color("9bb2bf")
	berth.position = Vector3(-3.2, 3.12, -8.0)
	bay.add_child(berth)
	var door := Node3D.new()
	door.position = Vector3(0, 0, DOOR_Z)
	bay.add_child(door)
	for side in [-1, 1]:
		var panel := Node3D.new()
		panel.position.x = side * 2.10
		door.add_child(panel)
		_box(panel, Vector3(0, 2.85, 0), Vector3(4.16, 5.75, 0.51), _steel)
		_box(panel, Vector3(0, 3.12, -0.27), Vector3(3.65, 4.70, 0.16), _dark)
		for brace in range(4):
			_box(panel, Vector3(0, 1.10 + brace * 1.30, -0.37), Vector3(3.9, 0.18, 0.14), _pale)
		_box(panel, Vector3(side * 1.92, 0.9, -0.39), Vector3(0.16, 1.31, 0.08), _amber)
	doors.append(door)
	var indicator := _lit(Color("729caa"), 0.6)
	_box(bay, Vector3(0, 5.92, DOOR_Z - 0.60), Vector3(2.8, 0.08, 0.06), indicator)
	docking_lights.append(indicator)
	if revised: _fit_service_bay(bay)


func _fit_service_bay(bay: Node3D) -> void:
	var structure := Assembly.new()
	var paint := Station.materials(Station.preset(Station.Profile.Form.EXTRACTION))
	var outboard := Assembly.new()
	for side in [-1, 1]:
		var x := float(side)
		structure.between(Vector3(x * 5.0, 0.42, -7.5), Vector3(x * 4.8, 5.0, -6.9), 0.21, 0.37, paint.armour)
		structure.between(Vector3(x * 4.9, 2.0, -7.43), Vector3(x * 3.2, 4.55, -8.55), 0.16, 0.23, paint.alloy)
		structure.box(Vector3(x * 4.36, 1.9, -5.8), Vector3(0.075, 2.9, 0.08), paint.light)
		structure.box(Vector3(x * 4.24, 0.14, 0.62), Vector3(0.08, 0.07, 6.7), paint.light)
		structure.box(Vector3(x * 4.05, 0.31, -3.64), Vector3(0.61, 0.34, 1.15), paint.armour)
		if not compact:
			Station._add_kit(outboard, Station.PIPE, Vector3(x * 4.55, 1.0, -4.7), Vector3(1.4, 2.7, 1.4), paint.alloy, x * PI / 2.0)
			Station._add_kit(outboard, Station.POD, Vector3(x * 3.67, 0.02, -6.15), Vector3(1.4, 1.4, 1.8), paint.armour)
	for panel in range(5 if compact else 8):
		var x := -4.55 + float(panel) * (2.25 if compact else 1.30)
		structure.box(Vector3(x, 2.05, -8.75), Vector3(1.12, 1.85, 0.18), paint.inset)
		structure.box(Vector3(x + 0.47, 1.94, -8.60), Vector3(0.065, 1.40, 0.06), paint.alloy)
		if panel % 2 == 0:
			structure.box(Vector3(x, 2.77, -8.58), Vector3(0.49, 0.045, 0.035), paint.light)
		if not compact:
			Station._add_kit(outboard, Station.PANEL, Vector3(x, 1.75, -8.57), Vector3.ONE * 0.75, paint.armour)
	structure.mount(bay, "ServiceGantry")
	service_details.append(outboard.mount(bay, "DetailFittings"))


func _fit_perimeter_walls(span: float) -> void:
	var walls := Assembly.new()
	var panel: Material = _steel
	if not compact:
		panel = PANELS.duplicate()
		panel.albedo_color = Color("84919e")
	for side in [-1, 1]:
		var x := 5.48 if side < 0 else span - 6.12
		if side < 0: x = -x
		for i in range(5 if compact else 7):
			var z := -10.0 + float(i) * (4.4 if compact else 3.65)
			# Leave the near camera aisle open on the service wall.
			if side > 0 and z > 3.5: continue
			walls.box(Vector3(x, 2.45, z), Vector3(0.13, 3.72, 2.82), panel)
			walls.box(Vector3(x - side * 0.10, 2.8, z + 1.34), Vector3(0.15, 4.92, 0.125), _pale)
			if i % 2 == 0:
				walls.box(Vector3(x - side * 0.12, 1.21, z), Vector3(0.046, 0.06, 1.82), _lamp)
	walls.mount(self, "PerimeterServiceWall")


func select(index: int) -> void:
	active_bay = index
	var x := bay_center(index)
	var key: SpotLight3D = get_node("ServiceKey")
	key.position = Vector3(x + 2.6, 6.9, 1.3)
	key.look_at(to_global(Vector3(x, 0.12, -0.75)))
	$OverheadFill.position = Vector3(x - 3.9, 4.6, -3.2)
	dust.position = Vector3(x, 3.30, -0.5)
	for i in docking_lights.size(): docking_lights[i].emission_energy_multiplier = 1.2 if i == index else 0.30
	for i in service_details.size(): service_details[i].visible = absi(i - index) <= 1


func idle(delta: float) -> void:
	pitch += delta * 0.28
	carriages[active_bay].position.z = -4.1 + sin(pitch) * 0.72


func launch_open(amount: float) -> void:
	var door := doors[active_bay]
	door.get_child(0).position.x = -2.10 - amount * 4.26
	door.get_child(1).position.x = 2.10 + amount * 4.26
	var light := docking_lights[active_bay]
	light.albedo_color = Color("e7b778").lerp(Color("bde6da"), amount)
	light.emission = light.albedo_color
	light.emission_energy_multiplier = 1.0 + amount * 0.48
	carriages[active_bay].position.z = lerpf(-4.1, -7.1, amount)
	$ServiceKey.light_energy = lerpf(4.65, 5.45, amount) if revised else lerpf(3.6, 4.8, amount)


func _make_dust() -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2(0.028, 0.028)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/opening_motes.gdshader")
	grain.material = material
	var motes := MultiMesh.new()
	motes.transform_format = MultiMesh.TRANSFORM_3D
	motes.mesh = grain
	motes.instance_count = 18 if compact else 36
	var scatter := RandomNumberGenerator.new()
	scatter.seed = 92177
	for index in motes.instance_count:
		var at := Vector3(scatter.randf_range(-3.15, 3.15), scatter.randf_range(-2.6, 2.6), scatter.randf_range(-4.1, 4.1))
		motes.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
	dust = MultiMeshInstance3D.new()
	dust.multimesh = motes
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.hide()
	add_child(dust)


static func bay_center(index: int) -> float:
	return float(index) * BAY_SPACING


static func _metal(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.23
	return material


static func _lit(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color * 0.7
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _box(parent: Node3D, at: Vector3, extent: Vector3, material: Material) -> void:
	if revised:
		if not _static_batches.has(parent): _static_batches[parent] = Assembly.new()
		_static_batches[parent].box(at, extent, material)
		return
	var mesh: BoxMesh = _meshes.get(extent)
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = extent
		_meshes[extent] = mesh
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	parent.add_child(instance)
