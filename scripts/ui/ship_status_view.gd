extends HBoxContainer
const Bay = preload("res://scripts/ui/diagnostic_bay.gd")
const Model = preload("res://scripts/ui/ship_status_model.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Icons = preload("res://scripts/ui/skill_icons.gd")
const GROUPS := {"hull":"Hull & defense", "emp":"EMP system", "development":"Development", "boons":"Major Boons",
	"preparations":"Next battle", "expedition":"Expedition"}
const INK := Color("9ab5c2")
var data := Model.new()
var bay := Bay.new()
var ship_name: Label
var classification: Label
var heading: Label
var readout: Label
var selector := OptionButton.new()
var producers := {}
var selected := "hull"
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
	add_theme_constant_override("separation", 24)
	var stage := VBoxContainer.new()
	stage.size_flags_horizontal = SIZE_EXPAND_FILL
	stage.size_flags_stretch_ratio = 1.9
	add_child(stage)
	classification = label(stage, "", 18, Holo.DEFAULT.edge)
	ship_name = label(stage, "", 48)
	bay.size_flags_vertical = SIZE_EXPAND_FILL
	stage.add_child(bay)
	var rail := HBoxContainer.new()
	stage.add_child(rail)
	for key in Model.PAIRS:
		var button := Button.new()
		button.toggle_mode = true
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		Holo.action(button, Holo.family(key))
		button.icon = Icons.texture(Model.PAIRS[key])
		button.add_theme_constant_override("icon_max_width", 26)
		button.pressed.connect(inspect.bind(key))
		rail.add_child(button)
		producers[key] = button
	var line := ColorRect.new()
	line.custom_minimum_size.x = 2
	line.color = Color("294750")
	add_child(line)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	label(column, "SYSTEM DIAGNOSTICS", 18, Holo.DEFAULT.edge)
	column.add_child(selector)
	for key in GROUPS: selector.add_item(GROUPS[key])
	for key in Model.PAIRS: selector.add_item(key.capitalize())
	selector.item_selected.connect(func(index): inspect((GROUPS.keys() + Model.PAIRS.keys())[index]))
	column.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	var details := VBoxContainer.new()
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(details)
	heading = label(details, "", 32)
	readout = label(details, "", 20, Color("c2d7df"))
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.add_theme_constant_override("line_spacing", 6)
	column.add_child(link)
	link.text = "Open Engineering"
	Holo.action(link)
	link.pressed.connect(engineering_requested.emit)
	resized.connect(_fit)


func _fit() -> void:
	if not is_inside_tree() or size.x < 10: return
	var metrics = Metrics.measure(get_viewport_rect().size, Vector2(get_window().size))
	for item in [selector, readout, classification] + producers.values():
		item.add_theme_font_size_override("font_size", metrics.font_pixels(19))
	for item in [selector, link] + producers.values(): item.custom_minimum_size.y = metrics.action_height(42)


func present(state: Resource) -> void:
	data.refresh(state)
	ship_name.text = state.ship().ship_name
	classification.text = state.ship().subtitle.to_upper()
	bay.hull_caption = "HULL    %d / %d" % [state.hull, state.hull_capacity()]
	bay.shield_caption = "SHIELDS    %d" % data.setup.player_state.shields
	bay.inspect(state.ship())
	bay.model.set_hull_strength(state.hull)
	bay.queue_redraw()
	for key in producers:
		producers[key].text = "%s  %d" % [key.capitalize(), data.setup.player_state.get(key)]
	inspect(selected, false)


func inspect(key: String, animate := true) -> void:
	selected = key
	selector.select((GROUPS.keys() + Model.PAIRS.keys()).find(key))
	heading.text = "Battle entry" if Model.PAIRS.has(key) else {"hull":"Integrity", "emp":"Pulse drive", "development":"Ship progression", "boons":"Acquired abilities", "preparations":"Pending effects", "expedition":"Mission record"}.get(key, key.capitalize())
	readout.text = data.detail(key)
	for id in producers: producers[id].set_pressed_no_signal(id == key)
	link.visible = key == "development"
	if animate:
		scroll.scroll_vertical = 0
		Motion.reveal(readout, 0.13)
