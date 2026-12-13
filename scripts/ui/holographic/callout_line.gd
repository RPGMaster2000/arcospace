extends Node2D
## Native canvas treatment for a projected attachment and a screen-space label.
var _points := PackedVector2Array()
var _ink := Color.TRANSPARENT
var _dot := 0.0


func trace(anchor: Vector2, label: Rect2, tint: Color, strength: float, snap := false) -> void:
	visible = anchor.is_finite() and strength > 0.0
	if not visible: return
	var origin := Vector2(clampf(anchor.x, label.position.x + 5.0, label.end.x - 5.0), label.end.y)
	var above := anchor.y < label.get_center().y
	if above: origin.y = label.position.y
	var direction := signf(anchor.x - label.get_center().x)
	var elbow := Vector2(origin.x, lerpf(origin.y, anchor.y, 0.35))
	if snap:
		elbow = Vector2(lerpf(origin.x, anchor.x, 0.58), origin.y)
	else:
		elbow.x += direction * minf(18.0, absf(anchor.x - origin.x) * 0.4)
	var ink := Color(tint, strength)
	var points := PackedVector2Array([origin, elbow, anchor])
	if _points == points and _ink == ink: return
	_points = points
	_ink = ink
	_dot = lerpf(2.0, 3.2, strength)
	queue_redraw()


func _draw() -> void:
	if _points.size() != 3: return
	draw_polyline(_points, Color(0.014, 0.028, 0.047, _ink.a * 0.92), 3.4, true)
	draw_polyline(_points, _ink, 1.15, true)
	draw_circle(_points[2], _dot + 1.2, Color("#081423"), true, -1.0, true)
	draw_circle(_points[2], _dot, _ink.lightened(0.47), true, -1.0, true)
