extends SceneTree
const Sound = preload("res://scripts/audio/sfx.gd")
const UI = Sound.InterfaceBank
const Chart = Sound.StarfrontBank
const Dev = preload("res://scripts/build_profile.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const P = State.Pulses
var service
var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func reset() -> void:
	service.stop_all()
	service._last_played.clear()

func heard(id: StringName) -> bool:
	return service.players.any(func(voice): return voice.playing and voice.get_meta(&"event") == id)

func played_group(group: StringName) -> bool:
	return service._last_played.has(group)

func fixture(bank, definitions: Dictionary) -> RefCounted:
	for id in definitions:
		for slot in definitions[id][0].split(" "):
			bank.cache[slot] = service.catalog.find_event(&"hull_hit").streams[0]
	return bank

func verify_bank(bank, definitions: Dictionary, required: bool, sustained: Array) -> void:
	for id in definitions:
		var spec: Array = definitions[id]
		for slot in spec[0].split(" "):
			check(not slot in ["15-033", "15-037", "16-049", "15-076"], "No retired glass source")
		if required:
			var real = bank.resolve(id)
			check(real != null and real.streams.size() == spec[0].split(" ").size(), "All variants loaded: " + id)
			if real != null and id in sustained:
				for take in real.streams:
					check(take.get_length() / float(spec[2]) >= 0.85, "Sustained feedback: " + id)
	check(bank.bytes <= Sound.SpaceBank.LIMIT, "Bank within compressed byte cap")
	print("Interaction private bytes checked ", bank.bytes)

func run() -> void:
	await process_frame
	service = root.get_node("Sfx")
	var original := ConfigFile.new()
	original.load(Prefs.PATH)
	Dev.lock()
	service.set_volume(1.0, false)
	check(service.interface_preview_active() and service.starfront_preview_active(), "Both standard interaction banks active in locked play")
	check(service.set_interface_preview(false, false) == ERR_UNAUTHORIZED and service.set_starfront_preview(false, false) == ERR_UNAUTHORIZED, "Developer lock gates interaction A/B overrides")
	var menu = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(menu)
	check(not menu._interface_toggle.visible and not menu._starfront_toggle.visible, "Ordinary play hides previews")
	Dev.unlock(Dev.DEVELOPER_PIN)
	service.set_space_preview(false, false)
	service.set_ground_preview(false, false)
	service.set_interface_preview(false, false)
	service.set_starfront_preview(false, false)
	menu._refresh_developer_controls()
	check(menu._interface_toggle.visible and menu._starfront_toggle.visible and menu._ground_toggle.visible and menu._space_toggle.visible, "Four independent preview controls")
	menu._interface_toggle.button_pressed = true
	check(service.interface_preview_active() and not service.starfront_requested() and not service.ground_requested() and not service.space_requested(), "UI opt-in is independent")
	menu._starfront_toggle.button_pressed = true
	var config := ConfigFile.new()
	config.load(Prefs.PATH)
	check(config.get_value("sfx", "gdc_interface_enabled", false) and config.get_value("sfx", "gdc_starfront_enabled", false), "Both real toggles persist independently")
	menu.queue_free()
	await process_frame

	var required := "--require-private" in OS.get_cmdline_user_args()
	verify_bank(service._interface_bank, UI.UI_CUES, required, ["upgrade_acquired", "ui_confirm"])
	verify_bank(service._starfront_bank, Chart.STARFRONT_CUES, required, ["reward","purchase","repair","result_negative"])
	var liberation: Array = Chart.STARFRONT_CUES.get("liberation_reward", [])
	check(liberation.size() >= 2 and liberation[0] == "19-049" and liberation[1] <= -19, "Liberation reward has a quiet distinct cue")
	var ui_fixture := fixture(UI.new(), UI.UI_CUES)
	var chart_fixture := fixture(Chart.new(), Chart.STARFRONT_CUES)
	service._interface_bank.cache[&"ui_preview_ui_confirm"] = null
	service._starfront_bank.cache[&"starfront_preview_departure"] = null
	reset()
	check(Sound.play(&"ui_confirm", root) and not heard(&"ui_preview_ui_confirm"), "Missing UI take uses stock")
	check(Sound.starfront(&"departure", root, &"map_departure") and not heard(&"starfront_preview_departure"), "Missing chart take uses stock")
	service._interface_bank = ui_fixture
	service._starfront_bank = chart_fixture
	reset()
	var receipt = load("res://scripts/ui/liberation_receipt.gd").new()
	root.add_child(receipt)
	receipt.present_liberation({"won": true, "secured": 2, "full_clear": false, "salvage": 10,
		"hull": 0, "skill_points": 1, "card_upgrades": 0, "immediate_upgrade": false,
		"card_selection": false, "mothership_warning": false},
		"Test planet", ["secured", "secured", ""], null, 44, null, func(): pass, func(): pass)
	check(heard(&"starfront_preview_liberation_reward") and not heard(&"result_reveal"), "Real liberation receipt plays one quiet event, no generic loot reveal")
	check(service.players.any(func(p): return p.playing and p.get_meta(&"event") == &"starfront_preview_liberation_reward" and p.volume_db <= -25.0), "Receipt cue includes quiet event gain")
	receipt.free()
	reset()
	# A complete optical pair plays one registered cue at close, preserving its
	# scope across the scene swap, but cancellation and accessibility silence it.
	Prefs.set_skip_cinematics(false)
	Prefs.set_ui_motion(1)
	var iris = load("res://scripts/presentation/star_system/white_transition.gd").new()
	root.add_child(iris)
	iris.optical_iris(false, 0.5, func(): return Vector2(0.5, 0.5))
	check(heard(&"starfront_preview_optical_transfer"), "The actual iris plays its dedicated sweep")
	check(service.players.any(func(p): return p.playing and p.get_meta(&"event") == &"starfront_preview_optical_transfer" and p.volume_db <= -19.0), "Optical sweep remains restrained")
	var sweep_at = service._last_played.get(&"starfront_preview_optical_transfer")
	iris.motion.pause()
	iris.motion.custom_step(0.70)
	iris.optical_iris(true, 0.5, func(): return Vector2(0.5, 0.5))
	check(sweep_at != null and service._last_played.get(&"starfront_preview_optical_transfer") == sweep_at, "Opening does not retrigger the close cue")
	iris.cancel()
	check(not heard(&"starfront_preview_optical_transfer"), "Cancellation stops the iris voice")
	reset()
	Prefs.set_ui_motion(0)
	iris.optical_iris(false, 0.5, func(): return Vector2(0.5, 0.5))
	check(not heard(&"starfront_preview_optical_transfer"), "Reduced motion suppresses decorative audio")
	iris.cancel()
	Prefs.set_ui_motion(1)
	Prefs.set_skip_cinematics(true)
	iris.optical_iris(false, 0.5, func(): return Vector2(0.5, 0.5))
	check(not heard(&"starfront_preview_optical_transfer"), "Skip suppresses decorative audio")
	iris.cancel()
	Prefs.set_skip_cinematics(false)
	service.set_volume(0.0, false)
	iris.optical_iris(false, 0.5, func(): return Vector2(0.5, 0.5))
	check(not heard(&"starfront_preview_optical_transfer"), "Muted iris respects shared SFX volume")
	iris.cancel()
	service.set_volume(1.0, false)
	reset()
	var cached_sweep = service._starfront_bank.cache[&"starfront_preview_optical_transfer"]
	service._starfront_bank.cache[&"starfront_preview_optical_transfer"] = null
	iris.optical_iris(false, 0.5, func(): return Vector2(0.5, 0.5))
	check(not heard(&"starfront_preview_optical_transfer") and heard(&"ui_preview_ui_confirm"), "Missing licensed sweep falls back to one quiet confirmation")
	iris.free()
	service._starfront_bank.cache[&"starfront_preview_optical_transfer"] = cached_sweep
	reset()
	# Real shared presentation buttons distinguish a normal click from a
	# primary confirmation; no changes to stock behavior when preview is off.
	var panel := Node.new()
	root.add_child(panel)
	var ordinary := Button.new()
	var primary := Button.new()
	panel.add_child(ordinary)
	panel.add_child(primary)
	var presentation = load("res://scripts/ui/encounter_presentation.gd")
	presentation.action(ordinary, false)
	presentation.action(primary, true)
	reset()
	ordinary.pressed.emit()
	await process_frame
	check(heard(&"ui_preview_ui_select") and not heard(&"ui_preview_ui_confirm"), "Ordinary UI press uses understated take")
	reset()
	primary.pressed.emit()
	await process_frame
	check(heard(&"ui_preview_ui_confirm") and not heard(&"ui_preview_ui_select"), "Primary UI press uses definitive confirmation")
	check(UI.UI_CUES.ui_confirm[0] != UI.UI_CUES.ui_select[0], "Separate confirmation source palette")
	panel.free()
	reset()
	check(Sound.play(&"ui_confirm", root) and heard(&"ui_preview_ui_confirm"), "UI confirmation private")
	check(Sound.starfront(&"departure", root, &"map_departure") and heard(&"starfront_preview_departure"), "Explicit chart departure private")
	check(not Sound.starfront(&"departure", root, &"map_departure"), "Chart throttle never leaks stock")
	check(Sound.play(&"map_arrival", root) and not heard(&"starfront_preview_arrival"), "Ordinary shared navigation does not activate Starfront bank")
	service.set_interface_preview(false, false)
	check(not heard(&"ui_preview_ui_confirm") and heard(&"starfront_preview_departure"), "UI off preserves active chart voices")
	service.set_interface_preview(true, false)
	service._interface_bank = ui_fixture
	reset()
	check(Sound.play(&"ui_confirm", root) and Sound.starfront(&"departure", root), "Concurrent UI and chart voices")
	service.set_starfront_preview(false, false)
	check(heard(&"ui_preview_ui_confirm") and not heard(&"starfront_preview_departure"), "Chart off preserves UI")
	service.set_starfront_preview(true, false)
	service._starfront_bank = chart_fixture
	check(service.players.size() == Sound.POOL_SIZE, "Share the same bounded voice pool")
	seed(72)
	var expected := randi()
	seed(72)
	var previous := -1
	for i in 12:
		reset()
		check(Sound.starfront(&"arrival", root), "Arrival selection")
		var take: int = service._last_take[&"starfront_preview_arrival"]
		check(take != previous, "No repeat arrival")
		previous = take
	check(randi() == expected, "No gameplay RNG changes")
	await actual_interactions()
	reset()
	service.set_volume(0.0, false)
	check(not Sound.starfront(&"reward", root) and not Sound.play(&"ui_confirm", root), "Mute prevents both banks")
	service.set_volume(1.0, false)
	original.save(Prefs.PATH)
	Dev.lock()
	service.refresh_qvantor_access()
	check(service.interface_preview_active() and service.starfront_preview_active() and service._interface_bank != null and service._starfront_bank != null, "Relock restores both standard interaction banks")
	for child in root.get_node("Music").get_children():
		if child is AudioStreamPlayer: child.stop()
	await create_timer(0.25).timeout
	print("Interaction SFX: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func actual_interactions() -> void:
	Prefs.set_skip_cinematics(true)
	Prefs.set_ui_motion(0)
	var state := State.new()
	state.start(0, Rules, 44, {}, State.SkillProgress.GRID)
	var target: Dictionary = {}
	for unit in state.defense.units:
		if state.defense.available(unit) and state.defense._base_speed(unit) > 0 and not unit.mothership:
			target = unit
			break
	check(not target.is_empty(), "Real generated hostile target")
	if target.is_empty(): return
	state.navigation.checkpoint_position(State.Defense.wire(target.position.move_toward(state.defense.home, 4)))
	state.grant_pulse(P.ION)
	state.grant_pulse(P.DISRUPTION)
	root.size = Vector2i(1280,720)
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.resume_data = {"state":state,"battle":{}}
	root.add_child(host)
	for i in 5: await process_frame
	reset()
	host._fire_map_pulse(P.ION, -1)
	check(state.pulse_count(P.ION) == 1 and not played_group(&"starfront_preview_pulse"), "Invalid action consumes nothing and stays silent")
	host._fire_map_pulse(P.ION, int(target.encounter))
	check(state.pulse_count(P.ION) == 0 and heard(&"starfront_preview_ion_pulse"), "Actual committed ion pulse fires exactly one cue")
	reset()
	host._fire_map_pulse(P.DISRUPTION)
	check(state.pulse_count(P.DISRUPTION) == 0 and heard(&"starfront_preview_disruption_pulse"), "Actual disruption distinct cue")
	reset()
	host.star_map.feedback.set_travel(true)
	check(heard(&"starfront_preview_departure"), "Real Starfront travel feedback")
	host.star_map.feedback.set_travel(false, true)
	check(heard(&"starfront_preview_arrival"), "Actual arrival feedback")
	host.star_map.feedback.cancel()
	check(not heard(&"starfront_preview_departure") and not heard(&"starfront_preview_arrival"), "Map cancel releases travel tails")
	reset()
	host._open_command_center()
	check(host.command_center.shade.visible and heard(&"ui_preview_panel_open"), "Actual Command Center opening")
	host.command_center.select_tab(1)
	check(heard(&"ui_preview_tab_change"), "Actual tab switch")
	host.command_center.request_close()
	host.queue_free()
	await process_frame
	check(not service.players.any(func(p): return p.playing and p.get_meta(&"private_take", false)), "Scene-owned preview voices released")
