extends SceneTree
const BuildProfile = preload("res://scripts/build_profile.gd")
const PreviewBank = preload("res://scripts/audio/music_preview.gd")
const FIXTURE_ROOT := "user://music_cue_fixture/"
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame
	var music = root.get_node("Music")
	var original: bool = music.enabled
	music.set_preview(false, false)
	BuildProfile.lock()
	music._preview_bank.roots = ["user://nonexistent_music_fixture/"]
	music.play_starmap()
	check(music.current_track == "starsystem", "Star system track selected")
	check(is_equal_approx(db_to_linear(music.player.volume_db - music.BASE_VOLUME_DB), 1.5), "Star system music is fifty percent louder")
	var first_player = music.player
	music.play_starmap()
	check(music.player == first_player, "One persistent audio player")
	music.play_battle()
	check(music.current_track in ["battle1", "battle2", "battle3"], "Battle selects one of three tracks")
	music.play_result(true)
	check(music.current_track == "victory_normal", "Victory replaces battle music")
	music.play_result(false)
	check(music.current_track.is_empty() and not music.player.playing, "Defeat stops battle music")
	for rank in range(3):
		music.play_battle()
		music.play_result(true, rank)
		check(music.current_track == ("victory_normal" if rank == 0 else "victory_special"), "Victory follows enemy tier")
		check(not music.player.playing and music.player.stream == null, "Victory cue is silent without approved music")
	var seen: Dictionary = {}
	for n in range(100):
		music.play_battle()
		seen[music.current_track] = true
	check(seen.size() == 3, "All three battle tracks are selectable")
	for track in music.TRACKS:
		music.play_track(track)
		check(music.current_track == track and not music.player.playing and music.player.stream == null, "Logical cue has no bundled playback: " + track)
		check(not FileAccess.file_exists("res://assets/sound/" + track + ".mp3"), "Placeholder recording absent: " + track)
	music.play_title()
	music.fade_title(0.05)
	await music.fade_tween.finished
	check(music.current_track.is_empty() and not music.player.playing, "Title fade stops at silence")
	music.play_title()
	music.fade_title(0.05)
	music.play_ship_selection()
	await create_timer(0.15).timeout
	check(music.current_track == "shipselect" and not music.player.playing and music.player.stream == null and music.player.volume_db == music.BASE_VOLUME_DB, "Old title fade cannot stop the next track")
	var script = load("res://scripts/ui/settings_button.gd")
	var first = script.new()
	var second = script.new()
	root.add_child(first)
	root.add_child(second)
	music.set_enabled(false)
	check(not first.menu.music_toggle.button_pressed and not second.menu.music_toggle.button_pressed, "Both controls reflect mute")
	first.menu.music_toggle.button_pressed = true
	check(music.enabled and first.menu.music_toggle.button_pressed and second.menu.music_toggle.button_pressed, "Toggle synchronizes both controls")
	music.play_starmap()
	check(music.enabled and music.current_track == "starsystem", "Music returns to exploration")
	# Exercise real two-player interruption with the existing silent Ogg fixture,
	# not unapproved stock recordings. The fixture never ships.
	music.play_track("", true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT))
	var silence := FileAccess.get_file_as_bytes("res://tests/fixtures/music_preview/silence.ogg")
	var fixture_paths: Array[String] = []
	for context in ["title", "starsystem", "space"]:
		for id in PreviewBank.POOLS[context]:
			var path: String = FIXTURE_ROOT + id + ".ogg"
			fixture_paths.append(path)
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(silence)
	BuildProfile.unlock(BuildProfile.DEVELOPER_PIN)
	check(music.set_preview(true, false) == OK, "Enable fixture preview")
	music._preview_bank.roots = [FIXTURE_ROOT]
	music.play_starmap()
	music.crossfade_to("title", 0.30)
	check(music.current_track == "title" and music.player.playing and music.outgoing.playing, "Crossfade overlaps both active tracks")
	music.fade_tween.custom_step(0.04)
	var interrupted_player: AudioStreamPlayer = music.outgoing
	var interrupted_gain: float = interrupted_player.volume_db
	music.play_battle(0.1)
	check(music.current_track in music.BATTLE_TRACKS and music.outgoing == interrupted_player,
		"Battle handoff reuses the two existing voices")
	check(is_equal_approx(music.outgoing.volume_db, interrupted_gain),
		"An interrupted crossfade preserves the previous voice's current gain")
	music.set_enabled(false)
	check(music.player.stream_paused and music.outgoing.stream_paused, "Mute applies to both sides of the crossfade")
	music.set_enabled(true)
	music.play_result(true)
	check(music.current_track == "victory_normal" and not music.outgoing.playing and music.player.stream == null and music.outgoing.stream == null, "An immediate cue cancels the previous fade and releases its track")
	music.set_preview(false, false)
	BuildProfile.lock()
	music.play_track("", true)
	for path in fixture_paths: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT))
	music.set_enabled(original)
	first.queue_free()
	second.queue_free()
	print("Music: %d failures" % failures)
	quit(1 if failures else 0)
