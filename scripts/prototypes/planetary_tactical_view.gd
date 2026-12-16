extends Control
## Orthographic orbital camera and projected lane instruments for the graybox.
## Reuses the holographic UI and spatial projection used by the PoI presentation.
const Anchor = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Meter = preload("res://scripts/ui/holographic/segmented_meter.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const ALLY = Color("80dce5")
const HOSTILE = Color("f49b8b")
const DEFAULT_YAW := 8.0
const DEFAULT_PITCH := 53.0
const MIN_ZOOM := 0.82
const MAX_ZOOM := 2.0
const MAX_YAW := 75.0
const MIN_PITCH := 30.0
const MAX_PITCH := 80.0
const TWIST_THRESHOLD := 8.0
const PINCH_THRESHOLD := 0.10
const TILT_THRESHOLD := 18.0
const TILT_SENSITIVITY := 0.22
const Terrain = preload("res://scripts/prototypes/planetary_battlefield.gd")
var terrain: Node3D
var pan_offset := Vector2.ZERO
var rotation_drag := false
var safe_area := Rect2()
var map: SubViewportContainer
var camera: Camera3D
var groups: Array[Dictionary]
var buttons: Array[Button] = []
var plates: Array[Dictionary] = []
var anchors: Array[Vector2] = []
var slots: Array[int] = [-1, -1, -1]
var yaw := DEFAULT_YAW
var pitch := DEFAULT_PITCH
var zoom := 1.0
var pointer := -2
var origin := Vector2.ZERO
var dragged := false
var fingers: Dictionary = {}
enum Gesture { NONE, PINCH, TWIST, TILT }
var gesture: Gesture = Gesture.NONE
var pair_ids: Array[int] = []
var pair_start: Array[Vector2] = []
var start_yaw := DEFAULT_YAW
var start_pitch := DEFAULT_PITCH
var start_zoom := 1.0
var selected := 1
var highlighted := -1
var highlight_color := Color.WHITE
var lanes: Array[Dictionary] = []
var focus := Vector3.ZERO
var fitted_size := 9.5
var initialized := false
var layout_dirty := true
var last_pose := Transform3D.IDENTITY
var last_lens_size := -1.0
var last_map_size := Vector2.ZERO
var last_positions: Array[Vector3] = []

func setup(view: SubViewportContainer, lens: Camera3D, formations: Array[Dictionary], select_lane: Callable, field: Node3D) -> void:
	terrain = field
	map = view
	camera = lens
	groups = formations
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 3
	for i in range(3):
		var button := Button.new()
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		Presentation.action(button)
		Holo.tactical_action(button, false, ALLY)
		add_child(button)
		button.pressed.connect(select_lane.bind(i))
		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 0)
		button.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 8
		content.offset_right = -8
		content.offset_top = 3
		content.offset_bottom = -3
		var heading := _line(content, 13, Color.WHITE)
		var friendly := _line(content, 12, ALLY)
		var hostile := _line(content, 12, HOSTILE)
		friendly.hide()
		hostile.hide()
		var meter := ProgressBar.new()
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meter.show_percentage = false
		meter.max_value = 100
		meter.custom_minimum_size.y = 5
		content.add_child(meter)
		Meter.attach(meter, ALLY, Color("293c4a"))
		buttons.append(button)
		plates.append({"heading": heading, "friendly": friendly, "hostile": hostile, "meter": meter})
		anchors.append(Vector2.ZERO)

func _line(parent: Control, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Typography.face(Typography.Command))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label

func reset_view() -> void:
	yaw = DEFAULT_YAW
	pitch = DEFAULT_PITCH
	zoom = 1.0
	pan_offset = Vector2.ZERO
	rotation_drag = false
	initialized = false
	pointer = -2
	fingers.clear()
	_clear_pair()
	dragged = false
	slots.assign([-1, -1, -1])
	layout_dirty = true

func rotate_view(relative: Vector2) -> void:
	yaw = clampf(yaw - relative.x * 0.25, -MAX_YAW, MAX_YAW)
	pitch = clampf(pitch + relative.y * 0.20, MIN_PITCH, MAX_PITCH)


func _clear_pair() -> void:
	gesture = Gesture.NONE
	pair_ids.clear()
	pair_start.clear()


func _begin_pair() -> void:
	_clear_pair()
	if fingers.size() != 2: return
	for id in fingers:
		pair_ids.append(int(id))
		pair_start.append(fingers[id])
	start_yaw = yaw
	start_pitch = pitch
	start_zoom = zoom


func _update_pair() -> void:
	if pair_ids.size() != 2 or fingers.size() != 2: return
	var first: Vector2 = fingers[pair_ids[0]]
	var second: Vector2 = fingers[pair_ids[1]]
	var base := pair_start[1] - pair_start[0]
	var current := second - first
	if base.length() < 12.0 or current.length() < 8.0: return
	var ratio := current.length() / base.length()
	var twist := rad_to_deg(base.angle_to(current))
	var a := first - pair_start[0]
	var b := second - pair_start[1]
	var midpoint_shift := (a + b) * 0.5
	if gesture == Gesture.NONE:
		# Compare normalized motion signals, and require both fingers to
		# travel vertically before tilting. Lock the chosen gesture until
		# a finger lifts to avoid accidental zoom during a twist or tilt.
		var pinch_score := absf(log(ratio)) / PINCH_THRESHOLD
		var twist_score := absf(twist) / TWIST_THRESHOLD
		var parallel_vertical := a.y * b.y > 0.0 and minf(absf(a.y), absf(b.y)) >= 8.0 and absf(midpoint_shift.y) > absf(midpoint_shift.x) * 1.4
		var tilt_score := absf(midpoint_shift.y) / TILT_THRESHOLD if parallel_vertical else 0.0
		if maxf(pinch_score,maxf(twist_score,tilt_score)) < 1.0: return
		if tilt_score >= pinch_score and tilt_score >= twist_score: gesture = Gesture.TILT
		elif twist_score >= pinch_score: gesture = Gesture.TWIST
		else: gesture = Gesture.PINCH
	match gesture:
		Gesture.PINCH:
			zoom = clampf(start_zoom * ratio, MIN_ZOOM, MAX_ZOOM)
			_clamp_pan()
		Gesture.TWIST:
			yaw = clampf(start_yaw - twist, -MAX_YAW, MAX_YAW)
		Gesture.TILT:
			pitch = clampf(start_pitch + midpoint_shift.y * TILT_SENSITIVITY, MIN_PITCH, MAX_PITCH)


func set_safe_area(area: Rect2) -> void:
	if safe_area.is_equal_approx(area): return
	safe_area = area
	layout_dirty = true


func pan_view(relative: Vector2) -> void:
	if not is_instance_valid(camera) or size.y <= 0.0: return
	var shift := camera.global_basis.x * (-relative.x * camera.size / size.y)
	var forward := camera.global_basis.y
	forward.y = 0.0
	shift += forward.normalized() * relative.y * camera.size / size.y / maxf(0.5, sin(deg_to_rad(pitch)))
	pan_offset += Vector2(shift.x,shift.z)
	_clamp_pan()


func _clamp_pan() -> void:
	# Bound the logical focus, not an offset around the landing zone.
	# At closer zoom every objective can be centered; at wide zoom the
	# camera stays near the center so the map cannot disappear.
	var reach := clampf((zoom - MIN_ZOOM) / (MAX_ZOOM - MIN_ZOOM), 0.0, 1.0)
	var limit := Vector2(lerpf(9.0, 19.0, reach), lerpf(3.0, 11.0, reach))
	var center := Vector2(-6.0, 0.0)
	pan_offset = (center + pan_offset).clamp(-limit, limit) - center


func zoom_by(factor: float) -> void:
	if factor > 0.0:
		zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
		_clamp_pan()

func sync(data: Array[Dictionary], current: int, cue: int, color: Color, busy: bool) -> void:
	lanes = data
	layout_dirty = true
	selected = current
	highlighted = cue
	highlight_color = color
	for i in range(3):
		var lane: Dictionary = lanes[i]
		var plate := plates[i]
		var button := buttons[i]
		var state := str(lane.status).to_upper() if not lane.status.is_empty() else "%d%%" % roundi(lane.progress)
		plate.heading.text = "%s · %s" % [Model.NAMES[i].to_upper(), state]
		plate.heading.add_theme_color_override("font_color", highlight_color if i == highlighted else (ALLY if i == selected or lane.status == "secured" else Color.WHITE))
		plate.friendly.text = "%d HP · %d ARM%s" % [lane.player.hull, lane.player.shields, " · T" if lane.player.has(preload("res://scripts/combat/traps.gd").KEY) else ""]
		plate.hostile.text = "%d HP · %d ARM" % [lane.enemy.hull, lane.enemy.shields]
		plate.meter.value = lane.progress
		button.set_pressed_no_signal(i == selected)
		button.disabled = busy or not lane.status.is_empty() or lane.player.hull <= 0
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE if busy else Control.MOUSE_FILTER_STOP
		button.accessibility_name = plate.heading.text + " · " + plate.friendly.text + " · " + plate.hostile.text

func _front_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in range(3):
		if not lanes.is_empty() and not lanes[i].status.is_empty(): continue
		var ally: Node3D = groups[i].player
		var hostile: Node3D = groups[i].enemy
		points.append(ally.global_position)
		if lanes.is_empty() or lanes[i].enemy.hull > 0: points.append(hostile.global_position)
	if points.is_empty():
		for group in groups:
			points.append((group.player as Node3D).global_position)
	return points

func update_view(delta: float) -> void:
	if not is_instance_valid(camera) or map.size.x < 1.0 or map.size.y < 1.0 or groups.size() != 3: return
	position = map.get_global_rect().position - (get_parent() as Control).global_position
	size = map.size
	# Fixed tactical orientation and bounded panning, independent of formation
	# motion. The initial focus is the landing half; zoom out reveals the map.
	_clamp_pan()
	var goal := Vector3(-6.0 + pan_offset.x,0.4,pan_offset.y)
	var azimuth := deg_to_rad(yaw)
	var elevation := deg_to_rad(pitch)
	var offset := Vector3(sin(azimuth)*cos(elevation),sin(elevation),cos(azimuth)*cos(elevation))*50.0
	var aspect := size.x / maxf(1.0,size.y)
	var goal_size := maxf(27.0, 46.0 / aspect)
	var ease := 1.0 if not initialized else 1.0 - exp(-12.0 * maxf(delta,0.001))
	focus = focus.lerp(goal,ease)
	fitted_size = lerpf(fitted_size,goal_size,ease)
	initialized = true
	camera.size = fitted_size / zoom
	# The battlefield is full-screen, but the command hand occupies its
	# lower edge. Aim the tactical focus into the unobstructed area.
	var pose := Transform3D(Basis.IDENTITY, offset).looking_at(Vector3.ZERO, Vector3.UP)
	var aim := focus
	if safe_area.has_area():
		var up_on_ground := pose.basis.y
		up_on_ground.y = 0.0
		var vertical_shift := (safe_area.get_center().y - size.y * 0.5) * camera.size / size.y
		aim += up_on_ground.normalized() * vertical_shift / maxf(0.5, sin(elevation))
	camera.global_position = aim + offset
	camera.look_at(aim, Vector3.UP)
	# Avoid running the slot search each rendered frame once the front settles.
	var positions: Array[Vector3] = []
	for group in groups:
		positions.append((group.player as Node3D).global_position)
		positions.append((group.enemy as Node3D).global_position)
	if layout_dirty or not last_pose.is_equal_approx(camera.global_transform) or not is_equal_approx(last_lens_size, camera.size) or not last_map_size.is_equal_approx(size) or positions != last_positions:
		_place_plates()
		last_pose = camera.global_transform
		last_lens_size = camera.size
		last_map_size = size
		last_positions = positions
		layout_dirty = false

func _place_plates() -> void:
	var safe := safe_area if safe_area.has_area() else Rect2(Vector2(5, 5), (size - Vector2(10, 10)).max(Vector2.ONE))
	var extent := Vector2(clampf(size.x / 5.2, 128.0, 156.0), 34.0)
	# Godot enforces the button theme minimum when assigning size. Reserve the
	# real extent before searching, otherwise a bottom slot may overflow.
	for button in buttons:
		extent = extent.max(button.get_combined_minimum_size())
	if safe.size.x < extent.x or safe.size.y < extent.y: return
	var obstacles: Array[Rect2] = []
	var subjects: Array[Rect2] = []
	for i in range(3):
		var a: Node3D = groups[i].player
		var e: Node3D = groups[i].enemy
		var allied_at := Anchor.project_world(camera, a.global_position + Vector3.UP * 0.5, Rect2(Vector2.ZERO, size))
		var enemy_at := Anchor.project_world(camera, e.global_position + Vector3.UP * 0.5, Rect2(Vector2.ZERO, size))
		var center := (allied_at + enemy_at) * 0.5
		if not center.is_finite(): center = safe.get_center()
		anchors[i] = center
		for point in [allied_at, enemy_at]:
			if point.is_finite(): subjects.append(Rect2(point - Vector2(32, 18), Vector2(64, 36)))
	var order: Array[int] = [highlighted if highlighted >= 0 else selected]
	for i in range(3):
		if i not in order: order.append(i)
	for i in order:
		var button := buttons[i]
		var preferred := anchors[i] - Vector2(extent.x * 0.5, extent.y + 24.0)
		var candidates := Anchor.negative_slots(safe, extent, preferred)
		var slot := Anchor.negative_slot(anchors[i], extent, safe, candidates, obstacles, subjects, slots[i], 20.0)
		button.visible = slot >= 0
		if slot < 0: continue
		slots[i] = slot
		button.position = candidates[slot]
		button.size = extent
		obstacles.append(Rect2(button.position, button.size).grow(4.0))
	queue_redraw()

func occupied_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for button in buttons:
		if button.visible: result.append(button.get_global_rect())
	return result

func _draw() -> void:
	for i in buttons.size():
		var button := buttons[i]
		if not button.visible or not anchors[i].is_finite(): continue
		var rect := Rect2(button.position, button.size)
		var point := anchors[i].clamp(Vector2.ZERO, size)
		var attach := point.clamp(rect.position, rect.end)
		var ink := highlight_color if i == highlighted else (ALLY if i == selected else Color("829ba9"))
		draw_line(attach, point, ink, 1.5, true)
		draw_arc(point, 5, 0, TAU, 16, ink, 1.5, true)

func lane_at(point: Vector2) -> int:
	if not is_instance_valid(camera) or map.size.x <= 0.0 or map.size.y <= 0.0: return -1
	var source := point * camera.get_viewport().get_visible_rect().size / map.size
	var hit: Variant = Plane(Vector3.UP, 0).intersects_ray(camera.project_ray_origin(source), camera.project_ray_normal(source))
	if hit is not Vector3 or not is_instance_valid(terrain): return -1
	return terrain.lane_at(hit)

## Left drag / single-finger pan; right drag adjusts bounded orientation.
## Two-finger pinch zooms, twist rotates, parallel vertical drag tilts.
func handle_input(event: InputEvent, select_lane: Callable) -> bool:
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == -1: return false
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(1.12 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			return true
		if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return false
		if event.pressed:
			pointer = -1
			origin = event.position
			rotation_drag = event.button_index == MOUSE_BUTTON_RIGHT
			dragged = rotation_drag
		elif pointer == -1:
			if not dragged and event.button_index == MOUSE_BUTTON_LEFT:
				var lane := lane_at(event.position)
				if lane >= 0: select_lane.call(lane)
			pointer = -2
		return true
	if event is InputEventMouseMotion and pointer == -1:
		if event.position.distance_to(origin) >= 6.0: dragged = true
		if dragged:
			if rotation_drag: rotate_view(event.relative)
			else: pan_view(event.relative)
		return true
	if event is InputEventMagnifyGesture:
		zoom_by(event.factor)
		return true
	if event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = event.position
			if fingers.size() == 1:
				pointer = event.index
				origin = event.position
				dragged = false
			else:
				dragged = true
				if fingers.size() == 2: _begin_pair()
				else: _clear_pair()
		else:
			if not dragged and fingers.size() == 1 and pointer == event.index:
				var lane := lane_at(event.position)
				if lane >= 0: select_lane.call(lane)
			fingers.erase(event.index)
			_clear_pair()
			pointer = -2 if fingers.is_empty() else int(fingers.keys()[0])
			if fingers.size() == 2: _begin_pair()
			if not fingers.is_empty(): dragged = true
		return true
	if event is InputEventScreenDrag and fingers.has(event.index):
		fingers[event.index] = event.position
		if fingers.size() == 2:
			_update_pair()
			dragged = true
		elif fingers.size() == 1:
			if event.position.distance_to(origin) >= 6.0: dragged = true
			if dragged: pan_view(event.relative)
		return true
	return false
