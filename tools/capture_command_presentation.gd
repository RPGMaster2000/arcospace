extends SceneTree
## Native captures run the same Board commands as the Combat Bench.
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
const Build = preload("res://scripts/build_profile.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const CardCatalogue = preload("res://scripts/expedition/faction_doctrines.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")
const Director = preload("res://scripts/presentation/command_presentation_director.gd")
const Measurements = preload("res://tools/presentation_measurements.gd")
const Traps = preload("res://scripts/ui/trap_audition.gd")
const Semantic = preload("res://scripts/ui/semantic_audition.gd")
const CASES := [
	["laser", preload("res://cards/12_laser_burst.tres"), 11],
	["reinforce", preload("res://cards/75_adaptive_command.tres"), 12],
	["power", preload("res://cards/82_power_siphon.tres"), 8],
	["transfer", preload("res://cards/22_energy_siphon.tres"), 12],
]

var output: String
var failed := false
var completed := false
var committed := false
var events: Array[Dictionary] = []
var marks: Dictionary = {}


func _initialize() -> void: run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	if "--audit" in args:
		write_catalogue()
		quit(int(failed))
		return
	Build.unlock(Build.DEVELOPER_PIN)
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	root.size = Vector2i(1680, 720) if "--wide" in args else Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	var compact := "--compact" in args
	var trap_capture := "--traps" in args
	var ordinary := "--ordinary" in args
	var premium := "--premium" in args
	var camera := "--camera" in args or premium
	var weapons := "--weapons" in args or (camera and not trap_capture and not ordinary)
	var evidence := "--evidence" in args
	var profile := Measurements.new(self, output.path_join("profile.jsonl"), {
		"fixture": "stage12e-camera" if camera else "stage12d-weapons" if weapons else ("stage12-traps" if trap_capture else ("stage12c-ordinary" if ordinary else "stage12-command")),
		"compact": compact, "seed": 4702,
		"evidence": "--evidence" in args})
	var console = lab.console
	var spec: Dictionary = console.configuration.duplicate()
	var samples: Array = []
	for sample in CASES:
		samples.append({"name": sample[0], "card": sample[1], "shields": sample[2], "actor": "player", "discard": false})
	if trap_capture:
		samples.clear()
		for i in Traps.TRAPS.size():
			var trap: Resource = Traps.TRAPS[i]
			var kind: String = trap.effects.trap.kind
			samples.append({"name": kind, "card": Traps.fixture(trap), "trap": trap,
				"actor": "player" if i % 2 == 0 else "enemy", "discard": kind in ["reserve", "salvage"]})
		var salvo: Resource = Traps.TRAPS[2]
		samples.append({"name": "terminal", "card": Traps.fixture(Traps.TRAPS[4]), "trap": salvo,
			"actor": "player", "discard": false, "condition": 3})
		samples.append({"name": "simultaneous", "card": Traps.fixture(Traps.TRAPS[4]), "trap": salvo,
			"actor": "enemy", "discard": false, "condition": 4})
	elif ordinary or weapons:
		samples.clear()
		var fixtures := Semantic.WEAPON_CASES if weapons else Semantic.CASES
		for i in fixtures.size():
			var fixture: Dictionary = fixtures[i]
			samples.append({"name": fixture.id, "fixture": fixture,
				"actor": fixture.get("actor", "player" if weapons or i % 2 == 0 else "enemy"), "discard": false})
	if premium:
		samples = samples.filter(func(s): return s.name in ["rail-heavy", "missile", "cutting-beam"])
	var family := args.find("--family")
	if family >= 0 and family + 1 < args.size():
		var names := args[family + 1].split(",")
		samples = samples.filter(func(s): return s.name in names)
	if samples.is_empty():
		fail("No matching capture fixtures")
		quit(1)
		return
	for sample in samples:
		var baseline: Dictionary = {}
		for mode in ["stage12e" if premium else "stage12d" if camera else "stage12c" if weapons else "established", "choreography"]:
			if weapons: spec.player = sample.fixture.get("ship", 0)
			console.start_scenario(spec)
			var board: Node = console.board
			var deadline := Time.get_ticks_msec() + 20000
			while not board.card_input_ready() and Time.get_ticks_msec() < deadline:
				await process_frame
			if not board.card_input_ready():
				fail("Production combat did not become ready")
				quit(1)
				return
			console.chrome.hide()
			board.enemy_timer.paused = true
			board.player_energy = 50
			board.player_crew = 50
			board.enemy_energy = 3
			var design: Resource = board.interface_design.duplicate()
			design.compact = compact
			board.audition_interface(design, false, camera)
			board.set_preview_camera(4)
			board.command_director.pilots_enabled = camera or weapons or mode == "choreography"
			board.command_director.weapon_choreography_enabled = camera or mode == "choreography"
			board.command_director.camera_choreography_enabled = premium or (camera and mode == "choreography")
			board.command_director.premium_camera_enabled = premium and mode == "choreography"
			if camera:
				# Isolate the same eight ordered commands as 12D. Exercise the
				# production heavy threshold separately with --scripted.
				OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
				console.configure_heavy_camera("--scripted" in args or (premium and mode == "choreography"))
			if "--cinematic" in args:
				OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
				board.command_director.settings_override = Vector2i(2, 0)
			if trap_capture:
				Traps.install(board, sample.trap, "enemy" if sample.actor == "player" else "player", sample.card,
					"--legacy" in args, sample.get("condition", 0))
			elif ordinary or weapons:
				Semantic.prepare(board, sample.fixture, sample.actor, 0)
			else:
				board.enemy_shields = sample.shields
				console.inject(sample.card, "player", 0)
			var record := await capture_action(board, sample.name + "-" + mode, evidence,
				sample.actor, sample.discard, trap_capture or ordinary, weapons)
			if camera or "--cinematic" in args: OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
			profile.write("command", record)
			if mode != "choreography": baseline = record
			elif record.get("state") != baseline.get("state") or record.get("events") != baseline.get("events") \
					or record.get("turn_events") != baseline.get("turn_events"):
				fail("Production outcome differs between presentation paths for " + sample.name)
	root.get_node("Music").play_track("", true)
	console.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab._stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab.queue_free()
	for frame in 8: await process_frame
	print("Stage 12 native commands: %d failures" % int(failed))
	quit(int(failed))


func capture_action(board: Node, name: String, evidence: bool, actor := "player", discard := false,
		trap := false, weapons := false) -> Dictionary:
	var view := board.battle_camera.get_viewport() as SubViewport
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for frame in Measurements.WARM_FRAMES: await process_frame
	completed = false
	committed = false
	events = []
	marks = {}
	var beats: Array[Dictionary] = []
	var turn_events: Array[Dictionary] = []
	var capture_beats: Array[String] = []
	var motion: Node = board.get_node("CardMotion")
	var premium := "--premium" in OS.get_cmdline_user_args()
	var camera_run := premium or "--camera" in OS.get_cmdline_user_args()
	var cuts := PackedStringArray()
	var rig = board.cinematic_director.command_camera
	rig.shot_changed.connect(func(label): cuts.append(label))
	if evidence and camera_run: await capture_frame(name + "-establishing")
	var started := Time.get_ticks_usec()
	board.command_resolved.connect(func(outcome):
		committed = true
		events = outcome
		marks.contact_ms = (Time.get_ticks_usec() - started) / 1000.0, CONNECT_ONE_SHOT)
	board.action_finished.connect(func(_side, _discard): completed = true, CONNECT_ONE_SHOT)
	board.turn_effects_resolved.connect(func(outcome):
		for event: Dictionary in outcome:
			var entry := event.duplicate()
			entry.erase("exchange")
			turn_events.append(entry))
	board.command_director.beat_presented.connect(func(event):
		var phase := "%02d-%s" % [event.index, event.kind]
		if event.kind in ["shield_restore", "shield_strip", "shield_absorption", "armor_prevention", "hull_damage",
				"resource", "production", "theft_prevention", "disruption_prevention", "transfer", "drain",
				"repair", "plating", "effect_applied", "effect_spent"]:
			capture_beats.append(phase)
		beats.append({"index": event.index, "kind": event.kind, "side": event.side, "stat": event.stat, "amount": event.amount,
			"ms": (Time.get_ticks_usec() - started) / 1000.0}))
	board.battle_effects.feedback_started.connect(func(kind, _side, _amount):
		if kind == &"transfer" and not marks.has("transfer_ms"):
			marks.transfer_ms = (Time.get_ticks_usec() - started) / 1000.0
		if kind in [&"materials", &"energy", &"crew"] and committed and not marks.has("gain_ms"):
			marks.gain_ms = (Time.get_ticks_usec() - started) / 1000.0)
	board._act(actor, 0, discard)
	var deadline := Time.get_ticks_msec() + 15000
	var prior := started
	var intervals := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var peak_draws := 0
	var peak_effects := 0
	var captured := {}
	var delivery_ids := {}
	var delivery_started := 0
	while not completed and Time.get_ticks_msec() < deadline:
		await process_frame
		if evidence and not camera_run and not weapons and is_instance_valid(motion.action_card):
			motion.action_card.modulate.a = 0.0
		var now := Time.get_ticks_usec()
		intervals.append((now - prior) / 1000.0)
		prior = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		peak_draws = maxi(peak_draws, RenderingServer.viewport_get_render_info(rid,
			RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		peak_effects = maxi(peak_effects, Measurements.tracked_effects(board.battle_effects))
		var phase := ""
		if camera_run and rig.active:
			marks.camera_recipe = rig.recipe
			marks.camera_angle = maxf(marks.get("camera_angle", 0.0), rad_to_deg(
				rig.rest.basis.get_rotation_quaternion().angle_to(board.battle_camera.global_basis.get_rotation_quaternion())))
		if board.cinematic_director.active: marks.scripted = board.cinematic_director.kind
		var revealed := board.get_node_or_null("TrapPresentation")
		if weapons:
			var shot = board.battle_effects.active_beam
			if is_instance_valid(shot) and shot.visible and not shot.is_queued_for_deletion():
				if shot.get("charging") and not captured.has("anticipation") and (not rig.active or rig.charge_progress > 0.64): phase = "anticipation"
				elif not shot.get("charging") and shot.get("release") < 0:
					if not captured.has("launch"): phase = "launch"
					elif shot.get("flight_progress") >= 0.53 and not captured.has("travel"): phase = "travel"
			if committed and not captured.has("contact"): phase = "contact"
			if camera_run and committed and phase.is_empty() and not captured.has("reaction") and (rig.phase in ["penetration", "overflow"] or now - started > marks.contact_ms * 1000.0 + 460000):
				phase = "reaction"
			if camera_run and rig.phase == "recovery" and not captured.has("recovery") and rig.recovery_progress >= 0.40:
				phase = "recovery"
			elif not rig.active and phase.is_empty() and committed and not captured.has("recovery") and now - started > marks.contact_ms * 1000.0 + 330000:
				phase = "recovery"
		elif trap and revealed != null and revealed.stage == "revealed" and not captured.has("reveal"):
			phase = "reveal"
		elif trap and not capture_beats.is_empty():
			phase = capture_beats.pop_front()
		elif committed and not captured.has("contact"): phase = "contact"
		elif marks.has("gain_ms") and not captured.has("consequence"):
			phase = "consequence"
		elif marks.has("transfer_ms") and not captured.has("transfer") \
				and now - started > marks.transfer_ms * 1000.0 + 72000:
			phase = "transfer"
		elif trap and is_instance_valid(board.battle_effects.active_beam) and board.battle_effects.active_beam.visible:
			var id: int = board.battle_effects.active_beam.get_instance_id()
			if not delivery_ids.has(id):
				delivery_ids[id] = delivery_ids.size()
				delivery_started = now
			var delivery := "weapon-%02d" % (delivery_ids[id] + 1)
			if now - delivery_started >= 70000 and not captured.has(delivery):
				phase = delivery
		elif not committed and is_instance_valid(board.battle_effects.active_beam) \
				and board.battle_effects.active_beam.visible and not captured.has("delivery"):
			phase = "delivery"
		if evidence and not phase.is_empty():
			captured[phase] = true
			await capture_frame(name + "-" + phase)
	if not completed or events.is_empty():
		fail("Action did not settle with an ordered result for " + name)
		return {}
	if name.ends_with("choreography") and premium and cuts.size() < 3:
		fail("Missing premium cuts for " + name)
	var scripted: bool = camera_run and "--scripted" in OS.get_cmdline_user_args() and marks.get("scripted") == "heavy_beam"
	if name.ends_with("choreography") and camera_run and weapons and not scripted:
		if not marks.has("camera_angle"): fail("No command camera owner for " + name)
	if name.ends_with("choreography") and board.command_director.recipe.is_empty() and not scripted:
		fail("Pilot fell back to established playback for " + name)
	if trap and name.ends_with("choreography") and beats.is_empty():
		fail("Command fell back to established playback for " + name)
	if trap and ((name.begins_with("terminal-") and board.winner != "enemy") \
			or (name.begins_with("simultaneous-") and board.winner != "draw")):
		fail("Unexpected terminal outcome for " + name)
	marks.duration_ms = (Time.get_ticks_usec() - started) / 1000.0
	if evidence: await capture_frame(name + "-settled")
	var state: Dictionary = {"ships": board._both_states(), "rng": str(board.modifier.rng.state),
		"actor": board.current_actor, "round": board.turn_number, "winner": board.winner,
		"hand_rng": [str(board.hand.rng.state), str(board.enemy_hand.rng.state)],
		"hands": [board.hand.cards.map(_identity), board.enemy_hand.cards.map(_identity)]}
	var ordered: Array[Dictionary] = []
	for event in events:
		var entry := event.duplicate()
		entry.erase("exchange")
		ordered.append(entry)
	return marks.merged({"sample": name, "cuts": Array(cuts), "state": state, "events": ordered, "beats": beats,
		"turn_events": turn_events, "frames": intervals.size(),
		"median_ms": Measurements.percentile(intervals, 0.5), "p95_ms": Measurements.percentile(intervals, 0.95),
		"viewport_cpu_ms": Measurements.percentile(cpu, 0.5), "viewport_gpu_ms": Measurements.percentile(gpu, 0.5),
		"peak_draws": peak_draws, "peak_effects": peak_effects, "scale": view.scaling_3d_scale})


func capture_frame(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_webp(output.path_join(name + ".webp"), true, 0.90) != OK:
		fail("Could not save frame " + name)


func _identity(card: Resource) -> String:
	return card.identity_key() if card != null else ""


func write_catalogue() -> void:
	var file := FileAccess.open(output.path_join("catalogue.csv"), FileAccess.WRITE)
	if file == null:
		fail("Could not write catalogue")
		return
	file.store_csv_line(PackedStringArray(["identity", "upgrade", "weapon_profile", "authored_effect_keys",
		"conditional_branches", "trap_kind", "stage12a_playback", "stage12c_route", "stage12c_native_fixture", "stage12d_native_fixture"]))
	var count := 0
	var catalogue := CardCatalogue.card_catalog()
	for card: Resource in catalogue.values():
		var identity: String = card.identity_key().get_file().get_basename()
		for level in mini(card.max_upgrades, card.upgrade_effects.size()) + 1:
			var variant: Resource = card.with_upgrade(level)
			var conditional: Dictionary = variant.effects.get("conditional", {})
			var fixture_ids := PackedStringArray()
			for sample in Semantic.CASES:
				if sample.card.identity_key() == card.identity_key() and int(sample.get("level", 0)) == level:
					fixture_ids.append(sample.id)
			var weapon_fixtures := PackedStringArray()
			for sample in Semantic.WEAPON_CASES:
				if sample.card.identity_key() == card.identity_key() and int(sample.get("level", 0)) == level:
					weapon_fixtures.append(sample.id)
			var route := "runtime coverage gate" if Director.Coverage.supports(variant.effects) else "established hand playback"
			if variant.effects.has("trap"): route = "stage12b trap"
			file.store_csv_line(PackedStringArray([identity, str(level), Weapons.cards.get(identity, "fallback"),
				";".join(PackedStringArray(variant.effects.keys())), JSON.stringify(conditional) if not conditional.is_empty() else "",
				variant.effects.get("trap", {}).get("kind", ""), "pilot" if Director.pilot(variant) else "established",
				route, ";".join(fixture_ids), ";".join(weapon_fixtures)]))
			count += 1
	print("Stage 12 card catalogue: %d identities, %d authored variants" % [catalogue.size(), count])


func fail(message: String) -> void:
	push_error(message)
	failed = true
