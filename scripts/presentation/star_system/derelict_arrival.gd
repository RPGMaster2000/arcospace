extends Control
## Cosmetic vignette only. Owns no navigation, choices, or expedition state.
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const REVEAL_SECONDS := 0.46
const REPEAT_SECONDS := 0.18
const RETURN_SECONDS := 0.16
var wreck_view: SubViewport
var blur_view: SubViewport
var wreck_picture: TextureRect
var original_picture: TextureRect
var backdrop: TextureRect
var approach: Tween
var beacon_motion: Tween
var leaving := false
var animate := false


func present(frozen_map: Texture2D, animated: bool, repeat_visit: bool) -> void:
	animate = animated
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	original_picture = _image(self, frozen_map)
	blur_view = SubViewport.new()
	blur_view.size = Vector2i(384, 216)
	blur_view.world_2d = World2D.new()
	add_child(blur_view)
	var input := _image(blur_view, frozen_map)
	var blur := ShaderMaterial.new()
	blur.shader = preload("res://shaders/derelict_map_blur.gdshader")
	input.material = blur
	blur_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	backdrop = _image(self, blur_view.get_texture())
	_build_wreck()
	if not animate:
		original_picture.hide()
		return
	var duration := REPEAT_SECONDS if repeat_visit else REVEAL_SECONDS
	backdrop.modulate.a = 0.0
	wreck_picture.modulate.a = 0.0
	approach = create_tween().set_parallel(true)
	approach.tween_property(backdrop, "modulate:a", 1.0, duration)
	approach.tween_property(wreck_picture, "modulate:a", 1.0, duration * 0.85)
	var camera := wreck_view.get_camera_3d()
	if not repeat_visit:
		camera.position *= 1.14
		approach.tween_property(camera, "position", camera.position / 1.14, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	approach.chain().tween_callback(original_picture.hide)


func fit_wreck(area: Rect2) -> void:
	if not is_instance_valid(wreck_picture): return
	wreck_picture.position = area.position
	wreck_picture.size = area.size


func dismiss(restore_map: bool) -> void:
	if leaving: return
	if not restore_map or not animate:
		hide()
		queue_free()
		return
	leaving = true
	if approach and approach.is_valid(): approach.kill()
	if beacon_motion and beacon_motion.is_valid(): beacon_motion.kill()
	original_picture.hide()
	wreck_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var exit := create_tween()
	exit.tween_property(self, "modulate:a", 0.0, RETURN_SECONDS)
	exit.tween_callback(queue_free)


func _image(parent: Node, texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func _build_wreck() -> void:
	wreck_view = SubViewport.new()
	wreck_view.size = Vector2i(512, 288)
	wreck_view.own_world_3d = true
	wreck_view.transparent_bg = true
	add_child(wreck_view)
	var world := Node3D.new()
	wreck_view.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7a99ba")
	env.ambient_light_energy = 0.8
	environment.environment = env
	world.add_child(environment)
	var rng := RandomNumberGenerator.new()
	rng.seed = 197
	var wreck: Node3D = Models.build({"model_kind": "derelict_starship"}, rng)
	wreck.rotation_degrees.y = -10.0
	world.add_child(wreck)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, -35, 18)
	key.light_color = Color("c9e6ff")
	key.light_energy = 2.0
	world.add_child(key)
	var beacon := OmniLight3D.new()
	beacon.position = Vector3(-1.0, 0.7, 0.5)
	beacon.light_color = Color("ff8357")
	beacon.omni_range = 4.0
	beacon.light_energy = 1.1
	world.add_child(beacon)
	var camera := Camera3D.new()
	camera.fov = 37.0
	camera.position = Vector3(3.0, 1.25, 4.9)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	wreck_picture = _image(self, wreck_view.get_texture())
	wreck_picture.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	wreck_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wreck_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if animate else SubViewport.UPDATE_ONCE
	if animate:
		beacon_motion = create_tween().set_loops()
		beacon_motion.tween_property(beacon, "light_energy", 0.35, 0.78)
		beacon_motion.tween_property(beacon, "light_energy", 1.2, 0.90)
