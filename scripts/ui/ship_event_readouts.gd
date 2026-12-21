extends Control
## Bounded, screen-crisp labels attached to temporary world-space events.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Framing = preload("res://scripts/presentation/cameras/camera_framing.gd")
const COUNT := 6
const EXTRA_HOLD := 1.0
const DURATION := 0.72 + EXTRA_HOLD

var camera: Camera3D
var flight_area: Callable
var hulls: Dictionary
var _lines: Array[Label] = []
var _events: Dictionary[int, Dictionary] = {}
var _next := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 8
	for i in COUNT:
		var line := Label.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_font_override("font", Typography.face(Typography.Command))
		line.add_theme_font_size_override("font_size", 21)
		line.add_theme_color_override("font_outline_color", Holo.DEFAULT.surface_depth)
		line.add_theme_constant_override("outline_size", 4)
		line.hide()
		add_child(line)
		_lines.append(line)
	set_process(false)


func present(ship: Node3D, bounds: AABB, anchor: Vector3, caption: String, tint: Color) -> void:
	var index := _next
	_next = (_next + 1) % COUNT
	_events[index] = {"ship": ship, "bounds": bounds,
		"point": ship.to_local(anchor) if anchor.is_finite() else bounds.get_center(),
		"age": 0.0, "drift": Motion.duration(1.0) > 0.0}
	_lines[index].text = caption
	_lines[index].add_theme_color_override("font_color", tint)
	_lines[index].modulate.a = 1.0
	set_process(true)


func clear() -> void:
	_events.clear()
	for line in _lines: line.hide()
	set_process(false)


func _process(delta: float) -> void:
	if not is_instance_valid(camera) or not flight_area.is_valid():
		clear()
		return
	var frame: Rect2 = flight_area.call()
	var viewport := camera.get_viewport().get_visible_rect().size
	if viewport.x <= 0.0 or viewport.y <= 0.0: return
	var occupied: Array[Rect2] = []
	var projected := {}
	for target in hulls:
		if not is_instance_valid(target): continue
		var hull := Framing.screen_bounds(camera.global_transform, camera.fov, viewport.aspect(),
			target.global_transform, hulls[target])
		if hull.has_area(): projected[target] = Rect2(hull.position * size, hull.size * size).grow(6.0)
	for index in _events.keys():
		var event := _events[index]
		var line := _lines[index]
		event.age += delta
		if event.age >= DURATION or not is_instance_valid(event.ship):
			_events.erase(index)
			line.hide()
			continue
		var ship: Node3D = event.ship
		var anchor := ship.to_global(event.point)
		if camera.is_position_behind(anchor):
			line.hide()
			continue
		var point := camera.unproject_position(anchor) * size / viewport
		var hull: Rect2 = projected.get(ship, Rect2())
		if not hull.has_area():
			var bounds := Framing.screen_bounds(camera.global_transform, camera.fov, viewport.aspect(),
				ship.global_transform, event.bounds)
			hull = Rect2(bounds.position * size, bounds.size * size).grow(6.0)
		var obstructions := occupied.duplicate()
		for target in projected:
			if target != ship: obstructions.append(projected[target])
		var extent := line.get_combined_minimum_size()
		var rise: float = 17.0 * event.age / DURATION if event.drift else 0.0
		var destination := _place(point - Vector2(0, rise), extent, hull, frame, obstructions)
		line.visible = destination.has_area()
		if not line.visible: continue
		line.position = destination.position
		line.size = destination.size
		line.modulate.a = 1.0 - smoothstep(0.28 + EXTRA_HOLD, DURATION, event.age)
		occupied.append(destination.grow(3.0))
	if _events.is_empty(): set_process(false)


static func _place(point: Vector2, extent: Vector2, hull: Rect2, frame: Rect2, occupied: Array[Rect2]) -> Rect2:
	var rows: Array[Vector2] = [
		Vector2(point.x - extent.x * 0.5, hull.end.y + 9.0),
		Vector2(hull.end.x + 8.0, point.y - extent.y * 0.5),
		Vector2(hull.position.x - extent.x - 8.0, point.y - extent.y * 0.5),
		Vector2(point.x - extent.x * 0.5, hull.position.y - extent.y - 7.0)
	]
	for origin in rows:
		var rect := Rect2(origin.clamp(frame.position, (frame.end - extent).max(frame.position)), extent)
		if rect.intersects(hull): continue
		if not occupied.any(func(other: Rect2): return other.intersects(rect)): return rect
	return Rect2()
