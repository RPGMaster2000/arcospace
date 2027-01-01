extends Node

# Coordinate track transitions and muting across screens.
# The spare player is only audible during an explicit crossfade.
signal enabled_changed(enabled: bool)
signal preview_changed(requested: bool)
const BuildProfile = preload("res://scripts/build_profile.gd")
const PreviewBank = preload("res://scripts/audio/music_preview.gd")
const PREVIEW_FADE := 1.6
# Logical cues remain stable for scene ownership, result timing and settings.
# No bundled soundtrack is cleared for distribution. A future approved music
# change can populate this map without changing the existing cue contracts.
const TRACKS = {
	"starsystem": "",
	"battle1": "",
	"battle2": "",
	"battle3": "",
	"victory_normal": "",
	"victory_special": "",
	"shipselect": "",
	"title": ""
}
const BATTLE_TRACKS = ["battle1", "battle2", "battle3"]
const BASE_VOLUME_DB: float = -12.0
var fade_tween: Tween
const SETTINGS_PATH = preload("res://scripts/ui/menu_preferences.gd").PATH
var enabled: bool = true
var volume: float = 1.0
var current_track: String = ""
var player: AudioStreamPlayer
var outgoing: AudioStreamPlayer
var _preview_requested := false
var _preview_active := false
var _preview_bank: RefCounted
var current_context := ""
var preview_take := ""
var _rotation_elapsed := 0.0
var _sound_test_owner := 0


func _ready() -> void:
	# Settings pause gameplay; audio must remain controllable and audible while open.
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = _make_player()
	player.finished.connect(_finished)
	var settings = ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		enabled = bool(settings.get_value("music", "enabled", true))
		_preview_requested = bool(settings.get_value("music", "licensed_preview", false))
	set_volume(float(settings.get_value("music", "volume", 1.0)), false)
	_apply_mute()
	_preview_active = preview_active()
	if _preview_active: _preview_bank = _new_preview_bank()
	set_process(false)


func _new_preview_bank() -> RefCounted:
	var bank := PreviewBank.new()
	var settings := ConfigFile.new()
	if settings.load(SETTINGS_PATH) == OK:
		var prior := str(settings.get_value("music", "starfront_last_take", ""))
		if prior in PreviewBank.POOLS.starsystem:
			bank.last_take["starsystem"] = prior
	return bank


func _remember_starfront_take(take_id: String) -> void:
	# Only save a successfully decoded take, so a missing bank cannot advance
	# the rotation. Re-read shared settings to preserve other current options.
	var settings := ConfigFile.new()
	var error := settings.load(SETTINGS_PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND: return
	if settings.get_value("music", "starfront_last_take", "") == take_id: return
	settings.set_value("music", "starfront_last_take", take_id)
	if settings.save(SETTINGS_PATH) != OK:
		push_warning("Could not save Starfront music rotation")


func _make_player() -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.volume_db = BASE_VOLUME_DB
	voice.bus = &"Music"
	add_child(voice)
	return voice


func crossfade_to(track: String, seconds: float, restart := false, context := "") -> void:
	if track == current_track and not restart: return
	if seconds <= 0.0 or not player.playing:
		play_track(track, restart, context)
		return
	if fade_tween != null: fade_tween.kill()
	player.finished.disconnect(_finished)
	if outgoing == null: outgoing = _make_player()
	# On interruption, keep whichever voice still carries the mix.
	if not outgoing.playing or player.volume_db >= outgoing.volume_db:
		var previous := player
		player = outgoing
		outgoing = previous
	player.finished.connect(_finished)
	_start_track(track, context)
	var incoming_gain := db_to_linear(player.volume_db)
	var outgoing_gain := db_to_linear(outgoing.volume_db)
	player.volume_db = -80.0
	fade_tween = create_tween()
	# Equal-power blending avoids the audible dip of interpolating decibels.
	fade_tween.tween_method(func(progress: float):
		var phase := progress * PI * 0.5
		player.volume_db = linear_to_db(maxf(0.0001, incoming_gain * sin(phase)))
		outgoing.volume_db = linear_to_db(maxf(0.0001, outgoing_gain * cos(phase))),
		0.0, 1.0, seconds)
	fade_tween.tween_callback(func():
		outgoing.stop()
		outgoing.stream = null
		fade_tween = null)


func play_starmap() -> void:
	if preview_active(): crossfade_to("starsystem", PREVIEW_FADE)
	else: play_track("starsystem")


func play_battle(fade_seconds := 0.0, context := "space") -> void:
	var track: String = BATTLE_TRACKS[randi_range(0, BATTLE_TRACKS.size() - 1)]
	crossfade_to(track, fade_seconds, true, context)


func play_title() -> void:
	_play_opening("title")


func play_ship_selection() -> void:
	_play_opening("shipselect")


func _play_opening(track: String) -> void:
	# Title and drydock have separate scene cues but share the same music.
	# Preserve the active voice, playback position and mute across the camera move.
	if current_track in ["title", "shipselect"] and current_context == "title":
		if track != current_track:
			if fade_tween != null: _cancel_fade()
			current_track = track
		return
	play_track(track)


func fade_title(seconds: float) -> void:
	if current_track != "title": return
	_cancel_fade()
	fade_tween = create_tween()
	fade_tween.tween_property(player, "volume_db", -80.0, maxf(seconds, 0.001))
	fade_tween.tween_callback(func():
		player.stop()
		player.stream = null
		current_track = ""
		current_context = ""
		preview_take = ""
		set_process(false)
		player.volume_db = BASE_VOLUME_DB
		fade_tween = null)


func _cancel_fade() -> void:
	if fade_tween != null:
		fade_tween.kill()
		fade_tween = null
	if outgoing != null and outgoing.stream != null:
		outgoing.stop()
		outgoing.stream = null
	player.volume_db = BASE_VOLUME_DB


func play_result(won: bool, enemy_rank: int = 0) -> void:
	if won:
		play_track("victory_normal" if enemy_rank == 0 else "victory_special")
	else:
		play_track("", true)


func play_track(track: String, restart: bool = false, context := "") -> void:
	if track == current_track and not restart:
		return
	_cancel_fade()
	_start_track(track, context)


func _start_track(track: String, context := "") -> void:
	current_track = track
	current_context = context if not context.is_empty() else ("space" if track in BATTLE_TRACKS else ("title" if track == "shipselect" else track))
	preview_take = ""
	set_process(false)
	player.volume_db = BASE_VOLUME_DB + linear_to_db(1.5) if track == "starsystem" else BASE_VOLUME_DB
	player.stop()
	player.stream = null
	_apply_mute()
	if preview_active() and _preview_bank != null and not track.is_empty():
		var take: Dictionary = _preview_bank.next_take(current_context)
		if not take.is_empty():
			preview_take = take.id
			if current_context == "starsystem": _remember_starfront_take(preview_take)
			# All owner audition tracks are level-matched offline. Keep the existing Music bus slider.
			player.volume_db = BASE_VOLUME_DB
			player.stream = take.stream
			player.play(0.0)
			_apply_mute()
			set_process(current_context in ["starsystem", "space"])
			return
	var path: String = TRACKS.get(track, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var source = load(path) as AudioStream
	if source == null:
		return
	# Duplicate before setting loop: never mutate the imported resource.
	var stream = source.duplicate() as AudioStream
	if stream is AudioStreamMP3:
		stream.loop = not track.begins_with("victory_")
		stream.loop_offset = 0.0
	player.stream = stream
	player.play(0.0)
	_apply_mute()


func set_enabled(value: bool) -> void:
	if enabled == value:
		return
	enabled = value
	_apply_mute()
	var settings = ConfigFile.new()
	settings.load(SETTINGS_PATH)
	settings.set_value("music", "enabled", enabled)
	settings.save(SETTINGS_PATH)
	enabled_changed.emit(enabled)


# Bus gain preserves track-specific gain and cinematic fades on the existing player.
func set_volume(value: float, persist: bool = true) -> void:
	volume = clampf(value, 0.0, 1.0)
	var bus: int = AudioServer.get_bus_index(&"Music")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
		AudioServer.set_bus_mute(bus, volume <= 0.0)
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("music", "volume", volume)
		if settings.save(SETTINGS_PATH) != OK:
			push_warning("Could not save Music Volume")


func _apply_mute() -> void:
	if is_instance_valid(player):
		player.stream_paused = not enabled or _sound_test_owner != 0
	if outgoing != null:
		outgoing.stream_paused = not enabled or _sound_test_owner != 0


# The developer desk owns its separate voice. Temporarily pause the normal
# voices and any existing fade, retaining position, track and mute settings.
func begin_sound_test(owner: Node) -> void:
	if not BuildProfile.developer_tools() or not is_instance_valid(owner) or not owner.is_inside_tree() or _sound_test_owner != 0: return
	_sound_test_owner = owner.get_instance_id()
	if fade_tween != null: fade_tween.pause()
	_apply_mute()


func end_sound_test(owner_id: int) -> void:
	if owner_id != _sound_test_owner: return
	_sound_test_owner = 0
	if fade_tween != null: fade_tween.play()
	_apply_mute()


func preview_requested() -> bool:
	return _preview_requested


func preview_active() -> bool:
	return _preview_requested and BuildProfile.developer_tools()


func set_preview(value: bool, persist := true) -> Error:
	if value and not BuildProfile.developer_tools(): return ERR_UNAUTHORIZED
	if persist:
		var settings := ConfigFile.new()
		settings.load(SETTINGS_PATH)
		settings.set_value("music", "licensed_preview", value)
		var error := settings.save(SETTINGS_PATH)
		if error != OK: return error
	_preview_requested = value
	refresh_preview_access()
	preview_changed.emit(value)
	return OK


func refresh_preview_access() -> void:
	var active := preview_active()
	if active == _preview_active: return
	_preview_active = active
	_preview_bank = _new_preview_bank() if active else null
	# Relocking must release the private voice immediately. Keep the logical
	# silent result and other contexts without private music uninterrupted.
	if not current_track.is_empty() and (not preview_take.is_empty() or (active and PreviewBank.POOLS.has(current_context))):
		play_track(current_track, true, current_context)
	elif not active and outgoing != null and outgoing.stream is AudioStreamOggVorbis:
		_cancel_fade()


func _process(delta: float) -> void:
	if _sound_test_owner != 0: return
	_rotation_elapsed += delta
	if _rotation_elapsed < 0.10: return
	_rotation_elapsed = 0.0
	if not preview_active():
		refresh_preview_access()
		set_process(false)
		return
	if not enabled or not player.playing or fade_tween != null or preview_take.is_empty(): return
	if current_context not in ["starsystem", "space"]: return
	if player.stream.get_length() - player.get_playback_position() <= PREVIEW_FADE:
		crossfade_to(current_track, PREVIEW_FADE, true, current_context)


func _finished() -> void:
	if not preview_take.is_empty() and current_context in ["starsystem", "space"]:
		play_track(current_track, true, current_context)
		return
	if not current_track.is_empty() and not current_track.begins_with("victory_") and player.stream != null:
		player.play()


func _exit_tree() -> void:
	play_track("", true)
