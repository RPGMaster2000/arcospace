extends ConfirmationDialog
## Temporary launch configuration. No expedition ownership or saves.
signal launch_requested(profile: Resource, pool: Array[Resource], map_index: int)

const Environments = preload("res://scripts/prototypes/planetary_environments.gd")
const ValleyLaunch = preload("res://scripts/prototypes/planetary_valley_launch_options.gd")

const Ships = preload("res://scripts/ships/ship_library.gd")
const BuildProfile = preload("res://scripts/build_profile.gd")
const Library = preload("res://scripts/cards/card_library.gd")
const GroundCards = preload("res://scripts/prototypes/planetary_cards.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Composition = preload("res://scripts/ui/deck_composition.gd")
var initial_ship := 0
var ship: OptionButton
var battlefield: OptionButton
var valley_options: HBoxContainer
var valley_seed: SpinBox
var valley_light: OptionButton
var valley_shadows: OptionButton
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
	for index in Ships.PLAYERS.size():
		var profile := Ships.test_player(index, BuildProfile.titania_siege_enabled())
		ship.add_item(profile.ship_name + (" · Siege Doctrine" if profile == Ships.TITANIA_SIEGE else ""))
	ship.select(initial_ship)
	ship.item_selected.connect(func(_index): _stock())
	var battlefield_row := HBoxContainer.new()
	column.add_child(battlefield_row)
	var battlefield_label := Label.new()
	battlefield_label.text = "Battlefield"
	battlefield_row.add_child(battlefield_label)
	battlefield = OptionButton.new()
	battlefield.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battlefield.custom_minimum_size.y = 42
	battlefield.accessibility_name = "Battlefield"
	battlefield_row.add_child(battlefield)
	for map_name in Environments.MAP_NAMES: battlefield.add_item(map_name)
	battlefield.select(0)
	valley_options = HBoxContainer.new()
	column.add_child(valley_options)
	var choice := ValleyLaunch.selected()
	var seed_label := Label.new()
	seed_label.text = "Seed"
	valley_options.add_child(seed_label)
	valley_seed = SpinBox.new()
	valley_seed.min_value = 1
	valley_seed.max_value = 2147483647
	valley_seed.step = 1
	valley_seed.value = choice.seed
	valley_seed.custom_minimum_size.x = 100
	valley_seed.tooltip_text = "Reproduce a battlefield layout with its seed."
	valley_options.add_child(valley_seed)
	valley_light = OptionButton.new()
	valley_light.accessibility_name = "Lighting at launch"
	valley_light.tooltip_text = "Select the fixed daylight before generating shadows."
	for label in ValleyLaunch.LIGHT_LABELS: valley_light.add_item(label)
	valley_light.select(choice.phase + 1)
	valley_options.add_child(valley_light)
	valley_shadows = OptionButton.new()
	valley_shadows.accessibility_name = "Battlefield graphics shadows"
	valley_shadows.tooltip_text = "Baked replaces recurring shadow maps; changes apply on the next launch."
	for label in ValleyLaunch.SHADOW_LABELS: valley_shadows.add_item(label)
	valley_shadows.select(choice.shadows)
	valley_options.add_child(valley_shadows)
	valley_options.hide()
	var row := HBoxContainer.new()
	column.add_child(row)
	available = OptionButton.new()
	available.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(available)
	catalogue.assign(GroundCards.filtered(Library.CARDS))
	available.tooltip_text = "Shield Exchange is space-only; ground armor cannot be exchanged."
	catalogue.sort_custom(func(a, b): return a.card_name < b.card_name)
	for card in catalogue: available.add_item(GroundCards.title(card.card_name))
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
	battlefield.item_selected.connect(func(_index: int): _refresh_valley_options())
	confirmed.connect(_launch)
	_refresh_valley_options()
	canceled.connect(queue_free)
	_stock()
	size = Vector2i(600, 440)


func _refresh_valley_options() -> void:
	var procedural := battlefield.selected >= Environments.VALLEY_TRIAL
	valley_options.visible = procedural
	equipped.custom_minimum_size.y = 132 if procedural else 175


func _launch() -> void:
	if battlefield.selected >= Environments.VALLEY_TRIAL:
		ValleyLaunch.set_selection(int(valley_seed.value), valley_light.selected - 1, valley_shadows.selected)
	launch_requested.emit(Ships.test_player(ship.selected, BuildProfile.titania_siege_enabled()), pool.duplicate(), battlefield.selected)


func _action(parent: Control, caption: String, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	Presentation.action(button)
	parent.add_child(button)
	button.pressed.connect(action)


func _stock() -> void:
	pool.assign(GroundCards.battle_pool([], Ships.test_player(ship.selected, BuildProfile.titania_siege_enabled()).starting_cards))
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
		equipped.add_item(GroundCards.title(card.card_name))
	composition.display(pool, pool.size())
	get_ok_button().disabled = pool.is_empty()
