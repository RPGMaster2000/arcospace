extends Control
## Lane capture visualization only. Fill follows the moving formation, not a second timer.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const CHECKPOINTS := 3
const EMPTY := Color("102233")
const FILLED := Color("286a78")
const SELECTED_FILL := Color("327c87")
const LOST_FILL := Color("683b48")
var captured := 0
var state := ""
var selected := false
var acting := false
var display_fraction := 0.0
var _wave_phase := 0.0
var _redraw_elapsed := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	Preferences.events.ui_motion_changed.connect(_motion_changed)
	_update_processing()

func target_fraction() -> float:
	return float(captured) / float(CHECKPOINTS)

func sync_progress(count: int, status: String, current: bool, action := false) -> void:
	count = clampi(count, 0, CHECKPOINTS)
	if captured == count and state == status and selected == current and acting == action: return
	captured = count
	state = status
	selected = current
	acting = action
	_update_processing()
	queue_redraw()

func set_fraction(value: float) -> void:
	# Presentation may interpolate below the authoritative capture count, but
	# never claim progress beyond it. Reset and terminal loss remain exact.
	var next := clampf(value, 0.0, target_fraction())
	if is_equal_approx(display_fraction, next): return
	display_fraction = next
	queue_redraw()

func _motion_changed(_profile: int) -> void:
	if Preferences.ui_motion() == 0: _wave_phase = 0.0
	_update_processing()
	queue_redraw()

func _update_processing() -> void:
	set_process(Preferences.ui_motion() > 0 and state != "lost")

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_wave_phase = fmod(_wave_phase + delta * .18, 1.0)
	_redraw_elapsed += delta
	if _redraw_elapsed >= 1.0 / 15.0:
		_redraw_elapsed = 0.0
		queue_redraw()

func _draw() -> void:
	if size.x < 22.0 or size.y < 22.0: return
	var r := Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0))
	var bevel := 9.0
	# Match the existing chamfered button while preserving its border and touch target.
	var shape := PackedVector2Array([
		r.position + Vector2(bevel, 0), Vector2(r.end.x - bevel, r.position.y),
		Vector2(r.end.x, r.position.y + bevel), r.end - Vector2(0, bevel),
		r.end - Vector2(bevel, 0), Vector2(r.position.x + bevel, r.end.y),
		Vector2(r.position.x, r.end.y - bevel), r.position + Vector2(0, bevel)])
	draw_colored_polygon(shape, Color(EMPTY, .97 if selected or acting else .88))
	var fill_ink := LOST_FILL if state == "lost" else (SELECTED_FILL if selected else FILLED)
	var fill_x := r.position.x + r.size.x * clampf(display_fraction, 0.0, 1.0)
	if display_fraction > 0.0:
		for clipped in Geometry2D.intersect_polygons(shape, _band(r.position.x, fill_x, r)):
			if clipped.size() >= 3: draw_colored_polygon(clipped, Color(fill_ink, .86))
		if display_fraction < .999 and fill_x > r.position.x + bevel and fill_x < r.end.x - bevel:
			draw_line(Vector2(fill_x, r.position.y + 1), Vector2(fill_x, r.end.y - 1), Color("86dde0", .48), 1.0, true)
	# Separate selected/acting emphasis from capture fill. No layout shifts.
	if selected or acting:
		var border := shape.duplicate()
		border.append(shape[0])
		draw_polyline(border, Color("7de8e8", .92) if selected else Color("eabf77", .85), 1.5, true)
		draw_line(Vector2(r.position.x + bevel, r.position.y + 1), Vector2(r.end.x - bevel, r.position.y + 1), Color("7de8e8") if selected else Color("eabf77"), 2.0, true)
	if Preferences.ui_motion() == 0 or state == "lost": return
	# A broad, soft travelling wave, clipped to the panel, not a second progress bar.
	var half_width := 28.0
	var wave_x := lerpf(r.position.x - half_width, r.end.x + half_width, _wave_phase)
	for clipped in Geometry2D.intersect_polygons(shape, _band(wave_x - half_width, wave_x, r)):
		_draw_wave(clipped, wave_x, half_width, fill_x)
	for clipped in Geometry2D.intersect_polygons(shape, _band(wave_x, wave_x + half_width, r)):
		_draw_wave(clipped, wave_x, half_width, fill_x)

func _band(left: float, right: float, rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(left, rect.position.y), Vector2(right, rect.position.y), Vector2(right, rect.end.y), Vector2(left, rect.end.y)])

func _draw_wave(points: PackedVector2Array, center: float, half_width: float, fill_x: float) -> void:
	if points.size() < 3: return
	var colors := PackedColorArray()
	for point in points:
		var alpha := (.075 if point.x <= fill_x else .025) * clampf(1.0 - absf(point.x - center) / half_width, 0.0, 1.0)
		colors.append(Color(.62, .95, .96, alpha))
	draw_polygon(points, colors)
