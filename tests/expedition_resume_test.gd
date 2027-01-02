extends SceneTree
const Save = preload("res://scripts/persistence/expedition_save.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Cards = preload("res://scripts/cards/card_library.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
var failures: int = 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func _initialize() -> void:
	# This regression exercises the retained exploration mode.
	var regression_rules: Resource = preload("res://encounters/expedition_rules.tres")
	regression_rules.game_mode = "exploration"
	call_deferred("run")
func new_host(store: RefCounted, data: Dictionary = {}) -> Node:
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.save_store = store
	host.resume_data = data
	root.add_child(host)
	current_scene = host
	return host
func opening(board: Node) -> Dictionary:
	var hand: Array = []
	for card in board.hand.cards: hand.append(card.identity_key())
	var enemy: Array = []
	for card in board.enemy_hand.cards: enemy.append(card.identity_key())
	return {"player": board.ship_snapshot("player"), "enemy": board.ship_snapshot("enemy"),
		"hand": hand, "enemy_hand": enemy, "modifier": board.modifier.kind,
		"modifier_rng": str(board.modifier.rng.state), "next_round": board.modifier.next_round,
		"ai_rng": str(board.enemy_ai.rng.state), "emp_rng": str(board.ftl.rng.state),
		"hand_rng": str(board.hand.rng.state), "enemy_hand_rng": str(board.enemy_hand.rng.state)}
func settle_dialog() -> void:
	for frame in range(6): await process_frame

func click(control: Control) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center()
	root.push_input(motion, true)
	await process_frame
	check(root.gui_get_hovered_control() == control, "Checkpoint pointer reaches " + control.name)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await settle_dialog()

func key_input(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame

func check_save_quit_modal(settings: CanvasLayer, store: RefCounted) -> void:
	var checkpoint_before := FileAccess.get_file_as_string(store.path)
	var dimensions_before := root.size
	root.size = Vector2i(804,360)
	await settle_dialog()
	settings.present()
	await settle_dialog()
	await click(settings.main_menu_button)
	var modal = settings.save_quit_confirmation
	check(is_instance_valid(modal) and modal.visible and paused, "Battle Save and Quit presents the in-game checkpoint modal while paused")
	if not is_instance_valid(modal):
		quit(1)
		return
	check(modal.copy.text == "Your current battle will restart when you continue.", "Battle Save and Quit explains restart policy")
	check(modal.title_label.text == "SAVE & RETURN TO TITLE?", "Return-to-title intent is clear")
	check(root.gui_get_focus_owner() == modal.cancel_button, "Cancel is the safe initial keyboard focus")
	for dimensions in [Vector2i(804,360), Vector2i(1280,720), Vector2i(1680,720), Vector2i(686,384)]:
		root.size = dimensions
		await settle_dialog()
		var rect: Rect2 = modal.panel.get_global_rect()
		check(root.get_visible_rect().grow(0.5).encloses(rect), "Save confirmation centered and fully visible at %s" % dimensions)
		check(rect.get_center().distance_to(root.get_visible_rect().get_center()) < 2.0, "Save confirmation centered after wrapped layout at %s" % dimensions)
		var metrics = Metrics.from_control(modal)
		for control in [modal.title_label, modal.copy, modal.cancel_button, modal.confirm_button]:
			check(rect.grow(0.5).encloses(control.get_global_rect()), "Readable checkpoint controls stay inside panel at %s" % dimensions)
		for button in [modal.cancel_button, modal.confirm_button]:
			check(button.size.y * metrics.scale >= 39.5, "Checkpoint action meets physical touch target at %s" % dimensions)
		check(not modal.cancel_button.get_global_rect().intersects(modal.confirm_button.get_global_rect()), "Checkpoint actions do not overlap at %s" % dimensions)
		if DisplayServer.get_name() != "headless":
			await create_timer(0.16).timeout
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/save-quit-%s.png" % dimensions.x)
	await key_input(KEY_TAB)
	check(root.gui_get_focus_owner() == modal.confirm_button, "Tab reaches confirmation without entering settings")
	await key_input(KEY_TAB)
	check(root.gui_get_focus_owner() == modal.cancel_button, "Tab wraps within checkpoint modal")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle_dialog()
	check(not modal.visible and settings.shade.visible and paused, "Android Back cancels the top modal without closing Settings")
	check(FileAccess.get_file_as_string(store.path) == checkpoint_before, "Cancel does not write or replace the checkpoint")
	root.size = Vector2i(804,360)
	await settle_dialog()
	settings._request_quit()
	await settle_dialog()
	check(modal.visible and modal.title_label.text == "SAVE & QUIT GAME?", "Native Quit Game explains the distinct exit intent")
	await click(modal.cancel_button)
	check(not modal.visible and not settings._quit_after_save and paused, "Cancel clears native quit intent and retains pause")
	check(FileAccess.get_file_as_string(store.path) == checkpoint_before, "Canceling native exit leaves save untouched")
	settings.dismiss()
	root.size = dimensions_before

func run() -> void:
	var store = Save.new()
	store.path = "user://test_resume.json"
	store.clear_run()
	var host = new_host(store)
	check(not store.load_run().is_empty(), "Fresh expedition autosaves")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	check(not quit_on_go_back and host.settings_button.menu.shade.visible, "Android Back opens Resume/Save and Quit rather than exiting")
	host.settings_button.menu.dismiss()
	host.state.salvage = 99
	host.state.hull = 23
	host.state.add_modifiers({"energy": 5, "shields": -3})
	var battle_index: int = -1
	for index in host.state.encounters.size():
		if host.state.encounters[index].kind == "battle": battle_index = index; break
	check(battle_index >= 0, "Generated battle is available")
	host.state.encounters[battle_index].enemy_data = preload("res://scripts/ships/ship_library.gd").ENEMIES[0]
	host.state.encounters[battle_index].modifier = 4
	host._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(store.load_run().state.hull == 23, "Android-style suspension saves a complete checkpoint")
	host.start_battle(battle_index, 778899)
	check(host.battle != null, "Durable entry starts battle")
	host.battle.enemy_timer.stop()
	var settings = host.battle.settings_button.menu
	await check_save_quit_modal(settings, store)
	# The modal pauses opening VFX. Mutating Hull before the first player
	# turn settles would put the simulated interruption into the checkpoint.
	while not host.battle._ui_turn_ready: await process_frame
	check(host.battle.settled_combat.get("ships", {}).get("player", {}).get("hull") == 23,
		"The settled opening turn captures the original Hull before interruption")
	var expected: Dictionary = opening(host.battle)
	var checkpoint: Dictionary = store.load_run()
	check(checkpoint.battle.index == battle_index and checkpoint.state.pending_bonuses.energy == 5, "Entry checkpoint retains exact unconsumed bonuses")
	host.battle.player_hull = 1
	host.battle.salvage = 0
	root.size = Vector2i(1280,720)
	await settle_dialog()
	settings.present()
	await settle_dialog()
	await click(settings.main_menu_button)
	check(settings.save_quit_confirmation.visible, "Save confirmation reopens after Cancel")
	await click(settings.save_quit_confirmation.confirm_button)
	check(current_scene != host or host.phase == host.Phase.EXITED, "Explicit Save and Quit succeeds")
	while current_scene == host: await process_frame
	while current_scene.has_node("SceneLoadingCover"): await process_frame
	var menu = current_scene
	menu.showcase.skip_cinematics = true
	menu.continue_fade_duration = 0.001
	menu.white_fade_duration = 0.001
	menu.map_reveal_duration = 0.001
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu._reveal_title_menu()
	await process_frame
	check(menu.scene_file_path.ends_with("battle_setup.tscn") and menu.continue_button.text == "CONTINUE" and not menu.continue_button.disabled, "Main menu promotes Continue directly")
	for dimensions in [Vector2i(1280, 720), Vector2i(686, 384)]:
		root.size = dimensions
		menu._layout()
		await process_frame
		await process_frame
		check(not menu.new_game_button.get_global_rect().intersects(menu.continue_button.get_global_rect()), "Continue and New Expedition fit both landscape sizes")
	root.size = Vector2i(1280, 720)
	menu._layout()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://continue-expedition.png")
	var before: String = FileAccess.get_file_as_string(store.path)
	menu.new_game_button.pressed.emit()
	await menu.showcase.selection_ready
	check(FileAccess.get_file_as_string(store.path) == before, "Entering drydock does not overwrite the save")
	menu._request_new()
	check(menu.overwrite_confirmation.visible and FileAccess.get_file_as_string(store.path) == before, "New run asks before overwriting")
	DirAccess.make_dir_absolute(store.path + ".tmp")
	menu.overwrite_confirmation.confirm_button.pressed.emit()
	check(current_scene == menu and FileAccess.get_file_as_string(store.path) == before, "Failed new-run replacement retains the original expedition")
	DirAccess.remove_absolute(store.path + ".tmp")
	check(menu.save_notice.visible and menu.save_notice.dialog_text.contains("previous") and menu.save_notice.get_ok_button().custom_minimum_size.y >= 48,
		"Dry dock explains the protected checkpoint and offers a touch-sized dismissal")
	menu.save_notice.hide()
	menu.back_button.pressed.emit()
	while menu.showcase.phase != menu.showcase.Phase.PRESS_TO_PLAY: await process_frame
	check(FileAccess.get_file_as_string(store.path) == before, "Returning to title preserves prior checkpoint")
	menu.continue_button.pressed.emit()
	while current_scene == menu: await process_frame
	while current_scene.has_node("SceneLoadingCover"): await process_frame
	host = current_scene
	host.battle.enemy_timer.stop()
	# The title handoff owns the initial pause until its independent reveal
	# completes. Exercise settings after that actual input barrier clears.
	var reveal_deadline := Time.get_ticks_msec() + 2000
	while paused and Time.get_ticks_msec() < reveal_deadline: await process_frame
	check(not paused, "Resumed battle releases its initial reveal pause")
	check(opening(host.battle) == expected, "Same enemy modifier stats opening decks and RNG after interruption")
	check(host.state.salvage == 99 and host.state.battles_won == 0, "No interrupted-battle gains or losses persist")
	# Failure keeps the existing scene and live battle intact.
	DirAccess.make_dir_absolute(store.path + ".tmp")
	var live: Node = host.battle
	check(not host._save_and_quit() and current_scene == host and host.battle == live, "Write failure preserves the active session")
	host.save_error.hide()
	settings = host.battle.settings_button.menu
	settings.present()
	await settle_dialog()
	settings.main_menu_button.pressed.emit()
	await settle_dialog()
	settings.save_quit_confirmation.confirm_button.pressed.emit()
	await settle_dialog()
	check(current_scene == host and host.battle == live and host.save_error.visible and settings.shade.visible and paused,
		"Failed confirmation keeps the live battle paused and reports the save failure")
	check(host.save_error.dialog_text == store.error and host.save_error.get_ok_button().custom_minimum_size.y >= 48,
		"Battle save error retains the storage message on a touch-sized modal")
	check(not settings.save_quit_confirmation.visible and not settings._quit_after_save, "Failed save closes only the confirmation and clears exit intent")
	DirAccess.remove_absolute(store.path + ".tmp")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await settle_dialog()
	check(not host.save_error.visible and settings.shade.visible and paused,
		"Back dismisses only the save error (error %s, settings %s, paused %s)" % [host.save_error.visible, settings.shade.visible, paused])
	settings.dismiss()
	# Quitting with already-determined lethal damage still restarts the encounter.
	host.battle.modifier.configure(0)
	host.battle.enemy_shields = 3
	host.battle.player_materials = 100
	host.battle.damage_timeline.set_process(false)
	var lethal = preload("res://scripts/cards/card_data.gd").new()
	lethal.family = "materials"
	lethal.cost = 0
	lethal.effects = {"damage": 1000}
	host.battle._resolve_card("player", 0, false, lethal)
	check(not host.battle.damage_timeline.pending.is_empty(), "Lethal Hull is waiting for its impact cue")
	check(host._save_and_quit(), "Pending impact can safely quit")
	while current_scene == host: await process_frame
	check(not store.load_run().battle.is_empty() and store.load_run().state.battles_won == 0, "Scene cleanup cannot commit phantom rewards")
	current_scene.queue_free()
	await process_frame
	host = new_host(store, store.load_run())
	host.battle.get_node("BattleEffects").enabled = false
	host.battle.enemy_timer.stop()
	host.battle.player_reactor = 0
	host.battle.player_quarters = 0
	host.battle.systems_failure.remaining.player = 0
	host.battle._check_winner()
	check(host.state.run_ended and host.state.hull > 0 and store.load_run().is_empty(), "Systems Failure is permanent defeat despite positive Hull")
	host.queue_free()
	await process_frame
	# Failed chase rolls and pending travel are not rerolled on load.
	var state = State.new()
	state.start(0, Rules, 8811)
	var destinations: Array[int] = []
	for index in state.encounters.size():
		if state.encounters[index].kind == "poi" and not state.objective_locked(index): destinations.append(index)
	var origin: int = destinations[0]
	var destination: int = destinations[1]
	state.arrive_destination(origin)
	state.begin_travel(destination, 1.0)
	check(store.save_run(state), "Navigation decision saves")
	var resumed = store.load_run().state
	var rng: int = resumed.chasedown_rng.state
	check(resumed.travel_destination == destination and not resumed.begin_travel(destination, 0.0) and resumed.chasedown_rng.state == rng, "Committed failed chase cannot be rerolled")
	resumed.arrive_destination(destination)
	check(resumed.travel_destination == -1, "Arrival clears committed travel")
	store.clear_run()
	print("Expedition resume: %d failures" % failures)
	quit(1 if failures else 0)
