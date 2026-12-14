extends SceneTree
## Fixed-seed recording of live production navigation and combat.
const Menu := preload("res://scenes/battle_setup.tscn")
const State := preload("res://scripts/expedition_state.gd")
const Rules := preload("res://encounters/expedition_rules.tres")
const Save := preload("res://scripts/persistence/expedition_save.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Tutorial := preload("res://scripts/tutorial/tutorial_profile.gd")
const Build := preload("res://scripts/build_profile.gd")
const Forecast := preload("res://scripts/combat/combat_forecast.gd")
const Lighting := preload("res://scripts/presentation/lighting/light_rig.gd")
const DeepSpace := preload("res://scenes/battlefield_3d.tscn")
const PlanetaryOrbit := preload("res://scenes/battlefield_planetary_orbit.tscn")
const Measurements := preload("res://tools/presentation_measurements.gd")
const RUN_SEED := 4702
const SIZE := Vector2i(1280, 720)

class SeededPersistence extends "res://scripts/expedition/expedition_persistence.gd":
	var benchmark_seed := RUN_SEED

	func checkpoint_battle(state: Resource, index: int, battle_seed: int, environment: Dictionary = {}, combat: Dictionary = {}) -> Dictionary:
		return super.checkpoint_battle(state, index, benchmark_seed if battle_seed < 0 else battle_seed, environment, combat)

class FramedBattle extends "res://scripts/expedition/expedition_battle.gd":
	var battlefield: PackedScene = DeepSpace

	func create(scene: PackedScene, state: Resource, index: int, battle_seed: int,
			finished: Callable, restarted: Callable, exited: Callable, environment: Dictionary = {}) -> Node:
		var board := super.create(scene, state, index, battle_seed, finished, restarted, exited, environment)
		# Normal arenas use a separate random cosmetic draw in production.
		# Pin that visual input before the real board enters the tree.
		board.normal_battlefield = battlefield
		return board

var output: String
var args: PackedStringArray
var trace: FileAccess
var metrics: FileAccess
var snapshots: Array[String] = []
var samples: Array[String] = []
var failed := false
var profile: Measurements


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	args = OS.get_cmdline_user_args()
	output = args[0] if not args.is_empty() else "user://presentation-slice"
	DirAccess.make_dir_recursive_absolute(output)
	trace = FileAccess.open(output.path_join("route.csv"), FileAccess.WRITE)
	metrics = FileAccess.open(output.path_join("performance.csv"), FileAccess.WRITE)
	if trace == null or metrics == null:
		fail("Could not open benchmark output in " + output)
		return
	trace.store_line("frame,event,detail,music,one_shots")
	metrics.store_line("renderer,width,height,scenario,scale,avg_ms,median_ms,p95_ms,viewport_cpu_ms,viewport_gpu_ms,draws,primitives,texture_mib,voices")
	root.size = SIZE
	if ("--measure" in args or "--profile" in args) and "--normal-pacing" not in args:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if "--profile" in args:
		profile = Measurements.new(self, output.path_join("profile.jsonl"), {
			"fixture": "production-route", "seed": RUN_SEED,
			"mode": "warzone" if "--warzone" in args else "starfront",
			"arena": PlanetaryOrbit.resource_path if "--planetary" in args else DeepSpace.resource_path,
		})
		if profile.file == null:
			quit(1)
			return
		profile.mark("harness-start", Time.get_ticks_msec())
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	Preferences.set_strategic_time_overview(false)
	Preferences.set_battle_vfx(true)
	Tutorial.skip(true)
	seed(RUN_SEED)
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	var menu := Menu.instantiate()
	menu.save_store = Save.new()
	menu.save_store.path = "user://presentation_slice_benchmark.json"
	menu.save_store.clear_run()
	root.add_child(menu)
	current_scene = menu
	if profile != null: profile.mark("menu-mounted", Time.get_ticks_msec())
	await create_timer(2.48).timeout
	await capture("01-title")
	press(KEY_ENTER)
	if not await until(func(): return menu.showcase.phase == menu.showcase.Phase.SHIP_SELECTION, 12.0, "selection"): return
	await settle(8)
	await capture("02-hangar")
	if "--measure" in args: await measure("hangar", menu.get_node("World/Viewport"))
	if profile != null: profile.mark("hangar-selectable", Time.get_ticks_msec())
	var run_state := State.new()
	var scenario := {}
	if "--warzone" in args:
		Build.unlock(Build.DEVELOPER_PIN)
		scenario = {"mode": "warzone", "stage": 2, "rank": -1}
	run_state.start(0, Rules, RUN_SEED, scenario, State.SkillProgress.GRID)
	if not menu.save_store.save_run(run_state):
		fail("Could not save benchmark seed")
		return
	var launch := Time.get_ticks_usec()
	menu._present_hangar_launch(run_state)
	await create_timer(2.0).timeout
	await capture("03-launch")
	await create_timer(4.6).timeout
	await capture("04-ascent")
	var source := menu.get_instance_id()
	if not await until(func(): return current_scene.get_instance_id() != source, 10.0, "map scene"): return
	var host := current_scene
	if not await until(func(): return is_instance_valid(host.star_map), 8.0, "map initialization"): return
	await capture("05-arrival")
	if not await until(func(): return host.phase == host.Phase.OVERVIEW, 14.0, "map arrival"): return
	if profile != null: profile.mark("hangar-to-map", (Time.get_ticks_usec() - launch) / 1000.0)
	var fixture_persistence := SeededPersistence.new()
	fixture_persistence.store = host.persistence.store
	fixture_persistence.enabled = host.persistence.enabled
	for flag in args:
		if flag.begins_with("--battle-seed="): fixture_persistence.benchmark_seed = int(flag.get_slice("=", 1))
	host.persistence = fixture_persistence
	var fixture_battle := FramedBattle.new()
	if "--planetary" in args: fixture_battle.battlefield = PlanetaryOrbit
	host.battle_session = fixture_battle
	await capture("06-overview")
	if "--measure" in args: await measure("warzone-overview" if run_state.is_warzone() else "starfront-overview", host.star_map.viewport)
	await encounter(host)
	if not failed:
		if is_instance_valid(host): host.queue_free()
		root.get_node("Music").play_track("")
		await settle(8)
		if profile != null:
			await settle(30)
			profile.mark("route-retired")
		print("Presentation slice: 0 failures")
		quit()


func encounter(host: Node) -> void:
	var destination := nearest_hostile(host)
	if destination < 0:
		fail("No reachable hostile destination")
		return
	host.star_map.travel(destination)
	if profile != null:
		await profile.frames("strategic-travel", host.star_map.viewport, 64, 0)
	await settle(8)
	await capture("07-pursuit")
	if not await until(func(): return host.view_kind == "preview" or is_instance_valid(host.battle), 50.0, "battle contact"): return
	if not is_instance_valid(host.battle):
		await capture("08-approach")
		await settle(12)
		var contact: int = host.state.defense.contact if host.state.is_defense() else destination
		event("approach", "phase %s contact %d eligible %s paused %s" % [host.phase, contact, host.state.can_engage(contact), paused])
		if "--strategic-only" in args: return
		var button := host.screen.find_child("CombatEntry", true, false) as Button
		if not is_instance_valid(button):
			fail("Production briefing did not expose Enter Combat")
			return
		button.pressed.emit()
	var entering := Time.get_ticks_usec()
	var battle_ready := func() -> bool:
		return is_instance_valid(host.battle) or not host.persistence.store.error.is_empty()
	if not await until(battle_ready, 10.0, "battle construction"): return
	if not is_instance_valid(host.battle):
		fail("Battle setup failed: " + host.persistence.store.error)
		return
	var board: Control = host.battle
	var view := board.get_node("BattleView/Viewport") as SubViewport
	if profile != null: profile.mark("battle-mounted", (Time.get_ticks_usec() - entering) / 1000.0)
	event("arena", view.get_node("Battlefield").scene_file_path)
	event("combat", "%s seed %s" % [board.enemy_ship_data.ship_name, board.battle_setup.battle_seed])
	board.cinematic_director.stage_changed.connect(func(stage): event("camera", stage))
	board.battle_effects.feedback_started.connect(func(kind, side, magnitude):
		event("feedback", "%s %s %d" % [kind, side, magnitude])
		if not kind in snapshots and kind in [&"shield_hit", &"shield_restore", &"shield_break", &"hull_hit", &"destroyed"]:
			snapshots.append(String(kind))
			capture_beat.call_deferred(String(kind))
		if kind in [&"shield_hit", &"shield_break", &"destroyed"]:
			sample_event(view, String(kind)))
	board.battle_effects.weapon_presented.connect(func(side, weapon):
		event("weapon", "%s %s" % [side, weapon])
		sample_event(view, "weapon-" + String(weapon)))
	await create_timer(1.0).timeout
	await capture("09-intro")
	if not await until(func(): return board.card_input_ready(), 18.0, "first playable turn"): return
	if profile != null: profile.mark("first-playable-turn", (Time.get_ticks_usec() - entering) / 1000.0)
	board.audition_interface(board.interface_design, true, true)
	board.set_preview_camera(4)
	await capture("10-confrontation")
	if "--measure" in args and profile == null: await battle_samples(board)
	for turn in 30:
		if not board.winner.is_empty(): break
		if not await until(func(): return board.card_input_ready() or not board.winner.is_empty(), 25.0, "next playable turn"): return
		if not board.winner.is_empty(): break
		var slot := choose_card(board)
		var played: Resource = board.hand.cards[-slot - 1 if slot < 0 else slot]
		event("discard" if slot < 0 else "play", "%d %s" % [board.turn_number, played.card_name])
		if slot < 0: board._discard_card(-slot - 1)
		else: board._on_card_pressed(slot)
		await settle(10)
	if board.winner != "player" and "--allow-defeat" in args:
		await capture("11-defeat")
		event("result", "Defeat or unfinished battle, player %d enemy %d" % [board.player_hull, board.enemy_hull])
		return
	if board.winner != "player":
		fail("The real benchmark battle did not end in a player victory")
		return
	if not await until(func(): return board.get_node("MatchResult/Panel/Continue").is_visible_in_tree(), 25.0, "victory result"): return
	await capture("11-rewards")
	var returning := Time.get_ticks_usec()
	board.get_node("MatchResult/Panel/Continue").pressed.emit()
	await settle(3)
	if host.state.pending_choice == "battle_reward":
		await capture("12-reward-choice")
		host._select_battle_reward(false)
	var returned := func() -> bool:
		return (not is_instance_valid(host.battle) and host.phase == host.Phase.OVERVIEW
			and host.view_kind == "system" and host.star_map.visible and not host.transitioning)
	if not await until(returned, 32.0, "strategic return"): return
	if profile != null: profile.mark("battle-to-map", (Time.get_ticks_usec() - returning) / 1000.0)
	await capture("13-return")
	if "--measure" in args: await measure("strategic-return", host.star_map.viewport)
	event("result", "wins %d hull %d salvage %d" % [host.state.battles_won, host.state.hull, host.state.salvage])


func nearest_hostile(host: Node) -> int:
	var best := INF
	var choice := -1
	for index in host.star_map.markers:
		if not host.star_map.objects.has(index) or host.star_map.markers[index].disabled: continue
		if not host.state.can_visit(index) or host.state.encounter_at(index).kind != "battle": continue
		var distance: float = host.star_map.objects[index].position.distance_squared_to(host.star_map.ship.position)
		if distance < best:
			choice = index
			best = distance
	return choice


func choose_card(board: Node) -> int:
	var actor: Dictionary = board.ship_snapshot("player")
	var target: Dictionary = board.ship_snapshot("enemy")
	var best := -INF
	var choice := -1
	var discard := 0
	for i in board.hand.cards.size():
		var card: Resource = board.hand.cards[i]
		if card == null: continue
		if board.hand.cards[discard] == null or card.cost > board.hand.cards[discard].cost: discard = i
		if not board._can_play_card(card, false, "player") or card.effects.has("hand_tactic"): continue
		var possible := Forecast.predict(card, actor, target, board.modifier.forecast_context())
		var score := 0.0
		for outcome in possible.outcomes:
			score += (target.hull - outcome.target.hull) * 2.4 + (target.shields - outcome.target.shields) * 0.95
			score += (outcome.actor.hull - actor.hull) * (2.0 if actor.hull <= 15 else 1.0)
			score += (outcome.actor.shields - actor.shields) * (0.95 if actor.shields < 8 else 0.28)
			for key in ["synthesizer", "reactor", "quarters"]:
				score += (outcome.actor[key] - actor[key]) * 2.7 + (target[key] - outcome.target[key]) * 1.5
		score /= maxi(1, possible.outcomes.size())
		if possible.guaranteed_win: score += 100.0
		if card.effects.has("trap"): score += 4.0
		if score > best:
			best = score
			choice = i
	return choice if choice >= 0 else -discard - 1


func battle_samples(board: Control) -> void:
	var view := board.get_node("BattleView/Viewport") as SubViewport
	var environment: Environment = board.lighting_rig.world.environment if board.lighting_rig != null else null
	for compact in [false, true]:
		var design: Resource = board.interface_design.duplicate()
		design.compact = compact
		for drift in [false, true]:
			board.audition_interface(design, drift, true)
			for glow in [false, true, true, false]:
				Lighting.apply_highlight_glow(environment, glow, compact)
				var label := "%s-%s-%s" % ["compact" if compact else "full", "drift" if drift else "idle", "glow" if glow else "clear"]
				await settle(12)
				await measure(label, view, 36)
				if not label in snapshots:
					snapshots.append(label)
					await capture(label)
	var full: Resource = board.interface_design.duplicate()
	full.compact = false
	board.audition_interface(full, true, true)
	Lighting.apply_highlight_glow(environment, "--glow" in args)


func sample_event(view: SubViewport, label: String) -> void:
	if "--measure" not in args or label in samples: return
	samples.append(label)
	# Live effects continue through the sample. The isolated Combat Bench
	# probe supplies fixed-phase costs for comparing the same effect.
	measure.call_deferred("active-" + label, view, 36)


func press(key: Key) -> void:
	for down in [true, false]:
		var input := InputEventKey.new()
		input.keycode = key
		input.pressed = down
		root.push_input(input)


func settle(frames: int) -> void:
	for unused in frames: await process_frame


func until(condition: Callable, seconds: float, description: String) -> bool:
	var elapsed := 0.0
	while not condition.call() and elapsed < seconds:
		await process_frame
		elapsed += root.get_process_delta_time()
	if condition.call(): return true
	fail("Timed out at " + description)
	return false


func fail(message: String) -> void:
	failed = true
	push_error(message)
	quit(1)


func capture_beat(kind: String) -> void:
	await create_timer(0.10).timeout
	await capture("effect-" + kind)


func capture(label: String) -> void:
	event("capture", label)
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_webp(output.path_join(label + ".webp"), true, 0.88) != OK:
		fail("Could not write " + label)


func event(kind: String, detail: String) -> void:
	var music: Node = root.get_node("Music")
	trace.store_csv_line(PackedStringArray([str(Engine.get_process_frames()), kind, detail, music.current_track, str(voices())]))
	trace.flush()


func voices() -> int:
	var active := 0
	for player in root.get_node("Sfx").players:
		active += int(player.playing)
	return active


func measure(label: String, view: SubViewport, count := 48) -> void:
	if profile != null:
		var active := label.begins_with("active-")
		await profile.frames(label, view, count if active else Measurements.STEADY_FRAMES, 0 if active else Measurements.WARM_FRAMES)
		return
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var intervals: Array[float] = []
	var cpu: Array[float] = []
	var gpu: Array[float] = []
	var start := Time.get_ticks_usec()
	var peak_voices := 0
	for frame in count:
		await process_frame
		if not is_instance_valid(view): return
		var now := Time.get_ticks_usec()
		intervals.append((now - start) * 0.001)
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		peak_voices = maxi(peak_voices, voices())
		start = now
	intervals.sort()
	cpu.sort()
	gpu.sort()
	var draws := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var primitives := RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	metrics.store_line("%s,%d,%d,%s,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%d,%.2f,%d" % [
		RenderingServer.get_current_rendering_method(), root.size.x, root.size.y, label, view.scaling_3d_scale,
		intervals.reduce(func(total, value): return total + value, 0.0) / count, intervals[count / 2], intervals[ceili(count * 0.95) - 1],
		cpu[count / 2], gpu[count / 2], draws, primitives,
		float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0, peak_voices])
	metrics.flush()
