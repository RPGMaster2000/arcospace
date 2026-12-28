extends HFlowContainer

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Glyph = preload("res://scripts/ui/holographic/system_glyph.gd")
const HoloMotion = preload("res://scripts/ui/holographic/motion.gd")

# RESPONSIBILITY: Show expedition starting reserves, pending adjustments and Hull warning feedback.
signal hull_requested
# Exploration only: ship starting reserves plus effective pending adjustments.
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const POSITIVE = Color("8ce4ad")
const NEGATIVE = Color("ffacb5")
# Copied from Expedition's Inspector settings; only the Hull button is animated.
var pulse_period: float = 1.45
var pulse_scale: float = 1.03
var pulse_intensity: float = 0.22
var field_repairs_enabled: bool = false
var edge_compact := false
var tactical_glyphs := false:
	set(value):
		if tactical_glyphs == value: return
		tactical_glyphs = value
		for key in entries:
			_present_value(key, entries[key])
# Strategic command HUD can label the separately mounted currency without
# changing the legacy/focus resource strip or the underlying resource value.
var salvage_caption := false:
	set(value):
		if salvage_caption == value: return
		salvage_caption = value
		if entries.has("salvage"): _present_value("salvage", entries.salvage)
const RESOURCE_CAPTIONS := {"materials": "Materials / Synthesizer", "energy": "Energy / Reactor", "crew": "Crew / Quarters"}
var command_dock := false:
	set(value):
		if command_dock == value: return
		command_dock = value
		clear_resource_caption()
var _caption: Label
var _caption_key := ""
var _caption_motion: Tween
var heartbeat_active: bool = false
var pulse_elapsed: float = 0.0
var overlay: CanvasLayer
var entries: Dictionary = {}
var markup = RegEx.create_from_string("\\[.*?\\]")


func _ready() -> void:
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 2)
	overlay = preload("res://scripts/ui/info_overlay.gd").new()
	add_child(overlay)


func put(
	key: String,
	value: String,
	detail: String = "",
	adjustment: String = "",
	negative: bool = false,
	extra_bonus: String = ""
) -> void:
	if not entries.has(key):
		var button = Button.new()
		button.custom_minimum_size.y = 48
		button.add_theme_font_override("font", Presentation.UI_FONT)
		button.add_theme_font_size_override("font_size", 20)
		Presentation.action(button)
		for style in ["normal", "hover", "pressed", "disabled"]:
			var box: Holo.Frame = button.get_theme_stylebox(style).duplicate()
			box.bg_color = Holo.family_surface(key)
			box.border_color = Color(Holo.family(key), 0.54 if style == "disabled" else 0.82)
			if style == "hover":
				box.bg_color = box.bg_color.lightened(.08)
			box.content_margin_left = Holo.DEFAULT.compact_padding
			box.content_margin_right = Holo.DEFAULT.compact_padding
			box.content_margin_top = 3
			box.content_margin_bottom = 3
			button.add_theme_stylebox_override(style, box)
		# Button text retains sizing/accessibility; child labels color each adjustment.
		for color in [
			"font_color",
			"font_hover_color",
			"font_pressed_color",
			"font_focus_color",
			"font_disabled_color"
		]:
			button.add_theme_color_override(color, Color.TRANSPARENT)
		var row = HBoxContainer.new()
		row.name = "Values"
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 0)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(row)
		row.minimum_size_changed.connect(func():
			if tactical_glyphs:
				button.custom_minimum_size.x = row.get_combined_minimum_size().x + 16.0)
		for part in ["Base", "Adjustment", "Bonus"]:
			var label = Label.new()
			label.name = part
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_override("font", Presentation.UI_FONT)
			label.add_theme_font_size_override("font_size", 20)
			label.add_theme_color_override("font_color", Color("edf3fa"))
			row.add_child(label)
		button.pressed.connect(
			func():
				if key == "hull":
					hull_requested.emit()
				elif command_dock and RESOURCE_CAPTIONS.has(key) and _caption_key != key:
					_show_resource_caption(key, button)
				else:
					clear_resource_caption()
					overlay.show_text(button.get_meta("description", button.tooltip_text))
		)
		entries[key] = button
		add_child(button)
	var entry: Button = entries[key]
	var suffix: String = " " + adjustment if not adjustment.is_empty() else ""
	var bonus: String = (" / " if tactical_glyphs and extra_bonus.ends_with("/t") else " · ") + extra_bonus if not extra_bonus.is_empty() else ""
	entry.set_meta("reserve_value", value)
	entry.set_meta("value_suffix", suffix + bonus)
	_present_value(key, entry)
	entry.get_node("Values/Adjustment").text = suffix
	entry.get_node("Values/Adjustment").add_theme_color_override(
		"font_color", NEGATIVE if negative else POSITIVE
	)
	entry.get_node("Values/Bonus").text = bonus
	var bonus_ink := Holo.family(key).lightened(0.16) if tactical_glyphs and extra_bonus.ends_with("/t") else POSITIVE
	entry.get_node("Values/Bonus").add_theme_color_override("font_color", bonus_ink)
	entry.set_meta("description", detail)
	entry.tooltip_text = markup.sub(detail, "", true)


# First activation identifies the reserve in-place; a second activation while
# its caption is visible retains the complete existing resource detail report.
func _show_resource_caption(key: String, button: Button) -> void:
	clear_resource_caption()
	_caption_key = key
	_caption = Label.new()
	_caption.name = "ResourceCaption"
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.text = RESOURCE_CAPTIONS[key]
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font", Presentation.UI_FONT)
	_caption.add_theme_font_size_override("font_size", 15)
	_caption.add_theme_color_override("font_color", Holo.family(key).lightened(0.20))
	_caption.add_theme_stylebox_override("normal", Holo.instrument_frame(Holo.family(key), 0.94, 6.0))
	_caption.z_index = 5
	button.add_child(_caption)
	var extent := _caption.get_combined_minimum_size()
	_caption.size = extent
	_caption.position = Vector2((button.size.x - extent.x) * 0.5, -extent.y - 7.0)
	var seconds := HoloMotion.duration(0.16, true)
	_caption.modulate.a = 0.0 if seconds > 0 else 1.0
	_caption_motion = create_tween()
	_caption_motion.tween_property(_caption, "modulate:a", 1.0, seconds)
	_caption_motion.tween_interval(2.4)
	_caption_motion.tween_property(_caption, "modulate:a", 0.0, seconds)
	_caption_motion.tween_callback(clear_resource_caption)


func clear_resource_caption() -> void:
	if _caption_motion and _caption_motion.is_valid(): _caption_motion.kill()
	_caption_motion = null
	if is_instance_valid(_caption):
		_caption.hide()
		_caption.queue_free()
	_caption = null
	_caption_key = ""


func _present_value(key: String, entry: Button) -> void:
	var value: String = entry.get_meta("reserve_value", "")
	var row: HBoxContainer = entry.get_node("Values")
	var glyph := row.get_node_or_null("Glyph") as Glyph
	if glyph == null and tactical_glyphs:
		glyph = Glyph.new()
		glyph.name = "Glyph"
		glyph.kind = "emp" if key == "jump" else key
		glyph.ink = Holo.DEFAULT.emp_color if key == "jump" else Holo.family(key)
		glyph.custom_minimum_size = Vector2(23, 22)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(glyph)
		row.move_child(glyph, 0)
	if glyph != null: glyph.visible = tactical_glyphs
	var name := "EMP" if key == "jump" else key.capitalize()
	var label := "" if tactical_glyphs else Presentation.icon(key, get_theme_default_font())
	if tactical_glyphs and (key in ["hull", "shields"] or (key == "salvage" and salvage_caption)): label = name.to_upper()
	if key == "jump" and edge_compact: label += (" " if not label.is_empty() else "") + name
	if not value.is_empty(): label += (" " if not label.is_empty() else "") + value
	entry.text = label + entry.get_meta("value_suffix", "")
	entry.accessibility_name = name + " " + value + entry.get_meta("value_suffix", "") if tactical_glyphs else ""
	row.get_node("Base").text = label
	row.add_theme_constant_override("separation", 2 if tactical_glyphs else 0)
	entry.custom_minimum_size.x = row.get_combined_minimum_size().x + 16.0 if tactical_glyphs else 0.0


func heading(key: String, name: String) -> String:
	return (
		"[font_size=28][b]%s %s[/b][/font_size]"
		% [Presentation.icon(key, get_theme_default_font()), name]
	)


func colored_delta(delta: int) -> String:
	if delta == 0:
		return ""
	return "[color=#%s]%+d[/color]" % [(NEGATIVE if delta < 0 else POSITIVE).to_html(false), delta]


func starting_resource(state: Resource, key: String, production: String = "") -> void:
	var base: int = int(state.ship().get(key))
	var final: int = state.starting_value(state.ship(), key)
	var delta: int = final - base
	var name: String = state.LABELS[key]
	var value: String = str(base)
	var income := ""
	var detail: String = heading(key, name) + "\n\n"
	if not production.is_empty():
		var effective: int = state.production(production) + (state.poi_effects.bonus(production) if state.is_defense() else 0)
		if tactical_glyphs: income = "+%d/t" % effective
		else: value = "+%d/t · %d" % [effective, base] if edge_compact else "+%d/t · %d %s" % [effective, base, name]
		detail += (
			"[b]%s[/b]  +%d / turn\n" % [state.LABELS[production], state.production(production)]
		)
		detail += (
			"[b]Next battle[/b]  %d %s = [b]%d[/b]\n[color=#b8c9d9]Before turn income[/color]"
			% [base, colored_delta(delta), final]
		)
		if int(state.pending_penalties.get(key, 0)) < 0:
			detail += "\nPenalty capped at 50% of base."
	else:
		detail += (
			"[b]Next battle[/b]  %d %s = [b]%d[/b]\nAbsorbs damage first. Resets each battle."
			% [base, colored_delta(delta), final]
		)
	if state.is_defense() and not production.is_empty() and state.poi_effects.production.has(production):
		var boost: Dictionary = state.poi_effects.production[production]
		detail += "\nTemporary: +%d production · %d completed battles remaining" % [boost.amount,boost.battles]
	put(key, value, detail, "%+d" % delta if delta else "", delta < 0, income)


func exploration(state: Resource) -> void:
	put(
		"hull",
		"%d/%d" % [state.hull, state.hull_capacity()],
		(
			heading("hull", "Hull")
			+ (
				"\n\n[b]%d / %d[/b]\nCarries between battles.\nExcess → temporary plating."
				% [state.hull, state.hull_capacity()]
			)
		)
	)
	entries.hull.get_node("Values/Base").add_theme_color_override(
		"font_color",
		Color(0.78, 0.57, 0.28) if state.hull > state.hull_capacity() else Color("edf3fa")
	)
	set_heartbeat(
		field_repairs_enabled and state.hull > 0 and state.hull < state.hull_capacity()
	)
	starting_resource(state, "shields")
	put(
		"salvage",
		str(state.salvage),
		(
			heading("salvage", "Salvage")
			+ "\n\n[b]%d[/b]\nRepairs · Cards · Supplies · Production" % state.salvage
		)
	)
	for pair in [["materials", "synthesizer"], ["energy", "reactor"], ["crew", "quarters"]]:
		starting_resource(state, pair[0], pair[1])
	var boost: int = clampi(state.modifier_value("emp_pulse_charge"), 0, state.ship().ftl_turns)
	var offline: int = maxi(0, state.modifier_value("emp_pulse_offline"))
	var detail: String = (
		heading("jump", "EMP Pulse")
		+ (
			"\n\n[b]Next battle[/b]\nStarting charge  [b]%d / %d[/b]\nOffline  [b]%d turns[/b]\n"
			% [boost, state.ship().ftl_turns, offline]
		)
	)
	if state.is_defense():
		detail += Presentation.EMP_ACTION
		if not state.defense.mothership_destroyed():
			detail += "\nMothership target   [b]%d charge[/b]" % (state.ship().ftl_turns + state.rules.defense_tuning.mothership_emp_bonus)
	else:
		detail += "Escape the battle at full charge."
	if state.is_defense() and not state.poi_effects.summary(state.opening_relief_active()).is_empty():
		detail += "\n\n[b]Active expedition effects[/b]\n" + state.poi_effects.summary(state.opening_relief_active())
	if state.is_defense() and tactical_glyphs:
		if offline > 0:
			put("jump", "OFF", detail, "-%dt" % offline, true, "+%d" % boost if boost else "")
		else:
			put("jump", str(state.ship().ftl_turns), detail, "+%d" % boost if boost else "")
	elif offline > 0:
		put(
			"jump", "", detail, "Disabled -%d" % offline, true, "Boost +%d" % boost if boost else ""
		)
	elif boost > 0:
		put("jump", "", detail, "Boost +%d" % boost)
	else:
		put("jump", "Nominal", detail)


func set_heartbeat(active: bool) -> void:
	heartbeat_active = active
	if not active: _reset_heartbeat()


func _reset_heartbeat() -> void:
	if not entries.has("hull"): return
	pulse_elapsed = 0.0
	entries.hull.scale = Vector2.ONE
	entries.hull.modulate = Color.WHITE


func _process(delta: float) -> void:
	if not heartbeat_active or not is_visible_in_tree(): return
	if HoloMotion.duration(1.0) == 0.0:
		if pulse_elapsed > 0.0: _reset_heartbeat()
		return
	pulse_elapsed += delta
	var phase: float = fmod(pulse_elapsed, maxf(0.5, pulse_period)) / maxf(0.5, pulse_period)
	# Two soft beats and a long rest; scale affects drawing, never container layout.
	var beat: float = minf(
		1.0, exp(-pow((phase - 0.14) / 0.055, 2)) + 0.6 * exp(-pow((phase - 0.30) / 0.065, 2))
	)
	var button: Button = entries.hull
	button.pivot_offset = button.size * 0.5
	button.scale = Vector2.ONE * (1.0 + (pulse_scale - 1.0) * beat)
	button.modulate = Color.WHITE.lerp(Color(1.0, 0.2, 0.2), pulse_intensity * beat)
