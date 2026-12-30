extends "res://scripts/ui/approach_confirmation.gd"

# Modal presentation only. The expedition validates and executes every action.
var grid: GridContainer
var slots: Dictionary = {}
var selected: Button

func _ready() -> void:
	super._ready()
	var title := Label.new()
	title.text = "STRATEGIC INVENTORY"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Presentation.Holo.DEFAULT.friendly)
	column.add_child(title)
	column.move_child(title, 0)
	grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	column.move_child(grid, 1)
	heading.add_theme_font_size_override("font_size", 18)
	heading.custom_minimum_size.y = 56
	cancel_button.text = "Close"
	initiate.text = "Select an item"
	initiate.disabled = true

func add_item(node_name: String, caption: String, tint: Color) -> Button:
	var button := Button.new()
	button.name = node_name
	button.custom_minimum_size = Vector2(0, 60)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	Presentation.Holo.tactical_action(button, false, tint, false)
	grid.add_child(button)
	slots[button] = {"caption": caption, "available": false, "count": 0}
	return button

func set_item(button: Button, count: int, available: bool) -> void:
	slots[button].count = count
	slots[button].available = available
	button.text = "%s  ·  %d" % [slots[button].caption, count]

func reset_selection() -> void:
	selected = null
	for button: Button in slots:
		button.set_pressed_no_signal(false)
	initiate.text = "Select an item"
	initiate.disabled = true

func select_item(button: Button, description: String, action: String) -> void:
	selected = button
	for item: Button in slots:
		item.set_pressed_no_signal(item == selected)
	var entry: Dictionary = slots[button]
	heading.text = description if entry.available else description + ("\nOut of stock." if entry.count == 0 else "\nCurrently unavailable.")
	initiate.text = action
	initiate.disabled = not entry.available
	_fit()

func _fit() -> void:
	if not is_instance_valid(panel): return
	panel.size = Vector2(minf(660, shade.size.x - 32), 0)
	panel.position = (shade.size - panel.size) * 0.5
