extends Control
## Shared non-diegetic formation telemetry. Values remain exact for accessibility.
const RED := Color("ff3b48")
const BLUE := Color("35b7ff")
const EDGE := Color("07101c")
var hull := 0
var hull_capacity := 1
var armor := 0
var mirrored := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func sync_values(values: Dictionary) -> void:
	var next_hull := maxi(0, int(values.get("hull", 0)))
	var next_capacity := maxi(1, int(values.get("hull_capacity", next_hull)))
	var next_armor := maxi(0, int(values.get("shields", 0)))
	if hull == next_hull and hull_capacity == next_capacity and armor == next_armor and not accessibility_name.is_empty(): return
	hull = next_hull
	hull_capacity = next_capacity
	armor = next_armor
	tooltip_text = "Health %d/%d · Armor %d" % [hull, hull_capacity, armor]
	accessibility_name = tooltip_text
	queue_redraw()

func health_fraction() -> float:
	return clampf(float(hull) / hull_capacity, 0.0, 1.0)

func shield_icon_count() -> int:
	return ceili(float(armor) / 2.0)

func shield_fraction(index: int) -> float:
	return clampf(float(armor - 2 * index) * 0.5, 0.0, 1.0)

func _draw() -> void:
	if size.x < 4.0 or size.y < 8.0: return
	var bar_height := maxf(6.0, size.y * .28)
	var bar := Rect2(Vector2(1.0, size.y - bar_height - 1.0), Vector2(size.x - 2.0, bar_height))
	draw_rect(bar.grow(1.0), EDGE)
	draw_rect(bar, Color("441721"))
	var fill_width := bar.size.x * health_fraction()
	if fill_width > 0.0:
		var x := bar.end.x - fill_width if mirrored else bar.position.x
		draw_rect(Rect2(Vector2(x, bar.position.y), Vector2(fill_width, bar.size.y)), RED)
	var count := shield_icon_count()
	if count == 0: return
	var gap := 2.0
	var icon := minf(size.y - bar_height - 4.0, (size.x - gap * (count - 1)) / count)
	if icon < 3.0:
		gap = 0.0
		icon = size.x / count
	var left := (size.x - count * icon - (count - 1) * gap) * 0.5
	for i in count:
		var at := Vector2(left + (icon + gap) * i, 1.0)
		_shield(at, icon, shield_fraction(i))

func _shield(at: Vector2, width: float, fraction: float) -> void:
	var whole := PackedVector2Array([
		at + Vector2(width * .5, 0), at + Vector2(width, width * .17),
		at + Vector2(width * .88, width * .61), at + Vector2(width * .5, width),
		at + Vector2(width * .12, width * .61), at + Vector2(0, width * .17)])
	draw_colored_polygon(whole, EDGE)
	if fraction >= 1.0:
		draw_colored_polygon(whole, BLUE)
	elif fraction > 0.0:
		draw_colored_polygon(PackedVector2Array([whole[0], whole[3], whole[4], whole[5]]), BLUE)
	whole.append(whole[0])
	draw_polyline(whole, Color("9fe2ff"), 1.1, true)
