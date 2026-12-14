extends SceneTree
## Native captures run the same Board commands as the Combat Bench.
const Lab = preload("res://scripts/ui/combat_presentation_lab.gd")
const Build = preload("res://scripts/build_profile.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const CardCatalogue = preload("res://scripts/expedition/faction_doctrines.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")
const Director = preload("res://scripts/presentation/command_presentation_director.gd")
const Measurements = preload("res://tools/presentation_measurements.gd")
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
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	root.size = Vector2i(1680, 720) if "--wide" in args else Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var lab := Lab.new()
	root.add_child(lab)
	lab.open_console()
	var compact := "--compact" in args
	var profile := Measurements.new(self, output.path_join("profile.jsonl"), {
		"fixture": "stage12-command", "compact": compact, "seed": 4702,
		"evidence": "--evidence" in args})
	var console = lab.console
	var spec: Dictionary = console.configuration.duplicate()
	for sample in CASES:
		var baseline: Dictionary = {}
		for mode in ["established", "choreography"]:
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
			board.enemy_shields = sample[2]
			var design: Resource = board.interface_design.duplicate()
			design.compact = compact
			board.audition_interface(design, false, false)
			board.set_preview_camera(4)
			board.command_director.pilots_enabled = mode == "choreography"
			console.inject(sample[1], "player", 0)
			var record := await capture_action(board, sample[0] + "-" + mode, "--evidence" in args)
			profile.write("command", record)
			if mode == "established": baseline = record
			elif record.get("state") != baseline.get("state") or record.get("events") != baseline.get("events"):
				fail("Production outcome differs between presentation paths for " + sample[0])
	root.get_node("Music").play_track("", true)
	console.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab._stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lab.queue_free()
	for frame in 8: await process_frame
	print("Stage 12 native commands: %d failures" % int(failed))
	quit(int(failed))


func capture_action(board: Node, name: String, evidence: bool) -> Dictionary:
	var view := board.battle_camera.get_viewport() as SubViewport
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for frame in Measurements.WARM_FRAMES: await process_frame
	completed = false
	committed = false
	events = []
	marks = {}
	var motion: Node = board.get_node("CardMotion")
	var started := Time.get_ticks_usec()
	board.command_resolved.connect(func(outcome):
		committed = true
		events = outcome
		marks.contact_ms = (Time.get_ticks_usec() - started) / 1000.0, CONNECT_ONE_SHOT)
	board.action_finished.connect(func(_side, _discard): completed = true, CONNECT_ONE_SHOT)
	board.battle_effects.feedback_started.connect(func(kind, _side, _amount):
		if kind == &"transfer" and not marks.has("transfer_ms"):
			marks.transfer_ms = (Time.get_ticks_usec() - started) / 1000.0
		if kind in [&"materials", &"energy", &"crew"] and committed and not marks.has("gain_ms"):
			marks.gain_ms = (Time.get_ticks_usec() - started) / 1000.0)
	board._act("player", 0, false)
	var deadline := Time.get_ticks_msec() + 15000
	var prior := started
	var intervals := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var peak_draws := 0
	var peak_effects := 0
	var captured := {}
	while not completed and Time.get_ticks_msec() < deadline:
		await process_frame
		if evidence and is_instance_valid(motion.action_card):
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
		if committed and not captured.has("contact"): phase = "contact"
		elif marks.has("gain_ms") and not captured.has("consequence"):
			phase = "consequence"
		elif marks.has("transfer_ms") and not captured.has("transfer") \
				and now - started > marks.transfer_ms * 1000.0 + 120000:
			phase = "transfer"
		elif not committed and is_instance_valid(board.battle_effects.active_beam) \
				and board.battle_effects.active_beam.visible and not captured.has("delivery"):
			phase = "delivery"
		if evidence and not phase.is_empty():
			captured[phase] = true
			await capture_frame(name + "-" + phase)
	if not completed or events.is_empty():
		fail("Action did not settle with an ordered result for " + name)
		return {}
	if name.ends_with("choreography") and board.command_director.recipe.is_empty():
		fail("Pilot fell back to established playback for " + name)
	marks.duration_ms = (Time.get_ticks_usec() - started) / 1000.0
	if evidence: await capture_frame(name + "-settled")
	var state: Dictionary = {"ships": board._both_states(), "rng": str(board.modifier.rng.state),
		"actor": board.current_actor, "round": board.turn_number,
		"hands": [board.hand.cards.map(_identity), board.enemy_hand.cards.map(_identity)]}
	var ordered: Array[Dictionary] = []
	for event in events:
		var entry := event.duplicate()
		entry.erase("exchange")
		ordered.append(entry)
	return marks.merged({"sample": name, "state": state, "events": ordered, "frames": intervals.size(),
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
		"conditional_branches", "trap_kind", "stage12a_playback"]))
	var count := 0
	var catalogue := CardCatalogue.card_catalog()
	for card: Resource in catalogue.values():
		var identity: String = card.identity_key().get_file().get_basename()
		for level in mini(card.max_upgrades, card.upgrade_effects.size()) + 1:
			var variant: Resource = card.with_upgrade(level)
			var conditional: Dictionary = variant.effects.get("conditional", {})
			file.store_csv_line(PackedStringArray([identity, str(level), Weapons.cards.get(identity, "fallback"),
				";".join(PackedStringArray(variant.effects.keys())), JSON.stringify(conditional) if not conditional.is_empty() else "",
				variant.effects.get("trap", {}).get("kind", ""), "pilot" if Director.pilot(variant) else "established"]))
			count += 1
	print("Stage 12 card catalogue: %d identities, %d authored variants" % [catalogue.size(), count])


func fail(message: String) -> void:
	push_error(message)
	failed = true
