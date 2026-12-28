extends CanvasLayer
## Scene-owned, opaque loading plate. The expensive main-thread work starts
## only after the cover has had a frame to draw. No invented percentages:
## callers name the phase they are actually performing.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const ScreenReveal = preload("res://scripts/ui/holographic/screen_reveal.gd")
const COVER_SECONDS := 0.12
const REVEAL_SECONDS := 0.22
var plate: ColorRect
var caption: Label
var heading: Label
var closing := false
var covered := false
var motion: Tween
var _reveal_start_usec := 0
var _reveal_duration_usec := 0
var field: TransitField


# One inexpensive CanvasItem for decorative instruments, no secondary 3D
# viewport, particle scene, texture readback or fictional loading percentage.
# Signal sweeps and rotating registration arcs communicate activity, not how
# much work has completed. They go static for accessibility/headless runs.
class TransitField extends Control:
	const INK := Color(0.35, 0.75, 0.91, 0.22)
	const DIM := Color(0.28, 0.62, 0.78, 0.085)
	const SIGNAL := Color(0.48, 0.88, 1.0, 0.56)
	var animated := false
	var clock := 0.0
	var _start := 0
	var _last_draw := 0

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		_start = Time.get_ticks_usec()
		animated = DisplayServer.get_name() != "headless" and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics()
		set_process(animated)
		resized.connect(queue_redraw)

	func _process(_delta: float) -> void:
		# Cap cosmetic redraws to 30 Hz; never spin during synchronous setup.
		var now := Time.get_ticks_usec()
		if now - _last_draw < 33333: return
		_last_draw = now
		clock = float(now - _start) / 1000000.0
		queue_redraw()

	func _draw() -> void:
		if size.x < 2.0 or size.y < 2.0: return
		var unit := minf(size.x, size.y)
		# Subdued reference grid and double angular registration frame.
		for x in range(1, 16):
			var at := size.x * float(x) / 16.0
			draw_line(Vector2(at, size.y * 0.08), Vector2(at, size.y * 0.92), DIM)
		for y in range(1, 10):
			var at := size.y * float(y) / 10.0
			draw_line(Vector2(size.x * 0.04, at), Vector2(size.x * 0.96, at), DIM)
		for direction in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var corner: Vector2 = size * (Vector2.ONE - direction) * 0.5 + direction * unit * 0.045
			var arm := unit * 0.145
			var corner_line := PackedVector2Array([corner + Vector2(direction.x * arm, 0), corner + Vector2(direction.x * arm * 0.23, 0), corner + direction * arm * 0.23, corner + Vector2(0, direction.y * arm)])
			draw_polyline(corner_line, INK, 2.0, true)
			draw_circle(corner + direction * unit * 0.012, 2.0, SIGNAL)
		# Flanking registration rings retain the same proportions on ultrawide
		# phones. Their segments are deliberately decorative and never a meter.
		for side in [-1, 1]:
			var center := Vector2(size.x * (0.50 + float(side) * 0.31), size.y * 0.50)
			var radius := unit * 0.22
			var rotation := float(side) * clock * 0.47
			draw_arc(center, radius, 0, TAU, 48, DIM, 1.0, true)
			draw_arc(center, radius * 0.77, 0, TAU, 40, INK, 1.0, true)
			for segment in 4:
				var offset := float(segment) * PI * 0.5 + rotation
				draw_arc(center, radius * 0.90, offset, offset + PI * 0.28, 14, SIGNAL, 2.0, true)
				var axis := Vector2.from_angle(offset - rotation)
				draw_line(center + axis * radius * 1.05, center + axis * radius * 1.15, INK, 1.0, true)
			var sweep := Vector2.from_angle(-rotation - PI * 0.25)
			draw_line(center + sweep * radius * 0.14, center + sweep * radius * 0.73, INK, 2.0, true)
			draw_circle(center + sweep * radius * 0.73, 2.5, SIGNAL)
			draw_line(center - Vector2(6, 0), center + Vector2(6, 0), INK)
			draw_line(center - Vector2(0, 6), center + Vector2(0, 6), INK)
		# Twin telemetry traces, mirrored and regularly pulsing, not percentages.
		for lane in [0.22, 0.78]:
			var y: float = size.y * float(lane)
			var span := size.x * 0.72
			var origin := Vector2((size.x - span) * 0.5, y)
			var trace := PackedVector2Array()
			for index in 33:
				var fraction := float(index) / 32.0
				var envelope := sin(fraction * PI) * (0.30 + 0.70 * pow(absf(sin(fraction * PI * 3.0)), 4.0))
				var pulse := sin(fraction * TAU * 7.0 - clock * 2.0) * envelope * unit * 0.018
				trace.append(origin + Vector2(fraction * span, pulse))
			draw_line(origin, origin + Vector2(span, 0), DIM)
			draw_polyline(trace, INK, 1.5, true)
			var scan := fposmod(clock * 0.30 + lane, 1.0)
			draw_circle(origin + Vector2(scan * span, 0), 2.5, SIGNAL)
		# Small drifting signal dashes outside the central readout.
		for index in 12:
			var fraction := float(index) / 12.0
			var x := size.x * (0.12 + fraction * 0.76)
			var alpha := 0.12 + 0.24 * pow(maxf(0.0, cos(clock * 1.8 - fraction * TAU)), 3.0)
			var tint := Color(SIGNAL, alpha)
			draw_line(Vector2(x, size.y * 0.10), Vector2(x + unit * 0.035, size.y * 0.10), tint, 2.0)
			draw_line(Vector2(x, size.y * 0.90), Vector2(x + unit * 0.035, size.y * 0.90), tint, 2.0)


static func mount(host: Node, title: String, stage: String) -> CanvasLayer:
	var cover = (load("res://scripts/presentation/opening/loading_cover.gd") as Script).new()
	cover.name = "SceneLoadingCover"
	host.add_child(cover)
	cover.heading.text = title
	cover.caption.text = stage
	return cover


func _ready() -> void:
	add_to_group(&"scene_loading_covers")
	set_process(false)
	layer = 310
	process_mode = Node.PROCESS_MODE_ALWAYS
	plate = ColorRect.new()
	plate.name = "InputBarrier"
	plate.color = Color("07121f")
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.gui_input.connect(func(_event): plate.accept_event())
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field = TransitField.new()
	field.name = "HolographicInstruments"
	plate.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 20
	center.offset_right = -20
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size.x = 320
	var skin = Holo.frame("dialog", Color("73b8d9"))
	skin.frame_texture = null
	skin.background_texture = null
	skin.ornament = null
	skin.bg_color = Color("0b2031")
	skin.depth_color = Color("0d1a2a")
	skin.set_content_margin_all(18)
	frame.add_theme_stylebox_override("panel", skin)
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 10)
	frame.add_child(stack)
	stack.add_child(_label("ARCOSPACE   /   TRANSIT LINK", 15, Color("7fbcd8")))
	heading = _label("", 30, Color("edf7ff"))
	stack.add_child(heading)
	var rule := ColorRect.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.color = Color("73b8d9")
	rule.custom_minimum_size.y = 2
	stack.add_child(rule)
	caption = _label("", 17, Color("b4cde0"))
	stack.add_child(caption)


func _label(words: String, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Type.face(Type.Heading if points >= 24 else Type.Body))
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	return label


func painted() -> void:
	# Two process-frame boundaries leave a render opportunity between them;
	# unlike frame_post_draw this remains safe with a minimized/background window.
	if DisplayServer.get_name() == "headless": return
	if not covered and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics():
		plate.modulate.a = 0.0
		motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		motion.tween_property(plate, "modulate:a", 1.0, COVER_SECONDS).set_trans(Tween.TRANS_SINE)
		await motion.finished
	covered = true
	if not is_inside_tree() or is_queued_for_deletion(): return
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion(): return
	await get_tree().process_frame


func advance(stage: String) -> void:
	caption.text = stage


func release(seconds := REVEAL_SECONDS) -> void:
	if closing: return
	closing = true
	# A newly mounted destination can now be the last sibling. Keep our input
	# receiver ahead of its raw-input callbacks until the reveal is complete.
	get_parent().move_child(self, -1)
	if DisplayServer.get_name() == "headless" or Preferences.ui_motion() == 0 or Preferences.skip_cinematics():
		dismiss()
		return
	# Keep the opaque plate for the destination's first render opportunity.
	await get_tree().process_frame
	if not is_inside_tree() or is_queued_for_deletion(): return
	if Preferences.ui_motion() == 0 or Preferences.skip_cinematics():
		dismiss()
		return
	_start_reveal(seconds)


func _start_reveal(seconds: float) -> void:
	# Presentation time must not depend on clamped simulation deltas. A first
	# terrain render can be very slow (especially on software/mobile renderers).
	# Keep the already-painted first frame, then finish at real elapsed time.
	if seconds <= 0.0:
		dismiss()
		return
	plate.material = ScreenReveal.make_material()
	_reveal_start_usec = Time.get_ticks_usec()
	_reveal_duration_usec = maxi(1, roundi(seconds * 1000000.0))
	set_process(true)


func _process(_delta: float) -> void:
	var progress := clampf(float(Time.get_ticks_usec() - _reveal_start_usec) / _reveal_duration_usec, 0.0, 1.0)
	plate.material.set_shader_parameter("progress", progress)
	var content_alpha := 1.0 - smoothstep(0.0, 0.65, progress)
	for child in plate.get_children():
		if child is CanvasItem: child.modulate.a = content_alpha
	if progress >= 1.0: dismiss()


func dismiss() -> void:
	set_process(false)
	closing = true
	hide()
	queue_free()


func _input(event: InputEvent) -> void:
	# GUI and raw-input paths must both be blocked: the new scene's
	# bookend/card-hold/map controllers also listen before ordinary GUI input.
	if visible and (event is InputEventKey or event is InputEventJoypadButton or
			event is InputEventJoypadMotion or event is InputEventMouse or
			event is InputEventScreenTouch or event is InputEventScreenDrag):
		get_viewport().set_input_as_handled()
