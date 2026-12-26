extends Control
## A presentation-only copy of the map destination. The map retains its own world.
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Foreground = preload("res://scripts/presentation/star_system/encounter_foreground.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

var viewport: SubViewport
var model: Node3D
var animated := false
var _kind := ""


func present(kind: String, seed_value: int) -> void:
	_kind = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	visibility_changed.connect(_sync_render)
	viewport = SubViewport.new()
	Foreground.configure(viewport)
	add_child(viewport)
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
	# Planetary destinations represent a local installation, not the planet.
	var visual_kind := "research_station" if kind in ["quarantined_colony", "gas_giant"] else kind
	model = Models.build({"model_kind": visual_kind}, random, null, true, true)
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
	if Preferences.events.ui_motion_changed.is_connected(_motion_changed):
		Preferences.events.ui_motion_changed.disconnect(_motion_changed)
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
