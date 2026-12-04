extends SceneTree

const Board = preload("res://scenes/board_3d.tscn")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Metrics = preload("res://scripts/ui/responsive_metrics.gd")
const Focus = preload("res://scripts/ui/focus_presentation.gd")
const Dev = preload("res://scripts/build_profile.gd")
const Attack = preload("res://cards/12_laser_burst.tres")
const Defense = preload("res://cards/01_shield_plating.tres")
const Production = preload("res://cards/04_synthesizer_upgrade.tres")
const Conditional = preload("res://cards/95_execution_beam.tres")
const Trap = preload("res://cards/147_threat_response.tres")
const Replace = preload("res://cards/159_adaptive_planning.tres")
const ExtraAction = preload("res://cards/14_energy_surge.tres")
const FIXTURES := [Vector2i(686, 384), Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Preferences.set_skip_cinematics(true)
	Preferences.set_ui_motion(0)
	Preferences.set_battle_vfx(false)
	Preferences.set_card_interaction(Preferences.CardInteraction.TACTICAL_SELECTION)
	var config := ConfigFile.new()
	config.load(Preferences.PATH)
	check(config.get_value("presentation", "card_interaction", -1) == 0, "Settings persist Tactical Selection")
	var safe = Metrics.measure(Vector2(1280, 720), Vector2(686, 384), Vector4(20, 10, 30, 12))
	check(safe.mode == Metrics.Mode.COMPACT and safe.bounds == Rect2(20, 10, 1230, 698), "Physical compact layout with safe insets")
	check(safe.font_pixels(20) * safe.scale >= 15, "Font floor is measured in output pixels")
	await generic_focus()
	var board = Board.instantiate()
	board.setup_settings = {"player_ship":0, "enemy_ship":0, "modifier":0}
	board.get_node("BattleEffects").enabled = false
	board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
	board.get_node("CardMotion").settings.enabled = false
	root.add_child(board)
	var wait_until := Time.get_ticks_msec() + 45000
	while not board.card_input_ready() and Time.get_ticks_msec() < wait_until: await process_frame
	check(board.card_input_ready(), "Authoritative opening turn becomes ready")
	if not board.card_input_ready():
		quit(1)
		return
	board.hand.cards.assign([Attack, Defense, Production, Trap, Conditional, Replace])
	board.player_materials = 20
	board.player_energy = 20
	board.player_crew = 20
	board.enemy_shields = 4
	board.refresh_display()
	var adapter = board.card_focus
	var focus = adapter.focus
	var safe_state: Dictionary = board._both_states()
	var rng := [board.hand.rng.state, board.modifier.rng.state, board.enemy_hand.rng.state]
	for dimensions in FIXTURES:
		root.size = dimensions
		await settle()
		if dimensions.x == 1280: await capture("normal-battle")
		var source := focus.bounds_for(adapter.hand_ids[0]) as Rect2
		await tap(source.get_center(), dimensions.x == 686)
		check(adapter.selected_card == Attack, "Card selection via viewport input at %s" % dimensions)
		if adapter.selected_card != Attack:
			adapter.choose(0)
		check(focus.active and not adapter.last_forecast.outcomes.is_empty(), "Authoritative offensive forecast")
		if not adapter.last_forecast.outcomes.is_empty():
			check(adapter.last_forecast.outcomes[0].target.hull == board.enemy_hull - 5, "Forecast carries damage past Shields and applies the post-hit condition")
		await settle()
		var metrics = Metrics.from_control(focus._root)
		check(metrics.mode == (Metrics.Mode.COMPACT if dimensions.x == 686 else (Metrics.Mode.WIDE if dimensions.x == 2560 else Metrics.Mode.STANDARD)), "Shipping stretch classification at %s" % dimensions)
		check(metrics.bounds.encloses(focus._panel.get_global_rect()), "Descriptor remains within safe bounds at %s" % dimensions)
		for control in focus._actions.get_children():
			check(metrics.bounds.encloses(control.get_global_rect()), "Action stays accessible at %s" % dimensions)
		var card_font: float = focus._foreground.get_node("DescriptionLabel").get_theme_font_size("font_size") * focus._foreground.scale.y * metrics.scale
		var label_font: float = focus._content.get_child(0).get_theme_font_size("font_size") * metrics.scale
		var button_height: float = focus._actions.get_child(0).size.y * metrics.scale
		check(card_font >= 14 and label_font >= 14 and button_height >= 39, "Essential type and actions remain legible on output")
		check(focus._panel.get_global_rect().end.y < source.position.y and focus._foreground.get_global_rect().end.y < source.position.y,
			"Foreground panel and floating card preserve the whole hand")
		print("Tactical output %s: description %.1f px, descriptor %.1f px, action %.1f px" % [dimensions, card_font, label_font, button_height])
		await capture("offense-%d" % dimensions.x)
		if dimensions.x == 686: await capture("reduced-motion-686")
		key("ui_cancel")
		await settle()
		check(not focus.active, "Back dismisses without playing")
	await tap(focus.bounds_for(adapter.hand_ids[1]).get_center())
	check(adapter.selected_card == Defense and adapter.last_forecast.outcomes[0].actor.shields > board.player_shields, "Defense forecast reflects the resolver")
	await capture("defense")
	await tap(focus.bounds_for(adapter.hand_ids[2]).get_center())
	check(adapter.selected_card == Production and adapter.last_forecast.outcomes[0].actor.synthesizer > board.player_synthesizer, "Switching to production updates forecast")
	await capture("production")
	await tap(focus.bounds_for(adapter.hand_ids[4]).get_center())
	check(adapter.selected_card == Conditional, "Complex conditional card can be reviewed")
	await capture("conditional")
	await tap(focus.bounds_for(adapter.hand_ids[3]).get_center())
	check(focus._actions.get_child(0).text == "Arm Trap", "Trap has an explicit arm action")
	await capture("trap")
	await tap(board.settings_button.get_global_rect().get_center())
	check(not focus.active and not board.settings_button.popup.visible, "Dismissing over Battle Menu cannot click through")
	check(safe_state == board._both_states() and rng == [board.hand.rng.state, board.modifier.rng.state, board.enemy_hand.rng.state], "Selection, switching and dismissal consume neither state nor RNG")
	Preferences.set_ui_motion(1)
	var first_position: Vector2 = focus.bounds_for(adapter.hand_ids[0]).position
	adapter.choose(0)
	check(focus._foreground.position.is_equal_approx(first_position) and focus._foreground.has_meta(&"holo_position"),
		"Standard motion starts the elevated card at its hand position")
	adapter.choose(2)
	adapter.choose(4)
	await create_timer(0.35).timeout
	check(adapter.selected_card == Conditional and focus._foreground.card_data.identity_key() == Conditional.identity_key(),
		"Rapid animated switches leave exactly the current visual")
	focus.dismiss()
	await create_timer(0.35).timeout
	check(not focus.active and focus._foreground == null, "Standard dismissal tears down the floating visual")
	Preferences.set_ui_motion(0)
	board.player_energy = 0
	board.refresh_display()
	var unaffordable_state: Dictionary = board._both_states()
	await tap(focus.bounds_for(adapter.hand_ids[0]).get_center())
	check(focus._actions.get_child(0).disabled and not focus._actions.get_child(1).disabled, "Unaffordable card is inspectable and discardable")
	check(board._both_states() == unaffordable_state, "Unaffordable selection leaves the turn intact")
	await capture("unaffordable")
	key("ui_cancel")
	adapter.choose(1)
	paused = true
	await settle()
	check(not focus.active and focus._foreground == null, "Pause releases the active layer and its visual")
	paused = false
	board.player_energy = 20
	board.refresh_display()
	adapter.choose(5)
	await settle()
	await tap(focus._actions.get_child(0).get_global_rect().get_center())
	check(is_instance_valid(board.tactic_picker) and board.tactic_picker.shade.visible and not focus.active, "Target action uses existing picker")
	board.tactic_picker.dismiss()
	await settle()
	check(board.hand.cards[5] == Replace and adapter.selected_slot == 5, "Cancel leaves targeted card unplayed and restores selection")
	focus.dismiss(false)
	if Dev.developer_tools():
		adapter.demo()
		await capture("guided-energy")
		adapter.demo(3)
		await capture("guided-card")
		adapter.choose(1)
		check(adapter.selected_slot == -1, "Guided focus blocks the wrong card")
		await tap(focus.bounds_for(adapter.hand_ids[0]).get_center())
		check(adapter.selected_slot == 0 and focus.policy == Focus.Policy.TACTICAL, "Guided selection enters normal Tactical Selection")
		focus.dismiss(false)
	board.hand.cards[0] = ExtraAction
	board.refresh_display()
	adapter.choose(0)
	var old_energy: int = board.player_energy
	var old_round: int = board.turn_number
	await settle()
	await tap(focus._actions.get_child(0).get_global_rect().get_center())
	check(not focus.active and board.player_energy == old_energy + 3 and board.turn_number == old_round, "Play Again commits once and returns to the same turn")
	adapter.choose(3)
	await settle()
	await tap(focus._actions.get_child(0).get_global_rect().get_center())
	check(not focus.active and board._player_state.armed_trap.slot == 3, "Arm Trap uses the authoritative combat action")
	board.enemy_timer.stop()
	board.current_actor = "player"
	board._ui_turn_ready = true
	board.refresh_display()
	adapter.choose(3)
	var after_arming: int = board.player_materials
	await settle()
	check(focus._actions.get_child(0).text == "Disarm", "An occupied slot offers its actual Disarm action")
	await tap(focus._actions.get_child(0).get_global_rect().get_center())
	check(board._player_state.armed_trap.is_empty() and not focus.active and board.player_materials == after_arming,
		"Disarm closes focus, clears the trap and pays no refund")
	board.enemy_timer.stop()
	board.current_actor = "player"
	board._ui_turn_ready = true
	board.refresh_display()
	adapter.choose(2)
	var materials: int = board.player_materials
	await settle()
	await tap(focus._actions.get_child(1).get_global_rect().get_center())
	check(not focus.active and board.player_materials == materials + floori(Production.cost / 3.0), "Discard refunds the printed base cost")
	board.enemy_timer.stop()
	board.current_actor = "player"
	board._ui_turn_ready = true
	Preferences.set_card_interaction(Preferences.CardInteraction.DIRECT_PLAY)
	board.hand.cards[0] = ExtraAction
	board.refresh_display()
	old_energy = board.player_energy
	await tap(focus.bounds_for(adapter.hand_ids[0]).get_center())
	check(not focus.active and board.player_energy == old_energy + 3, "Direct Play retains its immediate action")
	board.queue_free()
	await process_frame
	print("Tactical card selection: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func generic_focus() -> void:
	var presenter := Focus.new()
	root.add_child(presenter)
	var anchor := Button.new()
	anchor.size = Vector2(120, 45)
	root.add_child(anchor)
	anchor.grab_focus()
	presenter.register_target(&"fixture.control", anchor)
	check(not presenter.present({"targets":[&"missing"]}), "Missing target declines without locking input")
	check(presenter.present({"targets":[&"fixture.control"], "policy":Focus.Policy.INFORMATIONAL, "opacity":0.0}), "Informational focus can have no dimming")
	anchor.position.x += 30.0
	await process_frame
	check(presenter.bounds_for(&"fixture.control").position.x == 30.0, "Anchor reads actual updated bounds")
	presenter.dismiss()
	check(not presenter.active and anchor.has_focus(), "Reduced motion restores focus immediately")
	presenter.present({"targets":[&"fixture.control"], "policy":Focus.Policy.RESTRICTED})
	anchor.queue_free()
	await settle()
	check(not presenter.active, "Destroyed target releases restricted presentation")
	presenter.queue_free()
	await process_frame


func tap(point: Vector2, touch := false) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func key(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


func settle() -> void:
	for frame in 5: await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await settle()
	await RenderingServer.frame_post_draw
	var dir := "res://.godot/testlogs/ui-foundation"
	DirAccess.make_dir_recursive_absolute(dir)
	root.get_texture().get_image().save_webp("%s/%s-%s.webp" % [dir, name, RenderingServer.get_current_rendering_method()], true, 0.88)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
