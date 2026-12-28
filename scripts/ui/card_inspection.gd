extends CanvasLayer

const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")

# RESPONSIBILITY: Present one read-only enlarged original card and its full effect/upgrade panel.
# One lazily created, read-only overlay per SceneTree. Uses the original card scene, never a second renderer.
const Data = preload("res://scripts/cards/card_data.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Ground = preload("res://scripts/prototypes/planetary_cards.gd")
const CARD_SIZE := Vector2(198, 294)
const COMPANION_SCALE := 1.20
var shade: ColorRect
var info: PanelContainer
var column: VBoxContainer
var details: VBoxContainer
var info_scroll: ScrollContainer
var close_button: Button
var heading: Label
var metadata: Label
var visual: Button
var source: Control
var source_visual: Control
var settings: Resource
var current_card: Resource
var level_panels: Array[PanelContainer] = []
var previous_focus: Control
var suspended_scrolls: Array = []
var source_tooltips: Array = []
var tween: Tween
var closing: bool = false
var combined_rect: Rect2
var panel_size: Vector2


func _ready() -> void:
	layer = 200
	shade = ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.013, 0.023, 0.038, 0)
	add_child(shade)
	shade.gui_input.connect(_outside)
	info = PanelContainer.new()
	shade.add_child(info)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	info.add_child(column)
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	heading = _label("", 24, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	close_button = Button.new()
	close_button.text = "CLOSE"
	close_button.custom_minimum_size = Vector2(120, 48)
	Holo.contextual_action(close_button, Holo.ActionRole.PRIMARY)
	close_button.add_theme_font_override("font", Typography.face(Typography.Heading))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var button_style: Holo.Frame = close_button.get_theme_stylebox(state)
		button_style.frame_texture = null
		button_style.background_texture = null
		button_style.ornament = null
		button_style.shadow_size = 0
		button_style.details = 1 if state in ["focus", "pressed"] else 0
	row.add_child(close_button)
	close_button.pressed.connect(dismiss)
	metadata = _label("", 18)
	metadata.add_theme_color_override("font_color", Holo.DEFAULT.text.lerp(Holo.DEFAULT.muted, 0.36))
	column.add_child(metadata)
	info_scroll = ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(info_scroll)
	details = VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 6)
	info_scroll.add_child(details)
	shade.resized.connect(_resize)
	# Same-aspect physical resizes can retain the logical canvas size.
	get_window().size_changed.connect(_resize, CONNECT_DEFERRED)
	shade.hide()


func _label(text: String, font_size: int, bold := false) -> Label:
	var label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_font_override("font", Typography.face(Typography.Heading if bold else Typography.Body))
	label.add_theme_color_override("font_color", Holo.DEFAULT.text)
	label.add_theme_constant_override("line_spacing", 1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


# Use the same procedural holographic silhouette as the revised tactical UI, not
# the imported busy nine-slice on every effect row. Only the current level receives the stronger edge.
func _surface(accent: Color, row := false, active := false) -> Holo.Frame:
	var box := Holo.frame("compact" if row else "dialog", accent)
	box.frame_texture = null
	box.background_texture = null
	box.ornament = null
	box.shadow_size = 0
	box.details = 1 if active or not row else 0
	box.cut = 6.0 if row else 12.0
	box.bg_color = Color("152c3b").lerp(accent, 0.10) if active else Color("0c1925") if row else Color("0d1b29")
	box.depth_color = Color("09131e")
	box.border_width_top = 1.35 if active else 1.0
	box.border_color = Color(accent, 0.82 if active else 0.28 if row else 0.57)
	box.set_content_margin_all(7 if row else 14)
	return box


func _effect_text(effects: Dictionary) -> String:
	var copy := Data.describe_effects(effects)
	return Ground.words(copy) if current_card.get_meta("planetary_copy", false) else copy


func is_open() -> bool:
	return is_instance_valid(shade) and shade.visible


func present(owner: Control, original: Control, configuration: Resource) -> void:
	if is_open():
		dismiss(true)
	source = owner
	source_visual = original
	settings = configuration
	current_card = original.card_data
	previous_focus = get_viewport().gui_get_focus_owner()
	closing = false
	source_tooltips.clear()
	for control in [owner, original]:
		if owner == original and not source_tooltips.is_empty():
			continue
		source_tooltips.append([weakref(control), control.tooltip_text])
		control.tooltip_text = ""
	# Freeze global touch-drag adapters behind this modal; native GUI input is blocked by shade.
	suspended_scrolls.clear()
	for scroll in get_tree().root.find_children("*", "ScrollContainer", true, false):
		if scroll == info_scroll:
			continue
		suspended_scrolls.append([weakref(scroll), scroll.is_processing_input()])
		scroll.set_process_input(false)
		if scroll.has_method("allows_activation"):
			scroll.touch_index = -1
			scroll.dragged = false
			scroll.blocked_until = Time.get_ticks_msec() + 180
	for child in details.get_children():
		details.remove_child(child)
		child.queue_free()
	level_panels.clear()
	var base: Resource = current_card.get_meta("inspection_base", current_card)
	var shown_name: String = original.display_title if not original.display_title.is_empty() else current_card.card_name
	heading.text = shown_name.trim_suffix("++").trim_suffix("+")
	metadata.text = (
		"%s · Cost %d · Tier %d · %s"
		% [
			current_card.family.capitalize(),
			current_card.cost,
			current_card.tier,
			current_card.allocation_category.capitalize()
		]
	)
	var ground: bool = current_card.get_meta("planetary_copy", false)
	var spent: bool = current_card.get_meta("tactical_extra_spent", false)
	var notes := PackedStringArray()
	if not current_card.mechanical_tags.is_empty():
		var tags: Array = Array(current_card.mechanical_tags).map(func(tag): return tag.capitalize())
		notes.append(" · ".join(tags))
	if current_card.effects.has("trap"):
		notes.append("Arming ends your turn and holds this slot until triggered. Disarming costs a turn and gives no refund.")
		if current_card.effects.trap.kind in ["reserve", "salvage"]:
			notes.append("Supply means an ordinary Systems card that grants resources or production. Hand commands have their own rules.")
	var tactic: Dictionary = current_card.effects.get("hand_tactic", {})
	match tactic.get("kind", ""):
		"seek": notes.append("Your slot refills from the requested group if possible. Normal draw and rarity rules still apply.")
		"replace": notes.append("The first eligible card is replaced without a refund." if ground else "Choose another slot. Protected traps stay put. No discard refund.")
		"scan": notes.append("See the card in the enemy drawer until it leaves the slot or the enemy completes two turns.")
		"jam": notes.append("The scanned card takes priority. Otherwise target a random eligible slot. The card can still be discarded.")
		"scramble": notes.append("The scanned card takes priority. Otherwise target a random eligible slot. No discard refund.")
	if current_card.effects.has("hand_tactic") and current_card.play_again:
		notes.append("Only one tactical Play Again per turn.")
	if current_card.payable_cost() != current_card.cost:
		metadata.text += " · Pay %d this action" % current_card.payable_cost()
	var accent: Color = Holo.family(current_card.family)
	heading.add_theme_color_override("font_color", accent.lerp(Holo.DEFAULT.text, 0.52))
	info.add_theme_stylebox_override("panel", _surface(accent))
	for level in range(3):
		var panel = PanelContainer.new()
		var active: bool = level == current_card.upgrade_level
		panel.add_theme_stylebox_override("panel", _surface(accent, true, active))
		details.add_child(panel)
		level_panels.append(panel)
		panel.set_meta("current_level", active)
		var rows = VBoxContainer.new()
		rows.add_theme_constant_override("separation", 1)
		panel.add_child(rows)
		var caption := _label(["BASE EFFECT", "UPGRADE I", "UPGRADE II"][level] + ("  ·  CURRENT" if active else ""), 16, true)
		caption.set_meta("inspection_caption", true)
		caption.add_theme_color_override("font_color", accent if active else Holo.DEFAULT.muted.lerp(Holo.DEFAULT.text, 0.35))
		rows.add_child(caption)
		var effects: Dictionary = (
			base.effects
			if level == 0
			else base.upgrade_effects[level - 1] if level <= base.upgrade_effects.size() else {}
		)
		var text: String = _effect_text(effects)
		if base.play_again:
			text += ". Extra action used this turn." if spent and active else ". Play again."
		rows.add_child(
			_label(
				text if not text.is_empty() else "No upgrade defined.",
				settings.information_panel_text_size
			)
		)
	# Show actual temporary preview separately when Ion Storm changes the selected level.
	var actual: Dictionary = (
		base.effects
		if current_card.upgrade_level == 0
		else base.upgrade_effects[current_card.upgrade_level - 1]
	)
	if current_card.effects != actual:
		details.add_child(
			_label(
				"CURRENT COMBAT PREVIEW\n" + _effect_text(current_card.effects),
				settings.information_panel_text_size
			)
		)
	if not notes.is_empty():
		var note_heading := _label("FIELD NOTES", 16, true)
		note_heading.set_meta("inspection_caption", true)
		note_heading.add_theme_color_override("font_color", Holo.DEFAULT.muted.lerp(Holo.DEFAULT.text, 0.35))
		details.add_child(note_heading)
		for note in notes:
			details.add_child(_label(Ground.words(note) if ground else note, settings.information_panel_text_size))
	visual = load("res://scenes/card.tscn").instantiate()
	visual.adopt_face(original)
	visual.display_title = original.display_title
	visual.card_data = current_card
	shade.add_child(visual)
	visual.get_node("DiscardButton").hide()
	visual.tooltip_text = ""
	for control in [visual] + visual.find_children("*", "Control", true, false):
		control.mouse_filter = Control.MOUSE_FILTER_IGNORE
		control.focus_mode = Control.FOCUS_NONE
	# Use the original production card renderer at rest instead of copying the
	# transient selected glow or the unavailable-card dimmer. Its tint still
	# communicates the resource family, and the original data remains read-only.
	var card_art: Control = visual.get_node("ArtPlaceholder")
	var motif: TextureRect = card_art.get_node("EffectMotif")
	motif.pivot_offset = motif.size * 0.5
	var motif_scale := minf(1.0, maxf(1.0, card_art.size.y - 6.0) / maxf(1.0, motif.size.y))
	motif.scale = Vector2.ONE * motif_scale
	for state in ["normal", "hover", "pressed", "disabled"]:
		var card_frame: Holo.Frame = visual.get_theme_stylebox(state).duplicate()
		card_frame.frame_texture = null
		card_frame.background_texture = null
		card_frame.ornament = null
		card_frame.shadow_size = 0
		card_frame.details = 1
		card_frame.border_width_top = 1.4
		card_frame.border_color.a = 0.72
		visual.add_theme_stylebox_override(state, card_frame)
	if owner.has_method("set_card_scale") and is_instance_valid(owner.badge):
		visual.add_child(owner.badge.duplicate())
	info_scroll.scroll_vertical = 0
	shade.show()
	_layout()
	var seconds: float = Motion.duration(0.18) if owner.has_method("set_card_scale") else Motion.duration(settings.inspection_tween_duration)
	if seconds <= 0.0:
		info.modulate.a = 1.0
		shade.color.a = settings.background_dim_opacity
		close_button.grab_focus()
		return
	var target: Vector2 = visual.position
	var scale_target: Vector2 = visual.scale
	visual.position = original.get_global_transform_with_canvas().origin
	visual.scale = Vector2.ONE * original.get_global_transform_with_canvas().get_scale().x
	info.modulate.a = 0
	shade.color.a = 0
	tween = create_tween().set_parallel(true)
	(
		tween
		. tween_property(visual, "position", target, seconds)
		. set_trans(Tween.TRANS_CUBIC)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_property(visual, "scale", scale_target, seconds)
	tween.tween_property(info, "modulate:a", 1.0, seconds)
	tween.tween_property(
		shade, "color:a", settings.background_dim_opacity, seconds
	)
	close_button.grab_focus()


func _layout() -> void:
	var metrics = Metrics.from_control(shade)
	var safe: Rect2 = metrics.bounds.grow(-16.0)
	var available := safe.size
	var gap: float = settings.panel_card_spacing
	var body_size: int = metrics.font_pixels(settings.information_panel_text_size)
	var caption_size: int = metrics.font_pixels(16)
	heading.add_theme_font_size_override("font_size", metrics.font_pixels(24, 17.0))
	metadata.add_theme_font_size_override("font_size", body_size)
	close_button.add_theme_font_size_override("font_size", caption_size)
	close_button.custom_minimum_size = Vector2(maxf(120.0, ceilf(60.0 / metrics.scale)), metrics.action_height())
	for label in details.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", caption_size if label.has_meta("inspection_caption") else body_size)
	# Give the effect dossier more room on compact/ultrawide devices. The
	# unchanged card is a companion, not a second giant full-size panel.
	var preferred_width: float = maxf(settings.information_panel_width, maxf(440.0, body_size * 18.0))
	var width := maxf(180.0, minf(preferred_width + available.x * 0.045, available.x - gap - CARD_SIZE.x * 0.50))
	var enlarged: float = minf(minf(settings.enlarged_card_scale, COMPANION_SCALE), minf(available.y / CARD_SIZE.y, (available.x - width - gap) / CARD_SIZE.x))
	enlarged = maxf(0.1, enlarged)
	var height: float = minf(available.y, maxf(CARD_SIZE.y * enlarged + 24.0, body_size * 13.0 + 100.0))
	var combined: Vector2 = Vector2(CARD_SIZE.x * enlarged + gap + width, height)
	var origin: Vector2 = safe.get_center() - combined * 0.5
	combined_rect = Rect2(origin, combined)
	visual.position = origin + Vector2(0, (height - CARD_SIZE.y * enlarged) / 2.0)
	visual.scale = Vector2.ONE * enlarged
	info.position = origin + Vector2(CARD_SIZE.x * enlarged + gap, 0)
	panel_size = Vector2(width, height)
	info.size = panel_size


func _resize() -> void:
	if not is_open() or not is_instance_valid(visual):
		return
	if closing:
		if tween:
			tween.kill()
		_finish()
		return
	if tween:
		tween.kill()
	_layout()
	info.modulate.a = 1
	shade.color.a = settings.background_dim_opacity


func dismiss(immediate: bool = false) -> void:
	if not is_open() or (closing and not immediate):
		return
	closing = true
	if tween:
		tween.kill()
	var seconds: float = Motion.duration(0.18) if is_instance_valid(source) and source.has_method("set_card_scale") else Motion.duration(settings.inspection_tween_duration)
	if immediate or seconds <= 0.0 or not is_instance_valid(source_visual) or not source_visual.is_visible_in_tree():
		_finish()
		return
	tween = create_tween().set_parallel(true)
	tween.tween_property(
		visual,
		"position",
		source_visual.get_global_transform_with_canvas().origin,
		seconds
	)
	tween.tween_property(
		visual,
		"scale",
		Vector2.ONE * source_visual.get_global_transform_with_canvas().get_scale().x,
		seconds
	)
	tween.tween_property(info, "modulate:a", 0.0, seconds)
	tween.tween_property(shade, "color:a", 0.0, seconds)
	tween.chain().tween_callback(_finish)


func _finish() -> void:
	shade.hide()
	if is_instance_valid(visual):
		visual.queue_free()
	visual = null
	source = null
	source_visual = null
	for saved in suspended_scrolls:
		var scroll = saved[0].get_ref()
		if is_instance_valid(scroll):
			scroll.set_process_input(saved[1])
	suspended_scrolls.clear()
	for saved in source_tooltips:
		var control = saved[0].get_ref()
		if is_instance_valid(control):
			control.tooltip_text = saved[1]
	source_tooltips.clear()
	if (
		is_instance_valid(previous_focus)
		and previous_focus.is_inside_tree()
		and not previous_focus.is_queued_for_deletion()
		and previous_focus.is_visible_in_tree()
	):
		previous_focus.grab_focus()
	closing = false


func _process(_delta: float) -> void:
	# Wrapped labels can transiently expand a Container before its width settles.
	if is_open() and not closing and info.size != panel_size:
		info.size = panel_size
	if (
		is_open()
		and not closing
		and (
			not is_instance_valid(source)
			or not source.is_visible_in_tree()
			or source.is_queued_for_deletion()
		)
	):
		dismiss(true)


func _outside(event: InputEvent) -> void:
	var pressed: bool = (
		(event is InputEventMouseButton and event.pressed)
		or (event is InputEventScreenTouch and event.pressed)
	)
	if pressed and not combined_rect.has_point(event.position):
		shade.accept_event()
		dismiss()


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		dismiss()
	elif (
		event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion
	):
		# Keep keyboard/controller actions inside the read-only modal, including global shortcuts.
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_down"):
			info_scroll.scroll_vertical += settings.information_panel_text_size * 3
		elif event.is_action_pressed("ui_up"):
			info_scroll.scroll_vertical -= settings.information_panel_text_size * 3
		elif event is InputEventKey and event.pressed and event.keycode == KEY_PAGEDOWN:
			info_scroll.scroll_vertical += roundi(info_scroll.size.y)
		elif event is InputEventKey and event.pressed and event.keycode == KEY_PAGEUP:
			info_scroll.scroll_vertical -= roundi(info_scroll.size.y)
		close_button.grab_focus()
