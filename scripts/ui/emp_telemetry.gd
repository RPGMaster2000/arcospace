extends Control
## Paints the committed EMP snapshot and its one-shot presentation transitions.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const ACTIVATION_SIZE := Vector2(48, 48)
const ACTIVATION_JOIN := 4.0
const Display = preload("res://assets/fonts/ui/aerospace_display.tres")
const Typography = preload("res://scripts/ui/holographic/typography.gd")

var state := ""
var ratio := 0.0
var fill := 0.0:
	set(value):
		fill = value
		queue_redraw()
var sweep := 1.0:
	set(value):
		sweep = value
		queue_redraw()
var _icon: Control
var _frame: Holo.Frame
var activation_tab: Button
var _tab_requested := false
var _integrated := false
var _radial := false
var _horizontal := false
var _polished_type := false
var _plate: Panel
var _horizontal_frame: Holo.Frame
var _caption: Label
var _tab_styles: Dictionary = {}


func set_integrated(enabled: bool) -> void:
	if _integrated == enabled: return
	_integrated = enabled
	_update_ink()


func set_round_gauge(enabled: bool, polish := false) -> void:
	if _radial == enabled and _polished_type == polish: return
	_radial = enabled
	_polished_type = polish
	_plate.visible = not _horizontal and not enabled
	_plate.add_theme_stylebox_override("panel", _horizontal_frame if _horizontal else _frame)
	_caption.visible = _horizontal
	var blank := StyleBoxEmpty.new()
	for key in _tab_styles:
		activation_tab.add_theme_stylebox_override(key, blank if (enabled or _horizontal) and key != "focus" else _tab_styles[key])
	for child in activation_tab.get_children(): child.visible = not enabled and not _horizontal
	if enabled: $Charge.add_theme_font_override("font", Typography.face(Typography.Price) if polish else Display)
	else: $Charge.remove_theme_font_override("font")
	if enabled and polish and not _horizontal:
		$Charge.add_theme_color_override("font_shadow_color", Color(0.01, 0.025, 0.05, 0.9))
		$Charge.add_theme_constant_override("shadow_offset_y", 2)
		$Charge.add_theme_constant_override("shadow_outline_size", 2)
	else:
		$Charge.remove_theme_color_override("font_shadow_color")
		$Charge.remove_theme_constant_override("shadow_offset_y")
		$Charge.remove_theme_constant_override("shadow_outline_size")
	_fit()
	_update_ink()


func set_horizontal_gauge(enabled: bool) -> void:
	if _horizontal == enabled: return
	_horizontal = enabled
	var radial := _radial
	# Refit the same focusable activation control for the selected presentation.
	_radial = not radial
	set_round_gauge(radial, _polished_type)


static func passive_meter() -> Control:
	var meter := new()
	meter.name = "EnemyEMPTelemetry"
	var label := Label.new()
	label.name = "Charge"
	meter.add_child(label)
	var button := Button.new()
	button.name = "WarpButton"
	button.disabled = true
	button.hide()
	meter.add_child(button)
	return meter


func present_passive(info: Dictionary) -> void:
	var known := info.has("charge")
	var amount := clampf(float(info.get("charge", 0)) / maxi(1, info.get("charge_target", 1)), 0.0, 1.0)
	var before := ratio
	ratio = amount
	var next := "offline" if info.get("disabled_turns", 0) > 0 else ("near" if amount >= 0.8 else "charging")
	if state != next or not is_equal_approx(before, amount):
		state = next
		_animate(Holo.DEFAULT.meter_seconds if known else 0.0)
	tooltip_text = "Enemy EMP %d%%" % roundi(amount * 100.0) if known else "Enemy EMP charge unavailable"
	$Charge.tooltip_text = tooltip_text
	_update_ink()

func _ready() -> void:
	_frame = Holo.frame("status", Holo.DEFAULT.emp_color)
	_frame.details = 0
	_frame.cut = 6
	_plate = Holo.plate(self, _frame)
	_horizontal_frame = Holo.instrument_frame(Holo.DEFAULT.emp_color, 0.70, 11.0)
	_caption = Label.new()
	_caption.text = "EMP"
	_caption.mouse_filter = MOUSE_FILTER_IGNORE
	_caption.add_theme_font_override("font", Typography.face(Typography.Command))
	_caption.add_theme_font_size_override("font_size", 14)
	_caption.hide()
	add_child(_caption)
	$Charge.clip_text = true
	_icon = Glyph.new()
	_icon.kind = "emp"
	add_child(_icon)
	var transparent := StyleBoxEmpty.new()
	for key in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		$WarpButton.add_theme_stylebox_override(key, transparent)
	$WarpButton.add_theme_stylebox_override("focus", Holo.frame("focus", Holo.DEFAULT.emp_color))
	# Keep the entire strip as a secondary touch target. The top tab is the
	# primary visible action and shares the original pressed signal.
	$WarpButton.focus_mode = Control.FOCUS_NONE
	_make_activation_tab()
	Motion.Preferences.events.ui_motion_changed.connect(_motion_changed)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	_icon.size = Vector2(17, 17)
	_icon.position = Vector2((size.x - _icon.size.x) * 0.5, 5)
	$Charge.position = Vector2(0, size.y - 18)
	$Charge.size = Vector2(size.x, 14)
	$WarpButton.size = size
	activation_tab.position = Vector2.ZERO if _radial else Vector2(size.x - ACTIVATION_JOIN, 0)
	activation_tab.size = Vector2(58, 58) if _radial else ACTIVATION_SIZE
	$Charge.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _radial else HORIZONTAL_ALIGNMENT_CENTER
	if _radial:
		_icon.size = Vector2(24, 24)
		_icon.position = Vector2(16, 17)
		$Charge.position = Vector2(59, 15)
		$Charge.size = Vector2(maxf(2.0, size.x - 59), 29.0)
	if _horizontal:
		_icon.position = Vector2(4, 17)
		_icon.size = Vector2.ONE * 17.0
		_caption.position = Vector2(23, 15)
		_caption.size = Vector2(35, 20)
		$Charge.position = Vector2(maxf(58.0, size.x - 58.0), 15)
		$Charge.size = Vector2(minf(54.0, maxf(2.0, size.x - 62.0)), 20)
		$Charge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		$Charge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		activation_tab.position = Vector2.ZERO
		activation_tab.size = Vector2(48, 48)
	_fit_label()
	queue_redraw()


## Final tab footprint in board coordinates, reserved even while retracted.
func activation_bounds() -> Rect2:
	if _horizontal: return Rect2(position, Vector2(48, 48))
	if _radial: return Rect2(position, Vector2(58, 58))
	return Rect2(position + Vector2(size.x - ACTIVATION_JOIN, 0), ACTIVATION_SIZE)


func _make_activation_tab() -> void:
	activation_tab = Button.new()
	activation_tab.name = "ActivationTab"
	activation_tab.custom_minimum_size = ACTIVATION_SIZE
	activation_tab.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	activation_tab.accessibility_name = "Fire EMP Pulse"
	for key in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var frame := Holo.frame("focus" if key == "focus" else "compact", Holo.DEFAULT.emp_bright,
			"pressed" if key == "hover_pressed" else key)
		frame.set_content_margin_all(3)
		frame.cut = 6
		if key == "normal":
			frame.bg_color = Holo.DEFAULT.surface_depth.lerp(Holo.DEFAULT.emp_color, 0.30)
		activation_tab.add_theme_stylebox_override(key, frame)
		_tab_styles[key] = frame
	add_child(activation_tab)
	var bolt := Glyph.new()
	bolt.kind = "emp"
	bolt.ink = Holo.DEFAULT.emp_bright
	bolt.position = Vector2(12, 4)
	bolt.size = Vector2(24, 24)
	activation_tab.add_child(bolt)
	var caption := Label.new()
	caption.text = "EMP"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", Holo.DEFAULT.emp_bright)
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	caption.position = Vector2(0, 29)
	caption.size = Vector2(ACTIVATION_SIZE.x, 16)
	activation_tab.add_child(caption)
	activation_tab.pressed.connect(func():
		if $WarpButton.visible and not $WarpButton.disabled:
			$WarpButton.pressed.emit())
	activation_tab.disabled = true
	activation_tab.hide()


func _set_activation_tab(show_tab: bool) -> void:
	activation_tab.disabled = not show_tab or $WarpButton.disabled
	activation_tab.mouse_filter = Control.MOUSE_FILTER_STOP if show_tab else Control.MOUSE_FILTER_IGNORE
	activation_tab.focus_mode = Control.FOCUS_ALL if show_tab else Control.FOCUS_NONE
	activation_tab.tooltip_text = $WarpButton.tooltip_text
	if _tab_requested == show_tab: return
	_tab_requested = show_tab
	Motion.stop(self, &"activation")
	var seconds := Motion.duration(0.16, true)
	if seconds <= 0.0 or not is_visible_in_tree():
		_settle_activation_tab()
		return
	if show_tab and not activation_tab.visible:
		activation_tab.scale.x = 0.18
		activation_tab.modulate.a = 0.0
	activation_tab.show()
	var tween := Motion.start(self, &"activation").set_parallel()
	tween.tween_property(activation_tab, "scale:x", 1.0 if show_tab else 0.18, seconds)
	tween.tween_property(activation_tab, "modulate:a", 1.0 if show_tab else 0.0, seconds)
	if not show_tab:
		tween.chain().tween_callback(func():
			activation_tab.hide()
			activation_tab.scale = Vector2.ONE
			activation_tab.modulate.a = 1.0)


func _settle_activation_tab() -> void:
	Motion.stop(self, &"activation")
	activation_tab.scale = Vector2.ONE
	activation_tab.modulate.a = 1.0
	activation_tab.visible = _tab_requested


func present(data: Dictionary) -> void:
	var info: Dictionary = data.emp
	if data.escaped_by_ftl:
		if state == "used": return
		if data.get("emp_pending", false):
			if state != "firing":
				state = "firing"
				ratio = 1.0
				settle_display()
				$Charge.tooltip_text = "EMP Pulse firing"
				tooltip_text = $Charge.tooltip_text
				_update_ink()
		else:
			discharge()
		$WarpButton.hide()
		_set_activation_tab(false)
		return
	$Charge.tooltip_text = "EMP Pulse %d / %d" % [info.charge, info.charge_target]
	var next_ratio := clampf(float(info.charge) / maxi(1, info.charge_target), 0.0, 1.0)
	var next := "charging"
	if info.disabled_turns > 0:
		next = "offline"
		$Charge.tooltip_text += " · Offline (%d turns)" % info.disabled_turns
	elif info.can_warp:
		next = "ready"
		$Charge.tooltip_text += " · Ready"
	elif next_ratio >= 0.8:
		next = "near"
	var charged: bool = info.charge >= info.charge_target
	$WarpButton.visible = charged and (data.winner.is_empty() or data.get("destruction_presenting", false))
	$WarpButton.disabled = not info.can_warp or data.current_actor != "player" or data.resolving_card or data.effects_busy or data.get("presentation_locked", false) or not data.winner.is_empty()
	$WarpButton.accessibility_name = "Fire EMP Pulse" if info.can_warp else $Charge.tooltip_text
	tooltip_text = $Charge.tooltip_text
	$WarpButton.tooltip_text = tooltip_text
	_set_activation_tab(info.can_warp and data.winner.is_empty())
	if state == next and is_equal_approx(ratio, next_ratio): return
	var first := state.is_empty()
	state = next
	ratio = next_ratio
	_update_ink()
	_animate(0.0 if first else (Holo.DEFAULT.emp_ready_seconds if state == "ready" else Holo.DEFAULT.meter_seconds))


func discharge() -> void:
	if state == "used": return
	state = "used"
	ratio = 0.0
	$WarpButton.hide()
	_set_activation_tab(false)
	$Charge.tooltip_text = "EMP Pulse discharged"
	tooltip_text = $Charge.tooltip_text
	_update_ink()
	_animate(Holo.DEFAULT.emp_discharge_seconds)


func _update_ink() -> void:
	var tint := _tint()
	var idle := "%d%%" % roundi(ratio * 100.0) if _integrated else "EMP"
	$Charge.text = {"ready": "RDY", "offline": "OFF", "firing": "FIRE", "used": "USED"}.get(state, idle)
	if _radial:
		$Charge.text = "EMP " + {"ready": "READY", "offline": "OFF", "firing": "FIRE", "used": "USED"}.get(state, idle)
	if _horizontal:
		var charge := "%d%%" % roundi(ratio * 100.0)
		$Charge.text = {"ready": "READY", "offline": "OFF", "firing": "FIRE", "used": "USED"}.get(state, charge)
		_caption.add_theme_color_override("font_color", tint.lightened(0.14))
		_horizontal_frame.border_color = Color(tint, 0.96 if state == "ready" else 0.58)
		$Charge.add_theme_font_override("font", Typography.face(Typography.Command))
	_fit_label()
	$Charge.accessibility_name = $Charge.tooltip_text
	$Charge.add_theme_color_override("font_color", tint.lightened(0.16))
	_icon.ink = tint
	_frame.border_color = Color(tint, 0.82 if state == "ready" else 0.51)
	queue_redraw()


func _fit_label() -> void:
	var label: Label = $Charge
	var font := label.get_theme_font("font")
	var font_size := 16 if _horizontal else (17 if _radial else 10)
	while font_size > 6 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > label.size.x - 2:
		font_size -= 1
	label.add_theme_font_size_override("font_size", font_size)


func _animate(seconds: float) -> void:
	seconds = Motion.duration(seconds, state in ["ready", "used"])
	if seconds <= 0.0 or not is_visible_in_tree():
		settle_display()
		return
	sweep = 0.0 if state in ["ready", "used"] else 1.0
	var tween := Motion.start(self, &"charge").set_parallel()
	tween.tween_property(self, "fill", ratio, seconds)
	if sweep == 0.0:
		tween.tween_property(self, "sweep", 1.0, seconds).set_trans(Tween.TRANS_LINEAR)


func settle_display() -> void:
	Motion.stop(self, &"charge")
	fill = ratio
	sweep = 1.0


func _motion_changed(profile: int) -> void:
	if profile == 0:
		settle_display()
		_settle_activation_tab()


func _tint() -> Color:
	if state == "offline": return Holo.DEFAULT.muted
	if state in ["near", "ready", "firing", "used"]: return Holo.DEFAULT.emp_bright
	if _horizontal: return Holo.DEFAULT.emp_color.lerp(Holo.DEFAULT.emp_bright, ratio)
	return Holo.DEFAULT.emp_color


func _draw() -> void:
	var skin := Holo.DEFAULT
	if _horizontal:
		var tint := _tint()
		var trace := Rect2(60.0, 22.0, maxf(1.0, size.x - 122.0), 4.0)
		draw_line(Vector2(4.0, 37.0), Vector2(size.x - 4.0, 37.0), Color(tint, 0.38), 1.0, true)
		const SEGMENTS := 12
		var step := trace.size.x / SEGMENTS
		for index in SEGMENTS:
			var segment := Rect2(trace.position + Vector2(index * step, 0.0), Vector2(maxf(1.0, step - 1.5), trace.size.y))
			draw_rect(segment, Color(tint, 0.21))
			var fraction := clampf(fill * SEGMENTS - float(index), 0.0, 1.0)
			if fraction > 0.0:
				segment.size.x *= fraction
				draw_rect(segment, Color(tint.lightened(0.12), 0.94))
		if sweep < 1.0:
			draw_circle(trace.position + Vector2(trace.size.x * fill, 3.0), 2.5, Color(tint, sin(sweep * PI)))
		return
	if _radial:
		_draw_ring()
		return
	var top := 25.0
	var bottom := size.y - 18.0
	if bottom <= top: return
	var width: float = skin.emp_thickness
	var left := (size.x - width) * 0.5
	var length := bottom - top
	var tint := _tint()
	draw_rect(Rect2(left - 1, top - 1, width + 2, length + 2), Color(tint, 0.24), false)
	draw_rect(Rect2(left, top, width, length), Color(tint, 0.13))
	var lit := length * fill
	if lit > 0.0:
		draw_rect(Rect2(left, bottom - lit, width, lit), Color(tint, 0.34 if state == "offline" else 0.93))
		draw_line(Vector2(left, bottom - lit), Vector2(left + width, bottom - lit), tint.lightened(0.45))
	if sweep < 1.0:
		var wave_y := lerpf(top, bottom, sweep) if state == "used" else lerpf(bottom, top, sweep)
		var energy := sin(sweep * PI) * skin.emp_glow
		draw_rect(Rect2(left - 5, wave_y - 3, width + 10, 6), Color(skin.emp_bright, energy * 0.48))
		draw_rect(Rect2(left - 2, wave_y - 1, width + 4, 2), Color(Color.WHITE, energy))


func _draw_ring() -> void:
	var center := Vector2(28.0, 29.0)
	var tint := _tint()
	draw_circle(center, 26.0, Color(0.06, 0.04, 0.11, 0.83), true, -1.0, true)
	draw_arc(center, 25.0, 0.0, TAU, 48, Color(tint, 0.28), 1.0, true)
	const SEGMENTS := 14
	var step := TAU / SEGMENTS
	for index in SEGMENTS:
		var start := -PI * 0.5 + step * index + 0.04
		var finish := start + step - 0.09
		var fraction := clampf(fill * SEGMENTS - float(index), 0.0, 1.0)
		draw_arc(center, 20.0, start, finish, 4, Color(tint, 0.22), 4.0, true)
		if fraction > 0.0:
			draw_arc(center, 20.0, start, lerpf(start, finish, fraction), 4,
				tint.lightened(0.22 if state == "ready" else 0.04), 4.0, true)
	if sweep < 1.0:
		var phase := -PI * 0.5 + sweep * TAU
		draw_arc(center, 25.0, phase - 0.24, phase + 0.24, 6, Color(tint.lightened(0.45), sin(sweep * PI)), 1.8, true)
	draw_line(Vector2(60.0, 44.0), Vector2(size.x - 5.0, 44.0), Color(tint, 0.70), 1.0, true)
