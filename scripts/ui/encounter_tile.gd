extends Button

# RESPONSIBILITY: Render wrapping encounter buttons without expanding the gallery width.
# Label children wrap without imposing a horizontal minimum on GridContainer.
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Responsive = preload("res://scripts/ui/responsive_metrics.gd")
var icon_label: Label
var heading: Label
var details: Control
var content: MarginContainer
var accent: Color = Presentation.COLORS.special
var selected: bool = false
var compact := false
var contextual := false
var requirement_only := false
var encounter_duration: Label
var encounter_price: Label
var encounter_terms: Label
var _encounter_heading: HBoxContainer
var _measure_queued := false
var _context_scale := -1.0
var minimum_height: float = 84.0:
	set(value):
		if is_equal_approx(minimum_height, value): return
		minimum_height = value
		_queue_measure()
const REQUIREMENT_FONT_SIZE := 16
const MINIMUM_REQUIREMENT_FONT_SIZE := 14


func configure(title: String, body: String, color: Color, centered: bool = false) -> void:
	accent = color
	mouse_filter = Control.MOUSE_FILTER_PASS
	action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 84)
	content = MarginContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right"]:
		content.add_theme_constant_override("margin_" + edge, 16)
	for edge in ["top", "bottom"]:
		content.add_theme_constant_override("margin_" + edge, 6)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)
	var column = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(column)
	if centered and title.contains("\n"):
		icon_label = _label(title.get_slice("\n", 0), 34)
		icon_label.add_theme_font_override("font", Presentation.UI_FONT)
		icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(icon_label)
		title = title.substr(title.find("\n") + 1)
	heading = _label(title, 23)
	heading.add_theme_font_override("font", Presentation.UI_FONT)
	details = _label(body, 20)
	details.add_theme_font_override("font", Presentation.UI_FONT)
	if centered:
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	column.add_child(details)
	content.minimum_size_changed.connect(update_minimum_size)
	refresh_style()
	_observe_content()


func set_rich_details(value: String) -> void:
	var column = details.get_parent()
	column.remove_child(details)
	details.queue_free()
	var rich = RichTextLabel.new()
	rich.bbcode_enabled = true
	rich.fit_content = true
	rich.scroll_active = false
	rich.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rich.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rich.add_theme_font_override("normal_font", Presentation.UI_FONT)
	var bold = FontVariation.new()
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = .7
	bold.fallbacks = [Presentation.EMOJI_FONT]
	rich.add_theme_font_override("bold_font", bold)
	rich.add_theme_font_size_override("normal_font_size", 16 if contextual else (18 if compact else 22))
	rich.add_theme_font_size_override("bold_font_size", 16 if contextual else (18 if compact else 22))
	rich.text = value
	details = rich
	column.add_child(details)
	refresh_style()


# The price stays aligned at the right; outcomes and eligibility wrap below it.
func set_encounter_readout(price: String, outcome: String, terms := "", lock := "") -> void:
	var type := preload("res://scripts/ui/holographic/typography.gd")
	var column: VBoxContainer = heading.get_parent()
	_encounter_heading = HBoxContainer.new()
	_encounter_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_encounter_heading.add_theme_constant_override("separation", 12)
	column.add_child(_encounter_heading)
	column.move_child(_encounter_heading, 0)
	heading.reparent(_encounter_heading, false)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_font_override("font", type.face(type.Command))
	encounter_price = _label(price, 16)
	encounter_price.autowrap_mode = TextServer.AUTOWRAP_OFF
	encounter_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	encounter_price.add_theme_font_override("font", type.face(type.Price))
	encounter_price.modulate = Color("ffd699")
	_encounter_heading.add_child(encounter_price)
	encounter_price.visible = not price.is_empty()
	set_rich_details(preload("res://scripts/ui/expedition_text.gd").highlight_outcome(outcome))
	details.visible = not outcome.is_empty()
	encounter_terms = _label(lock if not lock.is_empty() else terms, 15)
	encounter_terms.add_theme_font_override("font", type.face(type.Body))
	encounter_terms.modulate = Color("ffcbad") if not lock.is_empty() else Color("a6c1d5")
	column.add_child(encounter_terms)
	encounter_terms.visible = not encounter_terms.text.is_empty()
	for edge in ["top", "bottom"]: content.add_theme_constant_override("margin_" + edge, 7)
	for edge in ["left", "right"]: content.add_theme_constant_override("margin_" + edge, 12)
	column.add_theme_constant_override("separation", 4)
	minimum_height = 56
	_queue_measure()


# Dossiers separate the actual strategic duration from the outcome text.
# Keep full values/terms available to accessibility and existing tooltips.
func set_dossier_readout(price: String, outcome: String, terms: String, lock: String, duration: String, compact_price := true) -> void:
	set_encounter_readout(price, outcome, terms, lock)
	encounter_duration = _label("(" + duration.trim_suffix(" strategic seconds") + "s)" if not duration.is_empty() else "", 16)
	encounter_duration.name = "StrategicDuration"
	encounter_duration.autowrap_mode = TextServer.AUTOWRAP_OFF
	encounter_duration.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	encounter_duration.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	encounter_duration.add_theme_color_override("font_color", Color("a6c1d5"))
	encounter_duration.tooltip_text = duration
	encounter_duration.accessibility_name = duration
	_encounter_heading.add_child(encounter_duration)
	encounter_duration.visible = not duration.is_empty()
	if encounter_price.visible and compact_price:
		# Use the same vector salvage icon and ink as the Starfront dock.
		var price_group := HBoxContainer.new()
		price_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_group.add_theme_constant_override("separation", 3)
		_encounter_heading.add_child(price_group)
		_encounter_heading.move_child(price_group, encounter_duration.get_index())
		var icon := _dossier_glyph("salvage")
		price_group.add_child(icon)
		encounter_price.reparent(price_group, false)
		encounter_price.text = price.trim_suffix(" Salvage")
		encounter_price.accessibility_name = price
	var glyph_keys: Array[String] = []
	var lower := outcome.to_lower()
	for pair in [["salvage","salvage"], ["hull","hull"], ["shields","shields"],
			["energy","energy"], ["materials","materials"], ["crew","crew"],
			["emp","emp"], ["skill point","boons"], ["upgrade","card_upgrade"]]:
		if lower.contains(pair[0]): glyph_keys.append(pair[1])
	if not glyph_keys.is_empty() and not outcome.is_empty():
		var column: VBoxContainer = details.get_parent()
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 5)
		column.add_child(row)
		column.move_child(row, details.get_index())
		var glyphs := VBoxContainer.new()
		glyphs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glyphs.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		glyphs.add_theme_constant_override("separation", 2)
		row.add_child(glyphs)
		for key in glyph_keys: glyphs.add_child(_dossier_glyph(key))
		details.reparent(row, false)
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "\n".join(PackedStringArray([heading.text, price, outcome, terms, lock, duration])).strip_edges()
	accessibility_name = tooltip_text
	_queue_measure()


func _dossier_glyph(key: String) -> Control:
	var glyph = preload("res://scripts/ui/holographic/system_glyph.gd").new()
	glyph.kind = key
	glyph.ink = Holo.DEFAULT.emp_color if key == "emp" else (Holo.DEFAULT.reward if key in ["boons", "card_upgrade"] else Holo.family(key))
	glyph.custom_minimum_size = Vector2(18, 18)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return glyph


func _ready() -> void:
	resized.connect(_queue_measure)
	resized.connect(_queue_contextual_output)
	get_window().size_changed.connect(_queue_contextual_output)
	_queue_contextual_output()
	_observe_content()


func _exit_tree() -> void:
	if get_window().size_changed.is_connected(_queue_contextual_output):
		get_window().size_changed.disconnect(_queue_contextual_output)


func _queue_contextual_output() -> void:
	_fit_contextual_output.call_deferred()


func _fit_contextual_output() -> void:
	if not is_inside_tree() or not contextual or not is_instance_valid(heading): return
	var metrics = Responsive.measure(get_viewport().get_visible_rect().size, Vector2(get_window().size))
	if is_equal_approx(_context_scale, metrics.scale): return
	_context_scale = metrics.scale
	minimum_height = metrics.action_height(48.0)
	heading.add_theme_font_size_override("font_size", metrics.font_pixels(18, 13))
	if details is RichTextLabel:
		details.add_theme_font_size_override("normal_font_size", metrics.font_pixels(16, 12))
		details.add_theme_font_size_override("bold_font_size", metrics.font_pixels(16, 12))
	else:
		details.add_theme_font_size_override("font_size", metrics.font_pixels(16, 12))
	for label in [encounter_price, encounter_duration, encounter_terms]:
		if is_instance_valid(label): label.add_theme_font_size_override("font_size", metrics.font_pixels(16, 12))


func _observe_content() -> void:
	# Both configure-before-add and add-before-configure are valid Control lifecycles.
	if not is_instance_valid(content): return
	if not content.minimum_size_changed.is_connected(_queue_measure):
		content.minimum_size_changed.connect(_queue_measure)
	_queue_measure()


func _queue_measure() -> void:
	if _measure_queued or not is_inside_tree(): return
	_measure_queued = true
	_measure_content.call_deferred()


func _measure_content() -> void:
	_measure_queued = false
	if is_instance_valid(content) and is_inside_tree():
		if requirement_only and size.x > 0:
			var available: float = maxf(1, size.x - 20)
			var width: float = heading.get_theme_font("font").get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, REQUIREMENT_FONT_SIZE).x
			var font_size: int = clampi(int(REQUIREMENT_FONT_SIZE * available / maxf(1, width)), MINIMUM_REQUIREMENT_FONT_SIZE, REQUIREMENT_FONT_SIZE)
			if heading.get_theme_font_size("font_size") != font_size:
				heading.add_theme_font_size_override("font_size", font_size)
			# A long name/gate can wrap, but cannot make the requirement unreadable.
			heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if width * font_size / REQUIREMENT_FONT_SIZE > available else TextServer.AUTOWRAP_OFF
		var icon_height: float = (
			icon_label.get_combined_minimum_size().y + 4 if is_instance_valid(icon_label) else 0
		)
		if is_instance_valid(_encounter_heading):
			custom_minimum_size.y = maxf(minimum_height, content.get_combined_minimum_size().y)
			return
		custom_minimum_size.y = maxf(
			minimum_height,
			(
				icon_height
				+ heading.get_combined_minimum_size().y
				+ (0 if requirement_only else details.get_combined_minimum_size().y)
				+ (8 if contextual else (10 if compact else 16))
			)
		)


func _label(value: String, font_size: int) -> Label:
	var label = Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func refresh_style() -> void:
	for key in ["normal", "hover", "pressed", "disabled"]:
		add_theme_stylebox_override(
			key, Presentation.style(accent, selected or key == "pressed", disabled, "selection")
		)
	if contextual:
		for key in ["normal", "hover", "pressed", "disabled"]:
			var frame := Holo.instrument_frame(accent, 0.25 if key == "normal" else 0.52, 5.0)
			frame.details = 0
			frame.shadow_size = 0
			frame.bg_color = Color("101e2b") if key == "normal" else Color("20394a")
			if key == "disabled": frame.bg_color = Color("0d1722")
			frame.border_color.a = 0.12 if key == "disabled" else (0.32 if key == "normal" else 0.85)
			add_theme_stylebox_override(key, frame)
	var focus = Presentation.style(Color("a8d9fc"), true, false, "focus")
	focus.bg_color = Color.TRANSPARENT
	add_theme_stylebox_override("focus", focus)
	if is_instance_valid(icon_label):
		icon_label.modulate = Color("82909f") if disabled else Color.WHITE
	if is_instance_valid(heading):
		heading.modulate = Color("82909f") if disabled else Color("f3f6fa")
		details.modulate = Color("82909f") if disabled else Color("c2d7e7")

func set_compact(value: bool) -> void:
	compact = value
	minimum_height = 60 if value else 84
	heading.add_theme_font_size_override("font_size",20 if value else 23)
	if details is RichTextLabel:
		details.add_theme_font_size_override("normal_font_size",18 if value else 22)
		details.add_theme_font_size_override("bold_font_size",18 if value else 22)
	else:
		details.add_theme_font_size_override("font_size",18 if value else 20)

# Contextual optical commands are denser without reducing their touch target.
func set_contextual() -> void:
	contextual = true
	set_compact(true)
	minimum_height = 48
	heading.add_theme_font_size_override("font_size", 18)
	if details is RichTextLabel:
		details.add_theme_font_size_override("normal_font_size", 16)
		details.add_theme_font_size_override("bold_font_size", 16)
	else: details.add_theme_font_size_override("font_size", 16)
	for edge in ["left", "right"]: content.add_theme_constant_override("margin_" + edge, 10)
	for edge in ["top", "bottom"]: content.add_theme_constant_override("margin_" + edge, 3)
	content.get_child(0).add_theme_constant_override("separation", 2)
	refresh_style()
	_queue_measure()
	if is_inside_tree(): _queue_contextual_output()


# Locked actions deliberately expose only the authoritative gate, never their outcomes.
func collapse_requirement(value: String) -> void:
	requirement_only = true
	heading.text = ("🔒 " if Presentation.EMOJI_FONT.has_char(0x1f512) else "LOCK ") + heading.text + " — " + value
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.add_theme_font_size_override("font_size",16)
	for edge in ["left","right"]: content.add_theme_constant_override("margin_"+edge,8)
	details.hide()
	minimum_height = 42
	details.custom_minimum_size = Vector2.ZERO
