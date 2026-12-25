extends SceneTree
const WindowWait = preload("res://tests/window_transition_wait.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
# Integration contract: navigation, tactical drawers and unobstructed battle geometry.
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for frame in range(6):
		await process_frame


func activate(control: Control, touch: bool = false) -> void:
	await tap(control.get_global_rect().get_center(), touch)


func tap(point: Vector2, touch: bool = false) -> void:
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
	await settle()


func capture(caption: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	root.get_texture().get_image().save_png(
		"res://.godot/testlogs/battle-layout-" + caption + ".png"
	)


func run() -> void:
	var previous_mode := Preferences.card_interaction()
	Preferences.set_card_interaction(Preferences.CardInteraction.DIRECT_PLAY)
	var layout := preload("res://scripts/ui/battle_layout.gd")
	var insets: Vector4 = layout.scaled_insets(
		Rect2i(90, 20, 2160, 1040), Vector2i(2340, 1080), Vector2(1560, 720)
	)
	check(
		insets.is_equal_approx(Vector4(60, 40.0 / 3.0, 60, 40.0 / 3.0)),
		"Android cutout insets convert to logical HUD coordinates"
	)
	for dimensions in [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(1680, 720), Vector2i(686, 384)]:
		root.size = dimensions
		var board = load("res://scenes/board_3d.tscn").instantiate()
		# The original dock is still available in the Interface audition.
		board.interface_design = preload("res://scripts/ui/battle_interface_profile.gd").legacy()
		board.setup_settings = {"player_ship": 0, "enemy_data": preload("res://ships/enemy/siege_monitor.tres"), "seed": 2026}
		root.add_child(board)
		board.enemy_timer.stop()
		await settle()
		board._fit_board_lines()
		await settle()
		var menu = board.settings_button
		var player_panel: Control = board.hud.player_panel
		var enemy_panel: Control = board.hud.enemy_panel
		var hand: Control = board.get_node(board.card_slots[0])
		var banner: Label = board.get_node("EnemyTurnBanner")
		var shifted_bounds: Rect2 = board._battle_bounds()
		shifted_bounds.position.x += 23.0
		shifted_bounds.size.x -= 23.0
		board.hud.fit_combat_controls(shifted_bounds)
		var rear_card: Control = board.get_node(board.card_slots.back())
		var hand_rect := hand.get_rect().merge(rear_card.get_rect())
		check(is_equal_approx(banner.get_rect().get_center().x, hand_rect.get_center().x),
			"Enemy-turn banner follows the centered hand even with asymmetric safe-area bounds")
		check(is_equal_approx(banner.resting_y + banner.size.y, hand_rect.position.y - 8.0),
			"Enemy-turn banner rests just above the cards")
		board._fit_combat_controls()
		var crew: Control = board.get_node("PlayerResource3")
		check(
			menu.get_global_rect().end.x < board.get_node("PlayerIdentity").position.x,
			"Menu sits to left of player information"
		)
		check(
			board.allocation_button.position.y >= crew.position.y + crew.size.y,
			"Allocation sits below Crew"
		)
		check(board.allocation_button.size.y >= 38 and menu.size.y >= 48, "Touch-friendly access")
		check(is_equal_approx(board.allocation_button.size.x, crew.size.x)
			and is_equal_approx(board.allocation_button.position.y - crew.get_rect().end.y,
				preload("res://resources/presentation/holographic_skin.tres").related_gap),
			"Power Allocation attaches directly to the rail at the same width")
		var heading: Label = board.get_node("ModeLabel")
		var subtitle: Label = heading.get_node("Subtitle")
		var skin := preload("res://resources/presentation/holographic_skin.tres")
		check(is_equal_approx(board.size.x - heading.get_rect().end.x, board.get_node("PlayerIdentity").position.x), "Ship identities have mirrored outside edges")
		check(heading.position.y == board.get_node("PlayerIdentity").position.y, "Ship identities align")
		check(subtitle.global_position.y == board.get_node("PlayerIdentity/Subtitle").global_position.y, "Header subtitles align")
		check(is_equal_approx(board.get_node("TurnLabel").get_rect().get_center().x, board.size.x * 0.5), "Round readout is centered")
		for resource_index in range(1, 4):
			check(board.get_node("PlayerResource%d" % resource_index).position.y == board.get_node("EnemyResource%d" % resource_index).position.y, "Resource rows mirror")
		var resources: Rect2 = board.get_node("PlayerResource1").get_rect().merge(crew.get_rect())
		var emp: Control = board.get_node("FTLPanel")
		var emp_rect := emp.get_rect()
		check(emp_rect.position.is_equal_approx(Vector2(resources.end.x + skin.related_gap, resources.position.y))
			and is_equal_approx(emp_rect.end.y, resources.end.y)
			and is_equal_approx(emp_rect.size.x, resources.size.x * 0.24), "EMP aligns with the player resource rail")
		var tab: Rect2 = emp.activation_bounds()
		check(tab.size.is_equal_approx(Vector2(48, 48)) and is_equal_approx(tab.position.y, emp_rect.position.y),
			"EMP activation tab is touch-sized and top-aligned")
		check(player_panel.handle.position.x >= emp_rect.end.x + skin.related_gap
			and player_panel.drawer.position.x >= player_panel.handle.get_rect().end.x + skin.related_gap
			and not tab.intersects(player_panel.handle.get_rect()) and not tab.intersects(player_panel.drawer.get_rect()),
			"Handle and drawer clear the expanded EMP tab")
		for control in [board.get_node("PlayerResource1"), board.get_node("PlayerResource2"), crew,
			board.allocation_button, board.player_hull_label, board.player_shields_label, hand]:
			check(not tab.intersects(control.get_rect()), "Top EMP activation tab clears other battle controls")
		check(not emp_rect.intersects(board.player_hull_label.get_rect()) and not emp_rect.intersects(board.allocation_button.get_rect()),
			"The attached EMP clears Hull and Power Allocation")
		var enemy_resources: Rect2 = board.get_node("EnemyResource1").get_rect()
		var player_resources: Rect2 = board.get_node("PlayerResource1").get_rect()
		check(is_equal_approx(player_resources.position.x, board.size.x - enemy_resources.end.x)
			and player_resources.size == enemy_resources.size, "Both resource rails share equal margins and dimensions")
		check(is_equal_approx(enemy_panel.handle.get_rect().end.x + skin.related_gap, enemy_resources.position.x)
			and enemy_panel.drawer.get_rect().end.x < enemy_panel.handle.position.x, "Enemy handle and drawer extend inward")
		var defense: Rect2 = board.player_hull_label.get_rect()
		check(is_equal_approx(hand.position.y - defense.end.y, 14.0)
			and is_equal_approx(defense.position.y, board.enemy_shields_label.position.y)
			and is_equal_approx(defense.position.x, board.size.x - board.enemy_hull_label.get_rect().end.x),
			"Hull and Shields mirror each other directly above the hand")
		var player_group := defense.merge(board.player_shields_label.get_rect())
		var right_shield: Rect2 = board.enemy_shields_label.get_rect()
		var min_flank := 0.5 * (player_group.size.x + hand.size.x * hand.scale.x) + skin.spacing * 2
		var max_flank: float = board.size.x * 0.5 - skin.section_gap - player_group.size.x * 0.5
		check(is_equal_approx(board.size.x * 0.5 - player_group.get_center().x,
			clampf(board._defense_flank_offset(), min_flank, max_flank)),
			"Defense groups follow the measured ship separation with central clearance")
		check(right_shield.position.x - player_group.end.x >= hand.size.x * hand.scale.x,
			"The centered card fits between the defense groups")
		check(not player_panel.drawer.visible and not enemy_panel.drawer.visible, "Drawers start closed")
		for panel in [player_panel, enemy_panel]:
			check(panel.drawer.get_global_rect().end.y < hand.position.y, "Drawer clears the card hand")
		check(not player_panel.drawer.get_rect().intersects(player_group)
			and not enemy_panel.drawer.get_rect().intersects(board.enemy_hull_label.get_rect().merge(right_shield)),
			"Drawers leave both defense readouts visible")
		var poses: Array = []
		for path in board.card_slots:
			var card: Control = board.get_node(path)
			poses.append([card.position, card.size, card.scale])
			check(
				card.size == Vector2(198, 294) and card.scale == Vector2.ONE,
				"Six original readable cards"
			)
		await activate(menu, dimensions.x == 1560)
		check(menu.popup.visible, "Battle Menu opens")
		for index in range(1, 4):
			check(
				not menu.panel.get_global_rect().intersects(
					board.get_node("PlayerResource%d" % index).get_global_rect()
				),
				"Open navigation clears resources"
			)
		await capture("menu-%d" % dimensions.x)
		await activate(menu.close_button)
		await WindowWait.until_closed(menu.popup)
		check(not menu.popup.visible, "Close dismisses Battle Menu")
		await activate(menu)
		await activate(menu.settings_option)
		check(
			not menu.popup.visible and menu.menu.shade.visible and paused,
			"Settings option closes navigation and opens existing settings"
		)
		menu.menu.dismiss()
		check(not paused, "Settings releases its pause")
		await activate(menu)
		await activate(menu.info_option)
		check(
			not menu.popup.visible and menu.information.shade.visible,
			"Existing legend opens from Game Information"
		)
		menu.information.dismiss()
		await activate(menu)
		for pressed in [true, false]:
			var outside := InputEventMouseButton.new()
			outside.button_index = MOUSE_BUTTON_LEFT
			outside.position = Vector2(board.size.x - 12, 200)
			outside.pressed = pressed
			root.push_input(outside, true)
			await process_frame
		await settle()
		await WindowWait.until_closed(menu.popup)
		check(not menu.popup.visible, "Outside tap dismisses navigation")
		await activate(board.allocation_button, true)
		check(board.allocation_popup.shade.visible, "Relocated allocation opens")
		check(
			board.allocation_popup.panel.get_global_rect().end.y < hand.position.y,
			"Allocation choices clear cards"
		)
		await capture("allocation-%d" % dimensions.x)
		await activate(board.allocation_popup.choices[1], true)
		check(
			board.hand.allocation_mode == "offense" and not board.allocation_popup.shade.visible,
			"Existing allocation selection works"
		)
		var touch: bool = dimensions.x in [1560, 686]
		await activate(crew, touch)
		check(player_panel.open and not enemy_panel.open, "Resource tile opens the player drawer")
		check(player_panel.drawer.visible and not player_panel.drawer.get_rect().intersects(emp_rect),
			"The open drawer leaves the charge strip visible and accessible")
		check(not board.hud.card_effects.player.visible, "Empty card effect section does not occupy drawer space")
		check(board._other_combat_effects().player.all(func(effect): return effect.title != "Allied fleet"),
			"Standalone battle does not show expedition support")
		for kind in range(board.modifier.NAMES.size()):
			board.modifier.configure(kind)
			board.modifier.next_round = 7
			board.modifier.ends_round = 8
			board.modifier.miss_rate = 30
			board.turn_number = 4
			var rng_state: int = board.modifier.rng.state
			var before: Dictionary = board._both_states()
			board.refresh_display()
			var rows: Dictionary = board._other_combat_effects()
			var text: String = rows.player[0].summary if kind != 0 else ""
			check(rows.player.all(func(effect): return not effect.has("tooltip")) if kind == 0
				else rows.player[0].tooltip == board.modifier.description(kind),
				"Drawer hides an empty environment and retains canonical rules for active modifiers")
			check(rows.enemy.is_empty() if kind == 0 else rows.enemy[0] == rows.player[0],
				"Enemy drawer shows applicable shared effects")
			if kind in [1, 2, 3, 6, 7]:
				check(text.contains("3 rounds"), "Inactive countdown reads actual state")
				board.turn_number = 5
				board.refresh_display()
				check(board._other_combat_effects().player[0].summary.contains("2 rounds"), "Countdown advances with round")
			if kind in [2, 3, 6, 7]:
				board.modifier.active = true
				board.turn_number = 6
				board.refresh_display()
				text = board._other_combat_effects().player[0].summary
				check(text.contains("2 rounds left"), "Active duration reads actual state")
				check(text.contains("Shields disabled" if kind == 3 else "effects doubled"), "Active effect is explicit")
			if kind == 4:
				check(text.contains("Targeting accuracy: 70%"), "Nebula displays hit probability")
			if kind == 5:
				check(text.contains("Uncommon card chance doubled"), "Rift displays actual draw multiplier")
			check(
				board._both_states() == before and board.modifier.rng.state == rng_state,
				"HUD cannot change combat state or random sequence"
			)
		await create_timer(0.25).timeout
		var behind := Button.new()
		behind.position = player_panel.drawer.position + Vector2(20, 8)
		behind.size = Vector2(80, 28)
		board.add_child(behind)
		board.move_child(behind, player_panel.get_index())
		behind.pressed.connect(func(): check(false, "Drawer leaked an input to the battlefield"))
		await activate(behind, touch)
		check(player_panel.open, "Tapping the panel background keeps it open")
		behind.free()
		await capture("%d-player-tactics" % dimensions.x)
		await activate(board.get_node("EnemyResource2"), touch)
		check(enemy_panel.open and not player_panel.drawer.visible, "Enemy resource tap switches drawers")
		check(enemy_panel.heading.text == board.enemy_ship_data.ship_name, "Enemy drawer identifies the ship")
		check(not str(board._other_combat_effects().enemy).contains("Counter Volley"),
			"An unplayed card is not an active enemy effect")
		await create_timer(0.25).timeout
		await capture("%d-enemy-tactics" % dimensions.x)
		await activate(enemy_panel.handle, touch)
		check(not enemy_panel.open, "Tapping again closes the enemy drawer")
		await activate(player_panel.handle, touch)
		board.cinematic_director._begin("heavy_beam", false)
		check(not player_panel.drawer.visible and enemy_panel.handle.disabled, "Cinematic closes and locks both drawers")
		board.cinematic_director.cancel()
		board.modifier.configure(0)
		board.refresh_display()
		await activate(player_panel.handle, touch)
		await board._finish_turn("enemy")
		check(not player_panel.open, "Ending a turn closes the drawer")
		for resource in ["materials", "energy", "crew"]:
			board.set("player_" + resource, 100)
		board.refresh_display()
		await activate(player_panel.handle, touch)
		var playable: int = -1
		for slot in range(board.hand.cards.size()):
			if board._can_play_card(board.hand.cards[slot], false, "player"):
				playable = slot
				break
		check(playable >= 0, "Fixture has a playable card")
		var action_completed := [false]
		if playable >= 0:
			board.action_finished.connect(func(side, _discard): action_completed[0] = side == "player", CONNECT_ONE_SHOT)
			await activate(board.get_node(board.card_slots[playable]), touch)
			check(not player_panel.open, "Playing a card closes the player drawer")
		for index in range(6):
			var card: Control = board.get_node(board.card_slots[index])
			check(
				[card.position, card.size, card.scale] == poses[index],
				"Utility panels preserve hand geometry"
			)
		if dimensions.x == 686:
			var safe := layout.safe_bounds(board.size, Vector4(64, 14, 12, 26))
			board.hud.fit_combat_controls(safe)
			layout.fit(board, board.settings_button, board.allocation_button, safe)
			board.allocation_popup.fit()
			board.hud.fit_side_panels(board)
			check(safe.encloses(emp.activation_bounds())
				and not emp.activation_bounds().intersects(player_panel.handle.get_rect()),
				"Top EMP tab and drawer handle remain separated inside asymmetric safe bounds")
			var first: Rect2 = hand.get_global_rect()
			var last: Rect2 = board.get_node(board.card_slots[5]).get_global_rect()
			check(safe.encloses(first) and safe.encloses(last)
				and is_equal_approx(first.merge(last).get_center().x, board.size.x * 0.5),
				"An asymmetric notch keeps the hand centered and inside the safe area")
			check(board.get_node("PlayerResource1").position.x >= safe.position.x
				and is_equal_approx(board.get_node("PlayerResource1").position.x,
					board.size.x - board.get_node("EnemyResource1").get_rect().end.x),
				"The larger cutout inset applies to both resource rails")
		# Direct Play now starts a real exchange. Do not destroy the scene
		# while the command director is awaiting a frame of its presentation.
		if playable >= 0:
			var deadline := Time.get_ticks_msec() + 30000
			while not action_completed[0] and Time.get_ticks_msec() < deadline:
				await process_frame
			check(action_completed[0] and not board.command_director.active,
				"Direct Play completes its exchange before layout fixture teardown")
		board.enemy_timer.stop()
		board.free()
		await process_frame
	Preferences.set_card_interaction(previous_mode)
	print("Battle layout: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
