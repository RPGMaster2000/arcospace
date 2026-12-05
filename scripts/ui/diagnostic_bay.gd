extends Control
## A single transparent preview above the projection grid. No simulation clock.
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
var viewport := SubViewport.new()
var surface := SubViewportContainer.new()
var scan_clock := 0.0
var pivot := Node3D.new()
var camera := Camera3D.new()
var model: Node3D
var profile: Resource
var hull_caption := ""
var shield_caption := ""
var caption_font := 18
var dragging := false
var spin := true


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	tooltip_text = "Drag or use Left and Right to rotate the ship"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.stretch = true
	surface.add_child(viewport)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	viewport.add_child(pivot)
	viewport.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position = Vector3(3.5, 5.2, 7.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	for lighting in [[Vector3(-48, -32, 0), Color("d4e4f5"), 1.08], [Vector3(-22, 145, 0), Color("77bfff"), 0.85]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = lighting[0]
		light.light_color = lighting[1]
		light.light_energy = lighting[2]
		viewport.add_child(light)
	resized.connect(_fit)
	visibility_changed.connect(_activity)
	_activity()


func inspect(ship: Resource) -> void:
	if profile == ship: return
	profile = ship
	if is_instance_valid(model):
		pivot.remove_child(model)
		model.queue_free()
	model = ship.model_scene.instantiate()
	pivot.add_child(model)
	model.set_hull_color(ship.hull_color)
	model.set_hull_strength(ship.hull_capacity)
	model.get_node("Shield").hide()
	model.process_mode = Node.PROCESS_MODE_DISABLED
	for light in model.find_children("*", "Light3D", true, false): light.hide()
	var bounds := AABB()
	for part: MeshInstance3D in model.get_node("Body").find_children("*", "MeshInstance3D", true, false):
		var local_box: AABB = (pivot.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		bounds = bounds.merge(local_box)
	model.position -= bounds.get_center()
	pivot.rotation.y = -0.37
	pivot.set_meta("diameter", maxf(bounds.size.x, bounds.size.z))
	spin = true
	_fit()


func _fit() -> void:
	if size.x > 0 and size.y > 0:
		var scale := minf(Vector2(get_window().size).x / get_viewport_rect().size.x,
			Vector2(get_window().size).y / get_viewport_rect().size.y)
		surface.stretch_shrink = 2 if scale < 0.7 else 1
		camera.size = float(pivot.get_meta("diameter", 4.0)) * maxf(0.76, 1.48 * size.y / size.x)
	queue_redraw()


func _activity() -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	set_process(is_visible_in_tree() and Motion.duration(1) > 0 and spin)
	dragging = false


func _process(delta: float) -> void:
	pivot.rotate_y(delta * 0.075)
	scan_clock += delta
	if scan_clock > 0.05:
		scan_clock = 0.0
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
		if dragging: grab_focus()
	elif event is InputEventMouseMotion and dragging:
		rotate_ship(event.relative.x * 0.009)
	elif event is InputEventScreenDrag:
		rotate_ship(event.relative.x * 0.009)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		rotate_ship(-0.15 if event.is_action_pressed("ui_left") else 0.15)
	else: return
	accept_event()


func rotate_ship(angle: float) -> void:
	spin = false
	set_process(false)
	pivot.rotate_y(angle)
	queue_redraw()


func _draw() -> void:
	var center := size * Vector2(0.50, 0.66)
	var radius := Vector2(size.x * 0.42, size.y * 0.19)
	var ink := Color("518398")
	for i in range(-9, 10):
		var x := center.x + i * size.x / 16
		draw_line(Vector2(x, size.y * 0.34), Vector2(center.x + (x-center.x)*2.5, size.y), Color(ink,0.12))
	for i in range(1, 10):
		var y := size.y * (0.34 + pow(i/9.0, 1.7)*0.66)
		draw_line(Vector2(0,y), Vector2(size.x,y), Color(ink,0.13))
	for factor in [1.0, 0.96, 0.72]:
		var points := PackedVector2Array()
		for i in 97: points.append(center + Vector2.from_angle(TAU*i/96.0) * radius * factor)
		draw_polyline(points, Color(ink,0.58 if factor == 1.0 else 0.26),1.5,true)
	for i in 60:
		var vec := Vector2.from_angle(TAU*i/60.0) * radius
		draw_line(center+vec, center+vec*(1.055 if i%5 == 0 else 1.018), Color("75abb9"),1.2,true)
	var sweep := fposmod(pivot.rotation.y * 1.2 + 0.5, 1.0)
	var beam_y := size.y * (0.36 + sweep * 0.53)
	draw_line(Vector2(size.x * 0.12, beam_y), Vector2(size.x * 0.88, beam_y), Color("254450"))
	for index in 2:
		var near := Vector2(0.40,0.43) if index == 0 else Vector2(0.64,0.50)
		var elbow := Vector2(0.23,0.18) if index == 0 else Vector2(0.81,0.24)
		var end := Vector2(0.04,elbow.y) if index == 0 else Vector2(0.97,elbow.y)
		draw_polyline(PackedVector2Array([near*size,elbow*size,end*size]),Color("54889d"),1.4,true)
		var caption := hull_caption if index == 0 else shield_caption
		var width := Style.DISPLAY_FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_font).x
		var at := Vector2(end.x * size.x - (width if index == 1 else 0.0),
			maxf(float(caption_font), elbow.y * size.y - 7))
		draw_string(Style.DISPLAY_FONT, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, caption_font, Color("c4e6ed"))
	if has_focus(): draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE*2), Color("87ccdf"),false,2)
