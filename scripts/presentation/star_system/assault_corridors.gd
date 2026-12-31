extends Control
## Illustrative landing corridors, not a projection of the generated battlefield.

func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	# Match the 16:9 model texture's letterboxed rectangle. The planet is the
	# real chart surface; these rings and approach paths are an orbital schematic.
	var height := minf(size.y, size.x * 9.0 / 16.0)
	var center := size * 0.5
	var radius := height * 0.375
	var site := center + Vector2(radius * 0.30, -radius * 0.23)
	var threat := Color("ff9690")
	var ink := Color("8be7f0")
	draw_arc(site, radius * 0.15, 0.0, TAU, 40, Color(threat, 0.72), 1.5, true)
	draw_arc(site, radius * 0.23, -0.5, 2.5, 30, Color(threat, 0.28), 1.0, true)
	for i in 3:
		var offset := (float(i) - 1.0) * radius * 0.24
		var start := center + Vector2(-radius * 1.15 + offset, radius * 0.93)
		var end := site + Vector2(offset * 0.65, radius * 0.12)
		for segment in 10:
			var a := start.lerp(end, float(segment) / 10.0)
			var b := start.lerp(end, (float(segment) + 0.55) / 10.0)
			draw_line(a, b, Color(ink, 0.82), 1.7, true)
		draw_string(ThemeDB.fallback_font, start + Vector2(-4, 17), ["N", "C", "S"][i],
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, ink)
		draw_circle(end, 3.2, threat)
