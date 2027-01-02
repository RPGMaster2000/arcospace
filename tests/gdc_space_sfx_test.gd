extends SceneTree
# Public suite uses the existing stock streams as stand-ins. Optional private
# check also verifies every actual licensed variant, including secondary layers.
const Sound = preload("res://scripts/audio/sfx.gd")
const Bank = Sound.SpaceBank
const Dev = preload("res://scripts/build_profile.gd")
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")
var service
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func reset() -> void:
	service.stop_all()
	service._last_played.clear()


func private_voices() -> Array:
	return service.players.filter(func(p): return p.playing and p.get_meta(&"private_take", false))


func heard(id: StringName) -> bool:
	return private_voices().any(func(p): return p.get_meta(&"event") == id)


func run() -> void:
	await process_frame
	service = root.get_node("Sfx")
	var original := ConfigFile.new()
	original.load(Prefs.PATH)
	Dev.lock()
	# Old optional-preview flags cannot keep the standard mix disabled.
	var legacy := ConfigFile.new()
	legacy.set_value("sfx", "gdc_space", false)
	legacy.set_value("sfx", "gdc_ground", false)
	legacy.set_value("sfx", "gdc_interface", false)
	legacy.set_value("sfx", "gdc_starfront", false)
	legacy.save(Prefs.PATH)
	var migrated := Sound.new()
	root.add_child(migrated)
	check(migrated.space_preview_active() and migrated.ground_preview_active()
		and migrated.interface_preview_active() and migrated.starfront_preview_active()
		and migrated.space_requested() and migrated.ground_requested()
		and migrated.interface_requested() and migrated.starfront_requested(),
		"Legacy opt-in flags do not disable standard mix on startup")
	migrated.free()
	service.set_volume(1.0, false)
	check(service.space_preview_active() and service._space_bank != null, "Standard GDC space bank active in locked play")
	check(service.set_space_preview(false, false) == ERR_UNAUTHORIZED, "Developer lock gates A/B override")
	var settings = load("res://scripts/ui/settings_menu.gd").new()
	root.add_child(settings)
	check(not settings._space_toggle.visible, "Checkbox hidden in ordinary play")
	Dev.unlock(Dev.DEVELOPER_PIN)
	settings._refresh_developer_controls()
	check(settings._space_toggle.visible, "Developer checkbox visible")
	settings._space_toggle.button_pressed = false
	settings._space_toggle.button_pressed = true
	var config := ConfigFile.new()
	config.load(Prefs.PATH)
	check(config.get_value("sfx", "gdc_space_enabled", false) and service.space_requested(), "Real checkbox persists opt-in")
	settings.queue_free()
	await process_frame
	var bank = service._space_bank
	var required := "--require-private" in OS.get_cmdline_user_args()
	var fixture := Bank.new()
	# Glass impacts and glass ticks are explicitly retired across this bank.
	var prohibited := ["15-033", "15-037", "16-049", "15-076"]
	var sustained := ["hull_repair", "shield_restore", "transfer", "materials_gain", "energy_gain", "crew_gain", "resource_drain", "production_gain", "production_loss"]
	for id in Bank.CUES:
		var spec: Array = Bank.CUES[id]
		if spec.size() > 6:
			check(Bank.CUES.has(spec[6]) and Bank.CUES[spec[6]].size() == 6, "One-level layer " + id)
		if required:
			var real = bank.resolve(id)
			check(real != null and real.streams.size() == spec[0].split(" ").size(), "All variants installed for " + id)
			if real != null and id in sustained:
				for take in real.streams:
					check(take.get_length() / float(spec[2]) >= 0.85, "Sustained feedback for " + id)
		for slot in spec[0].split(" "):
			check(not slot in prohibited, "No retired glass source for " + id)
			if slot != Bank.BUNDLED_SHATTER:
				fixture.cache[slot] = service.catalog.find_event(&"hull_hit").streams[0]
	var fracture = bank.resolve(&"shield_break")
	var stock_fracture: AudioStream = service.catalog.find_event(&"shield_break").streams[0]
	check(fracture != null and fracture.streams.size() == 1
		and fracture.streams[0] == stock_fracture
		and is_equal_approx(fracture.streams[0].get_length(), 0.53)
		and is_equal_approx(fracture.volume_db, -7.0)
		and is_equal_approx(fracture.pitch_scale, 1.0)
		and Bank.CUES.shield_break.size() == 6,
		"Standard shield collapse uses the short original electronic fracture without a layered tail")
	check(bank.bytes <= Bank.LIMIT, "Bank within compressed byte cap")
	print("Space SFX private bytes checked ", bank.bytes)
	var board := Node.new()
	var effect := Node.new()
	root.add_child(board)
	board.add_child(effect)
	board.set_meta(&"space_audio_board", true)
	reset()
	bank.cache[&"breach"] = null
	check(Sound.space(&"breach", effect, &"hull_hit") and private_voices().is_empty(), "Missing replacement uses stock")
	check(not Sound.space(&"breach", effect), "Missing supplement stays silent")
	service.set_qvantor_preview(true, false)
	check(Sound.space(&"breach", effect, &"hull_hit") and private_voices().is_empty()
		and service.event_for(&"hull_hit") != service.catalog.find_event(&"hull_hit"), "Fallback respects alternate bank")
	service.set_qvantor_preview(false, false)
	service._space_bank = fixture
	reset()
	check(Sound.play(&"ship_departure", root) and private_voices().is_empty(), "Same event outside battle stays stock")
	check(not Sound.space(&"approach", root), "Non-board supplemental cue stays silent")
	check(Sound.play(&"weapon_missile", effect) and heard(&"flight"), "Launch has separate flight layer")
	check(not Sound.play(&"weapon_torpedo", effect), "Launch throttle never leaks stock event")
	check(private_voices().size() == 2, "Two bounded layers")
	service.stop_space(board)
	check(private_voices().is_empty() and service.players.any(func(p): return p.playing), "Cancel preserves unrelated audio")
	var last := -1
	seed(178)
	var expected := randi()
	seed(178)
	for i in 12:
		reset()
		check(Sound.play(&"hull_hit", effect), "Collision sounds")
		var index: int = service._last_take[&"hull_hit"]
		check(index != last, "No immediate repeat")
		last = index
	check(randi() == expected, "Audio leaves global RNG untouched")
	for id in Bank.CUES: Sound.space(id, effect)
	check(service.players.size() == Sound.POOL_SIZE and private_voices().size() <= 12, "Shared pool bounded")
	service.set_volume(0.0, false)
	check(private_voices().is_empty() and not Sound.play(&"hull_hit", effect), "Mute clears tails")
	service.set_volume(0.5, false)
	reset()
	check(Sound.space(&"engine", effect), "Finite engine")
	effect.free()
	check(private_voices().is_empty(), "Scope teardown stops engine")
	board.free()

	check(Bank.timed("asteroid", {"hit":false}) == &"miss" and Bank.timed("asteroid", {"hit":true}) == &"asteroid", "Asteroid provenance")
	check(Bank.launch("32_antimatter_lance", Weapons.for_identity("32_antimatter_lance"), &"weapon_heavy") == &"antimatter", "Signature")
	check(Bank.launch("", Weapons.styles[&"missile_swarm"], &"weapon_missile") == &"swarm", "Multi-projectile salvo")
	check(Bank.hull(&"hull_hit", 12, true, true) == &"hull_spend" and Bank.hull(&"hull_hit", 12, false, true) == &"pierce", "Payment before pierce before intensity")
	var provenance := {}
	var accents := Bank.annotate([
		{"kind":"transfer", "amount":0}, {"kind":"effect_applied", "amount":0, "outcome":"declined"},
		{"kind":"shield_sacrifice", "amount":-4, "side":"player"},
		{"kind":"hull_damage", "amount":-4, "side":"enemy", "piercing":2},
		{"kind":"repair", "requested":6, "amount":0},
	], provenance)
	check(accents == [&"blocked"] and provenance == {"shield_payment":"player", "pierced":"enemy"},
		"Empty transfer and declined status stay silent, real payments and suppression retain provenance")
	await battle_checks()
	original.save(Prefs.PATH)
	Dev.lock()
	service.refresh_qvantor_access()
	check(service.space_preview_active() and service._space_bank != null and private_voices().is_empty(), "Relock retains standard bank without stale scene voices")
	print("Space SFX: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func battle_checks() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	Prefs.set_battle_vfx(true)
	Prefs.set_skip_cinematics(false)
	Prefs.set_ui_motion(1)
	var board = load("res://scenes/board_3d.tscn").instantiate()
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	board.enemy_timer.paused = true
	var fx = board.battle_effects
	fx.enabled = true
	var before: Dictionary = board._both_states()
	before.enemy.shields = 7
	var after := before.duplicate(true)
	reset()
	fx.play_changes(before, after)
	check(private_voices().is_empty(), "No actual change is silent")
	after.enemy.shields = 4
	fx.play_changes(before, after, "", "", 0, true)
	check(heard(&"shield_hit") and not heard(&"shield_break") and not heard(&"hull_hit"), "Ordinary absorption has no shatter or Hull strike")
	reset()
	after.enemy.shields = 0
	after.enemy.hull -= 3
	fx.play_changes(before, after, "", "", 0, true, false, {"pierced":"enemy"})
	check(heard(&"shield_break") and heard(&"pierce"), "Committed split contact")
	var fractures := private_voices().filter(func(p): return p.get_meta(&"event") == &"shield_break")
	check(fractures.size() == 1 and fractures[0].stream is AudioStreamWAV
		and is_equal_approx(fractures[0].stream.get_length(), 0.53)
		and not heard(&"field_fall") and not heard(&"shield_hit"), "One original fracture, no extra field tail on actual collapse")
	reset()
	fx.play_changes(after, after)
	check(not heard(&"shield_break"), "Already depleted shield never replays the collapse")
	reset()
	var payment := before.duplicate(true)
	payment.player.shields = 0
	fx.play_changes(before, payment, "", "", 0, true, false, {"shield_payment":"player"})
	check(heard(&"shield_spend") and not heard(&"shield_break"), "Shield sacrifice keeps its payment cue")
	reset()
	var original_bank = service._space_bank
	var empty_bank := Bank.new()
	empty_bank.roots = []
	service._space_bank = empty_bank
	fx.play_changes(before, payment, "", "", 0, true, false, {"shield_payment":"player"})
	check(service.players.any(func(p): return p.playing and p.get_meta(&"event") == &"shield_hit")
		and not service.players.any(func(p): return p.playing and p.get_meta(&"event") == &"shield_break"),
		"Stock-only shield payment does not use the collapse cue")
	reset()
	fx.play_changes(before, after, "", "", 0, true, false, {"pierced":"enemy"})
	check(heard(&"shield_break") and not heard(&"field_fall"), "Ordinary play without any private recordings still uses the short fracture")
	Sound.space_board(fx).set_meta(&"space_audio_skip", true)
	reset()
	check(not Sound.space(&"shield_break", fx, &"shield_break"), "Skip suppresses the bundled fracture even without private recordings")
	Sound.space_board(fx).set_meta(&"space_audio_skip", false)
	service._space_bank = original_bank
	reset()
	after.enemy.hull = 0
	fx.play_changes(before, after, "", "", 0, true)
	check(heard(&"breach") and not heard(&"ship_destroyed"), "Only breakup owns 3D kill explosion")
	reset()
	fx.play_timed_event("nebula_miss", "enemy")
	check(heard(&"miss") and private_voices().size() == 1, "Miss has no contact")
	reset()
	var commands = board.command_director
	commands.active = true
	Sound.space(&"engine", board)
	commands.skip()
	check(private_voices().is_empty() and not Sound.play(&"card_play", fx), "Fast-forward mutes private command cues")
	commands.end(board)
	check(Sound.play(&"card_play", fx), "Command end restores normal playback")
	reset()
	board.engagement_profile = {"name":"front"}
	board.initialize_engagement_entrance()
	board.settle_engagement(0.1, 0)
	check(heard(&"engine") and not heard(&"maneuver"), "Movement bed at entrance")
	board.settle_engagement(0.4, 0)
	check(heard(&"maneuver"), "Front angle cut cues maneuver")
	board.settle_engagement(1, 0)
	check(private_voices().is_empty(), "Engagement handoff stops tails")
	reset()
	var director = board.cinematic_director
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	director.introduction()
	check(heard(&"approach") and heard(&"engine"), "Opening stage owns approach and engine")
	director.skip()
	check(private_voices().is_empty(), "Intro skip cuts both layers")
	reset()
	director.introduction()
	director.cancel()
	check(private_voices().is_empty(), "Intro cancel clears layers")
	Prefs.set_ui_motion(0)
	reset()
	director.introduction()
	check(not heard(&"approach"), "Reduced motion omits movement accent")
	director.cancel()
	Prefs.set_skip_cinematics(true)
	reset()
	director.introduction()
	check(private_voices().is_empty(), "Skipped intro is silent")
	Sound.space(&"engine", board)
	board.queue_free()
	await process_frame
	check(private_voices().is_empty(), "Board teardown clears engine")
	# The board started the autoload's MP3 player. Retire that fixture too
	# so it does not mask a private voice leak at process exit.
	for child in root.get_node("Music").get_children():
		if child is AudioStreamPlayer: child.stop()
	await create_timer(0.25).timeout
