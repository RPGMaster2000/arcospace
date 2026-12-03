extends SceneTree

const Battle = preload("res://scenes/board_3d.tscn")
const Cards = preload("res://scripts/cards/card_library.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Shot = preload("res://cards/12_laser_burst.tres")
const Repair = preload("res://cards/03_hull_patch.tres")

var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for frame in range(4): await process_frame


func click(point: Vector2, mobile: bool) -> void:
	for pressed in [true, false]:
		if mobile:
			var touch := InputEventScreenTouch.new()
			touch.position = point
			touch.index = 0
			touch.pressed = pressed
			root.push_input(touch, true)
		# Godot's display server sends the emulated mouse event after device touch.
		var pointer := InputEventMouseButton.new()
		pointer.position = point
		pointer.global_position = point
		pointer.button_index = MOUSE_BUTTON_LEFT
		pointer.pressed = pressed
		root.push_input(pointer, true)
		await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var directory := "res://.godot/testlogs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	root.get_texture().get_image().save_webp(directory + "/tactics-" + name + ".webp", false, 0.82)


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Prefs.set_ui_motion(0)
	for dimensions in [Vector2i(1280, 720), Vector2i(686, 384)]:
		root.size = dimensions
		var board := Battle.instantiate()
		board.setup_settings = {"player_ship": 5, "enemy_ship": 0}
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		await process_frame
		board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
		board.get_node("CardMotion").settings.enabled = false
		board.enemy_timer.wait_time = 100
		var planning: Resource = Cards.TACTICAL_CARDS[0]
		var scan: Resource = Cards.TACTICAL_CARDS[10]
		var jam: Resource = Cards.TACTICAL_CARDS[11]
		var cards: Array[Resource] = [planning, Shot, scan, jam, Repair, Cards.TRAP_CARDS[4]]
		for card in cards:
			if card not in board.hand.card_pool: board.hand.card_pool.append(card)
		board.hand.cards.assign(cards)
		board.player_crew = 50
		board.player_energy = 50
		board.turn_number = 1
		var armed: Dictionary = board.ship_snapshot("player")
		board.Execution.Traps.arm(Cards.TRAP_CARDS[4], armed, 5, 1)
		board.apply_ship_snapshot("player", armed)
		board.refresh_display()
		await settle()
		var mobile: bool = dimensions.x < 800
		var card_view: Control = board.get_node(board.card_slots[0])
		var initial: int = board.player_crew
		var seed_before: int = board.hand.rng.state
		await click(card_view.get_global_rect().get_center(), mobile)
		await settle()
		var panel = board.tactic_picker
		check(is_instance_valid(panel) and panel.shade.visible, "Pointer opens the selector")
		if is_instance_valid(panel):
			var grid: GridContainer = panel.extra.get_child(0)
			check(grid.get_child_count() == 4 and panel.close.text == "Cancel", "Only the four eligible slots are offered")
			check(panel._safe.grow(1.0).encloses(panel.panel.get_global_rect()), "Selector stays in viewport safe area")
			check(grid.get_child(0).get_global_rect().size.y >= 48, "Touch target at least 48 logical units")
			await capture("select-" + str(dimensions.x))
			var back := InputEventAction.new()
			back.action = "ui_cancel"
			back.pressed = true
			root.push_input(back)
			await settle()
			check(not panel.shade.visible and board.hand.rng.state == seed_before and board.player_crew == initial, "Back cancels without payment or RNG")
			await click(card_view.get_global_rect().get_center(), mobile)
			await settle()
			var choice: Control = panel.extra.get_child(0).get_child(0)
			await click(choice.get_global_rect().get_center(), mobile)
			await settle()
			check(not panel.shade.visible and board.current_actor == "player" and board.player_crew == initial - planning.cost, "Confirm pays once and honors Play Again")
			var scan_view: Control = board.get_node(board.card_slots[2])
			check(scan_view.get_node("DescriptionLabel").text.contains("Extra action used"), "Second tactical command shows its spent extra action")
			check(board.hand.cards[1] != Shot and board.hand.cards[5] == Cards.TRAP_CARDS[4], "Manual replacement preserves trap")

		board.enemy_hand.cards.assign([Shot, null, null, null, null, null])
		if Shot not in board.enemy_hand.card_pool: board.enemy_hand.card_pool.append(Shot)
		board.hand.cards[2] = scan
		check(await board._act("player", 2, false), "Live battle resolves a scan")
		if board.current_actor == "enemy":
			board.enemy_timer.stop()
			await board._finish_turn("enemy")
		board.hand.cards[3] = jam
		check(await board._act("player", 3, false), "Live battle resolves a jam")
		board.enemy_timer.stop()
		check(board.enemy_hand.locked_slot == 0 and board._display_snapshot().enemy_intel.contains(Shot.card_name), "Only the scanned card reaches the enemy drawer")
		board.hud.refresh_panels(board._display_snapshot())
		board.hud.enemy_panel.set_open(true, true)
		await settle()
		await capture("scan-" + str(dimensions.x))
		var saved: Dictionary = JSON.parse_string(JSON.stringify(Checkpoint.capture(board)))
		check(Checkpoint.valid(saved), "Validate battle-local scan and jam")
		var bad := saved.duplicate(true)
		bad.hands.player.tactics = {"locked": 5, "revealed": 5, "turns": 2, "extra_used": false}
		check(not Checkpoint.valid(bad), "Saved intel cannot target an armed trap")
		Checkpoint.restore(board, saved)
		check(board.enemy_hand.locked_slot == 0 and board.enemy_hand.revealed_card() == Shot, "Restore exact visible intel and jam state")
		await board._finish_turn("enemy")
		check(board.enemy_hand.locked_slot == -1, "Victim's completed turn expires the jam")
		board.queue_free()
		await process_frame
	print("Hand tactics presentation: %d failures" % failures)
	quit(1 if failures else 0)
