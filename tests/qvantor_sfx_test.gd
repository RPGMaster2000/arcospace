extends SceneTree
# Exercise the alternate bank through the same shared Sfx gateway as game callers.
const Sound = preload("res://scripts/audio/sfx.gd")
const Dev = preload("res://scripts/build_profile.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	var service = root.get_node("Sfx")
	var original_requested: bool = service.qvantor_preview_requested()
	var original_volume: float = service.volume
	var old_catalog: Resource = service.catalog
	var original_config := ConfigFile.new()
	original_config.load(Prefs.PATH)
	Dev.lock()
	service.set_qvantor_preview(false, false)
	check(not service.qvantor_preview_active(), "Default/locked profile uses stock audio")
	check(service.event_for(&"ui_confirm") == old_catalog.find_event(&"ui_confirm"), "Stock event identity unchanged")
	check(service.set_qvantor_preview(true, false) == ERR_UNAUTHORIZED, "Locked build cannot enable alternate bank")
	Dev.unlock(Dev.DEVELOPER_PIN)
	check(service.set_qvantor_preview(true, false) == OK and service.qvantor_preview_active(), "Developer preview enables alternate bank")
	check(service._qvantor_catalog.events.size() == old_catalog.events.size(), "Every existing event covered")
	for stock in old_catalog.events:
		var event: Resource = service.event_for(stock.event_id)
		check(event != null and event != stock and event.enabled and not event.streams.is_empty(), "Alternate event exists: " + str(stock.event_id))
		check(event.priority == stock.priority and event.replay_group == stock.replay_group and is_equal_approx(event.replay_interval, stock.replay_interval) and event.concurrency_limit == stock.concurrency_limit, "Voice policy unchanged: " + str(stock.event_id))
		for stream in event.streams:
			check(stream is AudioStreamWAV and stream.get_length() > 0.02 and stream.resource_path.begins_with("res://third_party/qvantor_sfx/"), "Imported CC0 sample: " + str(stock.event_id))
			var shot := Sound.one_shot(stream)
			check(shot is AudioStreamWAV and shot.loop_mode == AudioStreamWAV.LOOP_DISABLED, "Non-looping one-shot")
	service.set_volume(1.0, false)
	var scope := Node.new()
	root.add_child(scope)
	check(Sound.play(&"weapon_heavy", scope), "Real shared gateway plays curated weapon")
	check(not Sound.play(&"weapon_plasma", scope), "Weapon families still share replay throttling")
	var loop := AudioStreamPlayer.new()
	scope.add_child(loop)
	var active_event: Resource = Sound.loop_event(&"map_engine", scope, loop)
	check(active_event != old_catalog.find_event(&"map_engine") and loop.stream is AudioStreamWAV and loop.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Moving map uses curated seamless loop")
	loop.volume_db = -27.0
	loop.play()
	service.set_qvantor_preview(false, false)
	check(service.event_for(&"map_engine") == old_catalog.find_event(&"map_engine"), "Toggle off switches to stock")
	check(loop.playing and is_equal_approx(loop.volume_db, -27.0) and loop.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Active engine swaps without changing fade gain")
	check(is_equal_approx(loop.stream.get_length(), old_catalog.find_event(&"map_engine").streams[0].get_length()), "Actual playing loop has stock stream duration")
	for player in service.players:
		check(not player.playing, "Switch clears old one-shots")
	service.set_qvantor_preview(true, false)
	check(service.event_for(&"map_engine") == active_event and loop.playing, "Live loop switches back")
	check(is_equal_approx(loop.stream.get_length(), active_event.streams[0].get_length()), "Actual playing loop has new stream duration")
	Dev.lock()
	service.refresh_qvantor_access()
	check(not service.qvantor_preview_active() and service.event_for(&"map_engine") == old_catalog.find_event(&"map_engine"), "Lock falls back immediately")
	check(loop.playing and is_equal_approx(loop.stream.get_length(), old_catalog.find_event(&"map_engine").streams[0].get_length()), "Lock preserves active movement loop using stock audio")
	scope.free()
	check(service._loop_voices.is_empty(), "Scene-owned loop references released")
	Dev.unlock(Dev.DEVELOPER_PIN)
	service.set_qvantor_preview(true, false)
	service.set_volume(0.0, false)
	check(not Sound.play(&"ui_confirm", root), "Mute is respected by alternate bank")
	service.set_volume(original_volume, false)
	# In the full game test the shared settings control and its persistence.
	# The isolated resource harness does not have the UI scene/autoloads.
	if root.has_node("Music") and root.has_node("CinematicGrade"):
		var settings = load("res://scripts/ui/settings_menu.gd").new()
		root.add_child(settings)
		check(settings._qvantor_toggle.visible and settings._qvantor_toggle.button_pressed, "Developer settings reflects active preview")
		settings._qvantor_toggle.button_pressed = false
		check(not service.qvantor_preview_requested(), "Real checkbox disables alternate bank")
		settings._qvantor_toggle.button_pressed = true
		var loaded := ConfigFile.new()
		loaded.load(Prefs.PATH)
		check(service.qvantor_preview_active() and loaded.get_value("sfx", "qvantor_preview", false), "Real checkbox persists and activates bank")
		Dev.lock()
		settings._refresh_developer_controls()
		check(not settings._qvantor_toggle.visible and not service.qvantor_preview_active(), "Developer lock hides switch and restores original")
		settings.free()
	Dev.unlock(Dev.DEVELOPER_PIN)
	service.set_qvantor_preview(original_requested, false)
	original_config.save(Prefs.PATH)
	service.stop_all()
	print("Qvantor SFX: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
