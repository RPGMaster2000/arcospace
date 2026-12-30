extends Control
## Diagrammatic lane markers. They are not a projection of generated terrain.

func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var center := size * Vector2(0.5, 0.52)
	var radius := minf(size.x * 0.28, size.y * 0.39)
	var ink := Color("78dcec")
	for i in 3:
		var offset := (float(i) - 1.0) * radius * 0.24
		var from := center + Vector2(-radius * 0.85 + offset, radius * 0.72)
		var to := center + Vector2(radius * 0.30 + offset, -radius * 0.34)
		for segment in 9:
			var a := from.lerp(to, float(segment) / 9.0)
			var b := from.lerp(to, (float(segment) + 0.55) / 9.0)
			draw_line(a, b, Color(ink, 0.8), 1.5, true)
		draw_string(ThemeDB.fallback_font, from + Vector2(-4, 17), ["N", "C", "S"][i],
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, ink)
		draw_circle(to, 3.5, Color("ff9c99"))
