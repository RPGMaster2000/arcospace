extends CanvasLayer
## Scene-owned, opaque loading plate. The expensive main-thread work starts
## only after the cover has had a frame to draw. No invented percentages:
## callers name the phase they are actually performing.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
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


static func mount(host: Node, title: String, stage: String) -> CanvasLayer:
	var cover = (load("res://scripts/presentation/opening/loading_cover.gd") as Script).new()
	cover.name = "SceneLoadingCover"
	host.add_child(cover)
	cover.heading.text = title
	cover.caption.text = stage
	return cover


func _ready() -> void:
	set_process(false)
	layer = 310
	process_mode = Node.PROCESS_MODE_ALWAYS
	plate = ColorRect.new()
	plate.name = "InputBarrier"
	plate.color = Color("091421")
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.gui_input.connect(func(_event): plate.accept_event())
	add_child(plate)
	plate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_left = 20
	center.offset_right = -20
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size.x = 280
	var skin = Holo.frame("dialog", Color("73b8d9"))
	skin.frame_texture = null
	skin.background_texture = null
	skin.ornament = null
	skin.bg_color = Color("102538")
	skin.depth_color = Color("0d1a2a")
	skin.set_content_margin_all(18)
	frame.add_theme_stylebox_override("panel", skin)
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 10)
	frame.add_child(stack)
	stack.add_child(_label("ARCOSPACE   /   TRANSIT", 15, Color("7fbcd8")))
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
	_reveal_start_usec = Time.get_ticks_usec()
	_reveal_duration_usec = maxi(1, roundi(seconds * 1000000.0))
	set_process(true)


func _process(_delta: float) -> void:
	var progress := clampf(float(Time.get_ticks_usec() - _reveal_start_usec) / _reveal_duration_usec, 0.0, 1.0)
	plate.modulate.a = (1.0 + cos(progress * PI)) * 0.5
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
