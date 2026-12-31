extends SceneTree
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void:
	# This regression exercises the retained exploration mode.
	var regression_rules: Resource = preload("res://encounters/expedition_rules.tres")
	regression_rules.game_mode = "exploration"
	call_deferred("run")
func run() -> void:
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	root.add_child(host)
	current_scene = host
	host._remove_battle()
	host.state.active_battle = -1
	var music = root.get_node("Music")
	music.set_preview(false, false)
	for rank in [0, 1, 2]:
		var expected: String = "victory_normal" if rank == 0 else "victory_special"
		host.state.start_upgrade_event(2)
		music.play_result(true, rank)
		check(music.player.stream == null and not music.player.playing, "Pending victory uses silent result cue")
		var original_stream := AudioStreamOggVorbis.load_from_buffer(FileAccess.get_file_as_bytes(
			"res://tests/fixtures/music_preview/silence.ogg"))
		check(original_stream != null, "Silent victory fixture decodes")
		if original_stream != null:
			music.player.stream = original_stream
			music.player.play(0.0)
		host.show_system()
		check(host.view_kind == "outcome" and music.current_track == expected and music.player.stream == original_stream, "Victory survives entering upgrades")
		var candidate: Resource = host.state.upgrade_candidates()[0]
		host._upgrade(candidate.identity_key())
		check(music.current_track == expected and music.player.stream == original_stream, "Victory survives card upgrade without restarting")
		if host.state.pending_choice == "battle_reward":
			host.state.choose_battle_reward(false)
		while host.state.pending_choice == "upgrade":
			host._upgrade(host.state.upgrade_candidates()[0].identity_key())
		check(music.current_track == expected, "Victory continues through reward confirmation")
		host.show_system()
		check(music.current_track == "starsystem" and music.player.stream == null, "Map cue starts only on returning after upgrades and releases fixture")
	host.queue_free()
	await process_frame
	print("Victory upgrade music: %d failures" % failures)
	quit(1 if failures else 0)
