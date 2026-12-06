extends SceneTree
## Record a continuous real Board sequence with fixed cards and input.
## Use Movie Maker at a fixed frame rate to compare exact authoritative outcomes.
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Board = preload("res://scenes/board_3d.tscn")
const ACTIONS := [
	["player", "12_laser_burst"],
	["enemy", "12_laser_burst"],
	["player", "28_breach_charge"],
	["enemy", "02_shield_array"],
	["player", "101_precision_boarding"],
	["enemy", "14_energy_surge"],
	["enemy", "16_missile_team"],
	["player", "03_hull_patch"],
	["enemy", "12_laser_burst"],
	["player", "27_missile_barrage"],
]


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Preferences.set_skip_cinematics(true)
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": 0, "enemy_ship": 0, "modifier": 0}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	root.add_child(board)
	current_scene = board
	board.hand.rng.seed = 6127
	board.enemy_hand.rng.seed = 6129
	board.enemy_timer.stop()
	board.player_hull = 31
	board.player_shields = 4
	board.enemy_hull = 14
	board.enemy_shields = 8
	for side in ["player", "enemy"]:
		var ship: Dictionary = board.ship_snapshot(side)
		for family in ["materials", "energy", "crew"]: ship[family] = 50
		board.apply_ship_snapshot(side, ship)
	board.refresh_display()
	var music := root.get_node("Music")
	music.set_enabled(false)
	await create_timer(0.7).timeout
	for action in ACTIONS:
		var side: String = action[0]
		if not board.winner.is_empty(): break
		if side != board.current_actor:
			push_error("Recording reached an unexpected turn")
			quit(1)
			return
		var hand = board.hand if side == "player" else board.enemy_hand
		hand.cards[0] = load("res://cards/" + action[1] + ".tres")
		board.refresh_display()
		var start := Engine.get_process_frames()
		if not await board._act(side, 0, false):
			push_error("Recording action rejected: " + action[1])
			quit(1)
			return
		board.enemy_timer.stop()
		print("CAPTURE ", action[1], " frames=", Engine.get_process_frames() - start,
			" hull=", board.player_hull, "/", board.enemy_hull,
			" shields=", board.player_shields, "/", board.enemy_shields)
		await create_timer(0.20).timeout
	await create_timer(0.85).timeout
	print("CAPTURE WINNER ", board.winner)
	board.queue_free()
	await process_frame
	quit()
