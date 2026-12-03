extends SceneTree
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Board = preload("res://scenes/board_3d.tscn")
const Routing = preload("res://cards/144_capacitor_routing.tres")
const Shot = preload("res://cards/12_laser_burst.tres")
const Scrambler = preload("res://cards/146_field_scrambler.tres")
const Turret = preload("res://cards/142_automated_turret.tres")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle(board: Node) -> void:
	await process_frame
	if board.battle_effects.busy: await board.battle_effects.finished
	await process_frame


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var output := DirAccess.open("res://")
	output.make_dir_recursive(".godot/testlogs")
	check(root.get_texture().get_image().save_webp("res://.godot/testlogs/" + name + ".webp", true, 0.88) == OK,
		"Capture the rendered Interface")


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Preferences.set_ui_motion(0)
	root.size = Vector2i(1280, 720)
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": 4, "enemy_ship": 0}
	board.pending_resource_bonus = 5
	board.pending_shield_bonus = 8
	root.add_child(board)
	board.enemy_timer.stop()
	await settle(board)
	board.hand.card_pool.append(Scrambler)
	board.hand.cards[0] = Routing
	board.hand.cards[1] = Shot
	board.hand.cards[2] = Scrambler
	board.player_energy = Shot.cost - 2
	board.player_crew = Routing.cost
	board.refresh_display()
	var reserve: int = board.player_energy
	var view: Button = board.get_node(board.card_slots[1])
	check(not board._can_play_card(Shot, false, "player"), "Printed price is unaffordable")
	check(await board._act("player", 0, false), "Play the preparation card through the real action path")
	await settle(board)
	check(board._can_play_card(Shot, false, "player") and board.player_energy == reserve, "Only the effective price changes")
	check(view.card_data.cost == Shot.cost and view.card_data.payable_cost() == Shot.cost - 2, "Card display keeps both prices")
	check(view.get_node("CostLabel").text.ends_with("↓"), "Visible discount mark is independent of color")
	check(view.get_node("DiscardButton").tooltip_text.contains(str(floori(Shot.cost / 3.0))), "Discard hint still uses the printed price")
	var real: Dictionary = board.ship_snapshot("player")
	for frame in range(4): board.refresh_display()
	check(real == board.ship_snapshot("player"), "HUD refresh cannot spend a discount")
	board.hud.player_panel.set_open(true, true)
	var status: VBoxContainer = board.hud.card_effects.player
	var effect: Dictionary = status.get_meta("effects")[0]
	check(status.is_visible_in_tree() and effect.title == "Capacitor Routing" and effect.status == "1 use"
		and effect.details.to_lower().contains("your next turn"),
		"Established tactics drawer shows the active effect with condition and allegiance")
	var applied: Array = board.hud.other_effects.player.get_meta("effects")
	check(applied.size() == 2 and applied.all(func(item): return item.status == "Applied"),
		"Starting resources and Shields remain visible as applied bonuses")
	await capture("persistent-effects-cost-1280")
	board.hud.player_panel.set_open(false, true)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Checkpoint.capture(board)))
	check(Checkpoint.valid(saved), "Existing prototype checkpoint validates active effects")
	var malformed := saved.duplicate(true)
	malformed.ships.player.active_effects.discount.uses = 100
	check(not Checkpoint.valid(malformed), "Checkpoint rejects unbounded charges")
	var historical := saved.duplicate(true)
	historical.ships.player.erase(Persistent.ACTIVE)
	check(Checkpoint.valid(historical), "Old prototype checkpoint remains valid")
	var saved_state: Dictionary = board.ship_snapshot("player")
	board._player_state.active_effects.clear()
	board.refresh_display()
	check(not board.hud.card_effects.player.visible, "An empty ledger hides the card effects section")
	saved.ships.player.combat_history = {}
	check(Checkpoint.valid(saved), "Explicit empty optional history remains valid")
	Checkpoint.restore(board, saved)
	board.refresh_display()
	check(board.ship_snapshot("player") == saved_state, "Prototype checkpoint restores the exact active effect and charges")
	check(board.hud.card_effects.player.get_meta("effects")[0].status == "1 use", "Restored effect redraws with the saved charge")


	board.player_energy = Scrambler.cost + Shot.cost
	check(await board._act("player", 2, false), "Play the hostile restriction through the real action path")
	board.enemy_timer.stop()
	await settle(board)
	root.size = Vector2i(686, 384)
	await settle(board)
	board.hud.enemy_panel.set_open(true, true)
	var enemy: VBoxContainer = board.hud.card_effects.enemy
	effect = enemy.get_meta("effects")[0]
	check(enemy.is_visible_in_tree() and effect.title == "Field Scrambler" and effect.summary.contains("4 fewer Shields"),
		"Hostile restriction identifies target and effect")
	check(root.get_visible_rect().encloses(board.hud.enemy_panel.drawer.get_global_rect()), "Drawer fits compact landscape")
	await capture("persistent-effects-debuff-compact")
	board.hud.enemy_panel.set_open(false, true)
	await board._finish_turn("enemy")

	board._resolve_card("player", 1, false, Shot)
	await settle(board)
	check(Persistent.get_effect(board.ship_snapshot("player"), "discount").is_empty(), "A committed attack spends the same discount shown by UI")
	check(not board.hud.card_effects.player.get_meta("effects").any(func(item): return item.title == "Capacitor Routing"),
		"Consumed discount leaves the drawer immediately")
	board.hand.cards[3] = Turret
	board.player_materials = Turret.cost
	board.enemy_shields = 0
	board.enemy_hull = 2
	# The terminal assertion covers the scheduled effect and committed result.
	# Ship destruction rendering is already exercised by its dedicated renderer suites.
	board.battle_effects.enabled = false
	board._resolve_card("player", 3, false, Turret)
	check(board.winner.is_empty() and board.enemy_hull == 2, "Deployment deals no immediate damage")
	await board._begin_turn("player")
	check(board.winner == "player" and board.result_recorded, "Scheduled damage finishes real battle before player input")
	check(not board.ship_snapshot("player").has(Persistent.ACTIVE) and not board.ship_snapshot("enemy").has(Persistent.ACTIVE), "Battle result clears both effect ledgers")
	board.queue_free()
	await process_frame
	print("Persistent effects presentation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
