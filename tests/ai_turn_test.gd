extends SceneTree
const Library = preload("res://scripts/cards/card_library.gd")
const BoardScene = preload("res://scenes/board.tscn")
var failures: int = 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func _tactical_priorities() -> void:
	var ai := preload("res://scripts/enemy_ai.gd").new()
	var sentinel = preload("res://ships/enemy/sentinel.tres")
	ai.tactical_weights = sentinel.tactical_weights.duplicate()
	ai.tactical_variation = 0.0
	ai.hull_capacity = sentinel.hull_capacity
	check(ai._shield_delta(14, 20) == 3.0, "Crossing the reserve discounts only the four excess points")
	check(ai._shield_delta(32, 24) == -8.0, "Protection spent above the reserve keeps its full cost")
	var actor := preload("res://scripts/combat/ship_combat_state.gd").new().snapshot()
	var target := actor.duplicate(true)
	var recharge = preload("res://cards/10_shield_recharge.tres")
	var laser = preload("res://cards/12_laser_burst.tres")
	var reactor = preload("res://cards/11_reactor_upgrade.tres")
	var factory = preload("res://cards/04_synthesizer_upgrade.tres")
	actor.shields = 0
	check(ai.choose([recharge, laser], actor, target).slot == 0, "Sentinel keeps defensive doctrine while exposed")
	actor.shields = 32
	check(ai.choose([recharge, laser], actor, target).slot == 1, "A protected Sentinel takes the attack instead of stacking a third screen")
	actor.shields = 0
	check(ai.choose([recharge, factory], actor, target, {"kind": 3, "active": true}).slot == 1,
		"Restoration suppressed by a flare cannot outrank a productive order")
	var storm := {"kind": 2, "active": true, "ion_factor": 0.5}
	check(ai.choose([reactor, factory], actor, target, storm).slot == 1,
		"A halved +1 reactor rounds to zero, leaving the other production upgrade preferable")
	storm.ion_factor = 2.0
	check(ai.choose([factory, reactor], actor, target, storm).slot == 1, "Amplification changes the nonlethal ranking")
	target.hull = 3
	target.shields = 0
	check(ai.choose([recharge, laser], actor, target).slot == 1, "Guaranteed lethal still precedes all defensive priorities")
	ai.free()


func run() -> void:
	_tactical_priorities()
	var board = BoardScene.instantiate()
	board.get_node("BattleEffects").enabled = false
	board.get_node("CardMotion").settings.enabled = false
	board.get_node("EnemyHand").starting_hand.assign([Library.CARDS[11]])
	root.add_child(board)
	check(board.player_energy == 18 and board.enemy_energy == 16, "Opening income only belongs to player")
	board.hand.cards[0] = Library.CARDS[13]
	board._on_card_pressed(0)
	check(board.current_actor == "player" and board.player_energy == 21, "Player play-again must not grant income")
	board.hand.cards[0] = Library.CARDS[0]
	board._on_card_pressed(0)
	check(board.current_actor == "enemy" and board.enemy_energy == 18, "Normal play must begin enemy turn with income")
	var hand_before: Array = board.hand.cards.duplicate()
	var before: Dictionary = board.ship_snapshot("player")
	board._discard_card(0)
	board._on_card_pressed(1)
	check(board.hand.cards == hand_before and board.ship_snapshot("player") == before, "Player input must be blocked during AI turn")
	# Force a single legal enemy choice, then let the actual scene Timer fire.
	board.enemy_hand.cards.assign([Library.CARDS[11]])
	board.enemy_timer.start(0.01)
	await create_timer(0.06).timeout
	check(board.current_actor == "player", "Timer must trigger enemy play and return control")
	check(board.player_shields == 8, "Enemy Laser Burst must damage player shields")
	check(board.enemy_energy == 12 and board.player_energy == 23, "AI pays once; next player turn grants income once")
	check(board.enemy_hand.cards.size() == 1, "AI must replace its used card")
	# Enemy extra action stays on the same turn with no repeated income.
	board._begin_turn("enemy")
	board.enemy_timer.stop()
	board.enemy_hand.cards.assign([Library.CARDS[13]])
	var energy: int = board.enemy_energy
	board._on_enemy_timeout()
	check(board.current_actor == "enemy" and board.enemy_energy == energy + 3, "AI play-again must retain control without income")
	check(not board.enemy_timer.is_stopped(), "AI extra action must schedule a new think delay")
	board.enemy_timer.stop()
	# No affordable cards: discard, with refund only, then return control.
	board.enemy_hand.cards.assign([Library.CARDS[19]])
	board.enemy_materials = 0
	board.enemy_energy = 0
	board.enemy_crew = 0
	var player_before: Dictionary = board.ship_snapshot("player")
	board.MatchRules.income(player_before)
	board._on_enemy_timeout()
	check(board.current_actor == "player" and board.enemy_crew == 3, "AI must discard when unable to afford any card")
	check(board.ship_snapshot("player") == player_before, "AI discard must not execute Torpedo Salvo")
	# Winning piercing attack must beat an otherwise tempting production upgrade.
	board.player_hull = 5
	board.player_shields = 100
	board.enemy_energy = 20
	board.enemy_materials = 20
	board.enemy_hand.cards.assign([Library.CARDS[3], Library.CARDS[20]])
	board._begin_turn("enemy")
	board.enemy_timer.stop()
	board._on_enemy_timeout()
	check(board.winner == "enemy" and board.player_hull == 0, "AI must select a winning piercing attack")
	check(board.enemy_timer.is_stopped(), "Victory must stop AI scheduling")
	check(board.get_node(board.card_slots[0]).get_node("DiscardButton").disabled, "Victory must disable discard")
	board.free()
	# Neither resource accumulation nor repairing to 50 Hull wins.
	for mode in ["resource", "hull"]:
		board = BoardScene.instantiate()
		board.get_node("BattleEffects").enabled = false
		board.get_node("CardMotion").settings.enabled = false
		root.add_child(board)
		if mode == "resource":
			board.player_materials = 99
			board.player_energy = 100
			board.player_crew = 100
			board.hand.cards[0] = Library.CARDS[0]
			board._discard_card(0)
		else:
			board.player_hull = 45
			board.hand.cards[0] = Library.CARDS[2]
			board._on_card_pressed(0)
		if mode == "resource":
			check(board.winner.is_empty() and board.current_actor == "enemy", "100/100/100 resources do not win")
		else:
			check(board.player_hull == 50 and board.winner.is_empty(), "Hull repair to 50 does not win")
		board.free()
	print("AI turn checks: %d failures" % failures)
	quit(1 if failures else 0)
