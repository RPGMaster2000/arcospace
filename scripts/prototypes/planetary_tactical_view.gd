extends Control
## Orbital camera and stationary checkpoint minimap.
## Reuses the holographic UI and spatial projection used by the PoI presentation.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const LaneProgress = preload("res://scripts/prototypes/planetary_lane_progress.gd")
const Durability = preload("res://scripts/prototypes/planetary_durability.gd")
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const ALLY = Color("80dce5")
const HOSTILE = Color("f49b8b")
const DEFAULT_YAW := 8.0
const DEFAULT_PITCH := 53.0
const CANYON_FOV := 38.0
const ISO_FOV := 18.0
const ISO_PITCH := 52.0
const ISO_YAW := -35.0
const CANYON_FRAMING := 0.91
const MIN_ZOOM := 0.82
const MAX_ZOOM := 2.0
const ENGAGEMENT_ZOOM := 2.8
const MAX_YAW := 75.0
const MIN_PITCH := 30.0
const MAX_PITCH := 80.0
const TouchCamera = preload("res://scripts/presentation/cameras/touch_camera_gesture.gd")
const Occlusion = preload("res://scripts/prototypes/planetary_camera_occlusion.gd")
const Terrain = preload("res://scripts/prototypes/planetary_battlefield.gd")
var terrain: Node3D
var explore_canyon := false
var explore_valley := false
var mobile_engagement := false
var isometric_view := false
var displayed_fov := CANYON_FOV
var pan_offset := Vector2.ZERO
var rotation_drag := false
var safe_area := Rect2()
var map: SubViewportContainer
var camera: Camera3D
var groups: Array[Dictionary]
var buttons: Array[Button] = []
var plates: Array[Dictionary] = []
var formation_readouts: Dictionary = {}
var yaw := DEFAULT_YAW
var pitch := DEFAULT_PITCH
var zoom := 1.0
var pointer := -2
var origin := Vector2.ZERO
var dragged := false
var fingers: Dictionary = {}
enum Gesture { NONE, PINCH, TWIST, TILT }
var gesture: int = Gesture.NONE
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
var displayed_zoom := 1.0
var displayed_yaw := DEFAULT_YAW
var displayed_pitch := DEFAULT_PITCH
var initialized := false
var directing := false
var saved_view := Vector3.ZERO
var saved_angles := Vector2.ZERO
var engagement_target := Vector3.ZERO
var engagement_focused := false
var saved_engagement := Vector3.ZERO
var saved_engagement_focused := false
var engagement_lane := -1
var saved_engagement_lane := -1
var occlusion := Occlusion.new()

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
		button.custom_minimum_size = Vector2(216, 60)
		Presentation.action(button)
		Holo.tactical_action(button, false, ALLY)
		add_child(button)
		button.pressed.connect(func():
			select_lane.call(i)
			focus_lane(i))
		var progress := LaneProgress.new()
		button.add_child(progress)
		progress.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 2)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		button.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var heading := _line(content, 15, Color.WHITE)
		heading.add_theme_font_override("font", Typography.face(Typography.Heading))
		var strength := HBoxContainer.new()
		strength.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strength.alignment = BoxContainer.ALIGNMENT_CENTER
		strength.add_theme_constant_override("separation", 6)
		content.add_child(strength)
		var ally := build_durability(strength, ALLY, 15)
		var enemy := build_durability(strength, HOSTILE, 15, true)
		var terminal := _line(strength, 13, Color.WHITE)
		terminal.custom_minimum_size = Vector2(94, 28)
		terminal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		terminal.hide()
		buttons.append(button)
		plates.append({"heading": heading, "progress": progress, "strength": strength, "ally": ally, "enemy": enemy, "terminal": terminal})
	for side in ["player", "enemy"]:
		var widget := Durability.new()
		widget.name = side.capitalize() + "FormationTelemetry"
		widget.mirrored = side == "enemy"
		widget.faction_colors = true
		add_child(widget)
		widget.hide()
		formation_readouts[side] = widget

# Shared, fixed-pixel health bar and armor pips. The overview keeps the same
# touch regions and accessible exact values while avoiding numeric clutter.
static func build_durability(parent: Control, _tint: Color, _font_size: int, mirrored := false) -> Dictionary:
	var widget := Durability.new()
	widget.mirrored = mirrored
	widget.faction_colors = true
	widget.custom_minimum_size = Vector2(94, 28)
	parent.add_child(widget)
	return {"root": widget}

static func sync_durability(readout: Dictionary, values: Dictionary, active := true) -> void:
	readout.root.visible = active
	readout.root.sync_values(values)

func update_formation_readouts(blocked: Array[Rect2]) -> Array[Rect2]:
	var used: Array[Rect2] = []
	if not is_instance_valid(camera) or map.size.x <= 0.0 or map.size.y <= 0.0: return used
	var index := highlighted if highlighted >= 0 and highlighted < groups.size() else selected
	var area := map.get_global_rect().grow(-4.0)
	var source_size := camera.get_viewport().get_visible_rect().size
	if source_size.x <= 0 or source_size.y <= 0: return used
	for side in ["player", "enemy"]:
		var widget = formation_readouts[side]
		var formation: Node3D = groups[index][side]
		var instrument = formation.get_node("FormationInstrument")
		if not instrument._present or not formation.is_visible_in_tree():
			widget.hide()
			continue
		var target := formation.global_position + Vector3(0, 1.5, 0)
		if camera.is_position_behind(target):
			widget.hide()
			continue
		var projected := map.get_global_rect().position + camera.unproject_position(target) * map.size / source_size
		if not area.has_point(projected):
			widget.hide()
			continue
		var width := 112.0 if map.size.x < 1000.0 else 132.0
		widget.size = Vector2(width, 29.0 if map.size.x < 1000.0 else 32.0)
		widget.sync_values(instrument.durability_values)
		var placed := false
		# Maintain the unambiguous directly-above-unit association. A small
		# upward offset avoids a neighbouring readout; never paint over HUD.
		for offset in [0.0, widget.size.y + 3.0]:
			var rect := Rect2(projected - Vector2(widget.size.x * .5, widget.size.y + 5.0 + offset), widget.size)
			if not area.encloses(rect): continue
			if blocked.any(func(b): return b.intersects(rect.grow(2.0))) or used.any(func(b): return b.intersects(rect.grow(2.0))): continue
			widget.global_position = rect.position
			widget.show()
			used.append(rect)
			placed = true
			break
		if not placed: widget.hide()
	return used


func mount_minimap(parent: Control) -> void:
	for button in buttons: button.reparent(parent, false)

func focus_lane(i: int) -> void:
	if i < 0 or i >= groups.size(): return
	# The two formation roots follow their actual seeded roads and height.
	# A fixed world offset cannot frame all uneven procedural engagements.
	engagement_target = groups[i].player.global_position.lerp(groups[i].enemy.global_position, 0.5)
	engagement_focused = true
	engagement_lane = i
	pan_offset = Vector2(engagement_target.x + (2.0 if explore_valley else 6.0), engagement_target.z)
	if isometric_view and not directing:
		zoom = 2.0
		yaw = ISO_YAW
		pitch = ISO_PITCH
	elif mobile_engagement or isometric_view:
		zoom = ENGAGEMENT_ZOOM
		# Broadside view of the actual opposing formations, not a fixed map
		# direction. The selected lane reads left-to-right on a narrow phone.
		var axis: Vector3 = groups[i].enemy.global_position - groups[i].player.global_position
		if Vector2(axis.x, axis.z).length() > .1:
			yaw = rad_to_deg(atan2(-axis.z, axis.x))
		pitch = 43.0
	else:
		zoom = maxf(zoom, 1.9)

func show_overview() -> void:
	directing = false
	engagement_focused = false
	engagement_lane = -1
	pan_offset = Vector2.ZERO
	zoom = 1.0
	yaw = ISO_YAW if isometric_view else (-12.0 if explore_valley else DEFAULT_YAW)
	pitch = ISO_PITCH if isometric_view else (48.0 if explore_valley else DEFAULT_PITCH)

func toggle_isometric() -> void:
	if not explore_valley: return
	finish_direction()
	isometric_view = not isometric_view
	if not isometric_view:
		yaw = -12.0
		pitch = 48.0
	if engagement_focused:
		focus_lane(selected)
	else:
		# Keep manual panning and zoom; only establish the new viewpoint.
		yaw = ISO_YAW if isometric_view else -12.0
		pitch = ISO_PITCH if isometric_view else 48.0

func toggle_engagement() -> void:
	if engagement_focused and zoom > 1.25:
		show_overview()
	else:
		focus_lane(selected)

func begin_direction() -> void:
	saved_view = Vector3(pan_offset.x, pan_offset.y, zoom)
	saved_angles = Vector2(yaw,pitch)
	saved_engagement = engagement_target
	saved_engagement_focused = engagement_focused
	saved_engagement_lane = engagement_lane
	directing = Preferences.ui_motion() > 0 and not Preferences.skip_cinematics() and fingers.is_empty() and pointer == -2

func direct_lane(i: int) -> void:
	if Preferences.ui_motion() == 0 or Preferences.skip_cinematics(): finish_direction()
	if directing: focus_lane(i)

func finish_direction() -> void:
	if directing:
		pan_offset = Vector2(saved_view.x, saved_view.y)
		zoom = saved_view.z
		if mobile_engagement or isometric_view:
			yaw = saved_angles.x
			pitch = saved_angles.y
		engagement_target = saved_engagement
		engagement_focused = saved_engagement_focused
		engagement_lane = saved_engagement_lane
	directing = false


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
	directing = false
	engagement_focused = false
	engagement_lane = -1
	if explore_valley: occlusion.reset()
	engagement_target = Vector3.ZERO
	yaw = ISO_YAW if isometric_view else (-12.0 if explore_valley else DEFAULT_YAW)
	pitch = ISO_PITCH if isometric_view else (48.0 if explore_valley else DEFAULT_PITCH)
	zoom = 1.0
	pan_offset = Vector2.ZERO
	rotation_drag = false
	initialized = false
	pointer = -2
	fingers.clear()
	_clear_pair()
	dragged = false

func rotate_view(relative: Vector2) -> void:
	yaw = _bound_yaw(yaw - relative.x * 0.25)
	pitch = _bound_pitch(pitch + relative.y * 0.20)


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
		gesture = TouchCamera.classify(a, b, ratio, twist)
	match gesture:
		Gesture.PINCH:
			zoom = _bound_zoom(start_zoom * ratio)
			_exit_close_on_zoom()
			_clamp_pan()
		Gesture.TWIST:
			yaw = _bound_yaw(start_yaw - twist)
		Gesture.TILT:
			pitch = _bound_pitch(start_pitch + midpoint_shift.y * TouchCamera.TILT_SENSITIVITY)


func set_safe_area(area: Rect2) -> void:
	if safe_area.is_equal_approx(area): return
	safe_area = area


func pan_view(relative: Vector2) -> void:
	if not is_instance_valid(camera) or size.y <= 0.0: return
	var shift := camera.global_basis.x * (-relative.x * camera.size / size.y)
	var forward := camera.global_basis.y
	forward.y = 0.0
	shift += forward.normalized() * relative.y * camera.size / size.y / maxf(0.5, sin(deg_to_rad(pitch)))
	engagement_focused = false
	pan_offset += Vector2(shift.x,shift.z)
	_clamp_pan()


func _bound_yaw(value: float) -> float:
	return wrapf(value, -180.0, 180.0) if explore_canyon else clampf(value, -MAX_YAW, MAX_YAW)

func _bound_pitch(value: float) -> float:
	return clampf(value, 16.0 if explore_canyon else MIN_PITCH, 86.0 if explore_canyon else MAX_PITCH)

func _bound_zoom(value: float) -> float:
	return clampf(value, 0.62 if explore_canyon else MIN_ZOOM, 2.8 if explore_canyon else MAX_ZOOM)

func _clamp_pan() -> void:
	# Explicit engagement framing is authoritative, manual panning stays bounded.
	if engagement_focused: return
	if explore_valley:
		# Seeded routes can extend past the old authored canyon pan limits.
		var low:=Vector2(INF,INF)
		var high:=Vector2(-INF,-INF)
		for curve: Curve3D in terrain.curves:
			for i in curve.point_count:
				var p:=curve.get_point_position(i)
				var point:=Vector2(p.x,p.z)
				low=low.min(point)
				high=high.max(point)
		var center:=Vector2(-2.0,0.0)
		var margin:=Vector2(3.0,3.0)
		pan_offset=(center+pan_offset).clamp(low-margin,high+margin)-center
		return
	if explore_canyon:
		var center := Vector2(-6.0, 0.0)
		var limit := Vector2(30.0, 21.0)
		pan_offset = (center + pan_offset).clamp(-limit, limit) - center
		return
	# Bound the logical focus, not an offset around the landing zone.
	# At closer zoom every objective can be centered; at wide zoom the
	# camera stays near the center so the map cannot disappear.
	var reach := clampf((zoom - MIN_ZOOM) / (MAX_ZOOM - MIN_ZOOM), 0.0, 1.0)
	var limit := Vector2(lerpf(9.0, 19.0, reach), lerpf(3.0, 11.0, reach))
	var center := Vector2(-6.0, 0.0)
	pan_offset = (center + pan_offset).clamp(-limit, limit) - center


func _exit_close_on_zoom() -> void:
	if mobile_engagement and engagement_focused and zoom <= 1.15:
		# Pinch back to the full map without leaving it centered on a remote
		# engagement. Deliberate panning is still available in either view.
		engagement_focused = false
		engagement_lane = -1
		pan_offset = Vector2.ZERO

func zoom_by(factor: float) -> void:
	if factor > 0.0:
		zoom = _bound_zoom(zoom * factor)
		_exit_close_on_zoom()
		_clamp_pan()

func sync(data: Array[Dictionary], current: int, cue: int, color: Color, busy: bool) -> void:
	lanes = data
	selected = current
	highlighted = cue
	highlight_color = color
	for i in range(3):
		var lane: Dictionary = lanes[i]
		var plate := plates[i]
		var button := buttons[i]
		var count := "%d/%d" % [lane.conquered, Model.Checkpoints.COUNT]
		var state := str(lane.status).to_upper()
		plate.heading.text = Model.NAMES[i].to_upper()
		plate.heading.add_theme_color_override("font_color", HOSTILE if lane.status == "lost" else (highlight_color if i == highlighted else (ALLY if i == selected or lane.status == "secured" else Color("afc0cf"))))
		plate.terminal.visible = not state.is_empty()
		plate.terminal.text = state
		plate.terminal.add_theme_color_override("font_color", HOSTILE if lane.status == "lost" else ALLY)

		plate.progress.sync_progress(int(lane.conquered), str(lane.status), i == selected, i == highlighted)
		sync_durability(plate.ally, lane.player)
		sync_durability(plate.enemy, lane.enemy, state.is_empty())
		button.set_pressed_no_signal(i == selected)
		button.disabled = busy or not lane.status.is_empty() or lane.player.hull <= 0
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.tooltip_text = str(lane.enemy.designation) + " · " + count
		if not state.is_empty(): button.tooltip_text += " · " + state
		if not button.disabled: button.tooltip_text += "\nSelect this lane to direct your next card."
		button.accessibility_name = plate.heading.text + " · " + count + (" · " + state if not state.is_empty() else "") + " · Allied hull %d, armor %d" % [lane.player.hull, lane.player.shields]
		if state.is_empty(): button.accessibility_name += " · Defender hull %d, armor %d" % [lane.enemy.hull, lane.enemy.shields]
	update_progress_fill()

func update_progress_fill(lane_index := -1) -> void:
	if lanes.size() != 3 or groups.size() != 3 or not is_instance_valid(terrain): return
	for i in range(3):
		if lane_index >= 0 and i != lane_index: continue
		var lane: Dictionary = lanes[i]
		var count := clampi(int(lane.conquered), 0, Model.Checkpoints.COUNT)
		var progress := float(count) / float(Model.Checkpoints.COUNT)
		if count > 0 and lane.status != "lost":
			var from := float(terrain.engagement_distance(i, count - 1))
			var to := float(terrain.engagement_distance(i, count))
			var unit := groups[i].player as Node3D
			var distance := float(unit.get_meta("road_distance", to))
			var advance := clampf((distance - from) / maxf(.001, to - from), 0.0, 1.0)
			progress = (float(count - 1) + advance) / float(Model.Checkpoints.COUNT)
		plates[i].progress.set_fraction(progress)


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
	var goal := Vector3(-2.0 + pan_offset.x,1.75,pan_offset.y) if explore_valley else Vector3(-6.0 + pan_offset.x,0.4,pan_offset.y)
	if engagement_focused:
		# Follow the physical road advance; no game position or timing changes.
		if mobile_engagement and engagement_lane >= 0:
			engagement_target = groups[engagement_lane].player.global_position.lerp(groups[engagement_lane].enemy.global_position, .5)
		goal = engagement_target
	var rotation_ease := 1.0 if not initialized or (not mobile_engagement and not isometric_view) or Preferences.ui_motion() == 0 else 1.0 - exp(-10.0 * maxf(delta,0.001))
	displayed_yaw = rad_to_deg(lerp_angle(deg_to_rad(displayed_yaw),deg_to_rad(yaw),rotation_ease))
	displayed_pitch = lerpf(displayed_pitch,pitch,rotation_ease)
	var wanted_fov := ISO_FOV if isometric_view and not directing else CANYON_FOV
	displayed_fov = lerpf(displayed_fov,wanted_fov,rotation_ease)
	var azimuth := deg_to_rad(displayed_yaw)
	var elevation := deg_to_rad(displayed_pitch)
	var orbit := Vector3(sin(azimuth)*cos(elevation),sin(elevation),cos(azimuth)*cos(elevation))
	var aspect := size.x / maxf(1.0,size.y)
	var visible_fraction := clampf(safe_area.size.y / size.y, 0.40, 1.0) if safe_area.has_area() else 1.0
	var goal_size := maxf(maxf(27.0, 46.0 / aspect), 20.0 / visible_fraction)
	if explore_valley: goal_size *= 1.32
	var ease := 1.0 if not initialized or Preferences.ui_motion() == 0 else 1.0 - exp(-12.0 * maxf(delta,0.001))
	focus = focus.lerp(goal,ease)
	fitted_size = lerpf(fitted_size,goal_size,ease)
	initialized = true
	displayed_zoom = lerpf(displayed_zoom, zoom, ease)
	camera.size = fitted_size / displayed_zoom
	var distance := 50.0
	if explore_canyon:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = displayed_fov
		# Match the familiar zoom scale, then pull in slightly. A wider lens offsets
		# some of the dolly so foreground relief reads without losing outer routes.
		# Long lens approaches orthographic framing while retaining the
		# perspective projection used by picking and the sight-corridor shader.
		var lens_scale := tan(deg_to_rad(CANYON_FOV * .5)) / tan(deg_to_rad(displayed_fov * .5))
		distance = minf(camera.size * CANYON_FRAMING / (2.0 * tan(deg_to_rad(displayed_fov * .5))), (62.0 if explore_valley else 44.0) * lens_scale / displayed_zoom)
	var offset := orbit * distance
	# The battlefield is full-screen, but the command hand occupies its
	# lower edge. Aim the tactical focus into the unobstructed area.
	var pose := Transform3D(Basis.IDENTITY, offset).looking_at(Vector3.ZERO, Vector3.UP)
	var aim := focus
	if safe_area.has_area():
		var up_on_ground := pose.basis.y
		up_on_ground.y = 0.0
		var vertical_span := 2.0 * distance * tan(deg_to_rad(displayed_fov * .5)) if explore_canyon else camera.size
		var screen_offset := safe_area.get_center() - size * 0.5
		var units_per_pixel := vertical_span / size.y
		if engagement_focused or explore_valley:
			# Translate the entire lens/image plane, not the terrain plane. The
			# midpoint stays at exactly the safe-area center at any terrain height.
			aim += (pose.basis.y * screen_offset.y - pose.basis.x * screen_offset.x) * units_per_pixel
		else:
			aim += up_on_ground.normalized() * screen_offset.y * units_per_pixel / maxf(0.5, sin(elevation))
	camera.global_position = aim + offset
	camera.look_at(aim, Vector3.UP)
	if explore_valley and is_instance_valid(terrain.valley):
		var screen_offset := safe_area.get_center() - size * 0.5 if safe_area.has_area() else Vector2.ZERO
		var targets: Array[Vector3] = []
		if engagement_focused and engagement_lane >= 0:
			for side in ["player", "enemy"]:
				var target := Occlusion.formation_target(groups[engagement_lane][side])
				if target.w > 0.0: targets.append(Vector3(target.x, target.y, target.z))
		camera.global_transform = occlusion.smoothed_pose(terrain.valley, focus, displayed_yaw, displayed_pitch, distance, screen_offset, size.y, displayed_fov, targets, delta, Preferences.ui_motion() == 0)
		update_cutaway(delta)

func update_cutaway(delta: float) -> void:
	if not explore_valley or not is_instance_valid(camera): return
	var lane := engagement_lane if engagement_focused else (highlighted if highlighted >= 0 else selected)
	occlusion.update(camera, terrain.valley, groups, lane, displayed_zoom >= 1.30, delta, Preferences.ui_motion() == 0)

func _exit_tree() -> void:
	if explore_valley: occlusion.reset()

func occupied_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	for button in buttons:
		if button.visible: result.append(button.get_global_rect())
	return result

func lane_at(point: Vector2) -> int:
	if not is_instance_valid(camera) or map.size.x <= 0.0 or map.size.y <= 0.0: return -1
	var source := point * camera.get_viewport().get_visible_rect().size / map.size
	if not is_instance_valid(terrain): return -1
	return terrain.lane_at_ray(camera.project_ray_origin(source), camera.project_ray_normal(source))

## Left drag / single-finger pan; right drag adjusts bounded orientation.
## Two-finger pinch zooms, twist rotates, parallel vertical drag tilts.
func handle_input(event: InputEvent, select_lane: Callable) -> bool:
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == -1: return false
	if event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventMagnifyGesture:
		directing = false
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
