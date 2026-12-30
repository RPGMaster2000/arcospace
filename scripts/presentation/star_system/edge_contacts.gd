extends Control
## Screen-space fallback contacts. Never owns navigation or changes the strategic clock.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const RADIUS := 19.0
var contacts: Array[Dictionary] = []


# Central 40% of each viewport dimension; feather the outer 5% of the full
# dimension so names appear smoothly while panning or zooming.
static func name_alpha(point: Vector2, dimensions: Vector2) -> float:
	if not point.is_finite() or dimensions.x <= 0.0 or dimensions.y <= 0.0: return 0.0
	var uv := point / dimensions
	var edge := minf(minf(uv.x, 1.0 - uv.x), minf(uv.y, 1.0 - uv.y))
	return smoothstep(0.30, 0.35, edge)


static func name_dwell(previous: float, alpha: float, delta: float) -> float:
	return minf(0.5, previous + maxf(delta, 0.0)) if alpha > 0.0 else 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 45
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func clear() -> void:
	if contacts.is_empty(): return
	contacts.clear()
	queue_redraw()


func hit(point: Vector2) -> bool:
	return contacts.any(func(contact): return point.distance_to(contact.position) <= RADIUS + 5.0)


# Reserve full icon footprints. Try nearest perimeter slot first, then an
# interior fallback in a crowded viewport. Direction remains world-derived.
static func _reserved(candidate: Vector2, reserved: Array) -> bool:
	var footprint := Rect2(candidate - Vector2.ONE * RADIUS, Vector2.ONE * RADIUS * 2.0)
	for area: Rect2 in reserved:
		if area.intersects(footprint): return true
	return false


static func slot(desired: Vector2, safe: Rect2, reserved: Array) -> Vector2:
	# The clamped desired point is the unique nearest in-bounds point, so
	# a clear first choice cannot be improved by scanning 84 other slots.
	var preferred := desired.clamp(safe.position, safe.end)
	if not _reserved(preferred, reserved): return preferred
	var best := Vector2.INF
	var cost := INF
	# Preserve exact original perimeter order and strict distance tie-break.
	for x in range(25):
		var px := lerpf(safe.position.x, safe.end.x, float(x) / 24.0)
		for y in [safe.position.y, safe.end.y]:
			var candidate := Vector2(px, y)
			var distance := candidate.distance_squared_to(desired)
			if distance >= cost or _reserved(candidate, reserved): continue
			cost = distance
			best = candidate
	for y in range(17):
		var py := lerpf(safe.position.y, safe.end.y, float(y) / 16.0)
		for x in [safe.position.x, safe.end.x]:
			var candidate := Vector2(x, py)
			var distance := candidate.distance_squared_to(desired)
			if distance >= cost or _reserved(candidate, reserved): continue
			cost = distance
			best = candidate
	if best.is_finite(): return best
	for x in range(1, 24):
		for y in range(1, 16):
			var candidate := safe.position + safe.size * Vector2(float(x) / 24.0, float(y) / 16.0)
			var distance := candidate.distance_squared_to(desired)
			if distance >= cost or _reserved(candidate, reserved): continue
			cost = distance
			best = candidate
	return best

func refresh(camera: Camera3D, subjects: Array[Dictionary], reserved: Array) -> void:
	contacts.clear()
	var safe := Rect2(Vector2.ONE * (RADIUS + 5.0), size - Vector2.ONE * (RADIUS + 5.0) * 2.0)
	if not safe.has_area():
		queue_redraw()
		return
	var occupied := reserved.duplicate()
	for subject in subjects:
		var behind := camera.is_position_behind(subject.world)
		var projected := camera.unproject_position(subject.world)
		if not projected.is_finite(): projected = size * 0.5
		var direction := projected - safe.get_center()
		if behind: direction = -direction
		if direction.length_squared() < 0.001: direction = Vector2.UP
		var desired := projected
		if behind or not safe.has_point(projected):
			var half := safe.size * 0.5
			var extent := minf(half.x / maxf(0.001, absf(direction.x)), half.y / maxf(0.001, absf(direction.y)))
			desired = safe.get_center() + direction * extent
		var at := slot(desired, safe, occupied)
		if not at.is_finite(): continue
		occupied.append(Rect2(at - Vector2.ONE * RADIUS, Vector2.ONE * RADIUS * 2.0).grow(3.0))
		var arrow := direction if behind else projected - at
		if arrow.length_squared() < 0.001: arrow = direction
		contacts.append({"index": subject.index, "position": at, "angle": arrow.angle(), "kind": subject.kind})
	queue_redraw()


func _draw() -> void:
	for contact in contacts:
		var at: Vector2 = contact.position
		var kind: String = contact.kind
		var tint := Color("ff5934") if kind == "missile" else Color("ff3044")
		if kind == "home": tint = Color("70c7ff")
		var radius := 17.0 if kind == "mothership" else 13.0
		draw_circle(at, radius + 3.0, Color("081321f5"), true, -1.0, true)
		draw_arc(at, radius, 0.0, TAU, 32, tint, 2.0, true)
		if kind == "mothership": draw_arc(at, radius - 4.0, 0.0, TAU, 32, tint, 1.4, true)
		var glyph := "M" if kind == "mothership" else ("!" if kind == "missile" else ("H" if kind == "home" else "×"))
		var font := Holo.STRATEGIC.font
		var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(font, at + Vector2(-width * 0.5, 6), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
		var arrow := Vector2.RIGHT.rotated(contact.angle)
		var side := arrow.orthogonal()
		draw_colored_polygon(PackedVector2Array([at + arrow * 22.0, at + arrow * (radius - 2.0) + side * 5.0, at + arrow * (radius - 2.0) - side * 5.0]), tint)
