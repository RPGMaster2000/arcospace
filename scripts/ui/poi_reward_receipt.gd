extends Control
## Presentation-only receipt for a completed Starfront PoI operation. All reward
## values and choices come from the already-committed ExpeditionState.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const Responsive = preload("res://scripts/ui/responsive_metrics.gd")
const TouchScroll = preload("res://scripts/ui/encounter_scroll.gd")

var panel: PanelContainer
var heading: Label
var location: Label
var detail_labels: Array[Label] = []
var actions: Array[Button] = []
var settings_action: Button
var accent := Holo.DEFAULT.reward
var reveal_motion: Tween
var _scan_layer: Control
var _scroll: ScrollContainer
var scan: float = 1.0:
	set(value):
		scan = value
		if is_instance_valid(_scan_layer): _scan_layer.queue_redraw()
var _submitted := false
var _fit_pending := false


func _ready() -> void:
	name = "PoIRewardReceipt"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 140
	resized.connect(_queue_fit)


func present(state: Resource, poi_name: String, frozen_map: Texture2D,
		attribute: Callable, continue_requested: Callable, settings_requested: Callable) -> void:
	# A parked viewport texture is deliberately a GPU reference: no readback,
	# copied skybox, animated 3D view, or change to camera zoom/framing.
	var background := ColorRect.new()
	background.color = Color("071220")
	_fullscreen(background, 0)
	if frozen_map != null:
		var still := TextureRect.new()
		still.texture = frozen_map
		still.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		still.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_fullscreen(still, 1)
	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.036, 0.061, 0.74)
	_fullscreen(shade, 2)
	_scan_layer = Control.new()
	_fullscreen(_scan_layer, 3)
	_scan_layer.draw.connect(_draw_scan)
	# These remain neutral when the previous operation was not a success.
	if state.last_poi_success == 0: accent = Holo.DEFAULT.warning
	panel = PanelContainer.new()
	panel.name = "ReceiptPanel"
	var frame := Holo.instrument_frame(accent, 0.98, 16.0)
	frame.bg_color = Color("102438")
	frame.border_color = Color(accent, 0.66)
	frame.details = 1
	frame.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	panel.size.x = maxf(1.0, minf(730.0, size.x - 36.0))
	panel.minimum_size_changed.connect(_queue_fit)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var glyph := Glyph.new()
	glyph.kind = "systems"
	glyph.ink = accent
	glyph.custom_minimum_size = Vector2(58, 58)
	top.add_child(glyph)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 3)
	top.add_child(titles)
	location = _label(poi_name.to_upper(), Typography.Heading, Holo.DEFAULT.muted)
	titles.add_child(location)
	heading = _label("REWARD SECURED" if state.last_poi_success == 1 else "OPERATION OUTCOME", Typography.Identity, accent)
	titles.add_child(heading)
	var divider := HSeparator.new()
	var line := StyleBoxFlat.new()
	line.bg_color = Color(accent, 0.45)
	line.content_margin_top = 2.0
	divider.add_theme_stylebox_override("separator", line)
	column.add_child(divider)
	# The log retains every actual duration/condition (next battle, strategic
	# seconds, etc.). Never replace it with inferred or decorative statistics.
	var scroll := TouchScroll.new()
	_scroll = scroll
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 8)
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.size_flags_vertical = SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(details)
	for sentence in str(state.last_outcome).split("\n", false):
		var item := PanelContainer.new()
		var item_frame := Holo.instrument_frame(accent, 0.55, 9.0)
		item_frame.border_color.a = 0.24
		item_frame.set_content_margin_all(12.0)
		item.add_theme_stylebox_override("panel", item_frame)
		details.add_child(item)
		var amount := _label(sentence.strip_edges(), Typography.Reserve, Holo.DEFAULT.text)
		detail_labels.append(amount)
		item.add_child(amount)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	if state.pending_choice in ["resource", "production"]:
		var instruction := _label("SELECT ONE REWARD", Typography.Command, Holo.DEFAULT.muted)
		details.add_child(instruction)
		var keys: Array = state.RESOURCES if state.pending_choice == "resource" else state.PRODUCTION
		for key in keys:
			var text: String = "%s  +%d" % [state.LABELS[key], state.choice_amount]
			text += " · Next battle" if state.pending_choice == "resource" else " · Expedition production"
			_add_button(details, text, Holo.family(key), attribute.bind(key))
	else:
		_add_button(footer, "CONTINUE", Holo.DEFAULT.friendly, continue_requested)
	settings_action = Button.new()
	settings_action.text = "SETTINGS"
	settings_action.tooltip_text = "Settings and Save & Quit"
	Holo.tactical_action(settings_action, false, Holo.DEFAULT.muted)
	Motion.bind_button(settings_action)
	Sound.bind_ui(settings_action)
	footer.add_child(settings_action)
	settings_action.pressed.connect(func():
		if not _submitted and is_visible_in_tree(): settings_requested.call())
	_fit()
	_queue_fit()
	_focus_primary.call_deferred()
	Holo.audio(Holo.DEFAULT.reward_sound, self)
	# Only the receipt animates, not the map. One short scan and staged fade
	# finish automatically; Reduced Motion and Skip Cinematics settle at once.
	var seconds := 0.0 if Preferences.skip_cinematics() else Motion.duration(0.52, true)
	if seconds > 0.0:
		Motion.ScreenReveal.mount(self).play(seconds, accent, false, Color("07131fdd"))
		panel.modulate.a = 0.32
		scan = 0.0
		reveal_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal_motion.tween_property(panel, "modulate:a", 1.0, seconds * 0.70)
		reveal_motion.tween_property(self, "scan", 1.0, seconds)
		for i in detail_labels.size():
			var label: Label = detail_labels[i]
			label.modulate.a = 0.0
			reveal_motion.tween_property(label, "modulate:a", 1.0, seconds * 0.55).set_delay(seconds * (0.13 + minf(i * 0.10, 0.30)))


func _focus_primary() -> void:
	# Continue can synchronously detach the receipt before the deferred
	# layout settles. Settings can also take modal focus in that same frame.
	if not is_inside_tree() or not is_visible_in_tree() or _submitted or get_tree().paused:
		return
	if not actions.is_empty() and is_instance_valid(actions[0]) \
		and actions[0].is_visible_in_tree() and not actions[0].disabled:
		actions[0].grab_focus()


func _fullscreen(control: Control, index: int) -> void:
	control.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(control)
	move_child(control, index)
	control.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _label(text: String, face: Font, tint: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Typography.face(face))
	label.add_theme_color_override("font_color", tint)
	return label


func _add_button(parent: Container, text: String, tint: Color, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	Holo.tactical_action(button, true, tint)
	Sound.bind_ui(button)
	Motion.bind_button(button)
	parent.add_child(button)
	actions.append(button)
	button.pressed.connect(func():
		if _submitted or not is_inside_tree() or not is_visible_in_tree() or not _scroll.allows_activation(): return
		_submitted = true
		for action in actions: action.disabled = true
		callback.call())


func _queue_fit() -> void:
	if _fit_pending: return
	_fit_pending = true
	_fit.call_deferred()


func _fit() -> void:
	_fit_pending = false
	if not is_instance_valid(panel) or not is_inside_tree(): return
	var metrics = Responsive.from_control(self)
	var bounds: Rect2 = metrics.bounds.grow(-18.0)
	var compact: bool = metrics.mode == Responsive.Mode.COMPACT
	location.add_theme_font_size_override("font_size", metrics.font_pixels(18, 12))
	heading.add_theme_font_size_override("font_size", metrics.font_pixels(32 if not compact else 28, 17))
	for label in detail_labels:
		label.add_theme_font_size_override("font_size", metrics.font_pixels(29 if label.text.length() <= 45 else 23, 15))
	for button in actions + [settings_action]:
		button.custom_minimum_size.y = metrics.action_height(52.0)
		button.add_theme_font_size_override("font_size", metrics.font_pixels(20, 15))
	panel.size = Vector2(minf(730.0, bounds.size.x), minf(430.0, bounds.size.y))
	panel.position = bounds.get_center() - panel.size * 0.5
	if is_instance_valid(_scan_layer): _scan_layer.queue_redraw()


func _draw_scan() -> void:
	if not is_instance_valid(panel): return
	# A brief radar sweep is explicitly decorative, not a percent-complete meter.
	if scan < 1.0:
		var center := panel.position + panel.size * 0.5
		var radius := panel.size.y * (0.6 + scan * 0.7)
		_scan_layer.draw_arc(center, radius, 0.0, TAU, 48, Color(accent, 0.28 * (1.0 - scan)), 2.0, true)
