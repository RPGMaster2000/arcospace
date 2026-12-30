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
var _scroll: ScrollContainer
var _submitted := false
var _fit_pending := false


func _ready() -> void:
	name = "PoIRewardReceipt"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 140
	resized.connect(_queue_fit)
	get_window().size_changed.connect(_queue_fit)


func _exit_tree() -> void:
	if get_window().size_changed.is_connected(_queue_fit):
		get_window().size_changed.disconnect(_queue_fit)


func present(state: Resource, poi_name: String, frozen_map: Texture2D,
		attribute: Callable, continue_requested: Callable, settings_requested: Callable,
		result_heading := "", result_text := "", result_success := -1) -> void:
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
	# These remain neutral when the previous operation was not a success.
	var outcome: int = state.last_poi_success if result_success < 0 else result_success
	if outcome == 0: accent = Holo.DEFAULT.warning
	panel = PanelContainer.new()
	panel.name = "ReceiptPanel"
	var frame := Holo.instrument_frame(accent, 0.98, 16.0)
	frame.bg_color = Color("102438")
	frame.border_color = Color(accent, 0.66)
	frame.details = 1
	frame.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	panel.size.x = maxf(1.0, minf(1000.0, size.x - 36.0))
	panel.minimum_size_changed.connect(_queue_fit)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	column.add_child(top)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 3)
	top.add_child(titles)
	location = _label(poi_name.to_upper(), Typography.Heading, Holo.DEFAULT.muted)
	titles.add_child(location)
	heading = _label(result_heading if not result_heading.is_empty() else ("REWARD SECURED" if outcome == 1 else "OPERATION OUTCOME"), Typography.Identity, accent)
	titles.add_child(heading)
	var divider := HSeparator.new()
	var line := StyleBoxFlat.new()
	line.bg_color = Color(accent, 0.45)
	line.content_margin_top = 2.0
	divider.add_theme_stylebox_override("separator", line)
	column.add_child(divider)
	# The log retains every actual duration/condition (next battle, strategic
	# seconds, etc.). Never replace it with inferred or decorative statistics.
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	content.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(content)
	var emblem := Glyph.new()
	emblem.name = "RewardEmblem"
	emblem.kind = "systems"
	var reward_copy: String = str(state.last_outcome if result_text.is_empty() else result_text).to_lower()
	if "ion pulse" in reward_copy or "emp" in reward_copy: emblem.kind = "emp"
	elif "shield" in reward_copy: emblem.kind = "shields"
	elif "hull" in reward_copy: emblem.kind = "hull"
	elif "salvage" in reward_copy: emblem.kind = "materials"
	emblem.ink = accent
	emblem.custom_minimum_size = Vector2(88, 88)
	emblem.size_flags_vertical = SIZE_SHRINK_CENTER
	content.add_child(emblem)
	var scroll := TouchScroll.new()
	_scroll = scroll
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 4)
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.size_flags_vertical = SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	scroll.add_child(details)
	var outcome_text: String = state.last_outcome if result_text.is_empty() else result_text
	for sentence in outcome_text.split("\n", false):
		var item := PanelContainer.new()
		var item_frame := Holo.instrument_frame(accent, 0.55, 9.0)
		item_frame.border_color.a = 0.24
		item_frame.set_content_margin_all(7.0)
		item.add_theme_stylebox_override("panel", item_frame)
		details.add_child(item)
		# Highlight actual gains in the committed text without changing its wording
		# or inferring new amounts. Conditions and penalties remain readable below.
		var is_gain := outcome == 1 and sentence.contains("+")
		var amount := _label(sentence.strip_edges(), Typography.Reserve, accent if is_gain else Holo.DEFAULT.text)
		amount.set_meta("reward_gain", is_gain)
		detail_labels.append(amount)
		item.add_child(amount)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	if result_heading.is_empty() and state.pending_choice in ["resource", "production"]:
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
	if outcome == 1: Holo.audio(Holo.DEFAULT.reward_sound, self)
	# Only the receipt panel and its details fade, not the parked map.
	# Reduced Motion and Skip Cinematics settle at once.
	var seconds := 0.0 if Preferences.skip_cinematics() else Motion.duration(0.52, true)
	if seconds > 0.0:
		panel.modulate.a = 0.32
		reveal_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal_motion.tween_property(panel, "modulate:a", 1.0, seconds * 0.70)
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
		var normal := 27 if label.get_meta("reward_gain", false) else (21 if detail_labels.size() >= 4 else (29 if label.text.length() <= 45 else 23))
		label.add_theme_font_size_override("font_size", metrics.font_pixels(normal, 15))
	for button in actions + [settings_action]:
		button.custom_minimum_size.y = metrics.action_height(52.0)
		button.add_theme_font_size_override("font_size", metrics.font_pixels(20, 15))
	panel.size = Vector2(minf(1000.0, bounds.size.x), minf(520.0 if compact else 460.0, bounds.size.y))
	panel.position = bounds.get_center() - panel.size * 0.5
