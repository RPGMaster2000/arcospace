extends SceneTree
const BuildProfile = preload("res://scripts/build_profile.gd")
const PreviewBank = preload("res://scripts/audio/music_preview.gd")
var failures := 0
var checks := 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var music = root.get_node("Music")
	var original := music.enabled as bool
	var original_volume := music.volume as float
	music.set_enabled(true)
	const FIXTURE_ROOT := "user://music_preview_fixture/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT))
	var silence := FileAccess.get_file_as_bytes("res://tests/fixtures/music_preview/silence.ogg")
	var installed := "--installed-music-preview" in OS.get_cmdline_user_args()
	var fixture_paths := []
	for pool in PreviewBank.POOLS.values():
		for id in pool:
			var path: String = FIXTURE_ROOT + id + ".ogg"
			fixture_paths.append(path)
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(silence)
	# Normal/locked playback must work without the old audition flag.
	BuildProfile.lock()
	music.set_preview(false, false)
	check(music.set_preview(true, false) == ERR_UNAUTHORIZED, "Only separate boss audition requires developer access")
	if not installed:
		music._preview_bank.roots = [FIXTURE_ROOT]
	music.play_track("title", true)
	check(music.preview_take == "alkakrab_01" and music.player.stream is AudioStreamOggVorbis and music.player.stream.loop, "Locked title selects its looping OGG")
	var title_voice = music.player
	var title_stream = music.player.stream
	music.play_ship_selection()
	check(music.current_track == "shipselect" and music.current_context == "title" and music.preview_take == "alkakrab_01", "Drydock retains the title preview context")
	check(music.player == title_voice and music.player.stream == title_stream and music.player.playing and music.fade_tween == null, "Drydock continues the same voice without a fade or reload")
	music.play_ship_selection()
	check(music.player.stream == title_stream, "Repeated selection-ready requests do not reload title music")
	music.play_title()
	check(music.current_track == "title" and music.player.stream == title_stream, "Returning to title keeps the opening music")
	music.play_track("shipselect", true)
	check(music.preview_take == "alkakrab_01" and music.player.stream.loop, "Direct drydock cue uses the looping title pool")
	music._preview_bank.last_take.erase("starsystem")
	music.play_track("starsystem", true)
	check(music.preview_take == "alkakrab_02", "First Starfront take plays")
	var first = music.player.stream
	music.play_starmap()
	check(music.player.stream == first, "Same map request leaves music playing")
	var seen := {}
	for i in range(4):
		seen[music.preview_take] = true
		music._finished()
	check(seen.size() == 4 and music.preview_take == "alkakrab_02", "Map rotates all four without repeats")
	music.crossfade_to("starsystem", 0.1, true)
	check(music.preview_take == "alkakrab_03" and music.outgoing.playing and music.player.playing, "Map rotation crossfades")
	music.set_enabled(false)
	check(music.player.stream_paused and music.outgoing.stream_paused, "Mute pauses both preview voices")
	music.set_enabled(true)
	await create_timer(0.16).timeout
	# Drive the actual near-end path using a seek rather than waiting minutes.
	var prior_take: String = music.preview_take
	music.player.seek(music.player.stream.get_length() - 0.8)
	for frame in 4: await process_frame
	music._process(0.2)
	check(music.preview_take != prior_take and music.player.playing, "Near-end playback advances the rotation automatically")
	var last_map_take: String = music.preview_take
	var persisted := ConfigFile.new()
	persisted.load(music.SETTINGS_PATH)
	check(persisted.get_value("music", "starfront_last_take", "") == last_map_take, "Successful map take is saved for the next app launch")
	music.play_result(true)
	music._preview_bank = music._new_preview_bank()
	music._preview_bank.roots = [FIXTURE_ROOT]
	music.play_starmap()
	var pool: Array = PreviewBank.POOLS.starsystem
	check(music.preview_take == pool[(pool.find(last_map_take) + 1) % pool.size()], "Recreated bank resumes the next map take on entry")
	music.play_battle(0.0, "space")
	check(music.preview_take == "torone_action_01", "Space uses action 1")
	music.play_battle(0.0, "space")
	check(music.preview_take == "torone_action_02", "Space uses action 2 next")
	music.play_battle(0.0, "ground")
	check(music.preview_take == "zhanko_rescue" and not music.player.stream.loop, "Ground uses full score with natural ending")
	music.play_battle(0.0, "mothership")
	check(music.preview_take in PreviewBank.POOLS.space and music.player.stream.loop, "Locked mothership uses cleared action loop")
	BuildProfile.unlock(BuildProfile.DEVELOPER_PIN)
	check(music.set_preview(true, false) == OK, "Developer can enable separate boss audition")
	check(music.preview_take == "torone_boss" and music.player.stream.loop, "Owner audition uses separate boss loop")
	BuildProfile.lock()
	music.refresh_preview_access()
	check(music.preview_take in PreviewBank.POOLS.space and music.player.playing, "Relock immediately replaces the restricted boss track")
	BuildProfile.unlock(BuildProfile.DEVELOPER_PIN)
	music.refresh_preview_access()
	music.play_result(true, 1)
	check(music.preview_take.is_empty() and music.current_track == "victory_special" and music.player.stream == null and not music.player.playing, "Existing victory cue timing preserved without recording")
	music.play_result(false)
	check(music.current_track.is_empty() and not music.player.playing, "Defeat silence preserved")
	music.play_starmap()
	check(not music.preview_take.is_empty(), "Map resumes private rotation")
	# Show and use real Settings control, not a separate debug-only UI.
	var settings = preload("res://scripts/ui/settings_menu.gd").new()
	root.add_child(settings)
	check(settings._music_preview_toggle.visible and settings._music_preview_toggle.button_pressed, "Shared Settings shows the enabled preview")
	music.crossfade_to("title", 1.0, true)
	check(music.outgoing.stream is AudioStreamOggVorbis, "Private outgoing voice exists")
	BuildProfile.lock()
	settings._refresh_developer_controls()
	check(not settings._music_preview_toggle.visible and not music.preview_active(), "Relock hides preview and revokes access")
	check(music.preview_take == "alkakrab_01" and music.player.playing and music.outgoing.stream == null, "Relock preserves standard title playback")
	BuildProfile.unlock(BuildProfile.DEVELOPER_PIN)
	music.set_preview(false, false)
	music.set_preview(true, false)
	music._preview_bank.roots = ["user://nonexistent_music_fixture/"]
	music.play_track("starsystem", true)
	check(music.preview_take.is_empty() and music.current_track == "starsystem" and music.player.stream == null and not music.player.playing, "Missing private bank falls back to silence")
	music._preview_bank.roots = [FIXTURE_ROOT]
	# Simulate a single corrupted local take. Remaining valid candidates still work.
	var bad := FileAccess.open(FIXTURE_ROOT + "alkakrab_02.ogg", FileAccess.WRITE)
	bad.store_string("not ogg")
	bad.close()
	music._preview_bank.last_take.clear()
	music.play_track("starsystem", true)
	check(music.preview_take == "alkakrab_03", "Malformed take is skipped without losing the rotation")
	music.set_volume(0.37, false)
	check(is_equal_approx(music.volume, 0.37), "Existing volume slider controls preview")
	music.set_preview(false, false)
	music.set_volume(original_volume, false)
	music.set_enabled(original)
	music.play_track("", true)
	settings.queue_free()
	first = null
	for frame in 8: await process_frame
	for path in fixture_paths: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE_ROOT))
	BuildProfile.lock()
	print("Music preview: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
