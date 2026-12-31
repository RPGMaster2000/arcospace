extends Control
## A static presentation overlay with no gameplay readouts.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	# Thin, static tactical rules keep the ship dominant and add no redraw cost.
	for fraction in [0.20, 0.50, 0.80]:
		var y: float = size.y * fraction
		draw_line(Vector2(12, y), Vector2(size.x - 12, y), Color(1.0, 0.40, 0.35, 0.035), 1.0)
	var center := size * Vector2(0.52, 0.5)
	var radius := minf(size.y * 0.43, size.x * 0.14)
	var ink := Color(0.55, 0.76, 0.88, 0.14)
	draw_arc(center, radius, 0.0, TAU, 96, ink, 1.0, true)
	draw_arc(center, radius * 0.75, 0.0, TAU, 72, Color(ink, 0.08), 1.0, true)
	for i in 36:
		var angle := TAU * float(i) / 36.0
		var direction := Vector2.from_angle(angle)
		draw_line(center + direction * radius, center + direction * (radius + 4.0), ink, 1.0)
	for i in 32:
		var x := fposmod(float(i * 83 + 17), 997.0) / 997.0
		var y := fposmod(float(i * 139 + 61), 991.0) / 991.0
		draw_circle(Vector2(x * size.x, y * size.y), 0.8, Color(0.67, 0.82, 1.0, 0.32))
