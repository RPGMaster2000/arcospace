extends SceneTree

const Execution = preload("res://scripts/combat/combat_execution.gd")
const Events = preload("res://scripts/combat/combat_presentation_events.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Board = preload("res://scenes/board_3d.tscn")
const Laser = preload("res://cards/12_laser_burst.tres")
const Adaptive = preload("res://cards/75_adaptive_command.tres")
const Power = preload("res://cards/82_power_siphon.tres")
const Transfer = preload("res://cards/22_energy_siphon.tres")
const Screen = preload("res://cards/147_threat_response.tres")
const Bench = preload("res://scripts/ui/developer_combat_console.gd")
const Build = preload("res://scripts/build_profile.gd")
const CardCatalogue = preload("res://scripts/expedition/faction_doctrines.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)


func state(shields: int, energy := 50) -> Dictionary:
	return {"hull": 35, "hull_capacity": 35, "shields": shields, "energy": energy,
		"materials": 50, "crew": 50, "reactor": 2, "synthesizer": 2, "quarters": 2}


func trace(card: Resource, target: Dictionary, side := "player") -> Array[Dictionary]:
	var stream := Events.new(7, side, card.identity_key(), card.upgrade_level)
	var actor := state(2)
	var reference_actor := actor.duplicate(true)
	var reference_target := target.duplicate(true)
	var observed_rng := RandomNumberGenerator.new()
	var baseline_rng := RandomNumberGenerator.new()
	observed_rng.seed = 4702
	baseline_rng.seed = 4702
	var reference := Execution.resolve(card, false, reference_actor, reference_target, null, baseline_rng)
	var result := Execution.resolve(card, false, actor, target, null, observed_rng, "", false, 0, 1, {}, false, stream)
	check(actor == reference_actor and target == reference_target and observed_rng.state == baseline_rng.state
		and result.hull_damage == reference.hull_damage and reference.presentation == null,
		"Observer preserves reserves, damage report and RNG for %s" % card.identity_key())
	var events := stream.snapshot()
	check(events.is_read_only() and events.all(func(event): return event.is_read_only()),
		"Ordered public event records are read-only")
	for index in events.size():
		check(events[index].index == index and events[index].exchange == 7, "Stable sequence identity")
	return events


func kinds(events: Array[Dictionary]) -> Array:
	return events.map(func(event): return event.kind)


func make_board(shields: int) -> Node:
	var board = Board.instantiate()
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	board.battle_effects.enabled = true
	board.enemy_timer.paused = true
	board.modifier.configure(0)
	board.command_director.settings_override = Vector2i(1, 0)
	board.current_actor = "player"
	board.player_energy = 50
	board.player_hull = 35
	board.enemy_hull = 35
	board.enemy_shields = shields
	var motion = board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate(true)
	motion.settings.enabled = false
	board.refresh_display()
	return board


func run() -> void:
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == OS.get_cmdline_user_args()[0], "Requested backend active")
	Preferences.set_battle_vfx(true)
	var laser := trace(Laser, state(4), "enemy")
	check(kinds(laser) == ["payment", "attack", "shield_absorption", "hull_damage", "condition", "attack", "hull_damage"]
		and laser[2].side == "player" and laser[6].amount == -3, "Laser resolves absorption, overflow and its conditional hit in order")
	var repair := trace(Adaptive.with_upgrade(2), state(20))
	check(kinds(repair) == ["payment", "shield_restore", "resource", "resource", "attack", "shield_absorption"]
		and repair[1].amount == 8 and repair[3].amount == 3 and repair[5].amount == -3,
		"Upgraded reinforcement and both reserve gains precede the new shield-first chip hit")
	var siphon := trace(Power, state(8))
	check(kinds(siphon) == ["payment", "attack", "shield_absorption", "resource"]
		and siphon[0].amount == -14 and siphon[3].amount == 6 and siphon[3].before == 36,
		"Power Siphon records separate payment and same-resource recovery")
	var transfer := trace(Transfer, state(6, 3))
	check(kinds(transfer) == ["payment", "transfer"] and transfer[1].amount == -3
		and transfer[1].recipient_after - transfer[1].recipient_before == 3, "Partial theft has matched endpoints")
	var defender := state(0)
	Execution.Traps.arm(Screen, defender, 4, 1)
	var trapped := trace(Laser, defender)
	check(kinds(trapped).slice(0, 5) == ["payment", "trap_reveal", "shield_restore", "attack", "shield_absorption"],
		"A confirmed Screen reveals and raises shields before the hit")
	var observer := Events.new(9, "enemy", "", 0)
	var armed := Execution.resolve(Screen, false, state(0), state(0), null, null, "", false, 4, 1, {}, false, observer)
	check(armed.armed and observer.snapshot().all(func(event): return event.card.is_empty()), "Private trap arming hides its identity")
	check_catalogue_parity()

	var board := make_board(8)
	board.hand.cards[0] = Power
	var commit_readouts: Array = []
	board.command_resolved.connect(func(events):
		commit_readouts.append([kinds(events), board.player_energy, board._display_snapshot().player.energy]))
	board._act("player", 0, false)
	await process_frame
	check(board.command_director.active and board.player_energy == 50 and board.enemy_shields == 8,
		"Anticipation projects payment without mutating either ship")
	check(board.command_director.toggle_pause(), "Workbench pauses the active beat")
	await process_frame
	check(commit_readouts.is_empty() and board.resolving_card, "Pause retains action ownership")
	board.command_director.skip()
	await board.action_finished
	check(commit_readouts.size() == 1, "Skip releases the single authoritative commit")
	if commit_readouts.size() == 1:
		check(commit_readouts[0] == [["payment", "attack", "shield_absorption", "resource"], 42, 36],
			"Visible reserve waits for the semantic gain while the resolved exchange is committed")
	check(not board.command_director.active and board.player_energy == 42 and board.enemy_shields == 0
		and board.battle_effects.imported_nodes.is_empty() and board._display_snapshot().player.energy == 42,
		"Settlement restores live telemetry and retires the weapon")
	board.queue_free()
	await process_frame

	var cancelled := make_board(8)
	cancelled.hand.cards[0] = Power
	var commits: Array = []
	cancelled.command_resolved.connect(func(events): commits.append(events))
	cancelled._act("player", 0, false)
	await process_frame
	cancelled.checkpoint_exit = true
	cancelled.queue_free()
	for frame in 4: await process_frame
	check(commits.is_empty(), "Scene exit during anticipation leaves the uncommitted checkpoint intact")
	await check_bench_repeat()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Command presentation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_bench_repeat() -> void:
	Build.unlock(Build.DEVELOPER_PIN)
	var bench := Bench.new()
	root.add_child(bench)
	var deadline := Time.get_ticks_msec() + 10000
	while not bench.board.card_input_ready() and Time.get_ticks_msec() < deadline:
		await process_frame
	if not bench.board.card_input_ready():
		check(false, "Bench settles for a repeatable production command")
		bench.queue_free()
		return
	bench.manual.set_pressed(true)
	bench._command_options = Vector2i(0, 3)
	bench.board.command_director.settings_override = bench._command_options
	bench.board.player_crew = 50
	bench.board.enemy_energy = 3
	bench.inject(Transfer.with_upgrade(1), "player", 0)
	await bench._play(false)
	var outcome: Dictionary = bench.board._both_states()
	var transcript := bench._command_log.text
	await bench._repeat_command()
	check(bench.board._both_states() == outcome and bench._command_log.text == transcript
		and not transcript.is_empty(), "Bench replay restores RNG and reproduces the same upgraded exchange")
	bench.queue_free()
	await process_frame


func check_catalogue_parity() -> void:
	for card: Resource in CardCatalogue.card_catalog().values():
		for level in mini(card.max_upgrades, card.upgrade_effects.size()) + 1:
			var variant: Resource = card.with_upgrade(level)
			var actor := state(20)
			var target := state(8, 3)
			var undirected_actor := actor.duplicate(true)
			var undirected_target := target.duplicate(true)
			var rng := RandomNumberGenerator.new()
			var undirected_rng := RandomNumberGenerator.new()
			rng.seed = 4702
			undirected_rng.seed = 4702
			var observer := Events.new(10, "player", variant.identity_key(), level)
			var observed := Execution.resolve(variant, false, actor, target, null, rng, "", false, 0, 1, {}, false, observer)
			var original := Execution.resolve(variant, false, undirected_actor, undirected_target, null, undirected_rng, "", false, 0)
			var same_report := (original == null and observed == null) or (original != null and observed != null
				and original.hull_damage == observed.hull_damage and original.extra_action == observed.extra_action
				and original.armed == observed.armed and original.paid == observed.paid)
			check(actor == undirected_actor and target == undirected_target and rng.state == undirected_rng.state
				and same_report, "Catalogue observer parity for %s upgrade %d" % [variant.identity_key(), level])
