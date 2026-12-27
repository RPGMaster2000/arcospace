extends Control
## A presentation-only copy of the map destination. The map retains its own world.
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Foreground = preload("res://scripts/presentation/star_system/encounter_foreground.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

var viewport: SubViewport
var model: Node3D
var animated := false
var _kind := ""
var _quality: RefCounted


func present(kind: String, seed_value: int) -> void:
	_kind = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	visibility_changed.connect(_sync_render)
	viewport = SubViewport.new()
	Foreground.configure(viewport)
	add_child(viewport)
	var display := get_node_or_null("/root/DisplayProfile")
	if display != null:
		_quality = display.quality
		_quality.changed.connect(_sync_quality)
		_sync_quality()
	var world := Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("9ab8d0")
	settings.ambient_light_energy = 0.75
	environment.environment = settings
	world.add_child(environment)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	# Planetary destinations show the service site rather than an entire planet.
	if kind == "quarantined_colony":
		model = _colony_site()
	elif kind == "gas_giant":
		model = _gas_harvester()
	else:
		model = Models.build({"model_kind": kind}, random, null, true, true)
	world.add_child(model)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, -35, 0)
	light.light_color = Color("c4e6ff")
	light.light_energy = 2.0
	world.add_child(light)
	var camera := Camera3D.new()
	camera.position = Vector3(4.5, 3.0, 6.5)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO)
	# Facilities and wreckage need a closer read, while broad phenomena retain
	# enough room for their translucent edges at both landscape ratios.
	camera.fov = 38.0 if kind in ["spatial_anomaly", "radiation_nebula", "unstable_wormhole"] else 26.0
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	Foreground.configure_picture(picture)
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Preferences.events.ui_motion_changed.connect(_motion_changed)
	_motion_changed(Preferences.ui_motion())
	if animated:
		preload("res://scripts/ui/holographic/motion.gd").reveal(self, 0.18)
	queue_redraw()


func _sync_quality() -> void:
	if not is_instance_valid(viewport) or _quality == null: return
	viewport.size = Vector2i(640, 360) if _quality.mobile() else Foreground.SIZE
	_sync_render()


func _colony_site() -> Node3D:
	var site := Node3D.new()
	site.set_meta("dossier_site", "colony")
	var pad := CylinderMesh.new()
	pad.top_radius = 1.65
	pad.bottom_radius = 1.76
	pad.height = 0.18
	pad.radial_segments = 24
	Models.part(site, pad, Color("535f62"), Vector3(0, -0.3, 0))
	var module := BoxMesh.new()
	module.size = Vector3(0.7, 0.42, 0.9)
	for at in [Vector3(-0.75, 0, 0), Vector3(0, 0, -0.35), Vector3(0.75, 0, 0)]:
		Models.part(site, module, Color("799193"), at)
	var roof := BoxMesh.new()
	roof.size = Vector3(0.58, 0.04, 0.62)
	for at in [Vector3(-0.75, 0.23, 0), Vector3(0, 0.23, -0.35), Vector3(0.75, 0.23, 0)]:
		Models.part(site, roof, Color("334c5c"), at)
	var window := BoxMesh.new()
	window.size = Vector3(0.12, 0.08, 0.018)
	for center in [Vector3(-0.75, 0.03, 0.46), Vector3(0, 0.03, 0.11), Vector3(0.75, 0.03, 0.46)]:
		for offset in [-0.20, 0.0, 0.20]:
			var light := Models.part(site, window, Color("b9e8ef"), center + Vector3(offset, 0, 0))
			light.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mast := CylinderMesh.new()
	mast.top_radius = 0.035
	mast.bottom_radius = 0.05
	mast.height = 0.62
	mast.radial_segments = 8
	Models.part(site, mast, Color("a4b7bf"), Vector3(0, 0.55, -0.35))
	Models.beacon(site, Vector3(0, 0.88, -0.35), Color("80ddec"), 0.055)
	Models.ring(site, 1.38, Color("839ca0"), Vector3(0, -0.19, 0))
	for at in [Vector3(-1.25, -0.14, 0.75), Vector3(1.25, -0.14, 0.75)]:
		Models.beacon(site, at, Color("ffb76f"), 0.07)
	var cargo := preload("res://third_party/kenney_station_details/container-wide.glb")
	for at in [Vector3(-0.88, -0.05, 0.75), Vector3(0.78, -0.05, 0.75)]:
		var container := cargo.instantiate() as Node3D
		container.position = at
		container.scale = Vector3.ONE * 0.25
		site.add_child(container)
	return site


func _gas_harvester() -> Node3D:
	var site := Node3D.new()
	site.set_meta("dossier_site", "harvester")
	Models._decorate_station(site, Models.Station.Profile.Form.EXTRACTION, true)
	var intake := CylinderMesh.new()
	intake.top_radius = 0.20
	intake.bottom_radius = 0.32
	intake.height = 1.8
	intake.radial_segments = 12
	Models.part(site, intake, Color("536b79"), Vector3(0, -0.9, 0))
	Models.ring(site, 0.55, Color("8ec8d4"), Vector3(0, -1.72, 0))
	Models.beacon(site, Vector3(0, -1.86, 0), Color("87def1"), 0.11)
	return site


func _motion_changed(profile: int) -> void:
	animated = profile > 0 and not Preferences.skip_cinematics()
	_sync_render()


func _sync_render() -> void:
	if not is_instance_valid(viewport): return
	var shown := is_visible_in_tree()
	viewport.render_target_update_mode = (SubViewport.UPDATE_ALWAYS if animated else SubViewport.UPDATE_ONCE) if shown else SubViewport.UPDATE_DISABLED
	set_process(shown and animated)


func _draw() -> void:
	var marker = preload("res://scripts/presentation/star_system/poi_marker.gd")
	var category: String = marker.CATEGORY.get(_kind, marker.TACTICAL_CATEGORIES.get(_kind, "utility"))
	var ink: Color = marker.CATEGORY_INK.get(category, Color("81caff"))
	ink.a = 0.6
	var r := Rect2(Vector2(14, 14), size - Vector2(28, 28))
	if r.size.x < 80 or r.size.y < 80: return
	var length := minf(26.0, minf(r.size.x, r.size.y) * 0.1)
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		draw_line(corner + Vector2(length * sx, 0), corner, ink, 1.0, true)
		draw_line(corner, corner + Vector2(0, length * sy), ink, 1.0, true)


func _process(delta: float) -> void:
	# Billboard phenomena animate in their shaders and must keep facing the lens.
	if is_instance_valid(model) and _kind not in ["spatial_anomaly", "radiation_nebula"]:
		model.rotate_y(delta * 0.06)


func _exit_tree() -> void:
	if _quality != null and _quality.changed.is_connected(_sync_quality):
		_quality.changed.disconnect(_sync_quality)
	if Preferences.events.ui_motion_changed.is_connected(_motion_changed):
		Preferences.events.ui_motion_changed.disconnect(_motion_changed)
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
