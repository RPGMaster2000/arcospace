extends CanvasLayer
## Owns a real, unsaved Board in a private viewport. No expedition or save store.
const Build = preload("res://scripts/build_profile.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const CardCatalogue = preload("res://scripts/expedition/faction_doctrines.gd")
const TrapAudition = preload("res://scripts/ui/trap_audition.gd")
const SemanticAudition = preload("res://scripts/ui/semantic_audition.gd")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const BoardScene = preload("res://scenes/board_3d.tscn")
const ClearField = preload("res://scenes/battlefield_3d.tscn")
const Layout = preload("res://scripts/ui/battle_layout.gd")
const Style = preload("res://scripts/ui/encounter_presentation.gd")
const Design = preload("res://scripts/ui/battle_interface_profile.gd")
const Shots = preload("res://resources/presentation/cameras/spacecraft_shots.tres")
const BENCHMARK_SEED := 4702
const BENCHMARK_ENEMY = preload("res://ships/enemy/rustjack.tres")
const STATS := ["hull", "shields", "materials", "energy", "crew", "reactor", "synthesizer", "quarters"]

var board: Control
var viewport: SubViewport
var chrome: Control
var inspector: PanelContainer
var configuration: Dictionary = {}
var checkpoint: Dictionary = {}
var status: Label
var player_picker: OptionButton
var enemy_picker: OptionButton
var arena_picker: OptionButton
var seed_field: LineEdit
var side: OptionButton
var slot: SpinBox
var target: SpinBox
var manual: CheckButton
var stats: Dictionary = {}
var card_picker: OptionButton
var upgrade_picker: OptionButton
var card_details: Label
var _focus: WeakRef
var _prior_back := true
var _owns_back := false
var _aspect_frame: AspectRatioContainer
var _aspect := 0.0
var _interface_preview: Dictionary = {}
var _command_options := Vector2i(1, 0)
var _command_pilots := true
var _weapon_choreography := true
var _camera_choreography := true
var _premium_camera := true
var _scripted_heavy := true
var _command_log: RichTextLabel
var _turn_log: RichTextLabel
var _last_command: Dictionary = {}
var _normal_arena: PackedScene = ClearField
var _host_track := ""
var _returning_to_host := false


func _ready() -> void:
	if not Build.developer_tools():
		queue_free()
		return
	layer = 226
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null: _focus = weakref(focus)
	_prior_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	_owns_back = true
	_host_track = get_node("/root/Music").current_track
	var view := SubViewportContainer.new()
	view.stretch = true
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_aspect_frame = AspectRatioContainer.new()
	_aspect_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_aspect_frame)
	_aspect_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_aspect_frame.resized.connect(_fit_aspect)
	_aspect_frame.add_child(view)
	_fit_aspect()
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	view.add_child(viewport)
	_build_controls()
	view.resized.connect(_fit_chrome.bind(view))
	_fit_chrome(view)
	benchmark()


func _fit_chrome(view: Control) -> void:
	var insets := Layout.safe_insets(view)
	chrome.offset_left = 12.0 + insets.x
	chrome.offset_top = 80.0 + insets.y
	chrome.offset_right = -12.0 - insets.z
	chrome.offset_bottom = -12.0 - insets.w


func benchmark() -> void:
	var enemy := Ships.ENEMIES.find(BENCHMARK_ENEMY)
	start_scenario({"player": 0, "enemy": enemy, "modifier": 0, "seed": BENCHMARK_SEED})
	player_picker.select(0)
	enemy_picker.select(enemy)
	arena_picker.select(0)
	seed_field.text = str(BENCHMARK_SEED)


func start_scenario(spec: Dictionary, turn: Dictionary = {}, normal_scene: PackedScene = ClearField) -> bool:
	if not Build.developer_tools() or not is_instance_valid(viewport): return false
	var seed := int(spec.get("seed", BENCHMARK_SEED))
	if seed < 0: return false
	configuration = {
		"player": clampi(int(spec.get("player", 0)), 0, Ships.PLAYERS.size() - 1),
		"enemy": clampi(int(spec.get("enemy", 1)), 0, Ships.ENEMIES.size() - 1),
		"modifier": clampi(int(spec.get("modifier", 0)), 0, 7),
		"seed": seed,
	}
	_normal_arena = normal_scene
	if is_instance_valid(board):
		board.checkpoint_exit = true
		# A replay can start from a frame callback. Retire the scene immediately
		# and let Godot release its nested renderer resources at frame cleanup.
		board.hide()
		board.process_mode = Node.PROCESS_MODE_DISABLED
		var old_viewport: SubViewport = board.get_node("BattleView/Viewport")
		old_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		board.queue_free()
	board = BoardScene.instantiate()
	board.setup_settings = {"player_ship": configuration.player, "enemy_ship": configuration.enemy,
		"modifier": configuration.modifier}
	board.normal_battlefield = normal_scene # Fix the base arena's cosmetic choice too.
	board.next_modifier = configuration.modifier
	board.battle_setup = Setup.new()
	board.battle_setup.battle_seed = seed
	board.progression_actions.rng.seed = seed ^ 0x42524159
	board.resume_combat = turn.get("snapshot", {}).duplicate(true)
	viewport.add_child(board)
	board.command_director.settings_override = _command_options
	board.command_director.pilots_enabled = _command_pilots
	board.command_director.weapon_choreography_enabled = _weapon_choreography
	board.command_director.camera_choreography_enabled = _camera_choreography
	board.command_director.premium_camera_enabled = _premium_camera
	configure_heavy_camera(_scripted_heavy)
	_command_log.clear()
	board.command_resolved.connect(_show_command)
	_turn_log.clear()
	board.turn_effects_resolved.connect(_show_turn_effects)
	if not turn.is_empty():
		board.hand.cards.assign(turn.player_cards)
		board.enemy_hand.cards.assign(turn.enemy_cards)
		board.refresh_display()
	var menu = board.settings_button
	menu.main_menu_requested.disconnect(board._return_to_setup)
	menu.main_menu_requested.connect(func(): _close.call_deferred())
	var result := board.get_node("MatchResult/Panel")
	result.get_node("Configure").pressed.disconnect(board._return_to_setup)
	result.get_node("Configure").pressed.connect(func(): _close.call_deferred())
	result.get_node("Continue").pressed.disconnect(board._continue_encounter)
	result.get_node("Continue").pressed.connect(func(): _restart.call_deferred())
	board.enemy_timer.paused = manual.button_pressed
	if not _interface_preview.is_empty(): _apply_interface_preview()
	status.text = "Seed %d · %s vs %s" % [seed, board.player_ship_data.ship_name, board.enemy_ship_data.ship_name]
	read_stats()
	return true


func _start_selected() -> void:
	var seed_text := seed_field.text.strip_edges()
	if not seed_text.is_valid_int() or int(seed_text) < 0:
		status.text = "Enter a nonnegative integer seed"
		return
	start_scenario({"player": player_picker.selected, "enemy": enemy_picker.selected,
		"modifier": arena_picker.selected, "seed": int(seed_text)})


func _restart() -> void:
	start_scenario(configuration)


func store_checkpoint() -> bool:
	if not _settled() or not board.card_input_ready():
		status.text = "Checkpoint requires a settled player turn"
		return false
	checkpoint = _capture_checkpoint()
	status.text = "Round %d checkpoint stored in memory" % board.turn_number
	return true


func restore_checkpoint() -> bool:
	if checkpoint.is_empty():
		status.text = "Store a checkpoint first"
		return false
	var spec: Dictionary = checkpoint.configuration
	player_picker.select(spec.player)
	enemy_picker.select(spec.enemy)
	arena_picker.select(spec.modifier)
	seed_field.text = str(spec.seed)
	return start_scenario(spec, checkpoint, checkpoint.arena)


func _capture_checkpoint() -> Dictionary:
	return {"configuration": configuration.duplicate(), "arena": _normal_arena,
		"snapshot": Checkpoint.capture(board), "player_cards": board.hand.cards.duplicate(),
		"enemy_cards": board.enemy_hand.cards.duplicate()}


func capture_battle() -> void:
	if DisplayServer.get_name() == "headless": return
	var path := "user://developer-bench-%d-%d.webp" % [configuration.seed, Time.get_ticks_msec()]
	await RenderingServer.frame_post_draw
	if is_queued_for_deletion(): return
	var image := viewport.get_texture().get_image()
	if image != null and image.save_webp(path, true, 0.9) == OK:
		status.text = "Saved " + path
	else:
		status.text = "Capture failed"


func _settled() -> bool:
	return Build.developer_tools() and is_instance_valid(board) and board.winner.is_empty() 		and board.current_actor in ["player", "enemy"] and not board.resolving_card 		and not board.battle_effects.busy and not board._presentation_locked()


func selected_side() -> String:
	return "enemy" if side.selected == 1 else "player"


func read_stats() -> void:
	if not is_instance_valid(board): return
	var snapshot: Dictionary = board.ship_snapshot(selected_side())
	for key in stats:
		stats[key].set_value_no_signal(snapshot[key])


func apply_stats() -> bool:
	if not _settled():
		status.text = "Wait for the current presentation to settle"
		return false
	var target_side := selected_side()
	var snapshot: Dictionary = board.ship_snapshot(target_side)
	for key in stats:
		snapshot[key] = int(stats[key].value)
	board.apply_ship_snapshot(target_side, snapshot)
	board._check_winner()
	board.refresh_display()
	return true


func force_result(winner: String) -> bool:
	if winner not in ["player", "enemy"] or not _settled(): return false
	var loser := "enemy" if winner == "player" else "player"
	var snapshot: Dictionary = board.ship_snapshot(loser)
	snapshot.hull = 0
	board.apply_ship_snapshot(loser, snapshot)
	board._check_winner()
	board.refresh_display()
	return board.winner == winner


func trigger_systems_failure() -> void:
	if not _settled(): return
	var target_side := selected_side()
	var snapshot: Dictionary = board.ship_snapshot(target_side)
	snapshot.reactor = 0
	snapshot.quarters = 0
	board.apply_ship_snapshot(target_side, snapshot)
	board._sync_systems_failure()
	board.refresh_display()


func preview_emp() -> void:
	if _settled() and board.card_input_ready():
		board.ftl.charge = board.ftl.charge_target
		board.ftl.disabled_turns = 0
		board._warp_out()


func inject(card: Resource, target_side: String, index: int) -> bool:
	if not _settled() or card == null or target_side not in ["player", "enemy"]: return false
	var hand: Node = board.hand if target_side == "player" else board.enemy_hand
	if index < 0 or index >= hand.cards.size() or hand.occupied_trap_slot.call() == index: return false
	hand.forget_slot(index)
	if target_side == "player": board.interface_motion.complete_slot(index)
	hand.cards[index] = card
	board.refresh_display()
	return true


func _play(discard: bool) -> void:
	if not _settled():
		if is_instance_valid(status): status.text = "Action unavailable · check turn, cost and target"
		return
	var before := _capture_checkpoint()
	before.merge({"side": selected_side(), "slot": int(slot.value) - 1, "discard": discard,
		"target": int(target.value) - 1, "camera": board.camera_preview_index})
	var owner := board
	if await owner._act(before.side, before.slot, discard, before.target):
		if board == owner: _last_command = before
	elif is_instance_valid(status):
		status.text = "Action unavailable · check turn, cost and target"


func _repeat_command() -> void:
	if _last_command.is_empty() or not is_instance_valid(board) or board.resolving_card or board.battle_effects.busy: return
	if board.winner.is_empty() and not _settled(): return
	var replay := _last_command
	if not start_scenario(replay.configuration, replay, replay.arena): return
	var owner := board
	# The developer checkpoint is in memory. Its acting side does not become an
	# expedition save field and the manual command owns the restored enemy clock.
	owner.enemy_timer.paused = true
	owner.current_actor = replay.side
	var deadline := Time.get_ticks_msec() + 10000
	while is_instance_valid(owner) and board == owner and not _settled() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not is_instance_valid(owner) or board != owner or not _settled(): return
	owner.set_preview_camera(replay.camera)
	if not await owner._act(replay.side, replay.slot, replay.discard, replay.target) and board == owner:
		status.text = "The stored command could not be replayed"


func _pick_card(query: String) -> void:
	card_picker.clear()
	var term := query.strip_edges().to_lower()
	for card: Resource in CardCatalogue.card_catalog().values():
		if term in card.card_name.to_lower() or term in card.resource_path.to_lower():
			card_picker.add_item(card.card_name)
			card_picker.set_item_metadata(card_picker.item_count - 1, card)
	if card_picker.item_count > 0: card_picker.select(0)
	_select_card()


func _select_card() -> void:
	upgrade_picker.clear()
	var card = card_picker.get_selected_metadata() if card_picker.selected >= 0 else null
	var maximum := mini(card.max_upgrades, card.upgrade_effects.size()) if card != null else 0
	for level in maximum + 1:
		upgrade_picker.add_item("Base card" if level == 0 else "Upgrade %d" % level)
	upgrade_picker.select(0)
	_show_card_details()


func _selected_card() -> Resource:
	if card_picker.selected < 0: return null
	var card: Resource = card_picker.get_selected_metadata()
	return card.with_upgrade(upgrade_picker.selected) if upgrade_picker.selected > 0 else card


func _show_card_details() -> void:
	var card := _selected_card()
	card_details.text = "%d %s · %s" % [card.cost, card.family.capitalize(), card.description] if card != null else "No matching card"


func _insert() -> void:
	var card := _selected_card()
	status.text = "Card installed for this battle" if inject(card,
		selected_side(), int(slot.value) - 1) else "Slot unavailable"


func _container(title: String, tabs: TabContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list


func _build_controls() -> void:
	chrome = MarginContainer.new()
	chrome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chrome)
	chrome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	chrome.offset_top = 80.0
	var dock := VBoxContainer.new()
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chrome.add_child(dock)
	var row := HFlowContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	dock.add_child(row)
	_button(row, "Console", func(): inspector.visible = not inspector.visible)
	_button(row, "Restart / replay entry", _restart)
	_button(row, "Skip", func():
		if board.cinematic_director.active: board.cinematic_director.skip()
		elif board.command_director.active: board.command_director.skip()
		elif board.interface_motion.booting: board.interface_motion.finish_boot()
		elif board.get_node("MatchResult").running: board.get_node("MatchResult").skip())
	_button(row, "Close bench", _close)
	inspector = PanelContainer.new()
	inspector.add_theme_stylebox_override("panel", Style.style(Style.COLORS.special))
	inspector.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inspector.custom_minimum_size = Vector2(510, 270)
	dock.add_child(inspector)
	var panel := VBoxContainer.new()
	inspector.add_child(panel)
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(status)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(tabs)
	var scenario := _container("Scenario", tabs)
	var ships := HBoxContainer.new()
	scenario.add_child(ships)
	player_picker = _picker(ships, "Player vessel", Ships.PLAYERS.map(func(ship): return ship.ship_name))
	enemy_picker = _picker(ships, "Enemy vessel", Ships.ENEMIES.map(func(ship): return ship.ship_name))
	arena_picker = _picker(scenario, "Battlefield", ["Deep space", "Asteroid belt", "Ion storm",
		"Solar flare", "Nebula", "Temporal rift", "Metal storm", "Psionic storm"])
	seed_field = LineEdit.new()
	seed_field.placeholder_text = "Scenario seed"
	seed_field.accessibility_name = "Scenario seed"
	scenario.add_child(seed_field)
	var presets := HFlowContainer.new()
	scenario.add_child(presets)
	_button(presets, "Launch", _start_selected)
	_button(presets, "Endeavour benchmark", benchmark)
	_button(presets, "Store checkpoint", store_checkpoint)
	_button(presets, "Restore checkpoint", restore_checkpoint)
	_button(presets, "Capture battle", capture_battle)

	var edit := _container("Stats & outcomes", tabs)
	side = _picker(edit, "Test side", ["Player", "Enemy"])
	side.item_selected.connect(func(_index): read_stats())
	var fields := HFlowContainer.new()
	edit.add_child(fields)
	for key in STATS:
		stats[key] = _spin(fields, key.capitalize(), 999, 0)
	var actions := HFlowContainer.new()
	edit.add_child(actions)
	_button(actions, "Read", read_stats)
	_button(actions, "Apply", apply_stats)
	_button(actions, "Victory", func(): force_result("player"))
	_button(actions, "Defeat", func(): force_result("enemy"))
	_button(actions, "EMP", preview_emp)
	_button(actions, "Systems Failure", trigger_systems_failure)

	var cards := _container("Cards", tabs)
	var query := LineEdit.new()
	query.placeholder_text = "Search card name or ID"
	query.text_changed.connect(_pick_card)
	cards.add_child(query)
	card_picker = _picker(cards, "Card result", [])
	card_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card_picker.item_selected.connect(func(_index): _select_card())
	upgrade_picker = _picker(cards, "Card upgrade", [])
	upgrade_picker.item_selected.connect(func(_index): _show_card_details())
	card_details = Label.new()
	card_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cards.add_child(card_details)
	_pick_card("")
	var hand := HFlowContainer.new()
	cards.add_child(hand)
	slot = _spin(hand, "Slot", 6, 1, 1)
	target = _spin(hand, "Target", 6, 0)
	_button(hand, "Install", _insert)
	_button(hand, "Play", _play.bind(false))
	_button(hand, "Discard", _play.bind(true))
	manual = CheckButton.new()
	manual.text = "Manual enemy turns"
	manual.toggled.connect(func(paused): board.enemy_timer.paused = paused)
	cards.add_child(manual)
	var side_here := _picker(cards, "Action side", ["Player", "Enemy"])
	side_here.item_selected.connect(func(index): side.select(index); read_stats())
	side.item_selected.connect(func(index): side_here.select(index))
	_build_interface_tab(tabs)
	_build_command_tab(tabs)
	_build_trap_audition(tabs)


func _build_trap_audition(tabs: TabContainer) -> void:
	var panel := _container("Traps", tabs)
	var traps := _picker(panel, "Prepared card", TrapAudition.TRAPS.map(func(card): return card.card_name))
	var level := _picker(panel, "Prepared upgrade", ["Base", "+1", "+2"])
	var holder := _picker(panel, "Trap holder", ["Enemy", "Player"])
	var trigger := _picker(panel, "Trigger", ["Matched live card", "Selected card from Cards tab",
		"Discard matched card", "Discard selected card"])
	var condition := _picker(panel, "Starting conditions", ["Family fixture", "Suppress restoration",
		"Guard retaliation target's production", "Attacker critically damaged", "Both ships critically damaged",
		"Keep current reserves and Hull"])
	var legacy := CheckButton.new()
	legacy.text = "Legacy saved trap"
	panel.add_child(legacy)
	var use_discard := func() -> bool:
		return trigger.selected >= 2 or (trigger.selected == 0 and legacy.button_pressed \
			and TrapAudition.TRAPS[traps.selected].effects.trap.kind in ["reserve", "salvage"])
	_button(panel, "Prepare exchange", func():
		if not _settled(): return
		var prepared: Resource = TrapAudition.TRAPS[traps.selected].with_upgrade(level.selected)
		var attacker := "player" if holder.selected == 0 else "enemy"
		var attacking: Resource = _selected_card() if trigger.selected in [1, 3] else TrapAudition.fixture(prepared)
		if attacking == null or (attacking.effects.has("trap") and trigger.selected < 2):
			status.text = "Select a non-trap card to trigger this exchange"
			return
		var prior: Dictionary = board.ship_snapshot(attacker)
		if board.Execution.Traps.occupied(prior) == TrapAudition.TRIGGER_SLOT:
			status.text = "The triggering slot is already occupied by an armed trap"
			return
		TrapAudition.install(board, prepared, "enemy" if holder.selected == 0 else "player", attacking,
			legacy.button_pressed, condition.selected, condition.selected != 5)
		manual.set_pressed_no_signal(true)
		side.select(holder.selected)
		slot.value = TrapAudition.TRIGGER_SLOT + 1
		status.text = "%s prepared · %s %s" % [prepared.card_name,
			"discard" if use_discard.call() else "play", attacking.card_name])
	_button(panel, "Play prepared trigger", func(): _play(use_discard.call()))
	_button(panel, "Replay last exchange", _repeat_command)


func configure_heavy_camera(enabled: bool) -> void:
	# Replays can isolate delivery without the authored cut.
	_scripted_heavy = enabled
	board.scripted_heavy_camera = enabled


func _build_command_tab(tabs: TabContainer) -> void:
	var panel := _container("Choreography", tabs)
	var director = preload("res://scripts/presentation/command_presentation_director.gd")
	var pacing := _picker(panel, "Battle choreography", director.PROFILES)
	pacing.select(_command_options.x)
	var speed := _picker(panel, "Playback speed", director.SPEED_LABELS)
	speed.select(_command_options.y)
	var select := func(_index: int):
		_command_options = Vector2i(pacing.selected, speed.selected)
		board.command_director.settings_override = _command_options
	pacing.item_selected.connect(select)
	speed.item_selected.connect(select)
	var pilots := CheckButton.new()
	pilots.text = "Stage 12 choreography"
	pilots.button_pressed = _command_pilots
	pilots.toggled.connect(func(value: bool):
		_command_pilots = value
		board.command_director.pilots_enabled = value)
	panel.add_child(pilots)
	var weapons := CheckButton.new()
	weapons.text = "Weapon delivery and ship reactions"
	weapons.button_pressed = _weapon_choreography
	weapons.toggled.connect(func(value: bool):
		_weapon_choreography = value
		board.command_director.weapon_choreography_enabled = value)
	panel.add_child(weapons)
	var camera := CheckButton.new()
	camera.text = "Command camera choreography"
	camera.button_pressed = _camera_choreography
	camera.toggled.connect(func(value: bool):
		_camera_choreography = value
		board.command_director.camera_choreography_enabled = value)
	panel.add_child(camera)
	var premium := CheckButton.new()
	premium.text = "Premium camera cuts"
	premium.button_pressed = _premium_camera
	premium.toggled.connect(func(value: bool):
		_premium_camera = value
		board.command_director.premium_camera_enabled = value)
	panel.add_child(premium)
	var heavy := CheckButton.new()
	heavy.text = "Use scripted heavy camera"
	heavy.button_pressed = _scripted_heavy
	heavy.toggled.connect(configure_heavy_camera)
	panel.add_child(heavy)
	var shot := Label.new()
	panel.add_child(shot)
	var monitor := Timer.new()
	monitor.wait_time = 0.12
	monitor.timeout.connect(func():
		if not shot.is_visible_in_tree() or not is_instance_valid(board): return
		var owner = board.cinematic_director
		var rig = owner.command_camera
		shot.text = "Scripted · " + owner.kind if owner.active else (
			"Command · %s · %s · %s" % [rig.recipe, rig.phase, rig.subject] if rig.active else "Gameplay · establishing")
		if rig.active and not rig.shot.is_empty(): shot.text += " · " + rig.shot)
	monitor.autostart = true
	shot.add_child(monitor)
	_button(panel, "Pause / resume beat", func(): board.command_director.toggle_pause())
	_button(panel, "Finish choreography", func(): board.command_director.skip())
	_button(panel, "Repeat last Bench command", _repeat_command)
	_button(panel, "Store exchange start", store_checkpoint)
	_button(panel, "Restore exchange start", restore_checkpoint)
	var fixtures := SemanticAudition.WEAPON_CASES + SemanticAudition.CASES
	var sample := _picker(panel, "Combat fixture", fixtures.map(func(entry): return entry.label))
	_button(panel, "Prepare selected fixture", func():
		if not _settled(): return
		var definition: Dictionary = fixtures[sample.selected]
		SemanticAudition.prepare(board, definition, selected_side(), int(slot.value) - 1)
		manual.set_pressed_no_signal(true)
		status.text = str(definition.label))
	_button(panel, "Play prepared command", func(): _play(false))
	_command_log = RichTextLabel.new()
	_command_log.custom_minimum_size = Vector2(460, 110)
	_command_log.fit_content = true
	panel.add_child(_command_log)
	_turn_log = RichTextLabel.new()
	_turn_log.fit_content = true
	panel.add_child(_turn_log)


func _show_turn_effects(events: Array[Dictionary]) -> void:
	if events.is_empty(): return
	var rows := PackedStringArray(["Turn boundary"])
	for event in events:
		var label: String = event.get("effect_id", event.stat)
		rows.append("%s  %s  %s  %+d" % [event.side, event.kind, label, event.amount])
	_turn_log.text = "\n".join(rows)


func _show_command(events: Array[Dictionary]) -> void:
	var recipe: String = board.command_director.recipe if board.command_director.active else "Established playback"
	var rows := PackedStringArray([recipe])
	for event in events:
		var value := "  %s  %d → %d" % [event.stat, event.before, event.after] if not event.stat.is_empty() else ""
		var provenance: String = event.get("effect_id", event.get("source", event.get("cause", "")))
		if event.has("branch"): provenance = str(event.branch)
		var detail := "  ·  " + provenance if not provenance.is_empty() else ""
		if event.stat != "" and event.requested != 0 and event.requested != event.amount:
			detail += "  (%+d requested)" % event.requested
		rows.append("%02d  %s  %s%s%s" % [event.index + 1, event.side.capitalize(), event.kind.capitalize(), value, detail])
	_command_log.text = "\n".join(rows)


func _fit_aspect() -> void:
	_aspect_frame.ratio = _aspect if _aspect > 0.0 else maxf(1.0, _aspect_frame.size.x) / maxf(1.0, _aspect_frame.size.y)


func _build_interface_tab(tabs: TabContainer) -> void:
	var panel := _container("Interface", tabs)
	var grid := GridContainer.new()
	grid.columns = 2
	panel.add_child(grid)
	var treatment := _picker(grid, "Visual treatment", ["Command console", "Stage 09C", "Stage 09B", "Stage 09"])
	var composition := _picker(grid, "Battlefield composition", ["Full battlefield", "Original split"])
	var identity := _picker(grid, "Ship identity typography", ["Aerospace identity", "Stage 09 identity"])
	var telemetry := _picker(grid, "Resource telemetry", ["Icon resource strip", "Stage 09 resources"])
	var defense := _picker(grid, "Ship indicators", ["Integrated callout", "Compact strip", "Conventional defense"])
	var gauge := _picker(grid, "EMP meter", ["Segmented EMP ring", "Vertical EMP strip"])
	var hand_style := _picker(grid, "Hand presentation", ["Compact combat hand", "Original hand"])
	var quality := _picker(grid, "Geometry quality", ["Full quality", "Compact quality"])
	var glow := _picker(grid, "Highlight glow", ["Glow follows settings", "Glow off", "Glow on"])
	var titles := Shots.gameplay.map(func(shot): return shot.title)
	titles.append(Shots.confrontation.title)
	titles.append(Shots.close_pursuit.title)
	var cameras := _picker(grid, "Battle camera", titles)
	var size_picker := _picker(grid, "Viewport aspect", ["Window aspect", "16:9", "1536:688", "1560:720", "21:9", "18:9 mobile"])
	var opacity := _spin(grid, "Backing % ", 100, 84)
	var accent := _spin(grid, "Accent % ", 100, 76)
	var leaders := _spin(grid, "Leader ink % ", 100, 84)
	var dead_zone := _spin(grid, "Callout dead zone ", 100, 46)
	var hand_height := _spin(grid, "Hand height % ", 39, 28, 25)
	hand_height.step = 0.5
	hand_height.value = 27.5
	var card_depth := _spin(grid, "Card gradient % ", 100, 78)
	var card_edge := _spin(grid, "Card edge % ", 100, 88)
	var focal_scale := _spin(grid, "Hull width % ", 130, 100, 85)
	var contrast := _spin(grid, "Header ink % ", 100, 86)
	var padding := _spin(grid, "Card pad ", 19, 15, 10)
	var typeface := _picker(grid, "Card typography", ["Barlow headings", "Exo headings"])
	var hand_lean := _picker(grid, "Perspective Hand", ["Flat", "6°", "8° authored", "10°", "15°"])
	hand_lean.select(2)
	var choices := HBoxContainer.new()
	panel.add_child(choices)
	var drift := CheckButton.new()
	drift.text = "Cinematic Drift"
	choices.add_child(drift)
	var reduced := CheckButton.new()
	reduced.text = "Reduced motion"
	choices.add_child(reduced)
	var motion := HBoxContainer.new()
	panel.add_child(motion)
	var amplitude := _spin(motion, "Orbit ° ", 15, 5)
	var seconds := _spin(motion, "Sec ", 120, 60, 20)
	var actions := HFlowContainer.new()
	panel.add_child(actions)
	_button(actions, "Apply audition", func():
		var design: Resource
		match treatment.selected:
			0: design = board.DEFAULT_INTERFACE.duplicate()
			1: design = Design.new()
			2: design = Design.stage09b()
			_: design = Design.stage09()
		design.full_battlefield = composition.selected == 0
		design.aircraft_identity = identity.selected == 0
		design.telemetry = telemetry.selected == 0
		design.spatial = defense.selected != 2
		design.compact_callouts = defense.selected == 1
		design.round_emp = gauge.selected == 0
		design.streamlined_hand = hand_style.selected == 0
		design.compact = quality.selected == 1
		design.backing_opacity = opacity.value * 0.01
		design.accent = accent.value * 0.01
		design.callout_ink = leaders.value * 0.01
		design.callout_dead_zone = dead_zone.value
		design.hand_height = hand_height.value * 0.01
		design.card_depth = card_depth.value * 0.01
		design.card_edge = card_edge.value * 0.01
		design.focal_scale = focal_scale.value * 0.01
		design.header_contrast = contrast.value * 0.01
		design.card_padding = padding.value
		design.exo_card_titles = typeface.selected == 1
		design.hand_lean = [0.0, 6.0, 8.0, 10.0, 15.0][hand_lean.selected]
		_aspect = [0.0, 16.0 / 9.0, 1536.0 / 688.0, 1560.0 / 720.0, 21.0 / 9.0, 2.0][size_picker.selected]
		_interface_preview = {"design": design, "camera": cameras.selected, "drift": drift.button_pressed,
			"motion": not reduced.button_pressed, "orbit": amplitude.value, "cycle": seconds.value,
			"glow": null if glow.selected == 0 else glow.selected == 2}
		_fit_aspect()
		_apply_interface_preview())
	_button(actions, "Restore authored", func():
		_interface_preview.clear()
		_aspect = 0.0
		_fit_aspect()
		for picker in [treatment, composition, identity, telemetry, defense, gauge, hand_style, quality, glow, cameras, size_picker]: picker.select(0)
		opacity.value = 84
		accent.value = 76
		amplitude.value = 5
		seconds.value = 60
		leaders.value = 84
		dead_zone.value = 46
		hand_height.value = board.DEFAULT_INTERFACE.hand_height * 100.0
		card_depth.value = 78
		card_edge.value = 88
		focal_scale.value = 100
		contrast.value = 86
		padding.value = 15
		typeface.select(0)
		hand_lean.select(2)
		drift.set_pressed_no_signal(false)
		reduced.set_pressed_no_signal(false)
		board.drift_profile = board.Drift.new()
		board.audition_highlight_glow()
		board.audition_interface(board.DEFAULT_INTERFACE, board.CardPreferences.cinematic_drift(), board.CardPreferences.ui_motion() > 0)
		board.set_preview_camera(0))


func _apply_interface_preview() -> void:
	if not is_instance_valid(board): return
	if not board.audition_interface(_interface_preview.design, _interface_preview.drift, _interface_preview.motion):
		return
	board.drift_profile.horizontal_degrees = _interface_preview.orbit
	board.drift_profile.cycle_seconds = _interface_preview.cycle
	board.audition_highlight_glow(_interface_preview.glow)
	board.set_preview_camera(mini(_interface_preview.camera, board.gameplay_shots().size() - 1))


func _button(parent: Control, title: String, action: Callable) -> void:
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 42
	Style.action(control)
	control.pressed.connect(action)
	parent.add_child(control)


func _picker(parent: Control, caption: String, values: Array) -> OptionButton:
	var control := OptionButton.new()
	control.accessibility_name = caption
	control.tooltip_text = caption
	control.fit_to_longest_item = false
	control.custom_minimum_size = Vector2(180, 34)
	for entry in values: control.add_item(entry)
	parent.add_child(control)
	return control


func _spin(parent: Control, caption: String, maximum: int, value: int, minimum := 0) -> SpinBox:
	var control := SpinBox.new()
	control.prefix = caption
	control.min_value = minimum
	control.max_value = maximum
	control.value = value
	control.custom_minimum_size.y = 34
	parent.add_child(control)
	return control


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if is_queued_for_deletion(): return
	chrome.hide()
	_returning_to_host = true
	queue_free()


func _exit_tree() -> void:
	if not _owns_back: return
	get_tree().quit_on_go_back = _prior_back
	if _focus != null:
		var control := _focus.get_ref() as Control
		if is_instance_valid(control) and control.is_visible_in_tree(): control.grab_focus()
	# A replaced scene can already have started the next screen's soundtrack.
	if _returning_to_host:
		var music := get_node_or_null("/root/Music")
		if music != null: music.play_track(_host_track)
