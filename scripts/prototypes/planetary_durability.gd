extends Control
## Shared non-diegetic formation telemetry. Values remain exact for accessibility.
const RED := Color("ff3b48")
const CYAN := Color("71e4df")
const BLUE := Color("35b7ff")
const EDGE := Color("07101c")
var hull := 0
var hull_capacity := 1
var armor := 0
var mirrored := false
# The normal rail is red for both sides; command telemetry opts into
# faction color so the source of a health change is immediately apparent.
var faction_colors := false

func health_ink() -> Color:
	return CYAN if faction_colors and not mirrored else RED

func armor_icon_size() -> float:
	var count := shield_icon_count()
	if count == 0: return 0.0
	return maxf(0.0, minf(12.0, minf(size.y * .38, (size.x - 2.0 * (count - 1)) / count)))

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
	# Broad rail, quiet compact shields, and a distinct inward-facing marker.
	var bar_height := maxf(7.0, size.y * .36)
	var bar := Rect2(Vector2(9.0, size.y - bar_height - 2.0), Vector2(size.x - 18.0, bar_height))
	if not bar.has_area(): return
	var ink := health_ink()
	draw_rect(bar.grow(1.0), EDGE)
	draw_rect(bar, Color(ink.darkened(.78), .96))
	var fill_width := bar.size.x * health_fraction()
	if fill_width > 0.0:
		var x := bar.end.x - fill_width if mirrored else bar.position.x
		var fill := Rect2(Vector2(x, bar.position.y), Vector2(fill_width, bar.size.y))
		draw_rect(fill, ink)
		draw_line(fill.position + Vector2(0, .5), Vector2(fill.end.x, fill.position.y + .5), ink.lightened(.3), 1.0)
	if faction_colors:
		var edge_x := size.x - 2.0 if mirrored else 2.0
		var direction := -1.0 if mirrored else 1.0
		var center_y := bar.get_center().y
		draw_colored_polygon(PackedVector2Array([Vector2(edge_x, center_y - 4.0), Vector2(edge_x, center_y + 4.0), Vector2(edge_x + direction * 5.0, center_y)]), ink)
	var count := shield_icon_count()
	if count == 0: return
	var gap := 2.0
	var icon := armor_icon_size()
	if icon < 3.0:
		gap = 0.0
		icon = minf(12.0, size.x / count)
	var left := (size.x - count * icon - (count - 1) * gap) * 0.5
	for i in count:
		var at := Vector2(left + (icon + gap) * i, maxf(1.0, bar.position.y - icon - 3.0))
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
