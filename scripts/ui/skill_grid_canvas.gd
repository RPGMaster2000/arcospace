extends Control
## Native constellation geometry. Coordinates remain independent of purchase rules.
signal selected(id: String)
signal details_requested
const Graph = preload("res://scripts/expedition/skill_graph.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Icons = preload("res://scripts/ui/skill_icons.gd")
const REGIONS := ["thunderbolt", "orion", "endeavour", "ganymede", "titania", "callisto"]
const SYMBOLS := {"energy": "ϟ", "crew": "♟", "materials": "▦", "shields": "◈", "hull_capacity": "✚",
	"reactor": "ϟ", "synthesizer": "▦", "quarters": "♟", "damage": "✦", "trap": "⌖",
	"repair": "+", "salvage": "⬡", "card": "▯", "start": "⊙"}
const BACKGROUND := Color("071420")
enum NodeState { DORMANT, REACHABLE, AVAILABLE, PURCHASED, START }
const ENERGIZED := Color("66e8dd")
const CHOICE_INK := Color("ffd692")
const REACHABLE_INK := Color("a6b8d1")
const DORMANT_INK := Color("58748b")
const ROUTE_INK := Color("d3b1ff")


var embedded := false
var state: Resource
var region := ""
var choice := ""
var hovered := ""
var digital_cursor := "universal"
var pan := Vector2.ZERO
var zoom := 1.0
var press := Vector2.ZERO
var mouse_down := false
var dragged := false
var fingers: Dictionary = {}
var route: Array[String] = []
var pulse_id := ""
var pulse := 1.0:
	set(value):
		pulse = value
		queue_redraw()


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_exited.connect(_hover.bind(""))
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(queue_redraw)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			mouse_down = false
			fingers.clear())


func display(id: String) -> void:
	region = id
	route.clear()
	choice = ""
	hovered = ""
	if not id.is_empty():
		digital_cursor = id + "/start"
	elif digital_cursor.contains("/"):
		digital_cursor = digital_cursor.get_slice("/", 0)
	pan = Vector2.ZERO
	zoom = 1.0
	queue_redraw()
	Motion.reveal(self)


func activate(id: String) -> void:
	pulse_id = id
	Motion.stop(self, &"skill_pulse")
	var duration := Motion.duration(0.65, true)
	if duration > 0.0:
		pulse = 0.0
		Motion.start(self, &"skill_pulse").tween_property(self, "pulse", 1.0, duration)
	queue_redraw()


func magnify(factor: float, point: Vector2) -> void:
	if region.is_empty():
		return
	var next := clampf(zoom * factor, 0.60, 2.8)
	pan = point - size / 2.0 - (point - size / 2.0 - pan) * (next / zoom)
	zoom = next
	queue_redraw()


func _fit() -> float:
	return minf(size.x / 590.0, (maxf(1, size.y - 36) if embedded else size.y) / 530.0)


func _point(node: Dictionary) -> Vector2:
	return size / 2.0 + pan + (node.position + Vector2(0, 27)) * _fit() * zoom


func _overview_point(id: String) -> Vector2:
	if id == "universal":
		return size / 2.0
	var angle := -PI / 2.0 + REGIONS.find(id) * TAU / 6.0
	return size / 2.0 + Vector2.from_angle(angle) * size * Vector2(0.32, 0.35)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACKGROUND)
	for x in range(0, int(size.x), 26):
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.24, 0.61, 0.74, 0.075))
	for y in range(0, int(size.y), 26):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.24, 0.61, 0.74, 0.075))
	if state == null:
		return
	if region.is_empty():
		_overview()
	else:
		_tree()


func _overview() -> void:
	var center := _overview_point("universal")
	for id in REGIONS:
		var point := _overview_point(id)
		var color := Color(Graph.Catalog.REGIONS[id].color)
		draw_line(center, point, Color(color, 0.12), 6.0, true)
		draw_line(center, point, Color(color, 0.55), 1.0, true)
	for id in REGIONS + ["universal"]:
		var definition: Dictionary = Graph.Catalog.REGIONS[id]
		var point := _overview_point(id)
		var active: bool = id in state.skills.disciplines
		var ready: bool = not active and state.skills.pending_disciplines > 0 and state.can_manage_progression()
		var color := Color(definition.color) if active else (CHOICE_INK if ready else DORMANT_INK)
		var count := 0
		for node_id in state.skills.purchased:
			count += int(node_id.begins_with(id + "/"))
		var total: int = definition.nodes.size()
		var status := "%d/%d · %s" % [count, total, "COMPLETE" if count == total else "OPEN"]
		if not active:
			status = "+ UNLOCK READY" if ready else "LOCKED"
		var width := clampf(size.x * 0.28, 102, 210)
		var height := clampf(size.y * 0.16, 43, 74)
		var rect := Rect2(point - Vector2(width, height) * 0.5, Vector2(width, height))
		draw_rect(rect.grow(3), Color(color, 0.09))
		draw_rect(rect, Color("102b38") if active else BACKGROUND)
		draw_rect(rect, Color(color, 0.95), false, 2.0 if active or ready else 1.0)
		if hovered == id: draw_rect(rect.grow(3), Color(color, 0.62), false, 1.0)
		if has_focus() and digital_cursor == id:
			draw_rect(rect.grow(5), Color.WHITE, false, 2.5)
		draw_line(rect.position, rect.position + Vector2(width * 0.32, 0), color, 3.0, true)
		var font_size := clampi(int(width * 0.095), 13, 19)
		_caption(definition.ship.to_upper(), point - Vector2(0, 3), font_size, color)
		_caption(status, point + Vector2(0, font_size), maxi(10, font_size - 4), Color("bdd7e5"))
		if active:
			var progress := Rect2(rect.position.x + 12, rect.end.y - 6, rect.size.x - 24, 2)
			draw_rect(progress, Color(color, 0.24))
			progress.size.x *= float(count) / maxi(1, total)
			draw_rect(progress, color)


static func node_state(expedition: Resource, node: Dictionary, graph: Dictionary) -> NodeState:
	if node.region not in expedition.skills.disciplines: return NodeState.DORMANT
	if node.effect == "start": return NodeState.START
	if expedition.skills.purchased.has(node.id): return NodeState.PURCHASED
	if not expedition.skills.accessible(node, graph) or not expedition.can_manage_progression():
		return NodeState.DORMANT
	return NodeState.AVAILABLE if expedition.skills.unspent > 0 else NodeState.REACHABLE


static func state_ink(activity: NodeState) -> Color:
	match activity:
		NodeState.START, NodeState.PURCHASED: return ENERGIZED
		NodeState.AVAILABLE: return CHOICE_INK
		NodeState.REACHABLE: return REACHABLE_INK
	return DORMANT_INK


func _tree() -> void:
	var graph := Graph.nodes()
	var activity := {}
	for node in graph.values():
		if node.region == region: activity[node.id] = node_state(state, node, graph)
	for id in activity:
		var node: Dictionary = graph[id]
		for key in node.links:
			if id >= key: continue
			var other: Dictionary = graph[key]
			var start := _point(node)
			var end := _point(other)
			var first_live: bool = activity[id] in [NodeState.START, NodeState.PURCHASED]
			var second_live: bool = activity[key] in [NodeState.START, NodeState.PURCHASED]
			if first_live and second_live:
				draw_line(start, end, Color(ENERGIZED, 0.19), 8.0, true)
				draw_line(start, end, ENERGIZED, 2.5, true)
				if pulse < 1 and pulse_id in [id, key]:
					draw_circle(start.lerp(end, pulse if key == pulse_id else 1.0 - pulse), 4, Color.WHITE)
			elif first_live or second_live:
				var adjacent: NodeState = activity[key] if first_live else activity[id]
				match adjacent:
					NodeState.AVAILABLE: draw_dashed_line(start, end, CHOICE_INK, 2.0, 7.0, true, true)
					NodeState.REACHABLE: draw_line(start, end, Color(REACHABLE_INK, 0.66), 1.4, true)
					_: draw_line(start, end, Color(DORMANT_INK, 0.58), 1.1, true)
			else:
				draw_line(start, end, Color(DORMANT_INK, 0.58), 1.1, true)
	for index in range(1, route.size()):
		draw_dashed_line(_point(graph[route[index-1]]), _point(graph[route[index]]), ROUTE_INK, 3.0, 12.0, true, true)
	for id in activity:
		var node: Dictionary = graph[id]
		var status: NodeState = activity[id]
		var tint := state_ink(status)
		var point := _point(node)
		var reach := _radius(node)
		var energized := status in [NodeState.START, NodeState.PURCHASED]
		if energized: draw_circle(point, reach + 6, Color(tint, 0.14), true, -1.0, true)
		if hovered == id and id != choice:
			draw_arc(point, reach + 4.0, 0, TAU, 30, Color(tint, 0.75), 1.2, true)
		if id == choice:
			draw_arc(point, reach + 5.0, 0, TAU, 44, Color("edf7ff"), 1.65, true)
		if has_focus() and digital_cursor == id:
			draw_rect(Rect2(point - Vector2.ONE * (reach + 10), Vector2.ONE * (reach + 10) * 2), Color.WHITE, false, 2.5)
		if pulse < 1.0 and id == pulse_id:
			draw_arc(point, reach + pulse * 48.0, 0, TAU, 40, Color(tint, 1.0 - pulse), 2.0, true)
		var fill := Color("205361") if energized else (Color("122333") if status == NodeState.DORMANT else Color("091722"))
		_node_shape(point, reach, node.kind, tint, fill, 2.3 if status == NodeState.AVAILABLE or energized else 1.4)
		var texture := Icons.Motifs.texture_for(Graph.cards()[node.card]) if node.effect == "card" else Icons.texture(node.icon)
		var icon_color := Color("91a8ba") if status == NodeState.DORMANT else Color("e4f6fb")
		if texture != null:
			var extent := Vector2.ONE * reach * 1.16
			draw_texture_rect(texture, Rect2(point - extent / 2.0, extent), false, icon_color)
		else:
			_caption(SYMBOLS.get(node.icon, "·"), point + Vector2(0, reach * 0.32),
				clampi(int(reach * 1.20), 11, 24), icon_color)
		if status not in [NodeState.START, NodeState.DORMANT]:
			_marker(point + Vector2(0.73, -0.73) * reach, status, tint)


func _marker(at: Vector2, activity: NodeState, tint: Color) -> void:
	draw_circle(at, 6, BACKGROUND, true, -1, true)
	match activity:
		NodeState.PURCHASED:
			draw_polyline(PackedVector2Array([at + Vector2(-3, 0), at + Vector2(-1, 2), at + Vector2(4, -3)]), tint, 1.8, true)
		NodeState.AVAILABLE:
			draw_line(at + Vector2(-3, 0), at + Vector2(3, 0), tint, 1.8, true)
			draw_line(at + Vector2(0, -3), at + Vector2(0, 3), tint, 1.8, true)
		NodeState.REACHABLE:
			draw_arc(at, 3, 0, TAU, 12, tint, 1.4, true)


func _node_shape(point: Vector2, radius: float, kind: String, ink: Color, fill: Color, stroke: float) -> void:
	if kind in ["start", "stat"]:
		draw_circle(point, radius, fill, true, -1.0, true)
		draw_arc(point, radius, 0, TAU, 32, ink, stroke, true)
		return
	var count: int = {"card": 4, "passive": 6, "advanced": 8, "capstone": 12}.get(kind, 6)
	var points := PackedVector2Array()
	for index in count:
		var extent := radius * (0.68 if kind == "capstone" and index % 2 == 1 else 1.0)
		points.append(point + Vector2.from_angle(-PI / 2.0 + index * TAU / count) * extent)
	draw_colored_polygon(points, fill)
	points.append(points[0])
	draw_polyline(points, ink, stroke, true)


func _radius(node: Dictionary) -> float:
	var radius: float = {"stat": 16.0, "card": 22.0, "passive": 21.0, "advanced": 24.0, "capstone": 27.0, "start": 23.0}[node.kind]
	return clampf(radius * _fit() * zoom, 10.0, 42.0)


func _owned(node: Dictionary) -> bool:
	return node.region in state.skills.disciplines and (node.effect == "start" or state.skills.purchased.has(node.id))


func _caption(value: String, at: Vector2, font_size: int, color: Color) -> void:
	var font: Font = Style.UI_FONT
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at - Vector2(width / 2.0, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _hit(point: Vector2) -> String:
	if state == null: return ""
	if region.is_empty():
		for id in REGIONS + ["universal"]:
			var delta := (point - _overview_point(id)).abs()
			if delta.x <= clampf(size.x * 0.28, 102, 210) / 2.0 and delta.y <= clampf(size.y * 0.16, 43, 74) / 2.0:
				return id
		return ""
	var best := ""
	var distance := INF
	for node in Graph.nodes().values():
		if node.region != region: continue
		var candidate := point.distance_to(_point(node))
		if candidate < distance and candidate <= _radius(node) + 7.0:
			distance = candidate
			best = node.id
	return best


func _hover(id: String) -> void:
	if hovered == id: return
	hovered = id
	queue_redraw()


func _select_at(point: Vector2) -> void:
	var hit := _hit(point)
	if hit.is_empty(): return
	digital_cursor = hit
	if not region.is_empty(): choice = hit
	selected.emit(hit)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		if not event.is_echo():
			if region.is_empty(): selected.emit(digital_cursor)
			else: details_requested.emit()
		accept_event()
		return
	var arrows := {"ui_left":Vector2.LEFT, "ui_right":Vector2.RIGHT, "ui_up":Vector2.UP, "ui_down":Vector2.DOWN}
	for action in arrows:
		if event.is_action_pressed(action):
			_step(arrows[action])
			accept_event()
			return
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			magnify(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15, event.position)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			mouse_down = event.pressed
			if mouse_down:
				press = event.position
				dragged = false
			elif not dragged and event.button_index == MOUSE_BUTTON_LEFT:
				_select_at(event.position)
		accept_event()
	elif event is InputEventMouseMotion:
		if mouse_down: _drag(event.position, event.relative)
		else: _hover(_hit(event.position))
	elif event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = event.position
			if fingers.size() == 1:
				press = event.position
				dragged = false
			else:
				dragged = true
		else:
			fingers.erase(event.index)
			if fingers.is_empty() and not dragged:
				_select_at(event.position)
		accept_event()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		if fingers.size() == 2:
			var previous: Vector2 = fingers[event.index]
			var other: Vector2 = fingers.values()[1 - fingers.keys().find(event.index)]
			var distance := previous.distance_to(other)
			if distance > 1.0:
				magnify(event.position.distance_to(other) / distance, (event.position + other) / 2.0)
		else:
			_drag(event.position, event.relative)
		fingers[event.index] = event.position
		accept_event()


func _step(direction: Vector2) -> void:
	var graph := Graph.nodes()
	var overview := region.is_empty()
	var origin := _overview_point(digital_cursor) if overview else _point(graph[digital_cursor])
	var neighbors: Array = REGIONS + ["universal"] if overview else graph[digital_cursor].links
	var best := ""
	var score := 0.0
	for candidate in neighbors:
		if candidate == digital_cursor: continue
		var point := _overview_point(candidate) if overview else _point(graph[candidate])
		var delta := point - origin
		var alignment := direction.dot(delta.normalized())
		var rank := alignment - delta.length() * 0.00015
		if alignment > 0.15 and rank > score:
			best = candidate
			score = rank
	if best.is_empty(): return
	digital_cursor = best
	if not overview:
		var point := _point(graph[best])
		var inset := Vector2.ONE * minf(54.0, size.y * 0.25)
		pan += point.clamp(inset, size - inset) - point
		selected.emit(best)
	accessibility_name = Graph.Catalog.REGIONS[best].ship if overview else graph[best].name
	queue_redraw()


func _drag(point: Vector2, relative: Vector2) -> void:
	if point.distance_to(press) > 5.0:
		dragged = true
	if dragged and not region.is_empty():
		pan += relative
		queue_redraw()
	accept_event()
