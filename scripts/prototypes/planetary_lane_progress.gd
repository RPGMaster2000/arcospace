extends Control
## Lane capture visualization only. Never advances a checkpoint or mutates a model.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const CHECKPOINTS := 3
const CAPTURE_SECONDS := .62
const CYAN := Color("71d5db")
const MUTED := Color("7997a5")
const LOST := Color("dd6d72")
var marker_slot: Control
var captured := 0
var state := ""
var selected := false
var display_fraction := 0.0
var capture_elapsed := CAPTURE_SECONDS
var _capture_from := 0.0
var _idle_time := 0.0
var _redraw_elapsed := 0.0
var _initialized := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	Preferences.events.ui_motion_changed.connect(_motion_changed)
	_update_processing()

func bind_markers(slot: Control) -> void:
	marker_slot = slot
	slot.resized.connect(queue_redraw)
	queue_redraw()

func target_fraction() -> float:
	return float(captured) / float(CHECKPOINTS)

func sync_progress(count: int, status: String, current: bool) -> void:
	count = clampi(count, 0, CHECKPOINTS)
	var changed := not _initialized or captured != count or state != status or selected != current
	if not changed: return
	if _initialized and count > captured and status != "lost" and Preferences.ui_motion() > 0:
		_capture_from = display_fraction
		capture_elapsed = 0.0
	elif not _initialized or count < captured or status == "lost" or Preferences.ui_motion() == 0:
		display_fraction = float(count) / float(CHECKPOINTS)
		capture_elapsed = CAPTURE_SECONDS
	captured = count
	state = status
	selected = current
	_initialized = true
	_update_processing()
	queue_redraw()

func _motion_changed(_profile: int) -> void:
	if Preferences.ui_motion() == 0:
		display_fraction = target_fraction()
		capture_elapsed = CAPTURE_SECONDS
		_idle_time = 0.0
	_update_processing()
	queue_redraw()

func _update_processing() -> void:
	set_process(Preferences.ui_motion() > 0 and (state.is_empty() or capture_elapsed < CAPTURE_SECONDS))

func _process(delta: float) -> void:
	# Active checkpoint breathes gently; keep resting redraws cheap on phones.
	if not is_visible_in_tree(): return
	_idle_time = fmod(_idle_time + delta, TAU * 8.0)
	if capture_elapsed < CAPTURE_SECONDS:
		capture_elapsed = minf(CAPTURE_SECONDS, capture_elapsed + delta)
		var t := capture_elapsed / CAPTURE_SECONDS
		display_fraction = lerpf(_capture_from, target_fraction(), 1.0 - pow(1.0 - t, 3.0))
		queue_redraw()
		_update_processing()
	else:
		_redraw_elapsed += delta
		if _redraw_elapsed >= 1.0 / 12.0:
			_redraw_elapsed = 0.0
			queue_redraw()

func _draw() -> void:
	if size.x < 22.0 or size.y < 22.0: return
	var ink := LOST if state == "lost" else CYAN
	var pulse := maxf(0.0, 1.0 - capture_elapsed / CAPTURE_SECONDS)
	# The filled region is itself the panel background. Clip to its chamfered
	# interior so the existing border, selection skin and touch target survive.
	var r := Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0))
	var bevel := 9.0
	var shape := PackedVector2Array([
		r.position + Vector2(bevel, 0), Vector2(r.end.x - bevel, r.position.y),
		Vector2(r.end.x, r.position.y + bevel), r.end - Vector2(0, bevel),
		r.end - Vector2(bevel, 0), Vector2(r.position.x + bevel, r.end.y),
		Vector2(r.position.x, r.end.y - bevel), r.position + Vector2(0, bevel)])
	var fill_x := r.position.x + r.size.x * clampf(display_fraction, 0.0, 1.0)
	if display_fraction > 0.0:
		var region := PackedVector2Array([r.position, Vector2(fill_x, r.position.y), Vector2(fill_x, r.end.y), Vector2(r.position.x, r.end.y)])
		for clipped in Geometry2D.intersect_polygons(shape, region):
			if clipped.size() >= 3:
				draw_colored_polygon(clipped, Color(ink, (.24 if selected else .16) + pulse * .13))
		if display_fraction < .999 and fill_x > r.position.x + bevel and fill_x < r.end.x - bevel:
			draw_line(Vector2(fill_x, r.position.y + 2.0), Vector2(fill_x, r.end.y - 2.0), Color(ink, .36 + pulse * .28), 1.0, true)
	if not is_instance_valid(marker_slot): return
	var center := marker_slot.get_global_rect().get_center() - global_position
	var gap := 25.0
	var first := center - Vector2(gap, 0)
	draw_line(first, center + Vector2(gap, 0), Color(MUTED, .34), 1.0, true)
	for i in CHECKPOINTS:
		var at := first + Vector2(gap * i, 0.0)
		if i < captured:
			draw_circle(at, 3.5, Color(ink, .88), true, -1.0, true)
			if i == captured - 1 and pulse > .0:
				draw_arc(at, 3.5 + (1.0 - pulse) * 6.0, 0, TAU, 20, Color(ink, pulse * .65), 1.0, true)
		elif i == captured and state.is_empty():
			var breath := .74 if Preferences.ui_motion() == 0 else .70 + .14 * sin(_idle_time * 2.0)
			var diamond := PackedVector2Array([at + Vector2(0, -4.5), at + Vector2(4.5, 0), at + Vector2(0, 4.5), at + Vector2(-4.5, 0)])
			draw_colored_polygon(diamond, Color(CYAN, breath))
		else:
			draw_circle(at, 3.3, Color("132437"))
			draw_arc(at, 3.3, 0, TAU, 16, Color(MUTED, .49), 1.0, true)
