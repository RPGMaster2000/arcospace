extends SceneTree

const Build = preload("res://scripts/build_profile.gd")
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
const Console = preload("res://scripts/ui/developer_combat_console.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const SlotCard = preload("res://cards/14_energy_surge.tres")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func settle(board: Control) -> bool:
	var deadline := Time.get_ticks_msec() + 50000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline:
		await process_frame
	return board.card_input_ready()


func save_fingerprint() -> String:
	return FileAccess.get_sha256(Save.PATH) if FileAccess.file_exists(Save.PATH) else "absent"


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	root.size = Vector2i(686, 384)
	var before_save := save_fingerprint()
	var prior_back := quit_on_go_back
	Build.lock()
	var denied := Console.new()
	root.add_child(denied)
	await process_frame
	check(not is_instance_valid(denied), "A directly constructed console still requires developer access")
	Build.unlock(Build.DEVELOPER_PIN)
	var lab := Lab.new()
	root.add_child(lab)
	await process_frame
	var stage = lab.stage
	check(stage != null and stage.ship_for("player").is_inside_tree(), "The standalone stage uses live spacecraft")
	var calls: Array[String] = []
	check(stage.register(&"probe", func(options): calls.append(options.side)), "A caller can register a local effect")
	check(not stage.register(&"probe", func(_options): pass), "Duplicate effect keys are rejected")
	check(stage.play(&"probe", {"side": "enemy"}) and calls == ["enemy"], "Independent registry dispatch needs no Board or expedition")
	check(not stage.play(&"missing"), "Unknown effects are rejected")
	for index in 12:
		stage.prepare_playback()
		stage.play(&"beam", {"audio": false})
		await process_frame
	check(stage.effects.tweens.size() <= 1 and stage.effects.temporary_nodes.size() <= 1,
		"Repeated weapon playback keeps one current timeline and beam")
	stage.prepare_playback()
	stage.play(&"destruction", {"side": "enemy", "audio": false, "reduced": 0})
	var old_field: WeakRef = weakref(stage.field)
	var original_light: float = stage.sun.light_energy
	stage.prepare_playback()
	check(old_field.get_ref() == null and stage.is_ancestor_of(stage.ship_for("enemy"))
		and is_equal_approx(stage.sun.light_energy, original_light), "Destruction cancellation frees its fragments and restores the stage")
	stage.play(&"shield_collapse", {"audio": false, "reduced": 0})
	var ship = stage.ship_for("player")
	check(ship.shield_strength == 0, "Collapse runs the real shield shatter")
	stage.prepare_playback()
	check(ship.shield_strength > 0, "Cancel restores the original shield strength")
	lab.open_console()
	check(lab._stage_viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The hidden independent viewport does not render under the combat bench")
	var console = lab.console
	if not await settle(console.board):
		check(false, "Real production board reaches input-ready state")
		lab.free()
		print("Developer workbench: %d checks, %d failures" % [checks, failures])
		quit(1)
		return
	var initial: Dictionary = Checkpoint.capture(console.board)
	var board: WeakRef = weakref(console.board)
	check(console.viewport.world_3d != root.world_3d and console.board.expedition == null, "Bench owns a private world with no expedition")
	check(console.board.player_ship_data.ship_name == "Endeavour"
		and console.board.enemy_ship_data.ship_name == "Rustjack", "Benchmark uses two authored ship models")
	check(root.get_visible_rect().encloses(console.inspector.get_global_rect()), "Inspector fits compact landscape")
	console.benchmark()
	check(await settle(console.board), "Reset settles")
	check(board.get_ref() == null and initial == Checkpoint.capture(console.board),
		"Reset recreates a deterministic hand, stats and RNG snapshot")
	console.stats.energy.value = 89
	check(console.apply_stats() and console.board.player_energy == 89, "Stat changes reach only the sandbox board")
	console._pick_card("energy surge")
	check(console.card_picker.item_count > 0 and console.inject(SlotCard, "player", 0), "Catalogue search and slot injection work")
	check(console.store_checkpoint(), "A settled player turn can store a development checkpoint")
	check(await console.board._act("player", 0, false) and console.board.player_energy == 92
		and console.board.current_actor == "player", "A test card uses normal payment, effect and Play Again")
	console.manual.button_pressed = true
	check(await console.board._act("player", 0, true) and console.board.current_actor == "enemy"
		and console.board.enemy_timer.paused, "Player discard hands control to the manual enemy")
	check(await console.board._act("enemy", 0, true) and console.board.current_actor == "player",
		"Manual enemy actions use the same turn resolver")
	console.manual.button_pressed = false
	var saved: Dictionary = console.checkpoint.snapshot
	console._restart()
	check(await settle(console.board) and console.board.player_energy != 89, "Restart discards edited stats")
	check(console.restore_checkpoint() and saved == Checkpoint.capture(console.board)
		and console.board.hand.cards[0] == SlotCard, "Checkpoint restores injected hand and exact combat state")
	console.board.battle_effects.enabled = false
	check(console.force_result("enemy") and console.board.result_recorded, "Defeat runs normal result resolution")
	console.benchmark()
	check(await settle(console.board), "Another replay can start after defeat")
	console.board.battle_effects.enabled = false
	check(console.force_result("player") and console.board.result_recorded, "Victory runs normal result resolution")
	check(save_fingerprint() == before_save, "The playground and bench leave production saves untouched")
	lab.queue_free()
	await process_frame
	check(not is_instance_valid(lab) and quit_on_go_back == prior_back, "Closing frees both scenes and restores Back behavior")
	if DisplayServer.get_name() == "headless":
		await check_strategic()
	check(save_fingerprint() == before_save, "The unsaved map controls also preserve the production save")
	print("Developer workbench: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)



func check_strategic() -> void:
	var state = preload("res://scripts/expedition_state.gd").new()
	var launch = preload("res://scripts/expedition/developer_launch.gd")
	state.start(0, preload("res://encounters/expedition_rules.tres"), 19,
		launch.configuration("warzone", 1, -1))
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.resume_data = {"state": state}
	root.add_child(host)
	await process_frame
	check(not host.persistence_enabled, "Development map disables persistence")
	host._developer_grant()
	check(state.salvage >= 50, "Runtime grants are applied to the sandbox state")
	host._developer_advance(false)
	var overview = host.strategic_overview
	check(overview.activity != null and overview._dev_controls.visible, "Development map exposes clock controls during committed spans")
	if overview.activity != null:
		var old_time: float = overview.activity.elapsed
		var stepped: bool = overview.developer_step()
		check(stepped and is_equal_approx(overview.activity.elapsed - old_time, overview.Activity.STEP),
			"Step consumes exactly one authoritative activity slice")
		var paused_time: float = overview.activity.elapsed
		for frame in 8: await process_frame
		check(is_equal_approx(overview.activity.elapsed, paused_time), "Paused activity stays at its current authoritative slice")
		overview.finish_immediately()
	host.free()
	await process_frame
