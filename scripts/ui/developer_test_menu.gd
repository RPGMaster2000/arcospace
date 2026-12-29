extends CanvasLayer

signal launch_requested(configuration: Dictionary)
signal presentation_lab_requested
signal planetary_assault_requested(profile: Resource, pool: Array[Resource], map_index: int)
var ship_index := 0

const Variation = preload("res://scripts/expedition/system_variation.gd")
const Warfare = preload("res://scripts/expedition/defense_warfare.gd")
const Factions = preload("res://scripts/expedition/faction_catalog.gd")
const Launch = preload("res://scripts/expedition/developer_launch.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Motion = preload("res://scripts/ui/holographic/motion.gd")

static var last_configuration := {"mode": "warzone", "stage": 1, "rank": -1}
var shade: ColorRect
var ship_name: String
var mode: OptionButton
var stage: OptionButton
var difficulty: OptionButton
var formation: OptionButton
var faction: OptionButton
var environment: OptionButton
var system_size: OptionButton
var home_region: OptionButton
var binary: OptionButton
var evacuation: OptionButton
var expedition_seed: LineEdit
var replay_opening: CheckButton
var setup_rows: VBoxContainer
var geography_rows: VBoxContainer
var geography_button: Button
var progression_rows: VBoxContainer
var progression_button: Button
var progression_preset: OptionButton
var progression_discipline: OptionButton
var progression_grants: Dictionary = {}
var doctrine: OptionButton
var overdrive_link: OptionButton
var overdrive_state: OptionButton
var battle_modifier: OptionButton
var launch_button: Button
var back_button: Button
var _previous_focus: Control
var _was_paused := false
var _was_back_quit := true
var _open := false


func _ready() -> void:
	layer = 221
	process_mode = Node.PROCESS_MODE_ALWAYS
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.8)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 430
	panel.add_theme_stylebox_override("panel", Presentation.style(Presentation.COLORS.special))
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "Developer Testing"
	heading.add_theme_font_size_override("font_size", 26)
	column.add_child(heading)
	var summary := Label.new()
	summary.text = "Unsaved session · Selected ship: %s" % ship_name
	if ship_index == 2:
		summary.text += " · Original Hull Doctrine (40 Hull)" if preload("res://scripts/build_profile.gd").titania_hull_enabled() else " · Revised Hull Doctrine (34 Hull)"
	column.add_child(summary)
	setup_rows = VBoxContainer.new()
	column.add_child(setup_rows)
	geography_rows = VBoxContainer.new()
	column.add_child(geography_rows)
	geography_rows.hide()
	mode = _selector(setup_rows, "Game Mode", Launch.MODE_LABELS, Launch.MODES.find(last_configuration.mode))
	var stages: Array = []
	for number in range(1, Launch.MAX_STAGE + 1):
		stages.append("System %d" % number)
	stage = _selector(setup_rows, "Expedition Stage", stages, int(last_configuration.stage) - 1)
	difficulty = _selector(setup_rows, "Enemy Difficulty", ["Automatic", "Tier 1", "Tier 2", "Tier 3"],
		int(last_configuration.rank) + 1)
	var formation_ids: Array = [""] + Warfare.FORMATIONS
	formation = _selector(setup_rows, "Formation", ["Automatic"] + Warfare.NAMES,
		formation_ids.find(last_configuration.get("formation", "")))
	var faction_ids: Array = Factions.DEFAULTS.map(func(profile): return profile.id)
	faction = _selector(setup_rows, "Enemy Faction", ["Automatic"] + Factions.DEFAULTS.map(func(profile): return profile.display_name),
		faction_ids.find(last_configuration.get("faction", "")) + 1)
	mode.item_selected.connect(func(_index): _update_scenario_selectors())
	stage.item_selected.connect(func(_index): _update_scenario_selectors())
	var environment_labels := Variation.ARCHETYPES.map(func(key): return key.replace("_", " ").capitalize())
	environment = _selector(geography_rows, "Environment", ["Automatic"] + environment_labels,
		Variation.ARCHETYPES.find(last_configuration.get("environment", "")) + 1)
	system_size = _selector(geography_rows, "System Size", ["Automatic"] + Variation.SIZE_CLASSES,
		Variation.SIZE_CLASSES.find(last_configuration.get("size_class", "")) + 1)
	home_region = _selector(geography_rows, "Homeworld Region", ["Automatic"] + Variation.HOME_REGIONS,
		Variation.HOME_REGIONS.find(last_configuration.get("home_region", "")) + 1)
	binary = _selector(geography_rows, "Stellar Configuration", ["Automatic", "Single", "Binary"],
		int(last_configuration.get("binary", -1)) + 1)
	var convoy_choice := int(last_configuration.get("convoy_integrity", 0) == 20)
	if last_configuration.get("convoy_force_pursuit", false): convoy_choice += 2
	evacuation = _selector(geography_rows, "Evacuation Convoy",
		["Default", "Damaged (20 integrity)", "Force pursuer", "Damaged + force pursuer"], convoy_choice)

	var seed_row := HBoxContainer.new()
	var seed_label := Label.new()
	seed_label.text = "Expedition Seed"
	seed_label.custom_minimum_size.x = 150
	seed_row.add_child(seed_label)
	expedition_seed = LineEdit.new()
	expedition_seed.accessibility_name = seed_label.text
	expedition_seed.placeholder_text = "Random"
	expedition_seed.text = last_configuration.get("seed", "")
	expedition_seed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expedition_seed.custom_minimum_size.y = 36
	expedition_seed.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	seed_row.add_child(expedition_seed)
	geography_rows.add_child(seed_row)
	replay_opening = CheckButton.new()
	replay_opening.text = "Replay hangar departure"
	replay_opening.button_pressed = last_configuration.get("replay_opening", false)
	geography_rows.add_child(replay_opening)
	for selector in [environment, system_size, home_region, binary, evacuation]:
		selector.custom_minimum_size.y = 36
	progression_rows = VBoxContainer.new()
	column.add_child(progression_rows)
	progression_rows.hide()
	var progression: Dictionary = last_configuration.get("progression", {})
	progression_preset = _selector(progression_rows, "Skill Build", Launch.PROGRESSION_PRESETS, progression.get("preset", 0))
	progression_discipline = _selector(progression_rows, "Next Discipline", ["Automatic"] + Launch.DISCIPLINES.map(func(id): return id.capitalize()),
		Launch.DISCIPLINES.find(progression.get("discipline", "")) + 1)
	var doctrine_ids: Array = Launch.Doctrines.DEFINITIONS.keys()
	doctrine = _selector(geography_rows, "Enemy Doctrine", ["Seeded"] + doctrine_ids.map(func(id): return Launch.Doctrines.DEFINITIONS[id].name),
		doctrine_ids.find(last_configuration.get("doctrine", "")) + 1)
	battle_modifier = _selector(geography_rows, "Battle Environment", ["Authored", "Clear", "Solar Flare", "Temporal Rift"],
		[-1, 0, 3, 5].find(last_configuration.get("battle_modifier", -1)))
	var families: Array = Launch.Boons.PRODUCTION.keys()
	overdrive_link = _selector(progression_rows, "Resource Overdrive", ["Expedition rules"] + Launch.Boons.PRODUCTION.values(),
		families.find(last_configuration.get("overdrive_link", "")) + 1)
	overdrive_state = _selector(progression_rows, "Overdrive State", Launch.OVERDRIVE_STATES,
		last_configuration.get("overdrive_state", 0))
	for pair in [["skill_points", "Unspent SP"], ["upgrades", "Card Upgrades"], ["salvage", "Extra Salvage"]]:
		var row := HBoxContainer.new()
		progression_rows.add_child(row)
		var caption := Label.new()
		caption.text = pair[1]
		caption.custom_minimum_size.x = 150
		row.add_child(caption)
		var value := SpinBox.new()
		value.min_value = 0
		value.max_value = 999
		value.value = progression.get(pair[0], 0)
		value.custom_minimum_size.y = 34
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(value)
		progression_grants[pair[0]] = value
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	back_button = _action(actions, "Back", _request_close)
	geography_button = _action(actions, "Environment & Seed", _toggle_geography)
	progression_button = _action(actions, "Progression", _toggle_progression)
	_update_scenario_selectors()
	_action(actions, "Presentation Lab", func():
		close()
		presentation_lab_requested.emit())
	launch_button = _action(actions, "Launch Test", _launch_selected, true)
	_action(setup_rows, "Planetary assault prototype", _configure_planetary_assault)
	# Keep keyboard focus inside the modal, including when wrapping past the buttons.
	mode.focus_previous = mode.get_path_to(launch_button)
	launch_button.focus_next = launch_button.get_path_to(mode)

	_previous_focus = get_viewport().gui_get_focus_owner()
	_was_paused = get_tree().paused
	_was_back_quit = get_tree().quit_on_go_back
	get_tree().paused = true
	get_tree().quit_on_go_back = false
	_open = true
	Motion.open_window(shade, true)
	mode.grab_focus()


func _configure_planetary_assault() -> void:
	var editor := preload("res://scripts/prototypes/planetary_pool_editor.gd").new()
	editor.initial_ship = ship_index
	add_child(editor)
	editor.launch_requested.connect(func(profile: Resource, pool: Array[Resource], map_index: int):
		close()
		planetary_assault_requested.emit(profile, pool, map_index))
	editor.popup_centered(Vector2i(600, 440))


func _selector(column: VBoxContainer, caption: String, choices: Array, selected: int) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size.x = 150
	row.add_child(label)
	var selector := OptionButton.new()
	selector.accessibility_name = caption
	selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selector.custom_minimum_size.y = 48
	for choice in choices:
		selector.add_item(choice)
	selector.get_popup().add_theme_constant_override("v_separation", 12)
	selector.select(selected)
	Presentation.action(selector)
	row.add_child(selector)
	return selector


func _action(row: Container, caption: String, action: Callable, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Presentation.action(button, primary)
	row.add_child(button)
	button.pressed.connect(action)
	return button


func _update_scenario_selectors() -> void:
	var defense: bool = Launch.MODES[mode.selected] == "defense"
	for selector in [environment, system_size, home_region, binary, evacuation]:
		selector.get_parent().visible = defense and stage.selected >= 2
	geography_button.text = "Environment & Seed" if defense and stage.selected >= 2 else "Seed"
	faction.get_parent().visible = defense
	formation.get_parent().visible = defense and stage.selected >= 2
	for index in Warfare.FORMATIONS.size():
		formation.set_item_disabled(index + 1, not Warfare.available_formation(Warfare.FORMATIONS[index], stage.selected + 1))
	if formation.is_item_disabled(formation.selected): formation.select(0)
	if formation.get_parent().visible:
		for selector in [mode, stage, difficulty, formation, faction]:
			selector.custom_minimum_size.y = 40
	else:
		for selector in [mode, stage, difficulty, formation, faction]:
			selector.custom_minimum_size.y = 48


func _toggle_geography() -> void:
	geography_rows.visible = not geography_rows.visible
	progression_rows.hide()
	progression_button.text = "Progression"
	setup_rows.visible = not geography_rows.visible
	if geography_rows.visible:
		geography_button.text = "Scenario Options"
	else:
		_update_scenario_selectors()
		mode.grab_focus()


func _toggle_progression() -> void:
	progression_rows.visible = not progression_rows.visible
	geography_rows.hide()
	setup_rows.visible = not progression_rows.visible
	progression_button.text = "Scenario Options" if progression_rows.visible else "Progression"
	_update_scenario_selectors()


func _launch_selected() -> void:
	if not _open or Motion.window_closing(shade):
		return
	var seed_text := expedition_seed.text.strip_edges()
	if not seed_text.is_empty() and (not seed_text.is_valid_int() or int(seed_text) == 0):
		if not geography_rows.visible: _toggle_geography()
		expedition_seed.placeholder_text = "Enter a nonzero integer"
		expedition_seed.clear()
		expedition_seed.grab_focus()
		return
	var overrides := {"seed":seed_text, "binary":binary.selected - 1, "replay_opening":replay_opening.button_pressed}
	if doctrine.selected > 0: overrides.doctrine = Launch.Doctrines.DEFINITIONS.keys()[doctrine.selected - 1]
	if overdrive_link.selected > 0:
		overrides.overdrive_link = Launch.Boons.PRODUCTION.keys()[overdrive_link.selected - 1]
		overrides.overdrive_state = overdrive_state.selected
	overrides.battle_modifier = [-1, 0, 3, 5][battle_modifier.selected]
	overrides.progression = {"preset": progression_preset.selected}
	if progression_discipline.selected > 0:
		overrides.progression.discipline = Launch.DISCIPLINES[progression_discipline.selected - 1]
	for key in progression_grants:
		overrides.progression[key] = int(progression_grants[key].value)
	if evacuation.selected % 2 == 1: overrides.convoy_integrity = 20
	if evacuation.selected >= 2: overrides.convoy_force_pursuit = true
	if environment.selected > 0: overrides.environment = Variation.ARCHETYPES[environment.selected - 1]
	if system_size.selected > 0: overrides.size_class = Variation.SIZE_CLASSES[system_size.selected - 1]
	if home_region.selected > 0: overrides.home_region = Variation.HOME_REGIONS[home_region.selected - 1]
	last_configuration = Launch.configuration(Launch.MODES[mode.selected], stage.selected + 1, difficulty.selected - 1,
		Warfare.FORMATIONS[formation.selected - 1] if formation.selected > 0 else "",
		Factions.DEFAULTS[faction.selected - 1].id if faction.selected > 0 else "", overrides)
	close()
	launch_requested.emit(last_configuration.duplicate())


func _request_close() -> void:
	if _open:
		Motion.close_window(shade, close, true)


func close() -> void:
	if not _open:
		return
	Motion.reset_window(shade)
	_restore_input()
	hide()
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()
	queue_free()


func _restore_input() -> void:
	if _open:
		_open = false
		get_tree().paused = _was_paused
		get_tree().quit_on_go_back = _was_back_quit


func _input(_event: InputEvent) -> void:
	if _open and Motion.window_closing(shade):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_request_close()


func _exit_tree() -> void:
	_restore_input()
