extends SceneTree
var failures: int = 0
var checks: int = 0
var music: Node
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void:
	call_deferred("run")
func make_board(enemy_index: int = 0) -> Node:
	var board = load("res://scenes/board_3d.tscn").instantiate()
	board.setup_settings = {"player_ship":0,"enemy_ship":enemy_index,"modifier":0}
	board.get_node("BattleEffects").enabled = false
	board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
	board.get_node("CardMotion").settings.enabled = false
	board.get_node("ModifierDisplay").cinematic_enabled = false
	root.add_child(board)
	return board
func run() -> void:
	await process_frame
	music = root.get_node("Music")
	var was_enabled: bool = music.enabled
	music.set_preview(false, false)
	preload("res://scripts/build_profile.gd").lock()
	music.set_enabled(true)
	for method in ["destruction","systems"]:
		var board = make_board()
		check(music.current_track in ["battle1","battle2","battle3"], "Battle music starts normally")
		board.resolving_card = true
		board.battle_effects.busy = true
		if method == "destruction": board.enemy_hull = 0
		else:
			board.enemy_quarters = 0
			board.enemy_reactor = 0
			board._sync_systems_failure()
			board.systems_failure.remaining.enemy = 0
		check(board._check_winner(), "Real win detected")
		board._record_result()
		board.refresh_display()
		check(board.result_recorded and not board.get_node("MatchResult").visible, "Rewards record while final animation is running")
		check(not board.result_music_started and (music.current_track.is_empty() if method == "destruction" else music.current_track in ["battle1","battle2","battle3"]), "Lethal hit stops music immediately; systems result retains existing timing")
		await create_timer(0.15).timeout
		board.battle_effects.busy = false
		board._record_result()
		board.refresh_display()
		check(not board.result_music_started, "Card animation still holds result music")
		board.resolving_card = false
		board._record_result()
		board.refresh_display()
		check(board.get_node("MatchResult").visible and board.result_music_started and music.current_track == "victory_normal", "Victory starts on result reveal")
		check(music.player.stream == null and not music.player.playing, "Victory cue is deliberately silent")
		check(music.outgoing == null or music.outgoing.stream == null, "Result releases all previous voices")
		# Supply a test-only silent one-shot to exercise the existing playback
		# ownership and completion behavior without a runtime soundtrack.
		var fixture := AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(
			"res://tests/fixtures/music_preview/silence.ogg"))
		check(fixture != null and not fixture.loop, "Silent victory test fixture is a one-shot")
		if fixture != null:
			music.player.stream = fixture
			music.player.play(0.0)
			check(music.player.get_playback_position() < 0.1, "Fixture begins at zero")
			var deadline := Time.get_ticks_msec() + 1500
			var position: float = music.player.get_playback_position()
			while position <= 0.1 and Time.get_ticks_msec() < deadline:
				await create_timer(0.025).timeout
				position = music.player.get_playback_position()
			check(position > 0.1, "Fixture playback advances with the audio mixer")
			for n in range(5): board.refresh_display()
			music.play_result(true)
			check(board.result_music_started and music.current_track == "victory_normal"
				and music.player.stream == fixture and music.player.get_playback_position() >= position - 0.05,
				"Repeated refresh/result request does not restart the one-shot")
			music.player.stop()
			music._finished()
			check(not music.player.playing, "Finished victory cue never loops")
			music.player.stream = null
		board.queue_free()
		await process_frame
	for enemy_index in range(preload("res://scripts/ships/ship_library.gd").ENEMIES.size()):
		var ranked = make_board(enemy_index)
		ranked.enemy_hull = 0
		ranked._check_winner()
		ranked._record_result()
		ranked.refresh_display()
		var expected: String = "victory_normal" if ranked.enemy_ship_data.enemy_rank == 0 else "victory_special"
		check(music.current_track == expected, "Real ship defeat selects cue for " + ranked.enemy_ship_data.ship_name)
		ranked.queue_free()
		await process_frame
	var escape = make_board()
	escape.ftl.charge = escape.ftl.charge_target
	escape._warp_out()
	check(escape.escaped_by_ftl and escape.result_music_started and music.current_track == "victory_normal" and music.player.stream == null and not music.player.playing, "EMP victory selects the tier-based silent cue")
	escape.queue_free()
	await process_frame
	for outcome in ["enemy","draw"]:
		var board = make_board()
		board.winner = outcome
		board._record_result()
		board.refresh_display()
		check(board.result_music_started and music.current_track.is_empty() and not music.player.playing, "Loss/draw stop battle music without victory")
		board.queue_free()
		await process_frame
	music.set_enabled(false)
	var muted = make_board()
	muted.enemy_hull = 0
	muted._check_winner()
	muted._record_result()
	muted.refresh_display()
	check(music.current_track == "victory_normal" and not music.enabled and music.player.stream == null, "Muted wins respect the shared setting")
	await create_timer(0.15).timeout
	music.set_enabled(true)
	check(music.enabled and music.current_track == "victory_normal" and music.player.stream == null and not music.player.playing, "Unmuting retains the logical result without a recording")
	muted.queue_free()
	await process_frame
	music.play_starmap()
	check(music.current_track == "starsystem" and music.player.stream == null and not music.player.playing, "Returning to map resumes the exploration cue")
	music.set_enabled(was_enabled)
	print("Victory music: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
