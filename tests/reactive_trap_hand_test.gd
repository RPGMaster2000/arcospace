extends SceneTree
const Scene = preload("res://scenes/board_3d.tscn")
const Cards = preload("res://scripts/cards/card_library.gd").TRAP_CARDS
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Shot = preload("res://cards/12_laser_burst.tres")
const Breach = preload("res://cards/28_breach_charge.tres")
const Traps = preload("res://scripts/combat/traps.gd")
const WindowWait = preload("res://tests/window_transition_wait.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var directory := "res://.godot/testlogs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	root.get_texture().get_image().save_webp(directory + "/trap-" + label + ".webp", false, 0.82)


func wait_for_stage(board: Node, stage: String) -> Control:
	var deadline := Time.get_ticks_msec() + 7000
	while Time.get_ticks_msec() < deadline:
		var overlay = board.get_node_or_null("TrapPresentation")
		if overlay != null:
			var tray: Control = overlay.get_node_or_null("RevealCard")
			var played: Control = board.get_node("CardMotion").action_card
			if tray != null and is_instance_valid(played) and played.visible:
				check(not tray.get_global_rect().intersects(played.get_global_rect()),
					"Trap travel and flip stay clear of the opposing card")
			if overlay.stage == stage: return overlay
		await process_frame
	check(false, "Trap presentation reaches " + stage)
	return null


func observe_reaction(board: Node, actor: String, slot: int, defending_slot: int, label: String) -> void:
	var player_defending := actor == "enemy"
	var defender := "player" if player_defending else "enemy"
	var hand: Node = board.hand if player_defending else board.enemy_hand
	var source: Control = board.hud.cards[defending_slot].trap_back if player_defending else board.hud.header.enemy_trap
	var armed: Resource = hand.cards[defending_slot]
	var trigger: Resource = (board.hand if actor == "player" else board.enemy_hand).cards[slot]
	var random: int = hand.rng.state
	var previous: Dictionary = board.ship_snapshot(defender)
	board._act(actor, slot, false)
	var overlay := await wait_for_stage(board, "shockwave")
	if overlay == null: return
	check((overlay.get_global_transform() * overlay.origin).is_equal_approx(source.get_global_rect().get_center()),
		"Shockwave starts at the displayed armed card")
	check(board.resolving_card and not await board._act(actor, slot, false), "Trigger sequence owns combat input")
	check(not board.hud.player_panel.open and board.hud.enemy_panel.handle.disabled, "Drawers lock during the interruption")
	check(hand.cards[defending_slot] == armed and hand.rng.state == random
		and board.ship_snapshot(defender) == previous, "Reaction preserves the original state and refill stream until reveal")
	await create_timer(0.18).timeout
	await capture(label + "-shockwave")
	if Prefs.ui_motion() == 0: check(overlay.progress == 0.0, "Reduced motion keeps the announcement without moving rings")
	if label == "player-1280":
		var menu := board.settings_button as Button
		for pressed in [true, false]:
			var touch := InputEventScreenTouch.new()
			touch.position = menu.get_global_rect().get_center()
			touch.pressed = pressed
			root.push_input(touch, true)
			await process_frame
		var navigation = board.settings_button
		check(navigation.popup.visible, "Battle Menu stays reachable by touch during the trap sequence")
		navigation.settings_option.pressed.emit()
		var stopped: float = overlay.progress
		await create_timer(0.18).timeout
		check(paused and overlay.progress == stopped and hand.rng.state == random, "Settings pauses the trap before commit")
		root.get_node("BackInput").notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await WindowWait.until_closed(navigation.menu.shade)
		check(not paused and not navigation.menu.shade.visible
			and board.get_node_or_null("TrapPresentation") == overlay and board.resolving_card
			and hand.cards[defending_slot] == armed and hand.rng.state == random,
			"Android Back closes Settings and resumes the same reaction")
	overlay = await wait_for_stage(board, "revealed")
	if overlay == null: return
	var face: Control = overlay.find_child("Card", true, false)
	check(face != null and face.card_data.identity_key() == armed.identity_key() and face.is_visible_in_tree(),
		"Only the confirmed card appears face up")
	var played: Control = board.get_node("CardMotion").action_card
	check(is_instance_valid(played) and played.visible
		and not face.get_global_rect().intersects(played.get_global_rect())
		and board._battle_bounds().encloses(face.get_global_rect()),
		"Both real cards are visible in separate reading areas")
	check(hand.rng.state == random and board.ship_snapshot(defender) == previous, "Reveal still precedes resolution")
	await capture(label + "-revealed")
	if armed.effects.trap.kind == "screen":
		while is_instance_valid(overlay) and overlay.visible: await process_frame
		var before_restore: int = previous.shields - int(trigger.effects.get("break_shields", 0))
		if trigger == Breach:
			check(board._display_snapshot()[defender].shields == before_restore,
				"Shield removal is visible before a hybrid attack's restoration")
			await create_timer(0.2).timeout
		check(board._display_snapshot()[defender].shields == before_restore + armed.effects.trap.amount
			and board.ship_snapshot(defender).shields == previous.shields,
			"Shield restoration is visible before damage and has not mutated the committed state")
		await capture(label + "-shield-restored")
	await board.action_finished
	check(Traps.occupied(board.ship_snapshot(defender)) < 0 and hand.rng.state != random,
		"Commit consumes the trap and refills its slot after the presentation")


func run() -> void:
	const Preferences = preload("res://scripts/ui/menu_preferences.gd")
	Preferences.set_card_interaction(Preferences.CardInteraction.DIRECT_PLAY)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Prefs.set_ui_motion(0)
	for resolution in [Vector2i(1280,720), Vector2i(1680,720), Vector2i(686,384)]:
		Prefs.set_ui_motion(1)
		root.size = resolution
		var board := Scene.instantiate()
		board.setup_settings = {"player_ship": 2, "enemy_ship": 0}
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		await process_frame
		board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
		board.get_node("CardMotion").settings.enabled = false
		board.enemy_timer.wait_time = 100
		var plating: Resource = Cards[4].with_upgrade(1)
		board.hand.card_pool.append(plating)
		board.hand.cards[1] = plating
		board.hand.cards[2] = Cards[3]
		board.hand.cards[3] = Cards[10]
		board.hand.cards[4] = Shot
		board.player_materials = 15
		board.refresh_display()
		var view = board.get_node(board.card_slots[1])
		for slot in [1, 2, 3]:
			var trap_view: Control = board.hud.cards[slot]
			var frame: StyleBox = trap_view.get_theme_stylebox("normal")
			check(frame.lower_edge == board.hud.DeckBack.TRAP_INK and frame.lower_surface == board.hud.DeckBack.TRAP_DEPTH
				and frame.border_color.is_equal_approx(Color(trap_view.family_tint, frame.border_color.a)),
				"Each trap keeps its family header and purple lower frame")
		check(view.get_node("DescriptionLabel").text.contains("Trap"), "Print trigger on ordinary drawable card")
		await capture("hand-" + str(resolution.x))
		var rng_before: int = board.hand.rng.state
		check(await board._act("player",1,false), "Live player arms")
		board.enemy_timer.stop()
		check(board.hand.rng.state == rng_before and board.hand.cards[1] == plating and board.current_actor == "enemy", "Same card, same slot, no replacement draw")
		board.hand.replace_card(1)
		board.hand.deal(6)
		check(board.hand.rng.state == rng_before and board.hand.cards[1] == plating, "Rerolls cannot evict an armed slot or consume RNG")
		check(view.armed and view.get_node("DiscardButton").text == "Disarm Trap", "Explicit removal action")
		check(view.get_global_rect().encloses(view.trap_back.get_global_rect()), "Face-down graphic contained by original hit target")
		await board._finish_turn("enemy")
		await capture("armed-" + str(resolution.x))
		var saved: Dictionary = JSON.parse_string(JSON.stringify(Checkpoint.capture(board)))
		check(Checkpoint.valid(saved), "Validate prototype checkpoint with occupied hand slot")
		var bad := saved.duplicate(true)
		bad.ships.player.armed_trap.slot = 3
		check(not Checkpoint.valid(bad), "Reject trap assigned to wrong saved hand card")
		Checkpoint.restore(board,saved)
		check(board.hand.cards[1].upgrade_level == 1 and board.ship_snapshot("player").armed_trap.strike == plating.effects.trap.strike,
			"Restore exact armed upgrade")
		var legacy := saved.duplicate(true)
		legacy.ships.player.armed_trap.erase("strike")
		legacy.ships.player.armed_trap.amount = 10
		check(Checkpoint.valid(legacy), "Previously valid settled traps still load")
		Checkpoint.restore(board, legacy)
		var restored: Dictionary = board.ship_snapshot("player")
		check(restored.armed_trap.slot == 1 and restored.armed_trap.strike == plating.effects.trap.strike
			and restored.armed_trap.amount == plating.effects.trap.amount and restored.materials == saved.ships.player.materials,
			"Legacy armed slot receives current effects without another charge")
		await board._finish_turn("player")
		board.enemy_timer.stop()
		board.enemy_hand.cards[0] = Shot
		board.player_shields = 0
		board.player_hull = 12
		board.enemy_energy = Shot.cost
		board.refresh_display()
		board.get_node("CardMotion").settings.enabled = true
		await observe_reaction(board, "enemy", 0, 1, "player-" + str(resolution.x))
		check(board.player_hull == 12 and not board.ship_snapshot("player").has("armed_trap") and board.hand.rng.state != rng_before, "Trigger before damage and refill")
		board.enemy_hand.cards[3] = Cards[0]
		board.enemy_materials = 15
		board._resolve_card("enemy",3,false,Cards[0])
		check(board.hud.header.enemy_trap.visible and not board._display_snapshot().enemy.has("armed_trap"), "Public enemy marker contains no identity")
		var expected_trap_scale := 1.14 if board.hud.design.command_console else 0.57
		check(board.hud.header.enemy_trap.trap and board.hud.header.enemy_trap.scale.is_equal_approx(Vector2.ONE * expected_trap_scale),
			"Enemy marker uses the same purple back at the authored interface scale")
		check(not str(board.hud.card_effects.enemy.get_meta("effects")).contains(Cards[0].card_name),
			"Enemy drawer shows only the generic armed state")
		check(board.get_node("LastActionLabel").text == "Enemy armed a trap", "No name on enemy arming")
		await board._finish_turn("enemy")
		await capture("enemy-armed-" + str(resolution.x))
		if resolution.x == 686: Prefs.set_ui_motion(0)
		board.hand.cards[0] = Breach if resolution.x == 686 else Shot
		board.player_energy = Shot.cost
		board.player_materials = Breach.cost
		board.enemy_shields = 10
		board.refresh_display()
		await observe_reaction(board, "player", 0, 3, "enemy-" + str(resolution.x))
		board.get_node("CardMotion").settings.enabled = false
		await board._finish_turn("enemy")
		board.enemy_hand.cards[3] = Cards[0]
		board.enemy_materials = 15
		board._resolve_card("enemy", 3, false, Cards[0])
		board.hand.cards[4] = Cards[6]
		board.player_crew = 12
		await board._act("player",4,false)
		board.enemy_timer.stop()
		await board._finish_turn("enemy")
		var disarm_view = board.get_node(board.card_slots[4])
		var before: int = board.player_crew
		board.get_node("DiscardMode").pressed.emit()
		check(board.discard_mode and disarm_view.get_node("DiscardButton").visible
			and disarm_view.get_node("RecoveryValue").text.contains("No refund"), "Discard Mode identifies trap disarm without exposing its face")
		if disarm_view._compact_finish:
			check(not disarm_view.trap_back.visible and not disarm_view.get_node("TitleLabel").visible
				and not disarm_view.get_node("CostLabel").visible and not disarm_view.get_node("TierLabel").visible
				and disarm_view.get_node("RecoveryCaption").text == "ARMED TRAP",
				"Compact disarm has a private violet recovery face without overlapping back artwork")
		disarm_view.get_node("DiscardButton").pressed.emit()
		await process_frame
		check(not board.ship_snapshot("player").has("armed_trap") and board.player_crew == before and board.current_actor == "enemy", "Footer disarms once without refund")
		board.enemy_hull = 0
		board._check_winner()
		check(not board.ship_snapshot("enemy").has("armed_trap"), "Committed result clears unused enemy trap")
		board.queue_free()
		await process_frame
	await terminal_reaction()
	await interrupted_reaction()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Reactive trap hand: %d failures" % failures)
	quit(1 if failures else 0)


func reacting_board(trap: Resource) -> Node:
	var board := Scene.instantiate()
	board.get_node("BattleEffects").enabled = false
	board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
	board.get_node("CardMotion").settings.enabled = false
	root.add_child(board)
	board.enemy_timer.stop()
	board.enemy_hand.cards[2] = trap
	board.enemy_materials = trap.cost
	board._resolve_card("enemy", 2, false, trap)
	board.hand.cards[0] = Shot
	board.player_energy = Shot.cost
	board.player_hull = 6
	board.enemy_hull = 5
	board.player_shields = 0
	board.enemy_shields = 0
	board.refresh_display()
	return board


func terminal_reaction() -> void:
	var board := reacting_board(Cards[2])
	var random: int = board.enemy_hand.rng.state
	board._act("player", 0, false)
	var overlay := await wait_for_stage(board, "revealed")
	check(overlay != null and board.winner.is_empty() and not board.get_node("MatchResult").visible,
		"Lethal exchange does not show results before reveal")
	await board.action_finished
	check(board.winner == "draw" and board.player_hull == 0 and board.enemy_hull == 0
		and board.enemy_hand.rng.state == random and board.get_node("MatchResult").visible,
		"Simultaneous destruction commits once and terminal traps do not refill")
	board.queue_free()
	await process_frame


func interrupted_reaction() -> void:
	var board := reacting_board(Cards[2])
	board._act("player", 0, false)
	var overlay := await wait_for_stage(board, "shockwave")
	check(overlay != null and board.player_energy == Shot.cost, "No cost or damage committed at interruption")
	board.checkpoint_exit = true
	board.queue_free()
	await process_frame
	check(not is_instance_valid(overlay) and not is_instance_valid(board), "Scene replacement removes the in-flight reveal")
