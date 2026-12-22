extends Control
## Visual mount for the hand and two equal defense lanes. This control owns no input.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const STEP := 1.0 / 24.0
const FIELD := Color("#61dbff")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const CardProjection = preload("res://scripts/ui/holographic/card_projection.gd")
const KEY_STYLES := [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]

var tray := Rect2()
var hand_plane := Rect2()
var hand_lean := 0.0
var lanes: Array[Rect2] = []
var _shields := Vector2i.ZERO
var _phase := 0.0
var _elapsed := 0.0
var _shield_overlay: Control


static func style_key(button: Button, tint: Color, enabled := true) -> void:
	if enabled == button.has_meta(&"command_key_styles"): return
	if not enabled:
		for state in KEY_STYLES:
			button.add_theme_stylebox_override(state, button.get_meta(&"command_key_styles")[state])
		button.remove_meta(&"command_key_styles")
		for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_disabled_color"]:
			button.remove_theme_color_override(state)
		return
	var previous := {}
	for state in KEY_STYLES:
		previous[state] = button.get_theme_stylebox(state)
		var pressed: bool = state in [&"pressed", &"hover_pressed"]
		var muted: bool = state == &"disabled"
		var frame := Holo.frame("focus" if state == &"focus" else "compact", tint, str(state))
		frame.cut = 12.0
		frame.details = 1 if muted else 2
		frame.border_width_top = 1.7 if pressed or state == &"hover" else 1.2
		frame.bg_color = Color("#192734") if not pressed else Color("#0c1720")
		frame.lower_surface = Color("#081019")
		frame.lower_edge = Color("#526176")
		frame.border_color = Color(tint.lerp(Color("#435365"), 0.72 if muted else 0.21), 0.68 if muted else 0.94)
		frame.shadow_color = Color(tint, 0.10 if muted else 0.24)
		frame.shadow_size = 2 if pressed else 4
		frame.draw_center = state != &"focus"
		frame.set_content_margin_all(4.0)
		button.add_theme_stylebox_override(state, frame)
	button.set_meta(&"command_key_styles", previous)
	button.add_theme_color_override("font_color", tint)
	button.add_theme_color_override("font_hover_color", tint.lightened(0.25))
	button.add_theme_color_override("font_pressed_color", tint)
	button.add_theme_color_override("font_disabled_color", Holo.DEFAULT.muted)
	button.add_theme_font_override("font", Typography.face(Typography.Heading))
	button.queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_overlay = Control.new()
	_shield_overlay.name = "ShieldIllumination"
	_shield_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shield_overlay)
	_shield_overlay.draw.connect(_draw_shields)
	visibility_changed.connect(_refresh_motion)
	Motion.Preferences.events.ui_motion_changed.connect(_refresh_motion.unbind(1))
	_refresh_motion()


func fit(area: Rect2, defense: Array[Rect2], hand := Rect2(), angle := 0.0) -> void:
	position = Vector2(area.position.x, defense[0].position.y)
	tray = Rect2(area.position - position, area.size)
	hand_plane = Rect2(hand.position - position, hand.size)
	hand_lean = angle
	lanes.clear()
	for lane in defense:
		lanes.append(Rect2(lane.position - position, lane.size))
	size = Vector2(area.size.x, tray.end.y)
	queue_redraw()
	_shield_overlay.queue_redraw()


## Planetary combat mounts the same physical hand without ship-defense rails.
func fit_hand_only(area: Rect2, hand: Rect2, angle: float) -> void:
	position = area.position
	tray = Rect2(Vector2.ZERO, area.size)
	hand_plane = Rect2(hand.position - position, hand.size)
	hand_lean = angle
	lanes.clear()
	size = area.size
	queue_redraw()
	_shield_overlay.queue_redraw()

func show_shields(player: int, enemy: int) -> void:
	if _shields == Vector2i(player, enemy): return
	_shields = Vector2i(player, enemy)
	_refresh_motion()


func shield_arc_visible(side: int) -> bool:
	return _shields[side] > 0 and visible


func _refresh_motion() -> void:
	set_process(is_visible_in_tree() and _shields != Vector2i.ZERO and Motion.duration(1.0) > 0.0)
	if not is_processing(): _phase = 0.0
	_shield_overlay.queue_redraw()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < STEP: return
	_phase = fmod(_phase + _elapsed * 2.4, TAU)
	_elapsed = 0.0
	_shield_overlay.queue_redraw()


func _draw() -> void:
	if not tray.has_area(): return
	var mount := CardProjection.mount_source_rect(tray, hand_plane, hand_lean)
	_mount(mount, 17.0, Color("#172636"), Color("#5d7186"), true, true)
	_mount(mount.grow(-5.0), 13.0, Color("#070e19"), Color("#2f4358"), false, true)
	for i in lanes.size():
		_mount(lanes[i], 11.0, Color("#0c1a28"), Color("#36586c"))
	var lip := tray.end.y - 2.0
	var center := tray.get_center().x
	for x in [tray.position.x + 44.0, center, tray.end.x - 44.0]:
		var span := 25.0 if is_equal_approx(x, center) else 9.0
		var start_point := project_mount_point(Vector2(x - span, lip))
		var end_point := project_mount_point(Vector2(x + span, lip))
		draw_line(start_point, end_point, Color(FIELD, 0.17), 5.0, true)
		draw_line(start_point, end_point, Color(FIELD, 0.78), 1.6, true)


func project_mount_point(point: Vector2) -> Vector2:
	return CardProjection.project_hand_point(point, hand_plane, hand_lean)


func _mount(rect: Rect2, cut: float, body: Color, edge: Color, thick := false, projected := false) -> void:
	var left := rect.position.x
	var right := rect.end.x
	var top := rect.position.y
	var bottom := rect.end.y
	var points := PackedVector2Array([
		Vector2(left + cut, top), Vector2(right - cut, top), Vector2(right, top + cut),
		Vector2(right, bottom - cut), Vector2(right - cut, bottom), Vector2(left + cut, bottom),
		Vector2(left, bottom - cut), Vector2(left, top + cut)
	])
	if projected:
		for index in points.size(): points[index] = project_mount_point(points[index])
	draw_colored_polygon(points, body)
	points.append(points[0])
	draw_polyline(points, edge, 2.2 if thick else 1.0, true)
	draw_line(points[0] + Vector2.DOWN, points[1] + Vector2.DOWN, edge.lightened(0.35), 1.0, true)


## Animate only the shield layer; static console geometry stays cached.
func _draw_shields() -> void:
	for i in lanes.size():
		if shield_arc_visible(i): _arc(lanes[i], i == 0)


func _arc(lane: Rect2, friendly: bool) -> void:
	var intensity := 0.72 + 0.28 * sin(_phase + (0.0 if friendly else 1.8)) if is_processing() else 0.86
	var edge := lane.end.x if friendly else lane.position.x
	var direction := -1.0 if friendly else 1.0
	var span := minf(82.0, lane.size.x * 0.34)
	var top := lane.position.y + 2.0
	var bottom := lane.end.y - 2.0
	var fade := edge + direction * span
	var inner := edge + direction * 11.0
	var points := PackedVector2Array([Vector2(fade, top), Vector2(inner, top),
		Vector2(edge, lane.get_center().y), Vector2(inner, bottom), Vector2(fade, bottom)])
	var clear := Color(FIELD, 0.0)
	var lit := Color(FIELD, 0.34 * intensity)
	_shield_overlay.draw_polygon(points, PackedColorArray([clear, lit, lit, lit, clear]))
	var center := Vector2(edge + direction * 23.0, lane.get_center().y)
	var bearing := 0.0 if friendly else PI
	_shield_overlay.draw_arc(center, 20.0, bearing - 0.85, bearing + 0.85, 24, Color(FIELD, 0.19 * intensity), 11.0, true)
	_shield_overlay.draw_arc(center, 20.0, bearing - 0.85, bearing + 0.85, 24, Color(FIELD, 0.45 * intensity), 6.0, true)
	_shield_overlay.draw_arc(center, 20.0, bearing - 0.85, bearing + 0.85, 24, Color(FIELD.lightened(0.35), intensity), 3.2, true)
