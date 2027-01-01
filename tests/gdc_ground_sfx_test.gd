extends SceneTree
const Sound = preload("res://scripts/audio/sfx.gd")
const Ground = Sound.GroundBank
const Dev = preload("res://scripts/build_profile.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Scene = preload("res://scenes/prototypes/planetary_assault.tscn")
const Laser = preload("res://cards/12_laser_burst.tres")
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
	return service.players.any(func(p): return p.playing and p.get_meta(&"event") == StringName("ground_" + str(id)))

func sounded_group(group: StringName) -> bool:
	return service._last_played.has(StringName("ground_" + str(group)))

func run() -> void:
	await process_frame
	service = root.get_node("Sfx")
	var original := ConfigFile.new()
	original.load(Prefs.PATH)
	Dev.lock()
	service.set_volume(1.0, false)
	check(service.ground_preview_active() and service._ground_bank != null, "Standard GDC ground bank active in locked play")
	check(service.set_ground_preview(false, false) == ERR_UNAUTHORIZED, "Developer lock gates ground A/B override")
	var settings = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(settings)
	check(not settings._ground_toggle.visible, "Ground checkbox hidden in ordinary play")
	Dev.unlock(Dev.DEVELOPER_PIN)
	service.set_space_preview(false, false)
	service.set_ground_preview(false, false)
	settings._refresh_developer_controls()
	check(settings._ground_toggle.visible and settings._space_toggle.visible, "Independent developer options")
	settings._ground_toggle.button_pressed = true
	var config := ConfigFile.new()
	config.load(Prefs.PATH)
	check(config.get_value("sfx", "gdc_ground_enabled", false) and not service.space_requested(), "Ground opt-in leaves space unchanged")
	settings.queue_free()
	await process_frame
	var real = service._ground_bank
	var fixture := Ground.new()
	var required := "--require-private" in OS.get_cmdline_user_args()
	var prohibited := ["15-033", "15-037", "16-049", "15-076"]
	# The former rebar-drop/barrel/footstep takes sounded like discrete objects.
	var laser_boom_slots := ["15-002", "16-045", "17-060", "17-062", "17-063", "18-014"]
	var impact_slots := ["17-057", "17-058", "17-059", "17-060", "18-011", "18-012"]
	for cue in Ground.GROUND_CUES:
		var palette: Array = laser_boom_slots if cue.begins_with("orbital_") or cue == "weapon_kinetic" else (
			impact_slots if cue in ["armor_hit", "armor_break", "body_hit", "body_heavy", "formation_destroyed", "checkpoint_destroyed", "hull_hit", "shield_hit", "shield_break", "ship_destroyed"] else [])
		if not palette.is_empty():
			for slot in Ground.GROUND_CUES[cue][0].split(" "):
				check(slot in palette, "Restrained ground laser/explosion palette " + cue)
	for cue in Ground.GROUND_CUES:
		var spec: Array = Ground.GROUND_CUES[cue]
		if required:
			var resolved = real.resolve(cue)
			check(resolved != null and resolved.streams.size() == spec[0].split(" ").size(), "All variants installed: " + cue)
			if resolved != null and cue in ["hull_repair","shield_restore","reinforcements","materials_gain","energy_gain","crew_gain","resource_drain","production_gain","production_loss"]:
				for stream in resolved.streams:
					check(stream.get_length() / float(spec[2]) >= 0.85, "Sustained feedback " + cue)
		for slot in spec[0].split(" "):
			check(not slot in prohibited, "No glass or bulb take " + cue)
			fixture.cache[slot] = service.catalog.find_event(&"hull_hit").streams[0]
	check(real.bytes <= Ground.LIMIT, "Private bank memory cap")
	print("Ground private bytes checked ", real.bytes)

	check(Ground.GROUND_CUES.victory[0] == "19-049" and Ground.GROUND_CUES.victory[1] <= -13, "Liberation victory uses understated confirmation instead of fanfare")
	var ground := Node.new()
	root.add_child(ground)
	ground.set_meta(&"ground_audio_board", true)
	var space := Node.new()
	root.add_child(space)
	space.set_meta(&"space_audio_board", true)
	real.cache[&"ground_body_hit"] = null
	reset()
	check(Sound.ground(&"body_hit", ground, &"hull_hit") and not heard(&"body_hit"), "Missing replacement uses stock")
	check(not Sound.ground(&"advance", root), "Non-board supplement stays silent")
	service._ground_bank = fixture
	reset()
	check(Sound.ground(Ground.outcome_cue("VICTORY"), ground, &"result_reveal", Ground.outcome_gain("VICTORY")) and heard(&"victory"), "Actual victory event plays the replacement cue")
	check(service.players.any(func(p): return p.playing and p.get_meta(&"event") == &"ground_victory" and p.volume_db <= -16.0), "Victory voice incorporates the quiet gain")
	check(Ground.outcome_gain("DEFEAT") == 1.0, "Defeat retains its authored level")
	reset()
	check(Sound.play(&"weapon_kinetic", ground) and heard(&"weapon_kinetic"), "Ground maps existing event")
	check(not Sound.play(&"weapon_kinetic", ground), "Ground throttle does not leak fallback")
	check(Sound.play(&"hull_hit", space) and not heard(&"hull_hit"), "Ground preference does not affect space")
	service.stop_ground(ground)
	check(not heard(&"weapon_kinetic") and service.players.any(func(p): return p.playing), "Ground stop preserves unrelated voices")
	service.set_space_preview(true, false)
	check(service.space_preview_active() and service.ground_preview_active(), "Both toggles coexist")
	service.set_space_preview(false, false)
	check(service.ground_preview_active(), "Space off leaves ground on")
	var previous := -1
	seed(176)
	var expected := randi()
	seed(176)
	for index in 12:
		reset()
		check(Sound.play(&"weapon_kinetic", ground), "Ground volley take plays")
		var take: int = service._last_take[&"ground_weapon_kinetic"]
		check(take != previous, "No immediate take repetition")
		previous = take
	check(randi() == expected, "Audio leaves gameplay RNG untouched")
	check(Ground.orbital_cue(Laser) == &"orbital_beam", "Laser profile maps to beam")
	check(Ground.committed_hit(9) == &"body_heavy" and Ground.committed_hit(2) == &"body_hit", "Committed impact magnitude")
	check(Ground.outcome_cue("VICTORY") == &"victory" and Ground.outcome_cue("DEFEAT") == &"defeat", "Distinct truthful outcome cues")
	ground.free()
	space.free()
	reset()
	await actual_assault()
	service.set_volume(0.0, false)
	check(not service.players.any(func(p): return p.playing), "Mute clears voices")
	service.set_volume(1.0, false)
	original.save(Prefs.PATH)
	Dev.lock()
	service.refresh_qvantor_access()
	check(service.ground_preview_active() and service._ground_bank != null, "Relock restores normal ground bank")
	for child in root.get_node("Music").get_children():
		if child is AudioStreamPlayer: child.stop()
	await create_timer(0.25).timeout
	print("Ground SFX: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func actual_assault() -> void:
	Prefs.set_ui_motion(0)
	Prefs.set_skip_cinematics(true)
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	check(Sound.ground_board(scene.card_motion) == scene, "Real ground card motion owned by ground board")
	reset()
	var before: Dictionary = scene.model.local_values("enemy", 1).duplicate(true)
	var after := before.duplicate(true)
	after.shields = maxi(0, before.shields - 1)
	if before.shields > 0:
		scene.feedback.formation_effect(1, "enemy", before, after)
		check(heard(&"armor_hit") or heard(&"armor_break"), "Actual committed armor feedback")
		check(not heard(&"body_hit"), "Armor has no body impact")
	reset()
	after.hull = 0
	scene.feedback.formation_effect(1, "enemy", before, after)
	check(not heard(&"formation_destroyed"), "Checkpoint owns the enemy destruction")
	scene.feedback.checkpoint_destroyed(1, "TEST CHECKPOINT")
	check(heard(&"checkpoint_destroyed"), "Checkpoint animation plays its own single destruction")
	scene._restart()
	check(not heard(&"checkpoint_destroyed"), "Restart interrupts ground tails")
	reset()
	var old_speed := Engine.time_scale
	Engine.time_scale = 8.0
	scene.model.hands.player.cards[0] = Laser
	scene.model.shared.player[Laser.family] = 50
	scene.model.local_values("enemy", 1).hull = 1
	scene.model.local_values("enemy", 1).shields = 0
	var conquered: int = scene.model.lanes[1].conquered
	var result: Dictionary = await scene._present_order("player", 0, 1, false)
	check(not result.is_empty() and scene.model.lanes[1].conquered == conquered + 1, "Actual played card conquers once")
	check(sounded_group(&"launch") and sounded_group(&"kill"), "Actual committed orbital launch and checkpoint sounds")
	check(sounded_group(&"advance"), "Presentation cues advance after conquered checkpoint")
	Engine.time_scale = old_speed
	scene.free()
	check(not service.players.any(func(p): return p.playing and p.get_meta(&"ground_board", 0) != 0), "Real ground teardown clears active voices")
