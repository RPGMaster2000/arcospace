extends SceneTree
const Build = preload("res://scripts/build_profile.gd")
const Catalog = preload("res://scripts/audio/sound_test_catalog.gd")
const MusicBank = preload("res://scripts/audio/music_preview.gd")
var checks := 0
var failures := 0
func _initialize() -> void: run.call_deferred()
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func settle() -> void:
	for frame in 6: await process_frame
func run() -> void:
	root.size = Vector2i(1280,720)
	await process_frame
	var music = root.get_node("Music")
	var sfx = root.get_node("Sfx")
	Build.lock()
	var menu = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(menu)
	menu.present()
	check(not menu._sound_test_button.is_visible_in_tree() and Catalog.bank(0) == null, "Locked Settings cannot access private sound desk")
	menu._open_sound_test()
	check(menu._sound_test == null, "Locked direct call denied")
	Build.unlock(Build.DEVELOPER_PIN)
	menu._refresh_developer_controls()
	check(menu._sound_test_button.is_visible_in_tree(), "Sound Test available in shared Settings")
	music.set_volume(1.0, false)
	sfx.set_volume(1.0, false)
	music.set_enabled(true)
	const FIXTURE := "user://sound_test_music_fixture/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FIXTURE))
	var bytes := FileAccess.get_file_as_bytes("res://tests/fixtures/music_preview/silence.ogg")
	var wanted: String = MusicBank.POOLS.title[0]
	var file := FileAccess.open(FIXTURE + wanted + ".ogg", FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	# Give the normal soundtrack an actual silent owner and active fade; no private data needed.
	music.set_preview(true, false)
	music._preview_bank.roots = [FIXTURE]
	music.play_track("title", true)
	music.crossfade_to("title", 30.0, true, "title")
	var original_fade = music.fade_tween
	var original_stream = music.player.stream
	var original_track: String = music.current_track
	var original_take: String = music.preview_take
	var original_volume: float = music.volume
	var original_sfx: float = sfx.volume
	var original_rotation = music._preview_bank.last_take.duplicate()
	var previous_settings := ConfigFile.new()
	previous_settings.load(music.SETTINGS_PATH)
	var original_map_take = previous_settings.get_value("music", "starfront_last_take", "")
	menu._sound_test_button.pressed.emit()
	await settle()
	var desk = menu._sound_test
	check(desk != null and not menu.panel.visible and paused, "Actual settings entry opens a paused listening desk")
	check(music.player.stream_paused and music._sound_test_owner == desk.get_instance_id(), "Normal music is isolated without replacing its track")
	check(music.outgoing.stream_paused and music.fade_tween == original_fade and not original_fade.is_running(), "Active soundtrack fade and outgoing voice remain paused")
	check(desk.groups.item_count == Catalog.GROUPS.size(), "All seven sound banks visible")
	for group in range(4):
		desk.select_group(group)
		check(desk.cues.item_count == Catalog.definitions(group).size(), "Every authored cue appears for group %d" % group)
		for index in desk.cues.item_count:
			desk.select_cue(index)
			var id: String = desk.cue_id
			var spec: Array = Catalog.definitions(group)[id]
			check(desk.takes.item_count == str(spec[0]).split(" ").size() and not desk.explanation.text.is_empty(), "Exact mapped take count and context: " + id)
	# The liberation victory audition includes its real presentation trim.
	desk.select_group(1)
	desk.select_cue(Catalog.definitions(1).keys().find("victory"))
	check(is_equal_approx(desk.variants[0].gain, float(Catalog.Ground.GROUND_CUES.victory[1]) + linear_to_db(Catalog.Ground.outcome_gain("VICTORY"))), "Victory audition includes its actual presentation gain")
	desk.select_group(3)
	desk.select_cue(Catalog.definitions(3).keys().find("liberation_reward"))
	check(is_equal_approx(desk.variants[0].gain, float(Catalog.Starfront.STARFRONT_CUES.liberation_reward[1]) + linear_to_db(Catalog.Starfront.liberation_reward_gain())), "Receipt audition includes its actual quiet gain")
	desk.select_cue(Catalog.definitions(3).keys().find("optical_transfer"))
	check(is_equal_approx(desk.variants[0].gain, float(Catalog.Starfront.STARFRONT_CUES.optical_transfer[1]) + linear_to_db(Catalog.Starfront.optical_transfer_gain())), "Iris audition includes its actual quiet gain")
	# Audition the same bundled fracture played by normal space combat.
	desk.select_group(0)
	desk.select_cue(Catalog.definitions(0).keys().find("shield_break"))
	check(desk.variants.size() == 1 and desk.variants[0].stream == sfx.catalog.find_event(&"shield_break").streams[0]
		and is_equal_approx(desk.variants[0].gain, -7.0) and is_equal_approx(desk.variants[0].pitch, 1.0)
		and not desk.explanation.text.contains("Runtime also layers"), "Shield collapse audition uses the original short single take")
	# Inject the existing stock fixture into the desk's independent private loader.
	desk.select_group(0)
	var ids: Array = Catalog.definitions(0).keys()
	var slot_ids: PackedStringArray = str(Catalog.Space.CUES.weapon_charge[0]).split(" ")
	var sample: AudioStream = sfx.catalog.find_event(&"weapon_charge").streams[0]
	desk.private_bank.cache[slot_ids[0]] = sample
	desk.private_bank.cache[slot_ids[1]] = null
	desk.select_cue(ids.find("weapon_charge"))
	check(desk.variants[0].present and not desk.variants[1].present and desk.takes.is_item_disabled(1), "Missing alternate remains unavailable, installed take selectable")
	var history: Dictionary = sfx._last_played.duplicate()
	var rng: int = sfx._rng.state
	desk.play_button.pressed.emit()
	check(desk.voice.playing and desk.voice.bus == &"SFX" and desk.voice.stream != sample and is_equal_approx(desk.voice.volume_db, -13.0) and is_equal_approx(desk.voice.pitch_scale, 0.84), "Isolated exact authored gain and pitch without resource mutation")
	check(sfx._last_played == history and sfx._rng.state == rng, "Audition bypasses gameplay voice pool and RNG")
	# Real touch input targets the visible Stop button through the desk router.
	for pressed in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.index = 0
		tap.position = desk.stop_button.get_global_rect().get_center()
		tap.pressed = pressed
		root.push_input(tap, true)
		await process_frame
	check(not desk.voice.playing and desk.voice.stream == null, "Explicit Stop releases one-shot")
	sfx.set_volume(0.0, false)
	desk.play_selected()
	check(not desk.voice.playing, "SFX volume zero respected")
	sfx.set_volume(original_sfx, false)
	desk.music_roots = [FIXTURE]
	desk.select_group(4)
	check(desk.cues.item_count == MusicBank.POOLS.size() and desk.takes.item_count == MusicBank.POOLS.title.size(), "Music pools read dynamically")
	check(desk.takes.get_item_text(0).contains(Catalog.music_title(wanted)) and desk.takes.get_item_tooltip(0).contains(wanted) and desk.bank_status.text.begins_with("1/"), "Music bank presence and friendly title retain stable track IDs")
	desk.play_selected()
	check(desk.voice.playing and desk.voice.bus == &"Music" and not desk.voice.stream.loop, "Exact music audition is temporary and non-looping")
	check(music.player.stream == original_stream and music.current_track == original_track and music.preview_take == original_take and music._preview_bank.last_take == original_rotation, "Music audition leaves normal ownership and rotation untouched")
	var later_settings := ConfigFile.new()
	later_settings.load(music.SETTINGS_PATH)
	check(later_settings.get_value("music", "starfront_last_take", "") == original_map_take, "Music audition does not advance persisted Starfront rotation")
	music.set_enabled(false)
	await process_frame
	check(not desk.voice.playing and music.player.stream_paused, "Music mute also stops audition")
	music.set_enabled(true)
	for group in [5, 6]:
		desk.select_group(group)
		check(desk.cues.item_count == desk.stock_catalog.events.size(), "Complete stock and Qvantor fallback cue inventory")
	for dimensions in [Vector2i(1280,720), Vector2i(1608,720), Vector2i(686,384)]:
		root.size = dimensions
		await settle()
		check(root.get_visible_rect().encloses(desk.panel.get_global_rect()), "Sound desk fits viewport " + str(dimensions))
		check(desk.panel.get_global_rect().encloses(desk.play_button.get_global_rect()) and desk.panel.get_global_rect().encloses(desk.back_button.get_global_rect()), "Compact action buttons stay inside panel")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/sound-test-" + str(dimensions.x) + ".png")
	desk.back_button.pressed.emit()
	await settle()
	check(menu._sound_test == null and menu.panel.visible and paused and not music.player.stream_paused and music.player.stream == original_stream, "Back returns to Settings and resumes same soundtrack")
	check(music.volume == original_volume and sfx.volume == original_sfx, "Volume preferences remain unchanged")
	check(music.fade_tween == original_fade and original_fade.is_running() and not music.outgoing.stream_paused, "Back resumes the same crossfade instead of restarting it")
	menu._open_sound_test()
	await settle()
	desk = menu._sound_test
	desk.music_roots = [FIXTURE]
	desk.select_group(4)
	desk.play_selected()
	Build.lock()
	await settle()
	check(menu._sound_test == null and music._sound_test_owner == 0, "External developer relock stops and closes audition")
	menu._refresh_developer_controls()
	check(not menu._sound_test_button.is_visible_in_tree(), "Sound Test hidden after relock")
	menu.dismiss()
	check(not paused, "Settings still owns and restores gameplay pause")
	menu.free()
	music.play_track("", true)
	sfx.stop_all()
	await create_timer(0.20).timeout
	print("Sound test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
