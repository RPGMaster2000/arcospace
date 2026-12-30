extends Control
## Owns the visual bookends and a bounded wreck render. The expedition owns input.
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Foreground = preload("res://scripts/presentation/star_system/encounter_foreground.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const REVEAL_SECONDS := 0.78
const REPEAT_SECONDS := 0.18
const RETURN_SECONDS := 0.17
const HULL = preload("res://assets/spacecraft/stage11/marauder_hull.obj")
const ARMOUR = preload("res://assets/spacecraft/stage11/marauder_armour.obj")
const MACHINERY = preload("res://assets/spacecraft/stage11/marauder_mechanical.obj")
const ALLOY = preload("res://resources/presentation/materials/naval_base.tres")
const AMBER := Color("f6ae73")

var wreck_view: SubViewport
var wreck_picture: TextureRect
var original_picture: TextureRect
var backdrop: TextureRect
var reticle: Control
var approach: Tween
var leaving := false
var animate := false
var _first_approach := false
var _anchor := Vector2.ZERO
var _beacon := Vector3(0.40, 0.10, 0.26)
var _replacement: Node3D
var _camera: Camera3D
var _key: DirectionalLight3D
var _wreck_area := Rect2()
var _idle_time := 0.0
var _debris: Array[Node3D] = []
var _debris_origins: Array[Vector3] = []
var _render_elapsed := 0.0
var _render_interval := 0.1
var _progress := 1.0:
	set(value):
		_progress = value
		if is_instance_valid(reticle): reticle.queue_redraw()


func present(frozen_map: Texture2D, animated: bool, repeat_visit: bool, marker: Vector2) -> void:
	animate = animated
	var display := get_node_or_null("/root/DisplayProfile")
	if display != null and display.quality.mobile():
		_render_interval = 0.25 if display.quality.frame_limit() <= 30 else 1.0 / 6.0
	_first_approach = animate and not repeat_visit
	_anchor = marker
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	original_picture = _image(self, frozen_map)
	var blur_view := SubViewport.new()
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
	reticle = Control.new()
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reticle.draw.connect(_draw_signal)
	Preferences.events.ui_motion_changed.connect(_motion_changed)
	set_process(animate)
	if not animate:
		original_picture.hide()
		return
	var duration := REVEAL_SECONDS if _first_approach else REPEAT_SECONDS
	_progress = 0.0
	backdrop.modulate.a = 0.0
	wreck_picture.modulate.a = 0.0
	approach = create_tween().set_parallel(true)
	approach.tween_property(self, "_progress", 1.0, duration)
	approach.tween_property(backdrop, "modulate:a", 1.0, duration * 0.72)
	approach.tween_property(wreck_picture, "modulate:a", 1.0, duration * 0.65).set_delay(duration * 0.24)
	if _first_approach:
		var settled := _camera.transform
		_camera.position += _camera.basis.z * 0.35 - _camera.basis.x * 0.20
		_key.light_energy = 0.48
		approach.tween_property(_camera, "transform", settled, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		approach.tween_property(_key, "light_energy", 2.45, duration * 0.55).set_delay(duration * 0.38)
	approach.chain().tween_callback(_settle)


func _settle() -> void:
	original_picture.hide()
	# Idle debris requests individual frames at a bounded cadence.
	wreck_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _motion_changed(profile: int) -> void:
	animate = profile > 0 and not Preferences.skip_cinematics()
	if not animate:
		if is_instance_valid(_replacement): Catalogue.pose(_replacement, 0.0)
		if approach and approach.is_valid(): approach.kill()
		_progress = 1.0
		if is_instance_valid(original_picture): original_picture.hide()
		if is_instance_valid(backdrop): backdrop.modulate.a = 1.0
		if is_instance_valid(wreck_picture): wreck_picture.modulate.a = 1.0
		if is_instance_valid(wreck_view): wreck_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	set_process(animate and not leaving)


func _exit_tree() -> void:
	if Preferences.events.ui_motion_changed.is_connected(_motion_changed):
		Preferences.events.ui_motion_changed.disconnect(_motion_changed)


func fit_wreck(area: Rect2) -> void:
	if not is_instance_valid(wreck_picture): return
	_wreck_area = area
	wreck_picture.position = area.position
	wreck_picture.size = area.size
	reticle.queue_redraw()


func dismiss(restore_map: bool) -> void:
	set_process(false)
	if not restore_map or not animate:
		hide()
		queue_free()
		return
	if leaving: return
	leaving = true
	if approach and approach.is_valid(): approach.kill()
	original_picture.hide()
	wreck_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var exit := create_tween()
	exit.tween_property(self, "modulate:a", 0.0, RETURN_SECONDS)
	exit.tween_callback(queue_free)


func _draw_signal() -> void:
	if _wreck_area.size.x <= 0.0: return
	var fit := minf(_wreck_area.size.x / wreck_view.size.x, _wreck_area.size.y / wreck_view.size.y)
	var origin := _wreck_area.get_center() - Vector2(wreck_view.size) * fit * 0.5
	var target := origin + _camera.unproject_position(_beacon) * fit
	if animate and not leaving:
		# Glint and scan use only the 2D overlay between bounded 3D updates.
		var sweep := fmod(_idle_time * 0.18, TAU)
		reticle.draw_arc(target, 17.0, sweep, sweep + 0.55, 10, Color(AMBER, 0.16), 1.0, true)
		var phase := fmod(_idle_time, 4.8)
		if phase < 0.16:
			var strength := sin(phase / 0.16 * PI)
			reticle.draw_line(target - Vector2(4, 0), target + Vector2(4, 0), Color(AMBER, strength * 0.7), 1.0, true)
			reticle.draw_line(target - Vector2(0, 4), target + Vector2(0, 4), Color(AMBER, strength * 0.7), 1.0, true)
	if not _first_approach or _progress >= 1.0: return
	var start := _anchor * size
	var blend := smoothstep(0.02, 0.77, _progress)
	var point := start.lerp(target, blend)
	var alpha := (1.0 - smoothstep(0.48, 0.94, _progress)) * 0.88
	var span := lerpf(19, 9, blend)
	for angle in [0.0, PI * 0.5, PI, PI * 1.5]:
		reticle.draw_arc(point, span, angle + 0.16, angle + 0.93, 8, Color(AMBER, alpha), 1.4, true)
	reticle.draw_circle(point, 2.6, Color(AMBER, alpha), true, -1.0, true)


func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_idle_time += delta
	if is_instance_valid(reticle): reticle.queue_redraw()
	if leaving or _progress < 1.0 or not is_instance_valid(wreck_view): return
	_render_elapsed += delta
	if _render_elapsed < _render_interval: return
	var elapsed := _render_elapsed
	_render_elapsed = 0.0
	if is_instance_valid(_replacement): Catalogue.pose(_replacement, _idle_time)
	for i in _debris.size():
		var fragment := _debris[i]
		fragment.position = _debris_origins[i] + Vector3(0, sin(_idle_time * 0.23 + i) * 0.035, 0)
		fragment.rotate_y(elapsed * (0.025 + i * 0.006))
	wreck_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _image(parent: Node, texture: Texture2D) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func _part(parent: Node3D, mesh: Mesh, material: Material, position := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = position
	parent.add_child(part)
	return part


func _build_wreck() -> void:
	wreck_view = SubViewport.new()
	Foreground.configure(wreck_view)
	add_child(wreck_view)
	var world := Node3D.new()
	wreck_view.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("849fb9")
	env.ambient_light_energy = 0.54
	environment.environment = env
	world.add_child(environment)
	var plating := ShaderMaterial.new()
	plating.shader = preload("res://shaders/derelict_fracture.gdshader")
	plating.set_shader_parameter("plating", ALLOY.albedo_texture)
	_replacement = Catalogue.optional_model("derelict_starship", true)
	if _replacement != null:
		world.add_child(_replacement)
	else:
		for mesh in [HULL, ARMOUR, MACHINERY]: _part(world, mesh, plating)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("475363")
	metal.metallic = 0.56
	metal.roughness = 0.72
	var spar := BoxMesh.new()
	spar.size = Vector3(0.57, 0.06, 0.055)
	var authored_stage: bool = is_instance_valid(_replacement) and Catalogue.entry("derelict_starship").get("dossier_authored_stage", false)
	for offset in ([] if authored_stage else [Vector3(0.51, 0.025, 0.18), Vector3(0.55, -0.075, 0.05), Vector3(0.48, 0.11, 0.08)]):
		var beam := _part(world, spar, metal, offset)
		beam.rotation_degrees = Vector3(0, -16, -12)
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.24, 0.075, 0.14)
	for offset in [Vector3(1.13, 0.30, 0.37), Vector3(1.56, -0.26, 0.09), Vector3(0.89, -0.36, 0.69)]:
		var debris := _part(world, chunk, metal, offset)
		debris.rotation = offset * 2.6
		_debris.append(debris)
		_debris_origins.append(offset)
	if is_instance_valid(_replacement): _beacon = Catalogue.entry("derelict_starship").get("dossier_marker", _beacon)
	var lamp := StandardMaterial3D.new()
	lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.albedo_color = AMBER
	var bulb := BoxMesh.new()
	bulb.size = Vector3(0.045, 0.025, 0.04)
	_part(world, bulb, lamp, _beacon)
	_key = DirectionalLight3D.new()
	_key.rotation_degrees = Vector3(-48, -32, 0)
	_key.light_color = Color("b1dcff")
	_key.light_energy = 2.45
	world.add_child(_key)
	var beacon := OmniLight3D.new()
	beacon.position = _beacon + Vector3(0.0, 0.02, 0.18)
	beacon.light_color = Color("ff9e61")
	beacon.omni_range = 1.1
	beacon.light_energy = 1.0
	world.add_child(beacon)
	_camera = Camera3D.new()
	var framing := Catalogue.entry("derelict_starship") if is_instance_valid(_replacement) else {}
	_camera.fov = float(framing.get("dossier_fov", 34.0))
	_camera.position = framing.get("dossier_camera", Vector3(1.30, 1.34, 3.19))
	world.add_child(_camera)
	_camera.look_at(framing.get("dossier_target", Vector3(0.08, 0.01, 0.04)), Vector3.UP)
	_camera.rotation.z += float(framing.get("dossier_roll", 0.12))
	_camera.current = true
	wreck_picture = _image(self, wreck_view.get_texture())
	# Keep the tableau above the dossier frame without lifting the frozen map.
	wreck_picture.z_index = 2
	wreck_picture.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	Foreground.configure_picture(wreck_picture)
	wreck_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if animate else SubViewport.UPDATE_ONCE
