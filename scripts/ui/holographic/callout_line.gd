extends Node2D
## Native canvas treatment for a projected attachment and a screen-space label.
var _points := PackedVector2Array()
var _ink := Color.TRANSPARENT
var _dot := 0.0
var _fade: Tween


func trace(anchor: Vector2, label: Rect2, tint: Color, strength: float, snap := false,
		polish := false, animate := true) -> void:
	if not anchor.is_finite() or strength <= 0.0 or (polish and label.grow(3).has_point(anchor)):
		if not polish or not animate or strength <= 0.0:
			hide()
		elif visible and _fade == null:
			_fade = create_tween().set_parallel()
			_fade.tween_property(self, "self_modulate:a", 0.0, 0.16)
			_fade.chain().tween_callback(hide)
		return
	if _fade != null:
		_fade.kill()
		_fade = null
	self_modulate.a = 1.0
	show()
	var origin := Vector2(clampf(anchor.x, label.position.x + 5.0, label.end.x - 5.0), label.end.y)
	var above := anchor.y < label.get_center().y
	if above: origin.y = label.position.y
	var direction := signf(anchor.x - label.get_center().x)
	var elbow := Vector2(origin.x, lerpf(origin.y, anchor.y, 0.35))
	if snap:
		elbow = Vector2(lerpf(origin.x, anchor.x, 0.58), origin.y)
	else:
		elbow.x += direction * minf(18.0, absf(anchor.x - origin.x) * 0.4)
	if polish:
		var horizontal: bool = anchor.x < label.position.x - 9.0 or anchor.x > label.end.x + 9.0
		if horizontal:
			origin = Vector2(label.end.x + 4.0 if direction > 0.0 else label.position.x - 4.0, label.get_center().y)
		else:
			origin = Vector2(clampf(label.get_center().x, label.position.x + 8.0, label.end.x - 8.0),
				label.position.y - 4.0 if above else label.end.y + 4.0)
		var reach := anchor - origin
		var diagonal := minf(absf(reach.x), absf(reach.y))
		elbow = anchor - Vector2(signf(reach.x), signf(reach.y)) * diagonal
		if not horizontal: elbow.x = origin.x
	var ink := Color(tint, strength)
	var points := PackedVector2Array([origin, elbow, anchor])
	if _points == points and _ink == ink: return
	_points = points
	_ink = ink
	_dot = lerpf(1.7, 2.7, strength) if polish else lerpf(2.0, 3.2, strength)
	queue_redraw()


func _draw() -> void:
	if _points.size() != 3: return
	draw_polyline(_points, Color(0.014, 0.028, 0.047, _ink.a * 0.92), 3.4, true)
	draw_polyline(_points, _ink, 1.15, true)
	draw_circle(_points[2], _dot + 1.2, Color("#081423"), true, -1.0, true)
	draw_circle(_points[2], _dot, _ink.lightened(0.47), true, -1.0, true)
