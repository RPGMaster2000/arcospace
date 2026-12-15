extends SceneTree

const Board = preload("res://scenes/board_3d.tscn")
const Field = preload("res://scenes/battlefield_3d.tscn")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const State = preload("res://scripts/combat/ship_combat_state.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Events = preload("res://scripts/combat/combat_presentation_events.gd")
const Coverage = preload("res://scripts/presentation/command_coverage.gd")
const Fixture = preload("res://scripts/ui/semantic_audition.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func live_board() -> Node:
	var board := Board.instantiate()
	board.normal_battlefield = Field
	board.battle_setup = Setup.new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	var motion := board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate()
	motion.settings.enabled = false
	root.add_child(board)
	board.battle_effects.enabled = true
	board.modifier.configure(0, 4702)
	board.command_director.settings_override = Vector2i(0, 3)
	return board


func capture(sample: Dictionary, side: String, ordered: bool) -> Dictionary:
	var board := live_board()
	board.command_director.pilots_enabled = ordered
	var card := Fixture.prepare(board, sample, side, 0)
	var committed: Array = []
	var beats: Array[Dictionary] = []
	var floor_values: Array = []
	board.command_resolved.connect(func(outcome): committed.append(outcome))
	board.command_director.beat_presented.connect(func(event):
		beats.append(event)
		if event.stat in Coverage.STATS:
			var display: Dictionary = board._display_snapshot()
			floor_values.append([display[event.side][event.stat], event.after]))
	check(await board._act(side, 0, false), "%s plays through Board" % sample.id)
	check(committed.size() == 1, "%s settles exactly one command" % sample.id)
	check(not board.command_director.active and board.battle_effects.imported_nodes.is_empty()
		and board.damage_timeline.pending.is_empty(), "%s retires contact and playback state" % sample.id)
	if ordered:
		check(not beats.is_empty(), "%s uses ordered production playback" % sample.id)
		check(floor_values.all(func(pair): return pair[0] == pair[1]), "%s shows each observed value" % sample.id)
	var result := {"state": board._both_states(), "rng": [board.modifier.rng.state, board.hand.rng.state,
		board.enemy_hand.rng.state], "turn": [board.current_actor, board.turn_number, board.winner],
		"hands": [board.hand.cards.map(identity), board.enemy_hand.cards.map(identity)],
		"events": committed[0] if not committed.is_empty() else [], "beats": beats, "card": card}
	board.queue_free()
	await process_frame
	return result


func identity(card: Resource) -> String:
	return card.identity_key() if card != null else ""


func ordered_kinds(events: Array, wanted: Array) -> bool:
	var at := 0
	for event in events:
		if event.kind == wanted[at]:
			at += 1
			if at == wanted.size(): return true
	return false


func observer_contracts() -> void:
	var actor := State.new().snapshot()
	var target := State.new().snapshot()
	actor.reactor = 2
	Execution.Persistent.apply({"kind": "production_jam", "stat": "reactor", "amount": 4}, "enemy-fixture", "Jam", target, actor)
	Execution.Persistent.apply({"kind": "scheduled_gain", "stat": "materials", "amount": 2}, "ally-fixture", "Supply", actor, target)
	var a := actor.duplicate(true)
	var b := target.duplicate(true)
	var observer := Events.new(14, "player", "", 0)
	var expected := Execution.begin_turn(a, b)
	var actual := Execution.begin_turn(actor, target, false, observer)
	check(expected == actual and a == actor and b == target, "Turn observation preserves income and scheduled operations")
	var income := observer.snapshot().filter(func(event): return event.kind == "income" and event.stat == "energy")
	check(income.size() == 1 and income[0].requested == -2 and income[0].amount == 0,
		"Modified income records the requested quantity and actual clamped result")
	check(observer.snapshot().filter(func(event): return event.has("effect_after")).all(func(event):
		return event.is_read_only() and event.effect_before.is_read_only() and event.effect_after.is_read_only()),
		"Published persistent records and their nested values are immutable")
	Execution.Persistent.apply({"kind": "production_guard", "amount": 2}, "guard-fixture", "Guard", target, actor)
	var ending := Events.new(15, "player", "", 0)
	Execution.Persistent.turn_end(actor, target, ending)
	check(ending.snapshot().any(func(event):
		return event.kind == "effect_expired" and event.side == "enemy" and event.source == "guard-fixture"),
		"Expiry records the actual holder and source")
	check(not Coverage.supports({"conditional": {"then": {"hand_tactic": {}}}}),
		"Deferred hand tactics stay with the established card presentation")
	var card := Fixture.Power
	var before := {"player": State.new().snapshot(), "enemy": State.new().snapshot()}
	before.player.energy = 50
	before.enemy.shields = 8
	var exchange := {"before": before, "actor": before.player.duplicate(true), "target": before.enemy.duplicate(true)}
	var proof := Events.new(16, "player", card.identity_key(), 0)
	Execution.resolve(card, false, exchange.actor, exchange.target, null, null, "", false, 0, 1, {}, false, proof)
	check(Coverage.observed(exchange, "player", proof.snapshot()), "A complete trace accounts for the resolved exchange")
	exchange.actor.energy += 1
	check(not Coverage.observed(exchange, "player", proof.snapshot()), "An unobserved write cannot enter ordered playback")


func consecutive_actions() -> void:
	var board := live_board()
	var surge = preload("res://cards/14_energy_surge.tres")
	Fixture.prepare(board, {"card": surge}, "player", 0)
	board.hand.cards[1] = Fixture.Power
	var commits: Array = []
	board.command_resolved.connect(func(outcome): commits.append(outcome))
	check(await board._act("player", 0, false), "Energy Surge completes through ordinary playback")
	check(board.current_actor == "player" and board.player_energy == 53 and not board.command_director.active,
		"Extra action retains the turn and releases its display overlay")
	check(await board._act("player", 1, false), "The next card plays on the same board")
	check(commits.size() == 2 and board.current_actor == "enemy" and board.player_energy == 39
		and board._display_snapshot().player.energy == 39 and board.battle_effects.imported_nodes.is_empty(),
		"Consecutive commands keep costs, turn and cleanup separate")
	board.queue_free()
	await process_frame


func terminal_fallback() -> void:
	var board := live_board()
	Fixture.prepare(board, {"card": Fixture.Power, "target": {"hull": 2, "shields": 0}}, "player", 0)
	var beats: Array = []
	board.command_director.beat_presented.connect(func(event): beats.append(event))
	check(await board._act("player", 0, false), "The lethal ordinary card plays")
	check(board.winner == "player" and board.enemy_hull == 0 and beats.is_empty(),
		"Established terminal playback retains destruction ownership")
	board.queue_free()
	await process_frame


func run() -> void:
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == OS.get_cmdline_user_args()[0], "Requested backend active")
	Preferences.set_battle_vfx(true)
	observer_contracts()
	var expected := {
		"adaptive": ["shield_restore", "resource", "resource"],
		"discharge": ["shield_restore", "resource", "shield_strip"],
		"power": ["attack", "shield_absorption", "resource"],
		"theft": ["payment", "transfer"],
		"fortress-repair": ["repair", "attack"],
		"fortress-field": ["shield_restore", "attack"],
		"reactor": ["production"],
		"sabotage": ["production", "attack", "drain"],
		"jam": ["transfer", "effect_applied"],
		"repair-block": ["effect_spent", "repair"],
		"skill": ["production", "resource"],
		"cargo": ["attack", "shield_absorption", "transfer"],
		"crew": ["payment", "transfer"],
	}
	for i in Fixture.CASES.size():
		var sample: Dictionary = Fixture.CASES[i]
		var side := "enemy" if i % 2 == 1 else "player"
		var plain := await capture(sample, side, false)
		var directed := await capture(sample, side, true)
		for key in ["state", "rng", "turn", "hands", "events"]:
			check(plain[key] == directed[key], "%s keeps %s identical between playback modes" % [sample.id, key])
		check(ordered_kinds(directed.beats, expected[sample.id]), "%s plays its resolved effects in order" % sample.id)
	await consecutive_actions()
	await terminal_fallback()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Semantic choreography: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
