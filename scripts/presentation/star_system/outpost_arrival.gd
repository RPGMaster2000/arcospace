extends Control
## A visual berth for the existing Starfront Trading Outpost.
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Foreground = preload("res://scripts/presentation/star_system/encounter_foreground.gd")
const STATION = preload("res://third_party/viktor_stations/trading_outpost.tscn")
const PANEL_SCENE = preload("res://third_party/kenney_station_details/structure-panel.glb")
const ENDEAVOUR = preload("res://assets/spacecraft/stage11/endeavour_hull.obj")
const RUSTJACK = preload("res://assets/spacecraft/stage11/rustjack_hull.obj")
const RECLAIMER = preload("res://assets/spacecraft/stage11/reclaimer_hull.obj")
const AMBER := Color("ffc586")
const FIRST_SECONDS := 0.82
const REPEAT_SECONDS := 0.19
const EXIT_SECONDS := 0.16

var port_view: SubViewport
var picture: TextureRect
var traffic: Array[MeshInstance3D] = []
var _routes: Array[Curve3D] = []
var _periods := PackedFloat32Array([23.0, 31.0, 17.0])
var _offsets := PackedFloat32Array([0.09, 0.68, 0.32])
var _map_picture: TextureRect
var _blurred: TextureRect
var _replacement: Node3D
var _camera: Camera3D
var _key: DirectionalLight3D
var _guide: StandardMaterial3D
var _signal: Control
var _motion: Tween
var _first := false
var _animated := false
var _clock := 0.0
var _replacement_elapsed := 0.0
var _marker := Vector2.ZERO
var _berth := Vector3(2.18, 0.21, 0.24)
var _area := Rect2()
var _progress := 1.0:
	set(value):
		_progress = value
		if is_instance_valid(_signal): _signal.queue_redraw()


func present(map_texture: Texture2D, marker: Vector2, animated: bool, repeat_visit: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker = marker
	_animated = animated
	_first = animated and not repeat_visit
	_map_picture = _image(self, map_texture)
	var blur := SubViewport.new()
	blur.size = Vector2i(384, 216)
	blur.world_2d = World2D.new()
	add_child(blur)
	var sample := _image(blur, map_texture)
	var filter := ShaderMaterial.new()
	filter.shader = preload("res://shaders/derelict_map_blur.gdshader")
	sample.material = filter
	blur.render_target_update_mode = SubViewport.UPDATE_ONCE
	_blurred = _image(self, blur.get_texture())
	_build_port()
	_signal = Control.new()
	_signal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_signal)
	_signal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_signal.draw.connect(_draw_docking_signal)
	_set_running(true)
	if not _animated:
		_map_picture.hide()
		return
	var duration := FIRST_SECONDS if _first else REPEAT_SECONDS
	_progress = 0.0
	_blurred.modulate.a = 0.0
	picture.modulate.a = 0.0
	_motion = create_tween().set_parallel(true)
	_motion.tween_property(self, "_progress", 1.0, duration)
	_motion.tween_property(_blurred, "modulate:a", 1.0, duration * 0.70)
	_motion.tween_property(picture, "modulate:a", 1.0, duration * 0.72).set_delay(duration * 0.22)
	if _first:
		var settled := _camera.transform
		_camera.position += _camera.basis.z * 0.42 - _camera.basis.x * 0.23
		_key.light_energy = 0.56
		_motion.tween_property(_camera, "transform", settled, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_motion.tween_property(_key, "light_energy", 2.15, duration * 0.56).set_delay(duration * 0.4)
	_motion.chain().tween_callback(_map_picture.hide)


func fit_port(area: Rect2) -> void:
	_area = area
	picture.position = area.position
	picture.size = area.size
	_signal.queue_redraw()


func set_port_visible(active: bool) -> void:
	visible = active
	_set_running(active)


func _set_running(active: bool) -> void:
	set_process(active and _animated)
	port_view.render_target_update_mode = SubViewport.UPDATE_DISABLED if not active else (
		SubViewport.UPDATE_ALWAYS if _animated else SubViewport.UPDATE_ONCE)


func dismiss(fade: bool) -> void:
	if _motion != null and _motion.is_valid(): _motion.kill()
	_set_running(false)
	if not fade or not _animated or not visible:
		hide()
		queue_free()
		return
	_map_picture.hide()
	_progress = 1.0
	var exit := create_tween()
	exit.tween_property(self, "modulate:a", 0.0, EXIT_SECONDS)
	exit.tween_callback(queue_free)


func _draw_docking_signal() -> void:
	if not _first or _progress >= 1.0 or _area.size.x <= 0.0: return
	var fit := minf(_area.size.x / port_view.size.x, _area.size.y / port_view.size.y)
	var origin := _area.get_center() - Vector2(port_view.size) * fit * 0.5
	var target := origin + _camera.unproject_position(_berth) * fit
	var blend := smoothstep(0.0, 0.84, _progress)
	var center := (_marker * size).lerp(target, blend)
	var ink := Color(AMBER, 0.90 * (1.0 - smoothstep(0.60, 1.0, _progress)))
	var radius := lerpf(19, 8, blend)
	for angle in [0.0, PI * 0.5, PI, PI * 1.5]:
		_signal.draw_arc(center, radius, angle + 0.12, angle + 1.16, 8, ink, 1.7, true)


func _image(parent: Node, texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func _build_port() -> void:
	port_view = SubViewport.new()
	Foreground.configure(port_view)
	add_child(port_view)
	var world := Node3D.new()
	port_view.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7e9ebb")
	env.ambient_light_energy = 0.58
	environment.environment = env
	world.add_child(environment)
	_replacement = Catalogue.optional_model("trading_outpost", true)
	if is_instance_valid(_replacement):
		_berth = Catalogue.entry("trading_outpost").get("dossier_marker", _berth)
	_build_station(world)
	_build_traffic(world)
	_key = DirectionalLight3D.new()
	_key.rotation_degrees = Vector3(-38, -33, -10)
	_key.light_color = Color("c4e6ff")
	_key.light_energy = 2.15
	world.add_child(_key)
	var warm := OmniLight3D.new()
	warm.position = _berth + Vector3(0, 0.18, 0.55)
	warm.light_color = AMBER
	warm.light_energy = 0.9
	warm.omni_range = 1.85
	world.add_child(warm)
	_camera = Camera3D.new()
	# Let the station fill more of its window without changing the map-to-berth aim.
	var framing := Catalogue.entry("trading_outpost") if is_instance_valid(_replacement) else {}
	_camera.fov = float(framing.get("dossier_fov", 21.0))
	_camera.position = framing.get("dossier_camera", Vector3(2.6, 3.48, 8.45))
	world.add_child(_camera)
	_camera.look_at(framing.get("dossier_target", Vector3(-0.15, 0.03, 0)), Vector3.UP)
	_camera.current = true
	picture = _image(self, port_view.get_texture())
	# The frozen map stays behind the dossier frame; the miniature sits above it.
	picture.z_index = 2
	picture.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	Foreground.configure_picture(picture)


func _build_station(world: Node3D) -> void:
	if _replacement != null:
		world.add_child(_replacement)
		if Catalogue.entry("trading_outpost").get("dossier_authored_stage", false):
			# A complete station already has its own bays, windows and fittings.
			# Retain the approach guide and traffic, not the old intersecting quay.
			_guide = _lamp(Color("73d7e5"))
			_window_row(world, [_berth], Vector3(0.055, 0.035, 0.055), _guide)
			return
	else:
		var station := STATION.instantiate() as Node3D
		world.add_child(station)
		for part: MeshInstance3D in station.get_children():
			var finish := part.material_override.duplicate() as StandardMaterial3D
			finish.emission = Color("ffd2a3")
			finish.emission_energy_multiplier = 1.15
			part.material_override = finish
	var alloy := _metal(Color("54677a"))
	var dark := _metal(Color("353f4c"))
	var trim := _metal(Color("a06a49"))
	# Long cargo quay and shorter, rearward service spur.
	_box(world, Vector3(1.64, 0.19, 0.48), Vector3(1.94, -0.08, 0.02), alloy)
	_box(world, Vector3(0.75, 0.40, 0.56), Vector3(2.33, -0.06, 0.06), dark)
	_box(world, Vector3(0.48, 0.08, 0.63), Vector3(2.31, 0.09, 0.17), trim)
	for z in [-0.08, 0.43]:
		_box(world, Vector3(0.61, 0.13, 0.075), Vector3(2.36, 0.15, z), dark)
	_box(world, Vector3(1.31, 0.17, 0.42), Vector3(-1.51, 0.02, -0.92), alloy).rotation.y = -0.27
	_box(world, Vector3(0.31, 0.35, 0.45), Vector3(-2.12, 0.10, -1.08), dark)
	var panel := PANEL_SCENE.instantiate()
	var fitting: MeshInstance3D = panel.find_children("*", "MeshInstance3D", true, false).front()
	var shield := _mesh(world, fitting.mesh, alloy, Vector3(1.86, 0.23, -0.08))
	shield.scale = Vector3(0.75, 0.32, 0.62)
	panel.free()
	var window := _lamp(Color("ffd1a0"))
	_guide = _lamp(Color("73d7e5"))
	var windows: Array[Vector3] = []
	for row in 2:
		for index in 8:
			var angle := 0.39 + index * 0.31
			var radius := 0.68 if row == 0 else 0.86
			windows.append(Vector3(cos(angle) * radius, 0.60 - row * 0.21, sin(angle) * radius))
	for i in 12:
		var angle := 0.34 + i * 0.158
		windows.append(Vector3(cos(angle) * 1.57, -0.035, sin(angle) * 1.57))
	_window_row(world, windows, Vector3(0.070, 0.047, 0.063), window)
	_window_row(world, [Vector3(1.62, 0.14, 0.29), Vector3(1.80, 0.14, 0.29),
		Vector3(1.98, 0.14, 0.29), _berth], Vector3(0.075, 0.04, 0.045), window)
	_window_row(world, [Vector3(2.65, 0.06, 0.06), Vector3(-2.27, 0.29, -1.10),
		Vector3(0.12, 1.04, 0.37)], Vector3(0.05, 0.05, 0.05), _guide)


func _build_traffic(world: Node3D) -> void:
	_add_route(world, ENDEAVOUR, Color("83aec2"), 0.16, [
		Vector3(-4.8, -0.47, 2.35), Vector3(-2.15, -0.63, 2.62), Vector3(2.4, -0.51, 2.32),
		Vector3(4.4, 0.02, 0.6), Vector3(3.42, 0.60, -2.55), Vector3(-3.1, 0.45, -2.8),
		Vector3(-4.8, -0.47, 2.35)], true)
	_add_route(world, RECLAIMER, Color("a99f83"), 0.13, [
		Vector3(5.2, 0.53, -1.72), Vector3(3.7, 0.30, -0.68), Vector3(3.12, 0.24, -0.13),
		Vector3(3.08, 0.23, 0.45), Vector3(3.08, 0.25, 0.83), Vector3(5.2, 0.52, 1.52)])
	_add_route(world, RUSTJACK, Color("c09774"), 0.12, [
		Vector3(-2.56, 0.10, -1.10), Vector3(-2.76, 0.15, -1.03), Vector3(-3.38, 0.2, -0.58),
		Vector3(-4.9, 0.45, 0.73), Vector3(-5.4, 0.80, 2.1)])
	_pose_traffic()


func _add_route(world: Node3D, source: Mesh, tint: Color, scale_factor: float,
		points: Array[Vector3], closed := false) -> void:
	var ship := _mesh(world, source, _metal(tint), Vector3.ZERO)
	ship.scale = Vector3.ONE * scale_factor
	_box(ship, Vector3(0.11, 0.05, 0.05), Vector3(-0.83, 0.04, 0.23), _lamp(Color("9be2ed")))
	traffic.append(ship)
	var path := Curve3D.new()
	for i in points.size():
		var previous := points[i - 1] if i > 0 else (points[-2] if closed else points[i])
		var following := points[i + 1] if i + 1 < points.size() else (points[1] if closed else points[i])
		var tangent := (following - previous) * 0.12
		path.add_point(points[i], -tangent, tangent)
	_routes.append(path)


func _process(delta: float) -> void:
	_clock += delta
	if is_instance_valid(_replacement):
		_replacement_elapsed += delta
		if _replacement_elapsed >= 0.125:
			_replacement_elapsed = 0.0
			Catalogue.pose(_replacement, _clock)
	_guide.albedo_color = Color("73d7e5").lerp(Color("428895"), 0.26 * (sin(_clock * 1.65) + 1.0))
	_pose_traffic()


func _pose_traffic() -> void:
	for i in traffic.size():
		var route := _routes[i]
		var phase := fposmod(_clock / _periods[i] + _offsets[i], 1.0)
		var distance := phase
		if i == 1: distance = smoothstep(0.0, 1.0, phase)
		if i == 2: distance = phase * phase
		var length := route.get_baked_length()
		var at := route.sample_baked(distance * length)
		var ahead := route.sample_baked(minf(length, distance * length + 0.06))
		var direction := (ahead - at).normalized()
		var ship := traffic[i]
		if direction.length_squared() > 0.01:
			var span := direction.cross(Vector3.UP).normalized()
			ship.basis = Basis(direction, span.cross(direction), span).scaled(Vector3.ONE * ship.scale.x)
		ship.position = at
		# The departure route waits out of sight before its next launch.
		ship.visible = i != 2 or phase > 0.16


func _mesh(parent: Node3D, source: Mesh, finish: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = source
	part.material_override = finish
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _box(parent: Node3D, extent: Vector3, at: Vector3, finish: Material) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = extent
	return _mesh(parent, shape, finish, at)


func _window_row(world: Node3D, points: Array[Vector3], extent: Vector3, finish: Material) -> void:
	var shape := BoxMesh.new()
	shape.size = extent
	shape.material = finish
	var row := MultiMesh.new()
	row.transform_format = MultiMesh.TRANSFORM_3D
	row.mesh = shape
	row.instance_count = points.size()
	for i in points.size():
		row.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
	var windows := MultiMeshInstance3D.new()
	windows.multimesh = row
	windows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(windows)


func _metal(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.22
	material.roughness = 0.62
	return material


func _lamp(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
