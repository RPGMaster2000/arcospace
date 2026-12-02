extends SceneTree
const Scene = preload("res://scenes/board_3d.tscn")
const Cards = preload("res://scripts/cards/card_library.gd").TRAP_CARDS
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Shot = preload("res://cards/12_laser_burst.tres")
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


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Prefs.set_ui_motion(0)
	for resolution in [Vector2i(1280,720), Vector2i(1920,810), Vector2i(686,384)]:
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
		board.player_materials = 15
		board.refresh_display()
		var view = board.get_node(board.card_slots[1])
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
		check(board.hand.cards[1].upgrade_level == 1 and board.ship_snapshot("player").armed_trap.amount == 10, "Restore exact armed upgrade")
		await board._finish_turn("player")
		board.enemy_timer.stop()
		board.enemy_hand.cards[0] = Shot
		board.player_shields = 0
		board.player_hull = 12
		board._resolve_card("enemy",0,false,Shot)
		check(board.player_hull == 12 and not board.ship_snapshot("player").has("armed_trap") and board.hand.rng.state != rng_before, "Trigger before damage and refill")
		check(board.get_node("PlayerIdentity/TrapReveal").card_data.identity_key() == plating.identity_key(), "Reveal actual triggered face")
		await capture("revealed-" + str(resolution.x))
		board.enemy_hand.cards[3] = Cards[0]
		board.enemy_materials = 15
		board._resolve_card("enemy",3,false,Cards[0])
		check(board.hud.header.enemy_trap.visible and not board._display_snapshot().enemy.has("armed_trap"), "Public enemy marker contains no identity")
		check(board.get_node("LastActionLabel").text == "Enemy armed a trap", "No name on enemy arming")
		await board._finish_turn("enemy")
		board.hand.cards[4] = Cards[6]
		board.player_crew = 12
		await board._act("player",4,false)
		board.enemy_timer.stop()
		await board._finish_turn("enemy")
		var disarm_view = board.get_node(board.card_slots[4])
		var before: int = board.player_crew
		disarm_view.get_node("DiscardButton").pressed.emit()
		await process_frame
		check(not board.ship_snapshot("player").has("armed_trap") and board.player_crew == before and board.current_actor == "enemy", "Footer disarms once without refund")
		board.enemy_hull = 0
		board._check_winner()
		check(not board.ship_snapshot("enemy").has("armed_trap"), "Committed result clears unused enemy trap")
		board.queue_free()
		await process_frame
	print("Reactive trap hand: %d failures" % failures)
	quit(1 if failures else 0)
