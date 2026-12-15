extends Node3D
## One reusable orbit stage supports the title and the high-altitude shot.
const PLANET := preload("res://shaders/opening_world.gdshader")
const ASCENT_SKY := preload("res://shaders/launch_sky.gdshader")
const ORBIT_SKY := preload("res://shaders/opening_sky.gdshader")
const ORBIT_SKY_GL := preload("res://shaders/opening_sky_compatibility.gdshader")
const Ships := preload("res://scripts/ships/ship_library.gd")
var planet: MeshInstance3D
var patrol: Node3D
var wing: Node3D
var _drift := 0.0
var cloud_layer: MeshInstance3D
var _environment: Environment
var _hangar_ambient := 0.52


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 32.0
	sphere.height = 64.0
	sphere.radial_segments = 96
	sphere.rings = 48
	planet = _mesh(sphere, _material(PLANET, {}), Vector3(17, -34, -66))
	planet.material_overlay = preload("res://resources/presentation/permanent_planet_rim.tres")
	var veil := QuadMesh.new()
	veil.size = Vector2(160, 96)
	cloud_layer = _mesh(veil, _material(ASCENT_SKY, {}), Vector3(0, 0, -25.6))
	cloud_layer.hide()
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-12, 150, 0)
	key.light_color = Color("d6e8ff")
	key.light_energy = 3.2
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, -38, 0)
	fill.light_color = Color("739de8")
	fill.light_energy = 0.20
	add_child(fill)
	patrol = _vessel(4, Vector3(9.0, -1.8, -21.0), 0.82)
	wing = _vessel(1, Vector3(12.0, -3.0, -29.0), 0.37)


func configure_background(environment: Environment) -> void:
	_environment = environment
	_hangar_ambient = environment.ambient_light_energy
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# The backdrop needs no reflection maps. Avoid allocating the GLES sky
		# cubemaps, which can survive a rapid menu-to-expedition handoff.
		var screen := QuadMesh.new()
		screen.size = Vector2(2, 2)
		var backdrop := _mesh(screen, _material(ORBIT_SKY_GL, {}), Vector3.ZERO)
		backdrop.name = "CompatibilityBackdrop"
		backdrop.extra_cull_margin = 400.0
	else:
		var sky := Sky.new()
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		sky.sky_material = _material(ORBIT_SKY, {})
		_environment.sky = sky
	set_active(true)


func set_active(active: bool) -> void:
	visible = active
	_environment.background_mode = Environment.BG_SKY if active and _environment.sky != null else Environment.BG_COLOR
	_environment.ambient_light_energy = 0.14 if active else _hangar_ambient


func idle(delta: float) -> void:
	_drift += delta
	planet.rotate_y(delta * 0.007)
	var phase := _drift * 0.13
	# A slow elliptical approach creates real perspective changes, without
	# teleporting ships or putting their silhouettes across the title text.
	patrol.position = Vector3(8.8 + sin(phase) * 3.2, -1.6 + cos(phase) * 0.5, -20.0 + cos(phase) * 7.0)
	wing.position = Vector3(10.5 + sin(phase - 0.65) * 3.0, -3.1 + cos(phase - 0.65) * 0.4, -28.0 + cos(phase - 0.65) * 6.0)
	patrol.rotation_degrees.y = 47.0 + sin(phase) * 9.0
	wing.rotation_degrees.y = 47.0 + sin(phase - 0.65) * 9.0


func ascent() -> void:
	patrol.hide()
	wing.hide()
	planet.position = Vector3(13.0, -37.5, -61.0)


func climb(progress: float) -> void:
	var veil := 1.0 - smoothstep(0.02, 0.54, progress)
	cloud_layer.visible = veil > 0.0
	if cloud_layer.visible:
		cloud_layer.material_override.set_shader_parameter("opacity", veil * 0.94)
		cloud_layer.material_override.set_shader_parameter("rise", Vector2(0.0, -progress * 0.48))
	planet.position.y = -36.0 - progress * 5.2


func _vessel(index: int, at: Vector3, size: float) -> Node3D:
	var profile = Ships.PLAYERS[index]
	var model: Node3D = profile.model_scene.instantiate()
	add_child(model)
	model.position = at
	model.scale = Vector3.ONE * size
	model.rotation_degrees = Vector3(0, 47, -9)
	model.apply_surface_set(model.authored_surface_set())
	model.set_hull_color(profile.hull_color.darkened(0.19))
	model.get_node("Shield").hide()
	model.set_process(false)
	for light in model.find_children("*", "Light3D", true, false): light.hide()
	return model


func _mesh(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	add_child(part)
	return part


static func _material(shader: Shader, parameters: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for key in parameters: material.set_shader_parameter(key, parameters[key])
	return material
