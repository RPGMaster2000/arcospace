extends Control
## One action-owned visual. Board commits the already resolved exchange after the reveal.
const Back = preload("res://scripts/ui/battle_deck_visual.gd")
const Card = preload("res://scenes/card.tscn")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const UNIT := Vector2(198, 250)

var origin := Vector2.ZERO
var stage := ""
var progress := 0.0:
	set(value):
		progress = value
		queue_redraw()


func reveal(card: Resource, source: Control, bounds: Rect2, side: String, vfx: bool, display_title: String) -> void:
	name = "TrapPresentation"
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 90
	size = get_parent().size
	origin = get_global_transform().affine_inverse() * (source.get_global_transform() * (source.size * 0.5))
	var moving := Motion.duration(1.0) > 0.0 and vfx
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
	var shock := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if moving:
		shock.tween_property(self, "progress", 1.0, 0.96).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		shock.tween_interval(0.3)
	await shock.finished

	var factor := clampf((bounds.size.y - 115) / UNIT.y, 0.74, 1.25)
	var center := bounds.get_center() + Vector2(0, 22)
	var tray := Control.new()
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
	face.inspection_enabled = false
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
		tray.position = origin - tray.pivot_offset
		tray.scale = source.get_global_rect().size / UNIT
		var approach := create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		approach.tween_property(tray, "position", center - tray.pivot_offset, 0.22)
		approach.tween_property(tray, "scale", Vector2.ONE * factor, 0.22)
		await approach.finished
		var flip := create_tween()
		flip.tween_property(tray, "scale:x", 0.03, 0.15)
		flip.tween_callback(back.hide)
		flip.tween_callback(face.show)
		flip.tween_property(tray, "scale:x", factor, 0.17)
		await flip.finished
	else:
		back.hide()
		face.show()
	stage = "revealed"
	var hold := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	hold.tween_interval(1.35)
	await hold.finished
	hide()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.015, 0.09, 0.42))
	if progress <= 0.0 or progress >= 1.0: return
	var reach := size.length() * 0.62
	for index in range(3):
		var radius := 15.0 + reach * progress - index * 21.0
		if radius <= 0.0: continue
		var fade := Color(Back.TRAP_INK, (1.0 - progress) * (0.95 - index * 0.23))
		draw_arc(origin, radius, 0.0, TAU, 64, Color(fade, fade.a * 0.21), 12, true)
		draw_arc(origin, radius, 0.0, TAU, 64, fade, 2.5, true)
