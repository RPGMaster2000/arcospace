extends Control
## One action-owned visual. Board commits the already resolved exchange after the reveal.
const Back = preload("res://scripts/ui/battle_deck_visual.gd")
const Card = preload("res://scenes/card.tscn")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Lanes = preload("res://scripts/ui/combat_card_lanes.gd")
const UNIT := Vector2(198, 250)

var origin := Vector2.ZERO
var stage := ""
var _compact_reveal := false
var progress := 0.0:
	set(value):
		progress = value
		queue_redraw()


func reveal(card: Resource, source: Control, bounds: Rect2, side: String, vfx: bool, display_title: String,
		clock: Node = null, seconds := 0.6) -> void:
	name = "TrapPresentation"
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 90
	size = get_parent().size
	origin = get_global_transform().affine_inverse() * (source.get_global_transform() * (source.size * 0.5))
	var moving := Motion.duration(1.0) > 0.0 and vfx
	_compact_reveal = clock != null
	var caption := Label.new()
	caption.text = "YOUR TRAP TRIGGERED" if side == "player" else "ENEMY TRAP TRIGGERED"
	caption.add_theme_font_override("font", Presentation.UI_FONT)
	caption.add_theme_font_size_override("font_size", 18)
	caption.add_theme_color_override("font_color", Back.TRAP_INK.lightened(0.45))
	caption.add_theme_constant_override("outline_size", 7)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(caption)
	caption.position = Vector2(bounds.position.x, bounds.position.y + 69)
	caption.size.x = bounds.size.x

	stage = "shockwave"
	var shock := create_tween()
	if moving:
		shock.tween_property(self, "progress", 1.0, seconds * 0.20 if _compact_reveal else 0.96).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		shock.tween_interval(seconds * 0.20 if _compact_reveal else 0.3)
	await _play(shock, clock)
	if not is_inside_tree() or get_parent().is_queued_for_deletion(): return

	var factor := minf(clampf((bounds.size.y - 115) / UNIT.y, 0.74, Lanes.REVEAL_SCALE),
		minf(bounds.size.x / UNIT.x, bounds.size.y / Lanes.CARD.y))
	var center_y := minf(bounds.get_center().y + 22, bounds.end.y - (Lanes.CARD.y - UNIT.y * 0.5) * factor)
	var center := Vector2(Lanes.center_x(bounds, side), center_y)
	var tray := Control.new()
	tray.name = "RevealCard"
	tray.z_index = 25
	tray.mouse_filter = MOUSE_FILTER_IGNORE
	tray.size = UNIT
	tray.pivot_offset = UNIT * 0.5
	tray.position = center - tray.pivot_offset
	tray.scale = Vector2.ONE * factor
	add_child(tray)
	var back := Back.new()
	back.trap = true
	back.stack = false
	back.assembly = 1.0
	back.size = UNIT
	tray.add_child(back)
	var face = Card.instantiate()
	var template: Control = source if source.has_method("set_hand_face") else get_parent().hud.cards[0]
	face.adopt_face(template)
	face.display_title = display_title
	face.card_data = card
	face.mouse_filter = MOUSE_FILTER_IGNORE
	tray.add_child(face)
	face.get_node("DiscardButton").hide()
	for child in face.find_children("*", "Control", true, false):
		child.mouse_filter = MOUSE_FILTER_IGNORE
	face.hide()
	stage = "flip"
	if moving:
		tray.scale = source.get_global_rect().size / UNIT
		tray.scale.x = minf(tray.scale.x, bounds.size.x / UNIT.x)
		var start := origin
		start.x = Lanes.entry_x(bounds, side, origin.x, UNIT.x * tray.scale.x * 0.5)
		tray.position = start - tray.pivot_offset
		var approach := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var approach_time := seconds * 0.22 if _compact_reveal else 0.22
		approach.tween_property(tray, "position", center - tray.pivot_offset, approach_time)
		approach.tween_property(tray, "scale", Vector2.ONE * factor, approach_time)
		await _play(approach, clock)
		if not is_inside_tree() or get_parent().is_queued_for_deletion(): return
		var flip := create_tween()
		flip.tween_property(tray, "scale:x", 0.03, seconds * 0.14 if _compact_reveal else 0.15)
		flip.tween_callback(back.hide)
		flip.tween_callback(face.show)
		flip.tween_property(tray, "scale:x", factor, seconds * 0.16 if _compact_reveal else 0.17)
		await _play(flip, clock)
		if not is_inside_tree() or get_parent().is_queued_for_deletion(): return
	else:
		back.hide()
		face.show()
	stage = "revealed"
	var hold := create_tween()
	hold.tween_interval(seconds * (0.28 if moving else 0.80) if _compact_reveal else 1.35)
	await _play(hold, clock)
	hide()


func _play(tween: Tween, clock: Node) -> void:
	if clock != null: await clock.play(tween)
	else: await tween.finished


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.015, 0.09, 0.13 if _compact_reveal else 0.42))
	if progress <= 0.0 or progress >= 1.0: return
	var reach := size.length() * (0.18 if _compact_reveal else 0.62)
	for index in range(3):
		var radius := 15.0 + reach * progress - index * 21.0
		if radius <= 0.0: continue
		var fade := Color(Back.TRAP_INK, (1.0 - progress) * (0.95 - index * 0.23))
		draw_arc(origin, radius, 0.0, TAU, 64, Color(fade, fade.a * 0.21), 12, true)
		draw_arc(origin, radius, 0.0, TAU, 64, fade, 2.5, true)
