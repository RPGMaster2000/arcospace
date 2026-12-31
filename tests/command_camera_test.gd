extends SceneTree

const Framing = preload("res://scripts/presentation/cameras/camera_framing.gd")
const Board = preload("res://scenes/board_3d.tscn")
const Field = preload("res://scenes/battlefield_3d.tscn")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Fixture = preload("res://scripts/ui/semantic_audition.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Rustjack = preload("res://ships/enemy/rustjack.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func report_phase(phase: String, started: int) -> void:
	# Leave a last completed phase in the log even if the process times out.
	print("REGRESSION_METRIC " + JSON.stringify({
		"phase": phase, "seconds": (Time.get_ticks_msec() - started) / 1000.0
	}))


func run() -> void:
	# A standalone invocation still exercises the entire suite.
	await run_cases(["standard"] if "--split-camera" in OS.get_cmdline_user_args() else
		["standard", "multi_hit", "premium", "interruptions"])


func run_cases(groups: Array) -> void:
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(2)
	Preferences.set_skip_cinematics(false)
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == OS.get_cmdline_user_args()[0], "Requested backend active")
	if "standard" in groups:
		await compare_exchanges([0, 1, 4])
	if "multi_hit" in groups:
		await compare_exchanges([5, 7])
		await compare_premium([1])
	if "premium" in groups:
		await compare_premium([3, 4])
	if "interruptions" in groups:
		# In the combined suite these follow the wide missile exchange.
		root.size = Vector2i(1680, 720)
		await check_interruptions()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Command camera: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))


func compare_exchanges(indices: Array) -> void:
	for i in indices:
		var started := Time.get_ticks_msec()
		var sample: Dictionary = Fixture.WEAPON_CASES[i]
		# The undirected control records gameplay, RNG and signal order only.
		# Keep scene processing live and render every directed exchange.
		var drawing := RenderingServer.render_loop_enabled
		RenderingServer.render_loop_enabled = false
		var original := await exchange(sample, false)
		RenderingServer.render_loop_enabled = drawing
		var directed := await exchange(sample, true)
		for key in original: check(original[key] == directed.get(key), "%s preserves %s" % [sample.id, key])
		report_phase("exchange_" + sample.id, started)


func compare_premium(indices: Array) -> void:
	for index in indices:
		var started := Time.get_ticks_msec()
		await premium_exchange(Fixture.WEAPON_CASES[index])
		report_phase("premium_" + Fixture.WEAPON_CASES[index].id, started)


func check_interruptions() -> void:
	var remaining := Time.get_ticks_msec()
	await premium_preferences()
	await fallback_exclusivity()
	await ownership()
	await interrupted(false)
	await interrupted(true)
	await interrupted(true, true)
	await consecutive()
	report_phase("preferences_and_interruptions", remaining)


func make_board(player := 0) -> Node:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": player, "enemy_ship": Ships.ENEMIES.find(Rustjack), "modifier": 0}
	board.normal_battlefield = Field
	board.battle_setup = Setup.new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	var motion := board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate()
	motion.settings.enabled = false
	root.add_child(board)
	board.battle_effects.enabled = true
	board.modifier.configure(0, 4702)
	board.command_director.settings_override = Vector2i(0, 2)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	board.scripted_heavy_camera = false
	board._drift_enabled = false
	check(board.set_preview_camera(4), "Manual camera can be chosen before a command")
	return board


func exchange(sample: Dictionary, enabled: bool) -> Dictionary:
	root.size = Vector2i(1680, 720) if sample.id == "missile" else Vector2i(1280, 720)
	await process_frame
	var board := make_board(sample.get("ship", 0))
	var side: String = sample.get("actor", "player")
	Fixture.prepare(board, sample, side, 0)
	var director = board.command_director
	director.camera_choreography_enabled = enabled
	director.premium_camera_enabled = false
	director.settings_override = Vector2i(1, 2)
	var rig = board.cinematic_director.command_camera
	var lens: Camera3D = board.battle_camera
	var rest := lens.global_transform
	var fov := lens.fov
	var results: Array = []
	var turns: Array = []
	var contacts: Array = []
	board.turn_effects_resolved.connect(func(outcome): turns.append(outcome))
	board.command_resolved.connect(func(outcome):
		results.append(outcome)
		if enabled: check(rig.phase == "contact", "Commit follows delivery and precedes reaction"))
	director.beat_presented.connect(func(event):
		if event.kind != "attack": return
		contacts.append(rig.recipe)
		check(rig.active == enabled, "Exactly one optional camera owner")
		if not enabled: return
		check(not board.set_preview_camera(0), "Manual input cannot steal a live command")
		check(not rest.is_equal_approx(lens.global_transform), "Delivery visibly reframes")
		var view: Vector2 = board.cinematic_director.view.size
		var frame: Rect2 = board._flight_frame()
		frame = Rect2(frame.position / view, frame.size / view)
		for ship in board._ship_bounds:
			var box: AABB = board._ship_bounds[ship]
			var before := Framing.screen_bounds(rest, fov, view.aspect(), ship.global_transform, box)
			var after := Framing.screen_bounds(lens.global_transform, fov, view.aspect(), ship.global_transform, box)
			check(after.has_area() and frame.merge(before).grow(0.004).encloses(after), "Both hulls retain the authored margins"))
	check(await board._act(side, 0, false), "Command settled")
	check(results.size() == 1 and contacts.size() == (2 if sample.id == "pulse-overflow" else 1), "Single commit and ordered attacks")
	if enabled and sample.id == "missile": check(contacts == ["Guided arc"], "Guided recipe")
	check(not rig.active and rest.is_equal_approx(lens.global_transform) and is_equal_approx(fov, lens.fov), "Exact manual pose restored")
	var snapshot := command_record(board, results, turns)
	board.queue_free()
	await process_frame
	return snapshot


func command_record(board: Node, results: Array, turns: Array) -> Dictionary:
	return {"ships": board._both_states(), "events": results, "turns": turns, "winner": board.winner,
		"rng": [board.modifier.rng.state, board.hand.rng.state, board.enemy_hand.rng.state],
		"hands": [board.hand.cards, board.enemy_hand.cards].map(func(cards): return cards.map(func(card):
			return card.identity_key() if card != null else "")), "actor": board.current_actor, "round": board.turn_number}

func ownership() -> void:
	var board := make_board()
	var owner = board.cinematic_director
	var rig = owner.command_camera
	var lens: Camera3D = board.battle_camera
	var rest := lens.global_transform
	var events: Array[Dictionary] = [{"kind": "payment"}]
	check(board.acquire_command_camera(1, events) == null, "Utility leaves the camera with gameplay")
	var attack := {"kind": "attack", "side": "enemy", "index": 1, "requested": -10}
	events.append(attack)
	events.append({"kind": "shield_absorption", "side": "enemy", "after": 0})
	var poses := []
	for i in 2:
		check(board.acquire_command_camera(2, events) == rig, "Camera available after settlement")
		rig.prepare(attack, events, "player", "rail")
		rig.sample(1.0, true, Vector3.INF, Vector3.INF)
		poses.append(lens.global_transform)
		rig.contact()
		rig.consequence("shield_absorption")
		check(rig.phase == "collapse" and rig.subject == "enemy", "Collapse emphasizes the recipient")
		if i == 0: rig.release()
	check(not poses[0].is_equal_approx(poses[1]), "Repeated compositions vary without a random draw")
	owner.cancel()
	rig.sample(0.7, true, Vector3.INF, Vector3.INF)
	check(not rig.active and rest.is_equal_approx(lens.global_transform), "Cancelled delivery cannot overwrite the lens")
	board.scripted_heavy_camera = true
	check(board._allows_heavy_camera(), "Normal heavy script retains priority")
	Preferences.set_ui_motion(0)
	check(not board._allows_heavy_camera(), "Minimal Motion omits the scripted turn")
	Preferences.set_ui_motion(2)
	board.queue_free()
	await process_frame


func premium_exchange(sample: Dictionary) -> void:
	var baseline := await exchange(sample, true)
	var board := make_board(sample.get("ship", 0))
	board.scripted_heavy_camera = true # Normal gameplay leaves the old camera available.
	var side: String = sample.get("actor", "player")
	Fixture.prepare(board, sample, side, 0)
	board.command_director.settings_override = Vector2i(1, 2)
	var owner = board.cinematic_director
	var rig = owner.command_camera
	var lens: Camera3D = board.battle_camera
	var rest := lens.global_transform
	var fov := lens.fov
	var cuts: Array[String] = []
	var poses: Array[Transform3D] = []
	var lenses: Array[float] = []
	var results := []
	var turns := []
	var generic_stages := []
	owner.stage_changed.connect(func(stage):
		if stage == "beam_charge": generic_stages.append(stage))
	board.turn_effects_resolved.connect(func(outcome): turns.append(outcome))
	var on_shot_changed := func(label):
		cuts.append(label)
		poses.append(lens.global_transform)
		lenses.append(lens.fov)
		check(rig.active and not owner.active, "Premium sequence owns the single lens")
		for ship in board._ship_bounds:
			var box: AABB = board._ship_bounds[ship]
			check(not box.grow(0.30).has_point(ship.to_local(lens.global_position)), "Cut clears each hull")
		var axis: Vector3 = owner.player.global_position.direction_to(owner.enemy.global_position)
		check(lens.global_basis.x.dot(axis) * rest.basis.x.dot(axis) > 0.0, "Cut stays on the gameplay side of the combat axis")
	rig.shot_changed.connect(on_shot_changed)
	board.battle_effects.weapon_presented.connect(func(_side, _kind):
		var missile: bool = sample.id == "missile"
		check(cuts.size() == (1 if missile else 2) and rig.phase == "launch" and results.is_empty(), "Release uses the authored shot before the weapon cue")
		if missile:
			check(cuts == ["Incoming salvo"] and poses[0].is_equal_approx(lens.global_transform)
				and is_equal_approx(lenses[0], lens.fov), "Missile release holds the preparation camera without a cut"))
	board.command_resolved.connect(func(outcome):
		results.append(outcome)
		var missile: bool = sample.id == "missile"
		check(cuts.size() == (1 if missile else 3) and rig.shot == ("Incoming salvo" if missile else "Defender impact")
			and rig.active and rig.phase == "contact", "Actual contact retains the authored camera before the commit"))
	check(await board._act(side, 0, false), "Premium exchange settles")
	var expected: Array = {
		"rail-heavy": ["Low-angle charge", "Over the shoulder"],
		"cutting-beam": ["Hull graze", "Beam traverse"],
		"missile": ["Incoming salvo"],
	}[sample.id]
	if sample.id != "missile": expected.append_array(["Defender impact", "Hull penetration"])
	expected.append("Gameplay")
	check(cuts == expected, "%s uses authored cuts in order: %s" % [sample.id, cuts])
	check(generic_stages.is_empty(), "%s never starts a generic high-damage shot" % sample.id)
	if poses.size() >= 3:
		for i in 2:
			var degrees := rad_to_deg(poses[i].basis.get_rotation_quaternion().angle_to(
				poses[i + 1].basis.get_rotation_quaternion()))
			check(degrees >= 14.0 and absf(lenses[i] - lenses[i + 1]) >= 4.0, "Cuts change both perspective and FOV")
	check(not rig.active and rest.is_equal_approx(lens.global_transform) and is_equal_approx(fov, lens.fov), "Premium camera restores CAM")
	var snapshot := command_record(board, results, turns)
	for key in baseline: check(baseline[key] == snapshot[key], "Premium %s preserves %s" % [sample.id, key])
	# The observer captures the RefCounted camera itself. Disconnect after
	# all assertions, before freeing its Node owner, to break that reference cycle.
	rig.shot_changed.disconnect(on_shot_changed)
	board.queue_free()
	await process_frame


func premium_preferences() -> void:
	var board := make_board()
	board.scripted_heavy_camera = true
	var rig = board.cinematic_director.command_camera
	var director = board.command_director
	var cuts := []
	var scripts := []
	rig.shot_changed.connect(func(label): cuts.append(label))
	board.cinematic_director.started.connect(func(): scripts.append(board.cinematic_director.kind))
	Fixture.prepare(board, Fixture.WEAPON_CASES[1], "player", 0)
	check(await board._act("player", 0, false), "Rapid still resolves the premium card")
	director.settings_override = Vector2i(1, 2)
	Preferences.set_ui_motion(0)
	Fixture.prepare(board, Fixture.WEAPON_CASES[1], "player", 0)
	check(await board._act("player", 0, false), "Minimal Motion still resolves the premium card")
	Preferences.set_ui_motion(2)
	Preferences.set_skip_cinematics(true)
	Fixture.prepare(board, Fixture.WEAPON_CASES[1], "player", 0)
	check(await board._act("player", 0, false), "Skip Cinematics still resolves the premium card")
	Preferences.set_skip_cinematics(false)
	check(cuts.is_empty() and scripts.is_empty() and not rig.active, "Reduced playback modes avoid cinematic cuts")
	board.queue_free()
	await process_frame


func fallback_exclusivity() -> void:
	# Disable the bespoke camera to exercise the exact circumstance in which
	# the generic heavy shot used to be selected instead.
	for card in [load("res://cards/27_missile_barrage.tres").with_upgrade(1),
			load("res://cards/21_phase_lance.tres").with_upgrade(2)]:
		var board := make_board()
		board.scripted_heavy_camera = true
		board.command_director.premium_camera_enabled = false
		board.command_director.settings_override = Vector2i(1, 2)
		var heavy := []
		board.cinematic_director.stage_changed.connect(func(stage):
			if stage == "beam_charge": heavy.append(stage))
		Fixture.prepare(board, {"card": card, "target": {"shields": 0}}, "player", 0)
		board.hand.cards[0] = card
		var hull: int = board.enemy_hull
		check(await board._act("player", 0, false), "%s settles with bespoke camera disabled" % card.card_name)
		check(board.enemy_hull == hull - int(card.effects.damage), "%s still applies actual damage" % card.card_name)
		check(heavy.size() == (0 if card.card_name.begins_with("Missile Barrage") else 1),
			"%s uses generic heavy camera only when no bespoke identity exists" % card.card_name)
		board.queue_free()
		await process_frame


func track_action(board: Node, result: Array) -> void:
	result.append(await board._act("player", 0, false))


func interrupted(cancel: bool, premium := false) -> void:
	var board := make_board()
	Fixture.prepare(board, Fixture.WEAPON_CASES[1], "player", 0)
	var rig = board.cinematic_director.command_camera
	var lens: Camera3D = board.battle_camera
	var rest := lens.global_transform
	var director = board.command_director
	director.settings_override = Vector2i(2, 0)
	director.premium_camera_enabled = premium
	var commits := []
	board.command_resolved.connect(func(events): commits.append(events))
	# Director release can precede the rest of the board's action coroutine.
	var result := []
	track_action(board, result)
	var delivery_deadline := Time.get_ticks_msec() + 7000
	while rig.phase != "delivery" and Time.get_ticks_msec() < delivery_deadline: await process_frame
	check(rig.phase == "delivery" and rig.active and director.toggle_pause(), "Pause in flight")
	var paused := lens.global_transform
	await create_timer(0.1).timeout
	check(paused.is_equal_approx(lens.global_transform) and commits.is_empty(), "No competing camera or early commit")
	if cancel:
		board.checkpoint_exit = true
		board.battle_effects.cancel_preview()
	else:
		director.skip()
	# Rendering the flight and pause can consume the delivery budget before
	# skip/cancel even starts. Bound release independently from delivery.
	var release := Time.get_ticks_msec()
	while (director.active or result.is_empty()) and Time.get_ticks_msec() - release < 7000: await process_frame
	report_phase("cancel_premium" if premium else ("cancel" if cancel else "skip"), release)
	check(not result.is_empty(), "Interrupted action returns before the board is freed")
	check(not director.active and not rig.active and rest.is_equal_approx(lens.global_transform), "Interrupt restores the manual pose")
	check(commits.size() == int(not cancel), "Finish commits once, cancelled shot never commits")
	board.queue_free()
	await process_frame


func consecutive() -> void:
	var board := make_board()
	var rig = board.cinematic_director.command_camera
	var phases := []
	board.command_director.beat_presented.connect(func(event):
		if event.kind == "attack": phases.append(rig.active))
	Fixture.prepare(board, Fixture.WEAPON_CASES[0], "player", 0)
	board.enemy_hand.cards[0] = Fixture.WEAPON_CASES[4].card
	check(await board._act("player", 0, false), "Rapid playback")
	Preferences.set_ui_motion(0)
	check(await board._act("enemy", 0, false), "Minimal Motion")
	check(phases == [true, false] and not rig.active and board.set_preview_camera(0), "Consecutive commands release before manual selection")
	board.queue_free()
	await process_frame


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
