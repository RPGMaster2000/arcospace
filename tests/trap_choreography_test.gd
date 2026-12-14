extends SceneTree

const Board = preload("res://scenes/board_3d.tscn")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Events = preload("res://scripts/combat/combat_presentation_events.gd")
const Fixture = preload("res://scripts/ui/trap_audition.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Shot = preload("res://cards/13_plasma_strike.tres")

var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(label)


func first(events: Array[Dictionary], kind: String, from_trap := false) -> int:
	return events.find_custom(func(event): return event.kind == kind and (not from_trap or event.has("trap")))


func trace(card: Resource, trap: Resource, side: String, legacy: bool, discard: bool) -> Array[Dictionary]:
	var actor := Ship.new().snapshot()
	var target := Ship.new().snapshot()
	actor.merge({"materials": 30, "energy": 30, "crew": 30}, true)
	target.shields = Fixture.SHIELDS.get(trap.effects.trap.kind, 10)
	Execution.Traps.arm(trap, target, Fixture.TRAP_SLOT, 1)
	if legacy:
		target.armed_trap.erase("strike")
		target.armed_trap.amount = Execution.Traps.PREVIOUS_AMOUNTS[trap.effects.trap.kind]
	var base_actor := actor.duplicate(true)
	var base_target := target.duplicate(true)
	var plain := RandomNumberGenerator.new()
	var traced := RandomNumberGenerator.new()
	plain.seed = 4702
	traced.seed = plain.seed
	var recorder := Events.new(24, side, card.identity_key(), card.upgrade_level)
	var reference := Execution.resolve(card, discard, base_actor, base_target, null, plain, "", false, 0)
	var outcome := Execution.resolve(card, discard, actor, target, null, traced, "", false, 0, 1, {}, false, recorder)
	var label: String = "%s +%d (%s)" % [trap.effects.trap.kind, trap.upgrade_level, side]
	check(outcome != null and reference != null and outcome.hull_damage == reference.hull_damage
		and actor == base_actor and target == base_target and traced.state == plain.state, label + " observer parity")
	var events := recorder.snapshot()
	var reveals := events.filter(func(event): return event.kind == "trap_reveal")
	check(reveals.size() == 1 and reveals[0].card == trap.identity_key()
		and reveals[0].upgrade == trap.upgrade_level and reveals[0].side != side,
		label + " exactly one confirmed reveal")
	check(events.all(func(event): return not event.has("trap") or event.source_side != side),
		label + " trap effects belong to the defender")
	return events


func catalogue() -> void:
	for trap: Resource in Fixture.TRAPS:
		var kind: String = trap.effects.trap.kind
		var card := Fixture.fixture(trap)
		for side in ["player", "enemy"]:
			for level in trap.max_upgrades + 1:
				var events := trace(card, trap.with_upgrade(level), side, false, kind == "salvage")
				var reveal := first(events, "trap_reveal")
				var return_shot := first(events, "attack", true)
				check(reveal >= 0 and return_shot > reveal, kind + " reveal precedes retaliation")
				match kind:
					"screen":
						check(first(events, "shield_strip") < reveal and first(events, "shield_restore", true) < first(events, "attack"),
							"Screen restores between shield stripping and launch")
					"plating":
						check(first(events, "shield_absorption") < reveal and first(events, "armor_prevention") > reveal,
							"Plating follows absorption")
						if level == 0:
							check(first(events, "hull_damage") > first(events, "armor_prevention")
								and first(events, "hull_damage") < return_shot, "Plating shows the remaining Hull loss before retaliation")
					"salvo", "reflect":
						check(first(events, "shield_absorption") < reveal, kind + " follows actual absorption")
					"emergency":
						check(first(events, "shield_absorption") < reveal and first(events, "shield_restore", true) > return_shot,
							"Emergency restores after retaliation")
					"pursuit":
						check(first(events, "shield_restore") < reveal and first(events, "shield_strip", true) < return_shot,
							"Pursuit follows Defense, strips and then retaliates")
					"reserve", "salvage", "reclaim", "absorb":
						var gain := first(events, "resource", true)
						check(gain > reveal and gain < return_shot and events[gain].amount > 0, kind + " gain is resolved before return fire")
					"agent":
						check(first(events, "theft_prevention") > reveal and first(events, "transfer") == -1,
							"Agent interrupts theft before any transfer")
					"counter":
						var blocks := events.filter(func(event): return event.kind == "disruption_prevention")
						check(blocks.size() == 2 and blocks[0].stat == "reactor" and blocks[1].stat == "energy"
							and blocks[1].remaining_budget < blocks[0].remaining_budget, "Counter spends its prevention budget in order")
			var legacy := trace(card, trap, side, true, kind in ["reserve", "salvage"])
			if kind == "emergency":
				check(first(legacy, "resource", true) >= 0 and first(legacy, "shield_restore", true) == -1,
					"Legacy Emergency gains Crew")
			if kind == "agent":
				var transfer := first(legacy, "transfer", true)
				check(transfer >= 0 and legacy[transfer].stat == "crew"
					and legacy[transfer].recipient_after - legacy[transfer].recipient_before == -legacy[transfer].amount,
					"Legacy Agent transfers only the intercepted Crew gain")
			if kind in ["salvo", "pursuit", "reflect"]:
				check(first(legacy, "attack", true) > first(legacy, "trap_reveal"), kind + " legacy strike")
			else:
				check(first(legacy, "attack", true) == -1, kind + " legacy utility never launches phantom ordnance")


func overdrive() -> void:
	var actor := Ship.new().snapshot()
	var target := Ship.new().snapshot()
	var trap: Resource = Fixture.TRAPS[9]
	Execution.Traps.arm(trap, target, Fixture.TRAP_SLOT, 1)
	var plain_actor := actor.duplicate(true)
	var plain_target := target.duplicate(true)
	var observer := Events.new(25, "player", "", 0)
	var plain := Execution.resolve_overdrive(false, 12, plain_actor, plain_target, false)
	var traced := Execution.resolve_overdrive(false, 12, actor, target, false, observer)
	var events := observer.snapshot()
	check(plain == traced and actor == plain_actor and target == plain_target, "Overdrive trap observation preserves resolved state")
	check(first(events, "shield_absorption") < first(events, "trap_reveal")
		and first(events, "attack", true) > first(events, "trap_reveal"),
		"Overdrive uses the same absorption and reflection boundaries")


func make_board() -> Node:
	var board := Board.instantiate()
	board.get_node("BattleEffects").enabled = false
	var motion := board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate()
	motion.settings.enabled = false
	root.add_child(board)
	board.battle_effects.enabled = true
	board.modifier.configure(0, 4702)
	board.enemy_timer.paused = true
	board.command_director.settings_override = Vector2i(0, 3)
	return board


func live_case(index: int, holder: String, condition := 0, skip := false, pacing := Vector2i(0, 3)) -> void:
	var trap: Resource = Fixture.TRAPS[index]
	var kind: String = trap.effects.trap.kind
	var card := Shot if condition == 4 else Fixture.fixture(trap)
	var board := make_board()
	board.command_director.settings_override = pacing
	Fixture.install(board, trap, holder, card, false, condition)
	var actor := "enemy" if holder == "player" else "player"
	var beats: Array[Dictionary] = []
	var commits: Array = []
	var resolved_before: Dictionary = board._both_states()
	var held_until_commit := [true]
	var refill_rng: int = (board.hand if holder == "player" else board.enemy_hand).rng.state
	board.command_director.beat_presented.connect(func(event):
		beats.append(event)
		held_until_commit[0] = held_until_commit[0] and board._both_states() == resolved_before \
			and board.resolving_card and board.winner.is_empty())
	board.command_resolved.connect(func(outcome): commits.append(outcome))
	board._act(actor, Fixture.TRIGGER_SLOT, kind in ["reserve", "salvage"])
	if skip:
		await process_frame
		check(board.command_director.toggle_pause(), "Trap beat pauses with the action held")
		await process_frame
		check(commits.is_empty() and board.resolving_card, "The paused trap has not committed")
		board.command_director.skip()
	if board.resolving_card: await board.action_finished
	check(held_until_commit[0] and commits.size() == 1 and not beats.is_empty()
		and first(beats, "trap_reveal") >= 0, kind + " ordered production playback commits once")
	check(not board.command_director.active and board.battle_effects.imported_nodes.is_empty()
		and board.get_node_or_null("TrapPresentation") == null, kind + " retires temporary effects")
	if condition == 4:
		check(board.player_hull == 0 and board.enemy_hull == 0 and board.winner == "draw",
			"A visually hit defender can deliver its authoritative lethal retaliation before the result")
		check((board.hand if holder == "player" else board.enemy_hand).rng.state == refill_rng,
			"The dying defender did not draw a replacement")
	elif condition == 3:
		check(board.winner == holder and board.get(actor + "_hull") == 0 and board.get(holder + "_hull") > 0,
			"Terminal retaliation defeats only the original attacker")
	else:
		check(Execution.Traps.occupied(board.ship_snapshot(holder)) == -1, kind + " trap consumed")
	if condition == 1:
		var repair := first(beats, "shield_restore", true)
		check(repair >= 0 and beats[repair].amount == 0 and repair < first(beats, "attack"),
			"A suppressed Screen announces its actual zero restoration before contact")
	board.queue_free()
	await process_frame


func cancel_at_reveal() -> void:
	var board := make_board()
	board.command_director.settings_override = Vector2i(1, 0)
	var trap: Resource = Fixture.TRAPS[0]
	Fixture.install(board, trap, "enemy", Fixture.fixture(trap))
	var commits: Array = []
	board.command_resolved.connect(func(outcome): commits.append(outcome))
	board._act("player", Fixture.TRIGGER_SLOT, false)
	var deadline := Time.get_ticks_msec() + 5000
	var face: Control
	while Time.get_ticks_msec() < deadline:
		face = board.get_node_or_null("TrapPresentation")
		if is_instance_valid(face) and face.stage == "revealed": break
		await process_frame
	check(is_instance_valid(face) and face.stage == "revealed", "Cancellation fixture reaches the confirmed reveal")
	board.checkpoint_exit = true
	board.queue_free()
	for frame in 4: await process_frame
	check(commits.is_empty() and not is_instance_valid(face) and not is_instance_valid(board),
		"Scene exit at reveal retires the face and leaves the checkpoint uncommitted")


func screen_saves_defender() -> void:
	var board := make_board()
	var trap: Resource = Fixture.TRAPS[0]
	Fixture.install(board, trap, "enemy", Fixture.fixture(trap))
	board.enemy_hull = 2
	var beats: Array[Dictionary] = []
	board.command_director.beat_presented.connect(func(event): beats.append(event))
	await board._act("player", Fixture.TRIGGER_SLOT, false)
	check(board.enemy_hull == 2 and board.winner.is_empty() and first(beats, "hull_damage") == -1,
		"Screen protects the critically damaged defender after Breach Charge strips its original field")
	check(first(beats, "shield_restore", true) < first(beats, "shield_absorption"),
		"The replacement field visibly intercepts the otherwise lethal hit")
	board.queue_free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == OS.get_cmdline_user_args()[0], "Requested backend active")
	Preferences.set_battle_vfx(true)
	catalogue()
	overdrive()
	for index in Fixture.TRAPS.size():
		await live_case(index, "enemy" if index % 2 == 0 else "player", 0, index == 0)
	await live_case(2, "enemy", 4)
	await live_case(2, "player", 4)
	await live_case(2, "enemy", 3, false, Vector2i(1, 2))
	await screen_saves_defender()
	Preferences.set_ui_motion(0)
	await live_case(0, "enemy", 1, false, Vector2i(2, 1))
	Preferences.set_ui_motion(2)
	await cancel_at_reveal()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Trap choreography: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
