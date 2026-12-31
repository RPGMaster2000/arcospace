@tool
extends Control
## Small vector symbols shared by the battle systems controls.
var kind := "balanced":
	set(value):
		kind = value
		queue_redraw()
var ink := Color.WHITE:
	set(value):
		ink = value
		queue_redraw()

# Human-designed Lucide icons are used only by the allocation control.
const ALLOCATION_ICONS := {
	"balanced": preload("res://third_party/lucide/scale.svg"),
	"offense": preload("res://third_party/lucide/swords.svg"),
	"defense": preload("res://third_party/lucide/shield.svg"),
	"systems": preload("res://third_party/lucide/cpu.svg"),
}
var allocation_icons := false
var glyph_scale := 1.0
var launcher := false
var vertical_launcher := false:
	set(value):
		vertical_launcher = value
		queue_redraw()
var expanded := false:
	set(value):
		expanded = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var zoom := minf(size.x, size.y) / 24.0 * glyph_scale
	draw_set_transform((size - Vector2.ONE * 24 * zoom) * 0.5, 0.0, Vector2.ONE * zoom)
	if allocation_icons and ALLOCATION_ICONS.has(kind):
		draw_texture_rect(ALLOCATION_ICONS[kind], Rect2(Vector2.ZERO, Vector2(24, 24)), false, ink)
	else:
		match kind:
			"lane":
				_path([Vector2(5, 22), Vector2(5, 3), Vector2(14, 5), Vector2(20, 3), Vector2(20, 13), Vector2(14, 15), Vector2(5, 13)])
			"missile":
				_path([Vector2(4, 17), Vector2(8, 10), Vector2(17, 3), Vector2(21, 3), Vector2(21, 7), Vector2(14, 16), Vector2(7, 20), Vector2(4, 17)])
				draw_arc(Vector2(15, 9), 2.0, 0.0, TAU, 16, ink, 1.5, true)
			"fighter":
				_path([Vector2(2, 13), Vector2(9, 12), Vector2(14, 3), Vector2(17, 3), Vector2(15, 11), Vector2(22, 14), Vector2(22, 17), Vector2(14, 16), Vector2(11, 21), Vector2(8, 21), Vector2(9, 16), Vector2(2, 15), Vector2(2, 13)])
			"clock":
				draw_arc(Vector2(12, 12), 9.0, 0.0, TAU, 48, ink, 1.8, true)
				_path([Vector2(12, 5), Vector2(12, 12), Vector2(16, 15)])
			"inventory":
				for x in [3, 13]:
					for y in [3, 13]:
						draw_rect(Rect2(x, y, 8, 8), ink, false, 1.7)
			"menu":
				for y in [6.0, 12.0, 18.0]:
					draw_line(Vector2(3.0, y), Vector2(21.0, y), ink, 2.0, true)
			"discard":
				_path([Vector2(7, 7), Vector2(8, 21), Vector2(17, 21), Vector2(18, 7)])
				_path([Vector2(5, 6), Vector2(20, 6)])
				_path([Vector2(9, 5), Vector2(9, 3), Vector2(16, 3), Vector2(16, 5)])
				for x in [11, 14]: draw_line(Vector2(x, 10), Vector2(x, 17), ink, 1.3, true)
			"boons":
				for y in [4.0, 10.0, 16.0]:
					_path([Vector2(4, y + 4), Vector2(12, y), Vector2(20, y + 4)])
			"materials":
				_path([Vector2(12, 2), Vector2(21, 7), Vector2(21, 17), Vector2(12, 22),
					Vector2(3, 17), Vector2(3, 7), Vector2(12, 2)])
				_path([Vector2(3, 7), Vector2(12, 12), Vector2(21, 7)])
				_path([Vector2(12, 12), Vector2(12, 22)])
			"crew":
				for x in [5, 12, 19]:
					draw_circle(Vector2(x, 7), 2.4, ink, true, -1.0, true)
					draw_rect(Rect2(x - 2.5, 11, 5, 8), ink)
			"offense":
				_path([Vector2(5, 20), Vector2(18, 7), Vector2(20, 3), Vector2(16, 5), Vector2(4, 17)])
				_path([Vector2(3, 14), Vector2(10, 21)])
				_path([Vector2(8, 6), Vector2(4, 3), Vector2(6, 8), Vector2(19, 21)])
				_path([Vector2(20, 15), Vector2(14, 21)])
			"card_upgrade":
				_path([Vector2(5, 2), Vector2(17, 2), Vector2(19, 4), Vector2(19, 21), Vector2(5, 21), Vector2(5, 2)])
				_path([Vector2(8, 12), Vector2(12, 8), Vector2(16, 12)])
				_path([Vector2(12, 8), Vector2(12, 17)])
			"salvage":
				for angle in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
					var direction := Vector2.from_angle(angle)
					var side := direction.orthogonal()
					var center := Vector2(12, 12)
					_path([center + direction * 3 + side * 3, center + direction * 9 + side * 3,
						center + direction * 9 - side * 3, center + direction * 3 - side * 3])
			"hull":
				_path([Vector2(12, 2), Vector2(21, 17), Vector2(17, 20), Vector2(7, 20),
					Vector2(3, 17), Vector2(12, 2)])
				_path([Vector2(7, 16), Vector2(17, 16)])
			"shields", "defense":
				_path([Vector2(12, 2), Vector2(20, 6), Vector2(19, 15), Vector2(12, 22),
					Vector2(5, 15), Vector2(4, 6), Vector2(12, 2)])
				_path([Vector2(12, 6), Vector2(12, 16)])
			"systems":
				draw_arc(Vector2(12, 12), 7, 0.0, TAU, 20, ink, 1.6, true)
				draw_arc(Vector2(12, 12), 3, 0.0, TAU, 12, ink, 1.4, true)
				for spoke in 8:
					var ray := Vector2.from_angle(spoke * TAU / 8.0)
					draw_line(Vector2(12, 12) + ray * 7, Vector2(12, 12) + ray * 10, ink, 2.0, true)
			"emp", "energy":
				_path([Vector2(14, 2), Vector2(5, 13), Vector2(11, 13), Vector2(10, 22),
					Vector2(19, 10), Vector2(13, 10), Vector2(14, 2)])
			_:
				_path([Vector2(12, 6), Vector2(12, 11), Vector2(5, 11), Vector2(5, 17)])
				_path([Vector2(12, 11), Vector2(19, 11), Vector2(19, 17)])
				_path([Vector2(12, 11), Vector2(12, 17)])
				for x in [5, 12, 19]:
					draw_rect(Rect2(x - 1.8, 17, 3.6, 3.6), ink, false, 1.2)
				draw_circle(Vector2(12, 4), 2, ink, true, -1.0, true)

	if launcher:
		var edge := Vector2(size.x - 6.0, size.y * 0.5)
		var direction := -1.0 if expanded else 1.0
		draw_set_transform(Vector2.ZERO)
		if vertical_launcher:
			draw_polyline(PackedVector2Array([edge + Vector2(-4, 2.5 * direction), edge + Vector2(0, -1.5 * direction),
				edge + Vector2(4, 2.5 * direction)]), ink, 1.25, true)
		else:
			draw_polyline(PackedVector2Array([edge + Vector2(-2.5 * direction, -4), edge + Vector2(1.5 * direction, 0),
				edge + Vector2(-2.5 * direction, 4)]), ink, 1.25, true)


func _path(points: PackedVector2Array) -> void:
	draw_polyline(points, ink, 1.6, true)
