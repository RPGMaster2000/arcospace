extends "res://scripts/ui/poi_reward_receipt.gd"
## Dedicated, read-only view of the committed assault transaction.
## The inherited receipt owns the frozen chart background, modal buttons,
## focus and sizing hooks; ordinary PoI transactions keep their own layout.
const Miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd")
const Lanes = preload("res://scripts/prototypes/planetary_lanes.gd")
const GOLD := Color("f5cb79")
const CYAN := Color("7fe5e6")
const HOSTILE := Color("ff817c")

class ResultOrbit extends Control:
	var ink := Color.WHITE:
		set(value):
			ink = value
			queue_redraw()
	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
	func _draw() -> void:
		var center := size * 0.5
		var r := minf(size.x, size.y) * 0.45
		draw_arc(center, r, 0.0, TAU, 96, Color(ink, 0.24), 1.0, true)
		for index in 3:
			var start := -PI/2 + float(index) * TAU/3
			draw_arc(center, r, start + 0.055, start + TAU/3 - 0.055, 36, ink, 2.4, true)
		for index in 24:
			var ray := Vector2.from_angle(float(index) * TAU/24)
			draw_line(center + ray * (r + 3), center + ray * (r + (9 if index % 4 == 0 else 6)), Color(ink, 0.50), 1.0, true)

var result_data: Dictionary
var portrait: Control
var orbit: Control
var lane_cards: Array[Control] = []
var reward_cards: Array[Control] = []
var quantity_labels: Array[Label] = []
var quantities: Array[int] = []
var reward_names: Array[Label] = []
var lane_labels: Array[Label] = []
var lane_summary: Label
var bonus_label: Label
var consequence: Label
var warning: Label
var portrait_column: Control
var right_column: VBoxContainer
var title_group: VBoxContainer
var _revealing := false

func _ready() -> void:
	super._ready()
	name = "LiberationReceipt"

func present_liberation(result: Dictionary, world_name: String, statuses: Array,
		surface: MeshInstance3D, seed_value: int, frozen: Texture2D,
		continue_requested: Callable, settings_requested: Callable) -> void:
	result_data = result.duplicate(true)
	var won: bool = result.won
	accent = CYAN if won else HOSTILE
	_add_background(frozen)
	panel = PanelContainer.new()
	panel.name = "LiberationPanel"
	var frame := Holo.instrument_frame(accent, 0.96, 17.0)
	frame.bg_color = Color("0d1e30")
	frame.border_color = Color(accent, 0.64)
	frame.set_content_margin_all(18.0)
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	panel.minimum_size_changed.connect(_queue_fit)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 26)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(body)
	portrait_column = Control.new()
	portrait_column.size_flags_vertical = SIZE_EXPAND_FILL
	portrait_column.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_child(portrait_column)
	portrait = Miniature.new()
	portrait.name = "LiberationPlanet"
	portrait.liberation_portrait = true
	portrait_column.add_child(portrait)
	portrait.present("occupied_planet", seed_value, null, surface)
	orbit = ResultOrbit.new()
	orbit.name = "OccupationOrbit"
	portrait_column.add_child(orbit)
	orbit.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	orbit.ink = accent
	orbit.z_index = 4

	right_column = VBoxContainer.new()
	right_column.size_flags_horizontal = SIZE_EXPAND_FILL
	right_column.size_flags_vertical = SIZE_EXPAND_FILL
	right_column.add_theme_constant_override("separation", 11)
	body.add_child(right_column)
	title_group = VBoxContainer.new()
	title_group.add_theme_constant_override("separation", 1)
	right_column.add_child(title_group)
	heading = _label("PLANET LIBERATED" if won else "ASSAULT DEFEATED", Typography.Identity, accent)
	title_group.add_child(heading)
	location = _label(world_name.to_upper(), Typography.Heading, Holo.DEFAULT.text)
	title_group.add_child(location)

	var lane_row := HBoxContainer.new()
	lane_row.add_theme_constant_override("separation", 7)
	right_column.add_child(lane_row)
	for index in Lanes.NAMES.size():
		var status: String = statuses[index] if index < statuses.size() else ""
		var secured := status == "secured"
		var lost := status == "lost"
		var tint := CYAN if secured else (HOSTILE if lost else Holo.DEFAULT.muted)
		var tile := _tile(lane_row, tint, 0.15 if secured else 0.04)
		lane_cards.append(tile)
		var name_label := _label(Lanes.NAMES[index].to_upper(), Typography.Command, tint)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(name_label)
		lane_labels.append(name_label)
		var state_label := _label("SECURED" if secured else ("LOST" if lost else "UNSECURED"), Typography.Command, tint)
		state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(state_label)
		lane_labels.append(state_label)
	lane_summary = _label("%d / %d LANES SECURED" % [result.secured, Lanes.NAMES.size()], Typography.Command, Holo.DEFAULT.muted)
	right_column.add_child(lane_summary)
	if result.full_clear:
		bonus_label = _label("FULL LIBERATION   ·   +30% REWARDS", Typography.Heading, GOLD)
		right_column.add_child(bonus_label)

	var reward_row := HBoxContainer.new()
	reward_row.name = "CommittedRewards"
	reward_row.add_theme_constant_override("separation", 9)
	reward_row.size_flags_vertical = SIZE_EXPAND_FILL
	right_column.add_child(reward_row)
	if won:
		_add_reward(reward_row, "salvage", "SALVAGE", result.salvage, GOLD)
		if result.skill_points > 0: _add_reward(reward_row, "boons", "SKILL POINTS", result.skill_points, CYAN)
		var upgrades: int = maxi(0, result.card_upgrades) + (1 if result.immediate_upgrade else 0)
		if upgrades > 0: _add_reward(reward_row, "card_upgrade", "CARD UPGRADES", upgrades, GOLD if result.full_clear else CYAN)
		if result.card_selection: _add_reward(reward_row, "card_upgrade", "CARD CHOICE", 1, CYAN)
		if result.hull > 0: _add_reward(reward_row, "hull", "HULL RESTORED", result.hull, CYAN)
	else:
		_add_reward(reward_row, "hull", "SHIP HULL LOST", result.hull, HOSTILE)
	var victory_consequence := "GARRISON SECURED" if result.get("launches_already_stopped", false) else "HOSTILE LAUNCHES STOPPED"
	consequence = _label(victory_consequence if won else "PLANET REMAINS OCCUPIED", Typography.Command, accent)
	right_column.add_child(consequence)
	if result.mothership_warning:
		warning = _label("MOTHERSHIP ADVANCING ON HOMEWORLD", Typography.Command, HOSTILE)
		right_column.add_child(warning)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	settings_action = Button.new()
	settings_action.text = "SETTINGS"
	settings_action.tooltip_text = "Settings and Save & Quit"
	Holo.tactical_action(settings_action, false, Holo.DEFAULT.muted)
	Motion.bind_button(settings_action)
	Sound.bind_ui(settings_action, false)
	footer.add_child(settings_action)
	settings_action.pressed.connect(func():
		if not _submitted and is_visible_in_tree():
			_finish_reveal()
			settings_requested.call())
	_add_button(footer, "CONTINUE", Holo.DEFAULT.friendly, continue_requested)
	_fit()
	_queue_fit()
	_focus_primary.call_deferred()
	if won:
		Sound.starfront(&"liberation_reward", self, &"ui_select", Sound.StarfrontBank.liberation_reward_gain())
	else:
		Sound.starfront(&"result_negative", self)
	_start_reveal(won)

func _tile(parent: Container, tint: Color, strength: float) -> VBoxContainer:
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = SIZE_EXPAND_FILL
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	var style := Holo.instrument_frame(tint, 0.85, 7.0)
	style.bg_color = Color("102438").lerp(tint, strength)
	style.border_color = Color(tint, 0.55)
	style.set_content_margin_all(8.0)
	plate.add_theme_stylebox_override("panel", style)
	parent.add_child(plate)
	var items := VBoxContainer.new()
	items.mouse_filter = MOUSE_FILTER_IGNORE
	items.alignment = BoxContainer.ALIGNMENT_CENTER
	items.add_theme_constant_override("separation", 2)
	plate.add_child(items)
	return items

func _add_reward(parent: Container, icon: String, title: String, amount: int, tint: Color) -> void:
	var tile := _tile(parent, tint, 0.065)
	reward_cards.append(tile)
	var glyph := Glyph.new()
	glyph.kind = icon
	glyph.ink = tint
	glyph.custom_minimum_size = Vector2(0, 42)
	tile.add_child(glyph)
	var value := _label(_number(amount), Typography.Price, tint)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(value)
	quantity_labels.append(value)
	quantities.append(amount)
	var name_label := _label(title, Typography.Command, Holo.DEFAULT.text)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tile.add_child(name_label)
	reward_names.append(name_label)

static func _number(value: int) -> String:
	return ("+" if value > 0 else "") + str(value)

func _start_reveal(won: bool) -> void:
	var duration := 0.0 if Preferences.skip_cinematics() else Motion.duration(1.48, true)
	if duration <= 0.0: return
	_revealing = true
	reveal_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	title_group.modulate.a = 0.0
	reveal_motion.tween_property(title_group, "modulate:a", 1.0, duration * 0.25)
	if won:
		orbit.ink = HOSTILE
		reveal_motion.tween_property(orbit, "ink", CYAN, duration * 0.55).set_delay(duration * 0.06)
	for i in lane_cards.size():
		lane_cards[i].get_parent().modulate.a = 0.12
		reveal_motion.tween_property(lane_cards[i].get_parent(), "modulate:a", 1.0, duration * 0.22).set_delay(duration * (0.13 + i * 0.08))
	for i in reward_cards.size():
		reward_cards[i].get_parent().modulate.a = 0.0
		reveal_motion.tween_property(reward_cards[i].get_parent(), "modulate:a", 1.0, duration * 0.26).set_delay(duration * (0.40 + i * 0.07))
		var label: Label = quantity_labels[i]
		var final: int = quantities[i]
		reveal_motion.tween_method(func(value: float): label.text = _number(roundi(value)), 0.0, float(final), duration * 0.28).set_delay(duration * (0.40 + i * 0.07))
	if is_instance_valid(bonus_label):
		bonus_label.modulate.a = 0.0
		reveal_motion.tween_property(bonus_label, "modulate:a", 1.0, duration * 0.24).set_delay(duration * 0.34)
	reveal_motion.finished.connect(_finish_reveal)

func _finish_reveal() -> void:
	if not _revealing: return
	_revealing = false
	if reveal_motion != null and reveal_motion.is_running(): reveal_motion.kill()
	title_group.modulate.a = 1.0
	orbit.ink = accent
	for tile in lane_cards + reward_cards: tile.get_parent().modulate.a = 1.0
	for i in quantities.size(): quantity_labels[i].text = _number(quantities[i])
	if is_instance_valid(bonus_label): bonus_label.modulate.a = 1.0

func _input(event: InputEvent) -> void:
	if not _revealing or not is_visible_in_tree() or get_tree().paused: return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed):
		_finish_reveal()
		get_viewport().set_input_as_handled()

func _fit() -> void:
	_fit_pending = false
	if not is_instance_valid(panel) or not is_inside_tree() or not is_instance_valid(heading): return
	var metrics = Responsive.from_control(self)
	var bounds: Rect2 = metrics.bounds.grow(-18.0)
	var compact: bool = metrics.mode == Responsive.Mode.COMPACT
	var width := minf(1160.0 if not compact else 1370.0, bounds.size.x)
	portrait_column.custom_minimum_size.x = width * (0.29 if compact else 0.31)
	heading.add_theme_font_size_override("font_size", metrics.font_pixels(42, 21))
	location.add_theme_font_size_override("font_size", metrics.font_pixels(26, 15))
	lane_summary.add_theme_font_size_override("font_size", metrics.font_pixels(19, 13))
	for label in lane_labels: label.add_theme_font_size_override("font_size", metrics.font_pixels(19, 13))
	for label in quantity_labels: label.add_theme_font_size_override("font_size", metrics.font_pixels(44, 23))
	for label in reward_names: label.add_theme_font_size_override("font_size", metrics.font_pixels(18, 13))
	if is_instance_valid(bonus_label): bonus_label.add_theme_font_size_override("font_size", metrics.font_pixels(23, 15))
	consequence.add_theme_font_size_override("font_size", metrics.font_pixels(20, 14))
	if is_instance_valid(warning): warning.add_theme_font_size_override("font_size", metrics.font_pixels(20, 14))
	for button in actions + [settings_action]:
		button.custom_minimum_size.y = metrics.action_height(52.0)
		button.add_theme_font_size_override("font_size", metrics.font_pixels(21, 15))
	panel.size = Vector2(width, minf(548.0 if not compact else 606.0, bounds.size.y))
	panel.position = bounds.get_center() - panel.size * 0.5
