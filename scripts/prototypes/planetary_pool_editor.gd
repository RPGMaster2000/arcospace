extends ConfirmationDialog
## Temporary launch configuration. No expedition ownership or saves.
signal launch_requested(profile: Resource, pool: Array[Resource])

const Ships = preload("res://scripts/ships/ship_library.gd")
const Library = preload("res://scripts/cards/card_library.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Composition = preload("res://scripts/ui/deck_composition.gd")
var initial_ship := 0
var ship: OptionButton
var available: OptionButton
var upgrade: OptionButton
var equipped: ItemList
var composition: Control
var pool: Array[Resource] = []
var catalogue: Array = []


func _ready() -> void:
	title = "Planetary Assault starting pool"
	ok_button_text = "Launch assault"
	process_mode = Node.PROCESS_MODE_ALWAYS
	max_size = Vector2i(700, 500)
	var column := VBoxContainer.new()
	add_child(column)
	column.custom_minimum_size = Vector2(560, 350)
	ship = OptionButton.new()
	column.add_child(ship)
	for profile in Ships.PLAYERS: ship.add_item(profile.ship_name)
	ship.select(initial_ship)
	ship.item_selected.connect(func(_index): _stock())
	var row := HBoxContainer.new()
	column.add_child(row)
	available = OptionButton.new()
	available.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(available)
	catalogue.assign(Library.CARDS)
	catalogue.sort_custom(func(a, b): return a.card_name < b.card_name)
	for card in catalogue: available.add_item(card.card_name)
	upgrade = OptionButton.new()
	row.add_child(upgrade)
	for level in ["Base", "+1", "+2"]: upgrade.add_item(level)
	_action(row, "Add / upgrade", _add)
	equipped = ItemList.new()
	equipped.size_flags_vertical = Control.SIZE_EXPAND_FILL
	equipped.custom_minimum_size.y = 175
	column.add_child(equipped)
	var controls := HBoxContainer.new()
	column.add_child(controls)
	_action(controls, "Remove selected", _remove)
	_action(controls, "Use stock deck", _stock)
	composition = Composition.new()
	column.add_child(composition)
	confirmed.connect(func(): launch_requested.emit(Ships.PLAYERS[ship.selected], pool.duplicate()))
	canceled.connect(queue_free)
	_stock()
	size = Vector2i(600, 440)


func _action(parent: Control, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	Presentation.action(button)
	parent.add_child(button)
	button.pressed.connect(action)


func _stock() -> void:
	pool.assign(Ships.PLAYERS[ship.selected].starting_cards)
	_refresh()


func _add() -> void:
	if available.selected < 0: return
	var original: Resource = catalogue[available.selected]
	var card: Resource = original.with_upgrade(mini(upgrade.selected, original.max_upgrades))
	for i in pool.size():
		if pool[i].identity_key() == card.identity_key():
			pool[i] = card
			_refresh()
			return
	pool.append(card)
	_refresh()


func _remove() -> void:
	var indexes := equipped.get_selected_items()
	if indexes.is_empty(): return
	pool.remove_at(indexes[0])
	_refresh()


func _refresh() -> void:
	equipped.clear()
	for card in pool:
		equipped.add_item(card.card_name + "+".repeat(card.upgrade_level))
	composition.display(pool, pool.size())
	get_ok_button().disabled = pool.is_empty()
