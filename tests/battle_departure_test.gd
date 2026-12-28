extends SceneTree
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const VictoryTiming = preload("res://scripts/presentation/battle_cinematic_settings.gd")
var checks := 0
var failures := 0
var previous_skip := false


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func wait_until(condition: Callable, message: String) -> void:
	var deadline := Time.get_ticks_msec() + 40000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(condition.call(), message)


func snapshot(state: Resource) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Save.encode(state)))


func fresh() -> Node:
	Preferences.set_skip_cinematics(true)
	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.game_mode = "defense"
	host.rules.debug_seed = 717
	root.add_child(host)
	host.start_expedition(host.State.SkillProgress.LEGACY)
	host.state.defense.contact = 0
	host.start_battle(0, 707)
	var board: Node = host.battle
	board.enemy_timer.stop()
	board.battle_effects.enabled = false
	board.cinematic_settings = board.cinematic_settings.duplicate(true)
	board.cinematic_director.settings = board.cinematic_settings
	board.cinematic_settings.attack_seconds = .1
	board.cinematic_settings.orbit_seconds = .2
	board.cinematic_settings.boost_seconds = .2
	board.cinematic_settings.fade_seconds = .04
	return host


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/battle-sequencing")
	root.get_texture().get_image().save_webp(
		(
			"res://.godot/testlogs/battle-sequencing/%s-%s.webp"
			% [RenderingServer.get_current_rendering_method(), label]
		)
	)


func stage_capture(board: Node, label: String) -> void:
	await process_frame
	if is_instance_valid(board) and board.cinematic_director.active:
		await capture(label)


func result_ready(board: Node) -> bool:
	return (
		board.get_node("MatchResult").visible
		and not board._presentation_locked()
		and not board.resolving_card
		and not board.battle_effects.busy
	)


func boost_alignment(board: Node) -> void:
	var director = board.cinematic_director
	var forward: Vector3 = director.player.global_basis.x.normalized()
	var departure_pose: Transform3D = director.camera.global_transform
	check(
		forward.dot(director.camera.global_position - director.player.global_position) < 0,
		"Boost camera finishes behind the model's actual forward axis"
	)
	await process_frame
	await process_frame
	check(
		is_instance_valid(board) and director.active,
		"Unskipped boost remains active for its configured duration"
	)
	if is_instance_valid(board) and director.active:
		var body_delta: Vector3 = director.player.get_node("Body").position - director._body_rest
		var shield_delta: Vector3 = (
			director.player.get_node("Shield").position - director._shield_rest
		)
		check(
			body_delta.length() > 0 and body_delta.is_equal_approx(shield_delta),
			"Shield follows the accelerating hull instead of remaining at the battle anchor"
		)
		check(director.camera.global_transform.is_equal_approx(departure_pose), "Departure camera stays fixed through thrust")


func win(board: Node) -> void:
	board.enemy_hull = 0
	board._check_winner()
	board.refresh_display()
	await wait_until(
		func(): return result_ready(board), "Committed victory reaches usable result screen"
	)


func finish_upgrades(host: Node, interrupt := false) -> void:
	var board: Node = host.battle
	var salvage: int = host.state.salvage
	board._continue_encounter()
	check(host.state.active_battle == -1 and host.battle == null,
		"Existing result confirmation releases the live battle handle once")
	if host.state.pending_choice == "battle_reward":
		host.state.choose_battle_reward(false)
	host.show_outcome()
	check(host.state.pending_choice == "upgrade" and host.card_management.shade.visible,
		"Existing upgrade UI follows result confirmation")
	while host.state.pending_choice == "upgrade" and not host.state.upgrade_candidates().is_empty():
		host._upgrade(host.state.upgrade_candidates()[0].identity_key())
	check(host.state.pending_choice.is_empty() and host.state.salvage == salvage,
		"Upgrades complete without duplicate rewards")
	host.show_system()
	if interrupt:
		check(host._aftermath_running and board.cinematic_director.active, "Interrupt the live victory orbit")
		var revision: int = host.screen.view_revision
		var committed := snapshot(host.state)
		root.remove_child(host)
		# Screen exit and host cancellation each invalidate the view once.
		# An extra reset here means a scene was mounted during teardown.
		check(host.screen.view_revision == revision + 2 and host.phase == host.Phase.EXITED,
			"Exiting the director cannot remount a partially detached map")
		check(snapshot(host.state) == committed, "Teardown preserves the committed reward and RNG")
		return
	var deadline := Time.get_ticks_msec() + 40000
	var warp_hidden := true
	var aftermath_hidden := true
	while not (host._map_input_allowed() and host.phase == host.Phase.OVERVIEW) and Time.get_ticks_msec() < deadline:
		if host._aftermath_running and is_instance_valid(host.star_map):
			if is_instance_valid(host._return_board):
				warp_hidden = warp_hidden and not host.star_map.is_visible_in_tree()
			else:
				aftermath_hidden = aftermath_hidden and not host.star_map.interactive and not host.screen.overview_hud.is_visible_in_tree()
				for marker in host.star_map.markers.values():
					aftermath_hidden = aftermath_hidden and not marker.is_visible_in_tree()
		await process_frame
	check(host._map_input_allowed() and host.phase == host.Phase.OVERVIEW, "Departure and aftermath complete before map input")
	check(warp_hidden, "Strategic map remains hidden on every warp frame")
	check(aftermath_hidden, "Strategic labels and HUD stay hidden until the return settles")
	check(host.star_map.visible and host._map_input_allowed(),
		"Map input restored after the final pullback")
	check(not is_instance_valid(host._return_board) and not is_instance_valid(host._aftermath_wreck)
		and not is_instance_valid(host._aftermath_label), "Temporary presentation nodes are released")


func _initialize() -> void:
	previous_skip = Preferences.skip_cinematics()
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1280, 720)
	var timing := VictoryTiming.new()
	check(is_equal_approx(VictoryTiming.POST_VICTORY_PLAYBACK_RATE, 0.5), "Post-result departure uses local half-speed playback")
	for seconds in [timing.orbit_seconds, timing.engine_charge_seconds, timing.boost_seconds, timing.fade_seconds]:
		check(is_equal_approx(timing.post_victory_duration(seconds), timing.duration(seconds) * 2.0), "Departure beats take twice the previous time")
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	var baseline := fresh()
	await win(baseline.battle)
	await finish_upgrades(baseline)
	var expected := snapshot(baseline.state)
	baseline.free()
	await process_frame
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	for skipped_stage in ["", "victory_orbit", "engine_charge", "engine_boost", "fade_to_white", "preference"]:
		var host := fresh()
		var board: Node = host.battle
		var director = board.cinematic_director
		if skipped_stage.is_empty():
			board.cinematic_settings.boost_seconds = .38
		Preferences.set_skip_cinematics(skipped_stage == "preference")
		var events: Array = []
		var committed: Array = [{}]
		var post_rewards: Array = [{}]
		var progress := [0]
		host.state.progress_committed.connect(func(): progress[0] += 1)
		var rectangles: Array = []
		for slot in board.card_slots:
			rectangles.append(board.get_node(slot).get_global_rect())
		director.stage_changed.connect(func(stage):
			events.append(stage)
			if stage in ["victory_orbit", "engine_charge", "engine_boost", "fade_to_white"]:
				check(not host.star_map.is_visible_in_tree(), "No strategic PoI tags behind warp: " + stage)
				if stage == "victory_orbit": post_rewards[0] = snapshot(host.state)
				check(not board.get_node("MatchResult").visible and host.state.pending_choice.is_empty(),
					"Departure happens only after rewards are resolved")
				check(host.battle == null and not host._map_input_allowed(),
					"Committed return blocks new gameplay until map reveal")
				if not post_rewards[0].is_empty():
					check(snapshot(host.state) == post_rewards[0], "Warp never mutates committed reward state")
				if stage == "engine_boost" and skipped_stage.is_empty(): boost_alignment(board)
				if stage == "fade_to_white":
					check(board.victory_transition.curtain.color.r == 1.0, "Warp cuts to white")
			if stage == skipped_stage: director.skip()
			if skipped_stage.is_empty(): stage_capture(board, stage))
		board.get_node("MatchResult").visibility_changed.connect(func():
			if board.get_node("MatchResult").visible: events.append("result"))
		board.enemy_hull = 0
		board._check_winner()
		committed[0] = snapshot(host.state)
		check(board.lethal_cue_started and root.get_node("Music").current_track.is_empty(),
			"Lethal damage stops music immediately at the committed result")
		check(board.aftermath_before > board.aftermath_after, "Count is taken from real strategic force reduction")
		board.refresh_display()
		if director.kind == "destruction" and director.active:
			check(is_zero_approx(board.get_node("BattleView").offset_bottom), "Destruction stays in the full gameplay viewport")
			for i in board.card_slots.size():
				check(board.get_node(board.card_slots[i]).visible
					and board.get_node(board.card_slots[i]).get_global_rect() == rectangles[i],
					"Destruction preserves hand geometry")
		await wait_until(func(): return result_ready(board), "Victory reaches result screen before departure")
		check(board.victory_ready and events[-1] == "result", "Result is revealed before departure")
		check("victory_orbit" not in events and "engine_boost" not in events, "No premature warp")
		check(progress[0] == 1 and snapshot(host.state) == committed[0],
			"Combat presentation emits no extra reward commits")
		if skipped_stage.is_empty():
			await capture("victory-result")
		await finish_upgrades(host)
		if skipped_stage == "preference":
			check("engine_boost" not in events and "fade_to_white" not in events, "Skip preference bypasses departure")
		else:
			check(events.find("result") < events.find("victory_orbit") and events.count("fade_to_white") == 1,
				"Result precedes the single white handoff")
			if skipped_stage.is_empty():
				check(events.find("victory_orbit") < events.find("engine_charge")
					and events.find("engine_charge") < events.find("engine_boost")
					and events.find("engine_boost") < events.find("fade_to_white"),
					"Anticipation, boost and white flash occur in sequence")
		check(snapshot(host.state) == expected, "New presentation order preserves final save record")
		host.free()
		await process_frame
	var interrupted := fresh()
	Preferences.set_skip_cinematics(false)
	await win(interrupted.battle)
	await finish_upgrades(interrupted, true)
	interrupted.free()
	await process_frame
	# Defeat and ordinary EMP escape never enter the player's departure sequence.
	for outcome in ["defeat", "escape"]:
		var host := fresh()
		var board: Node = host.battle
		await wait_until(
			func(): return not board.resolving_card and not board.battle_effects.busy,
			"Initial turn is ready before legal non-victory action"
		)
		if outcome == "defeat":
			board.player_hull = 0
			board._check_winner()
			board.refresh_display()
		else:
			board.ftl.charge = board.ftl.charge_target
			board._warp_out()
			check(board.escaped_by_ftl, "Fully charged legal EMP escape actually resolves")
		await wait_until(
			func():
				return board.get_node("MatchResult").visible and not board._presentation_locked(),
			"Non-victory retains its existing result flow: " + outcome
		)
		check(
			not board.victory_started and board.cinematic_director.kind != "departure",
			"Defeat and ordinary FTL escape have no victory orbit"
		)
		host.free()
		await process_frame
	Preferences.set_skip_cinematics(previous_skip)
	print("Battle victory departure: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
