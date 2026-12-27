extends Control
## Short cosmetic trace over the dossier's existing instrument frame.
var progress := 1.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()
var motion: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()


func reveal(seconds: float) -> void:
	if motion and motion.is_valid(): motion.kill()
	if seconds <= 0.0:
		hide()
		return
	show()
	progress = 0.0
	motion = create_tween()
	motion.tween_property(self, "progress", 1.0, seconds)
	motion.tween_callback(hide)


func _draw() -> void:
	var points := [Vector2(12, 0), Vector2(size.x - 12, 0), Vector2(size.x, 12),
		Vector2(size.x, size.y - 12), Vector2(size.x - 12, size.y), Vector2(12, size.y),
		Vector2(0, size.y - 12), Vector2(0, 12), Vector2(12, 0)]
	var total := 0.0
	for i in points.size() - 1: total += points[i].distance_to(points[i + 1])
	var remaining := total * progress
	for i in points.size() - 1:
		var distance: float = points[i].distance_to(points[i + 1])
		var fraction := clampf(remaining / maxf(0.001, distance), 0.0, 1.0)
		if fraction > 0.0:
			draw_line(points[i], points[i].lerp(points[i + 1], fraction), Color("a0faff"), 2.0, true)
		remaining -= distance
