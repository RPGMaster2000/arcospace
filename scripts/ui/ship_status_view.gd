extends HBoxContainer
const Bay = preload("res://scripts/ui/diagnostic_bay.gd")
const Model = preload("res://scripts/ui/ship_status_model.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Density = preload("res://scripts/ui/command_center_density.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Icons = preload("res://scripts/ui/skill_icons.gd")
const GROUPS := {"overview":"More diagnostics", "hull":"Hull & defense", "emp":"EMP system",
	"development":"Development", "boons":"Major Boons", "preparations":"Next battle", "expedition":"Expedition"}
const INK := Color("9ab5c2")
var data := Model.new()
var bay := Bay.new()
var ship_name: Label
var classification: Label
var readout: Label
var at_a_glance: Label
var reserve_table := GridContainer.new()
var source_table := GridContainer.new()
var selector := OptionButton.new()
var producers := {}
var values := {}
var selected := "overview"
var scroll := ScrollContainer.new()
var link := Button.new()
signal engineering_requested


static func label(parent: Control, value: String, points: int, color := Color.WHITE) -> Label:
	var item := Label.new()
	item.text = value
	item.add_theme_font_override("font", Style.UI_FONT)
	item.add_theme_font_size_override("font_size", points)
	item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item


func _ready() -> void:
	add_theme_constant_override("separation", Density.SECTION)
	var stage := VBoxContainer.new()
	stage.add_theme_constant_override("separation", Density.ROW)
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 1.15
	add_child(stage)
	ship_name = label(stage, "", 26)
	ship_name.add_theme_font_override("font", Style.DISPLAY_FONT)
	classification = label(stage, "", 16, Holo.DEFAULT.edge)
	at_a_glance = label(stage, "", 18, INK)
	at_a_glance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bay.size_flags_vertical = SIZE_EXPAND_FILL
	stage.add_child(bay)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", Density.GAP)
	add_child(column)
	reserve_table.columns = 3
	reserve_table.add_theme_constant_override("h_separation", Density.SECTION)
	reserve_table.add_theme_constant_override("v_separation", Density.ROW)
	column.add_child(reserve_table)
	for title in ["Resource systems", "Entry reserve", "Income/turn"]:
		var item := label(reserve_table, title, 16, INK)
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if title != "Resource systems" else HORIZONTAL_ALIGNMENT_LEFT
	for key in Model.PAIRS:
		var family: String = Model.PAIRS[key]
		var button := Button.new()
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s · %s" % [key.capitalize(), family.capitalize()]
		button.accessibility_name = "Inspect " + button.text
		button.icon = Icons.texture(family)
		button.add_theme_constant_override("icon_max_width", 22)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		Holo.action(button, Holo.family(family))
		button.pressed.connect(inspect.bind(key))
		reserve_table.add_child(button)
		producers[key] = button
		var reserve := label(reserve_table, "", 26, Holo.family(family))
		var income := label(reserve_table, "", 26, Holo.family(family))
		for item in [reserve, income]:
			item.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			item.add_theme_font_override("font", Style.DISPLAY_FONT)
		values[key] = [reserve, income]
	column.add_child(selector)
	for key in GROUPS: selector.add_item(GROUPS[key])
	selector.item_selected.connect(func(index): inspect(GROUPS.keys()[index]))
	column.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", Density.ROW)
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(details)
	source_table.columns = 2
	source_table.add_theme_constant_override("h_separation", Density.SECTION)
	source_table.add_theme_constant_override("v_separation", Density.ROW)
	details.add_child(source_table)
	readout = label(details, "", 18, Color("c2d7df"))
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.add_theme_constant_override("line_spacing", 3)
	column.add_child(link)
	link.text = "Open Engineering"
	Holo.action(link)
	link.pressed.connect(engineering_requested.emit)
	resized.connect(_fit)


func _fit() -> void:
	if not is_inside_tree() or size.x < 10: return
	var metrics = Metrics.measure(get_viewport_rect().size, Vector2(get_window().size))
	ship_name.add_theme_font_size_override("font_size", Density.font(metrics, "value"))
	readout.add_theme_font_size_override("font_size", Density.font(metrics, "body"))
	for item in [classification, at_a_glance] + reserve_table.get_children().slice(0, 3) + source_table.get_children():
		item.add_theme_font_size_override("font_size", Density.font(metrics, "label"))
	for item in [selector, link] + producers.values():
		item.add_theme_font_size_override("font_size", Density.font(metrics, "navigation"))
		item.custom_minimum_size.y = Density.action(metrics)
	for pair in values.values():
		for item in pair: item.add_theme_font_size_override("font_size", Density.font(metrics, "value"))
	bay.caption_font = Density.font(metrics, "value")
	bay.queue_redraw()


func present(state: Resource) -> void:
	data.refresh(state)
	ship_name.text = state.ship().ship_name
	classification.text = state.ship().subtitle
	bay.hull_caption = "Hull  %d / %d" % [state.hull, state.hull_capacity()]
	bay.shield_caption = "Shields  %d" % data.setup.player_state.shields
	bay.inspect(state.ship())
	bay.model.set_hull_strength(state.hull)
	var highlights := PackedStringArray(["EMP  %dt" % data.emp_turns()])
	if not state.pending_bonuses.is_empty() or not state.pending_penalties.is_empty() or state.arsenal.shields 		or (state.is_warzone() and not state.warzone.player_preparation.is_empty()):
		highlights.append("Preparation pending")
	for id in state.boons.owned:
		highlights.append(state.MajorBoons.DEFINITIONS[id].name)
	at_a_glance.text = "  ·  ".join(highlights)
	for key in values:
		values[key][0].text = str(data.setup.player_state.get(Model.PAIRS[key]))
		values[key][1].text = "%+d" % data.setup.player_state.get(key)
	inspect(selected, false)


func inspect(key: String, animate := true) -> void:
	selected = key
	selector.select(maxi(0, GROUPS.keys().find(key)))
	for id in producers: producers[id].set_pressed_no_signal(id == key)
	for child in source_table.get_children():
		source_table.remove_child(child)
		child.queue_free()
	source_table.hide()
	readout.text = ""
	link.visible = key == "development"
	if Model.PAIRS.has(key):
		# Totals are already in the overview. Source rows appear only when changed.
		var income := data.stat(key)
		var reserve := data.stat(Model.PAIRS[key])
		if income.adjustments.is_empty() and reserve.adjustments.is_empty():
			readout.text = "Unmodified"
		else:
			_breakdown("Income / turn", income)
			_breakdown("Entry reserve", reserve)
	elif key == "hull":
		_breakdown("Hull capacity", data.stat("hull_capacity"))
		_breakdown("Starting Shields", data.stat("shields"))
		var passives := PackedStringArray()
		for id in data.state.skills.purchased:
			var node: Dictionary = Model.Graph.nodes()[id]
			if node.effect == "passive" and node.icon in ["hull", "hull_capacity", "shields", "repair"]:
				passives.append(node.name + " · " + node.description)
		readout.text = "Unmodified" if not source_table.visible and passives.is_empty() else "\n".join(passives)
	elif key == "overview":
		readout.text = "Reserves reset at battle entry. Select a resource system for its sources."
	else:
		readout.text = data.detail(key)
	readout.visible = not readout.text.is_empty()
	_fit()
	if animate:
		scroll.scroll_vertical = 0
		Motion.reveal(scroll, 0.13)


func _breakdown(title: String, stat: Dictionary) -> void:
	if stat.adjustments.is_empty(): return
	source_table.show()
	_source_row(title, "", Holo.DEFAULT.edge)
	_source_row("Base ship", str(stat.base), INK)
	for source in stat.adjustments:
		_source_row(source.label + " · " + source.scope,
			"%+d" % source.amount, Holo.DEFAULT.reward if source.temporary else Holo.DEFAULT.edge)


func _source_row(title: String, value: String, tint: Color) -> void:
	var source := label(source_table, title, 16, INK)
	source.size_flags_horizontal = SIZE_EXPAND_FILL
	source.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var amount := label(source_table, value, 16, tint)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
