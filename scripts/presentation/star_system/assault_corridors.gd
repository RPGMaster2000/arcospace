extends Control
## Illustrative landing corridors, not a projection of the generated battlefield.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
var _elapsed := 0.0
var _redraw_clock := 0.0

func _ready() -> void:
	resized.connect(queue_redraw)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or Preferences.ui_motion() <= 0 or Preferences.skip_cinematics(): return
	_elapsed += delta
	_redraw_clock += delta
	if _redraw_clock >= 0.125:
		_redraw_clock = 0.0
		queue_redraw()


func _draw() -> void:
	# Match the 16:9 model texture's letterboxed rectangle. The planet is the
	# real chart surface; these rings and approach paths are an orbital schematic.
	var height := minf(size.y, size.x * 9.0 / 16.0)
	var center := size * 0.5
	var radius := height * 0.42
	var threat := Color("ff9690")
	var ink := Color("8be7f0")
	draw_arc(center, radius * 1.06, 0.0, TAU, 72, Color(ink, 0.25), 1.0, true)
	var region := PackedVector2Array()
	for point in [Vector2(-0.25, -0.58), Vector2(0.13, -0.68), Vector2(0.48, -0.38), Vector2(0.34, -0.10), Vector2(0.02, -0.04), Vector2(-0.32, -0.28)]:
		region.append(center + point * radius)
	var moving := Preferences.ui_motion() > 0 and not Preferences.skip_cinematics()
	draw_colored_polygon(region, Color(threat, 0.15 + (0.03 * sin(_elapsed * 1.4) if moving else 0.0)))
	region.append(region[0])
	draw_polyline(region, Color(threat, 0.65), 1.4, true)
	for i in 3:
		var offset := (float(i) - 1.0) * radius * 0.34
		var start := center + Vector2(offset, radius * 0.72)
		var end := center + Vector2(offset * 0.55, -radius * 0.25)
		var bend := center + Vector2(offset * 0.8 - radius * 0.07, radius * 0.14)
		var curve := PackedVector2Array()
		for segment in 25:
			var t := float(segment) / 24.0
			curve.append(start.lerp(bend, t).lerp(bend.lerp(end, t), t))
		draw_polyline(curve, Color(ink, 0.75), 1.7, true)
		if moving:
			var step := clampi(int(fposmod(_elapsed * 0.18 + i * 0.12, 0.84) * 24.0) + 2, 2, 22)
			var direction := (curve[step + 1] - curve[step - 1]).normalized()
			var side := direction.orthogonal()
			draw_polyline(PackedVector2Array([curve[step] - direction * 5.0 + side * 4.0,
				curve[step], curve[step] - direction * 5.0 - side * 4.0]), ink, 1.6, true)
		draw_string(ThemeDB.fallback_font, start + Vector2(-4, 17), ["N", "C", "S"][i],
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, ink)
		draw_circle(end, 3.2, threat)
