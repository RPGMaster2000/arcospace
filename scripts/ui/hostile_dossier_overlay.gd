extends Control
## Diagnostic projection plate behind the real rotating hull. No invented stats.

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The transparent 3D portrait is already z=2. Keep the floor behind it.
	z_index = 1
	resized.connect(queue_redraw)


func _draw() -> void:
	var center := size * Vector2(0.50, 0.66)
	var radius := Vector2(size.x * 0.42, size.y * 0.19)
	var ink := Color("518398")
	# Echo the Command Center diagnostic bay's perspective grid and ring.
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
