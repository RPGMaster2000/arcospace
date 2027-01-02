extends Control
## Decorative engineering registration grid. No gameplay readouts.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var r := Rect2(Vector2(15, 15), size - Vector2(30, 30))
	if r.size.x < 40 or r.size.y < 40: return
	var minor := Color(0.44, 0.75, 0.88, 0.045)
	var major := Color(0.44, 0.75, 0.88, 0.11)
	var center := r.get_center()
	# Window-fixed Cartesian rules echo the Command Center's chart plate.
	var pitch := clampf(r.size.y / 10.0, 18.0, 42.0)
	var x := center.x
	while x <= r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), major if is_equal_approx(x, center.x) else minor, 1.0)
		if x > center.x: draw_line(Vector2(center.x * 2.0 - x, r.position.y), Vector2(center.x * 2.0 - x, r.end.y), minor, 1.0)
		x += pitch
	var y := center.y
	while y <= r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), major if is_equal_approx(y, center.y) else minor, 1.0)
		if y > center.y: draw_line(Vector2(r.position.x, center.y * 2.0 - y), Vector2(r.end.x, center.y * 2.0 - y), minor, 1.0)
		y += pitch
	for i in range(1, 10):
		var at := r.position.x + r.size.x * float(i) / 10.0
		draw_line(Vector2(at, r.end.y - 5.0), Vector2(at, r.end.y), major, 1.0)
	for i in range(1, 8):
		var at := r.position.y + r.size.y * float(i) / 8.0
		draw_line(Vector2(r.position.x, at), Vector2(r.position.x + 5.0, at), major, 1.0)
