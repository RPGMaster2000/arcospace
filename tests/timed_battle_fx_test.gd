extends SceneTree
const Board = preload("res://scenes/board_3d.tscn")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Mod = preload("res://scripts/combat_modifier.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const TimedFX = preload("res://scripts/effects/timed_battle_fx.gd")
const SCREENSHOTS := "res://.godot/testlogs/timed-battle-fx"
var checks := 0
var failures := 0
var events: Array = []


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func captured(kind: String, side: String, hit := true) -> bool:
	return [kind, side, hit] in events


func drain(fx: Node) -> void:
	if fx.busy: await fx.finished
	await process_frame


func capture(board: Node, kind: String, side := "enemy", options := {}) -> void:
	var fx = board.battle_effects
	fx.play_timed_event(kind, side, options)
	var nodes: Array = fx.imported_nodes.filter(func(node): return is_instance_valid(node) and node is TimedFX)
	check(nodes.size() == 1, "One visual root for " + kind)
	if nodes.size() != 1: return
	var cue: Node3D = nodes[0]
	check(cue.get_meta("event_kind") == kind and cue.get_meta("flight_end").is_finite(), "Bounded, finite authored event " + kind)
	check(cue.get_child_count() in range(1, 5), "Small top-level effect budget " + kind)
	if kind == "asteroid" and options.get("hit", true):
		check(is_instance_valid(cue.rock) and is_instance_valid(cue.pulse), "Rock and local impact")
	if kind == "asteroid" and not options.get("hit", true):
		check(is_instance_valid(cue.rock) and cue.pulse == null, "Miss never spawns impact")
		var nearest := Geometry3D.get_closest_point_to_segment(cue._center, cue.flight_start, cue.flight_end)
		check(nearest.distance_to(cue._center) > cue.radius * 2.0, "Entire miss trajectory clears the hull")
	if kind == "scheduled_fire":
		check(is_instance_valid(cue.turret) and is_instance_valid(cue.projectile), "Actual source model and outgoing shot")
	if kind == "nebula_miss":
		check(not cue.hit and cue.pulse == null, "No false hit on target")
	if DisplayServer.get_name() != "headless":
		# Freeze just this test cue to capture its visible trajectory or pulse.
		for timeline in fx.tweens: timeline.pause()
		cue.advance(0.42 if kind in ["asteroid", "friendly_turret", "allied_fleet", "scheduled_fire", "nebula_miss"] else 0.30)
		await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%s-%s.png" % [SCREENSHOTS, RenderingServer.get_current_rendering_method(), kind, "hit" if options.get("hit", true) else "miss"]
		check(root.get_texture().get_image().save_png(path) == OK, "Rendered actual scene " + kind)
		for timeline in fx.tweens: timeline.play()
	await drain(fx)
	check(not is_instance_valid(cue), "Cue removed after bounded lifetime " + kind)


func run() -> void:
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(false)
	root.size = Vector2i(1608, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCREENSHOTS))
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": 0, "enemy_ship": 0, "modifier": 0}
	board.get_node("ModifierDisplay").cinematic_enabled = false
	root.add_child(board)
	board.enemy_timer.stop()
	var fx = board.battle_effects
	fx.timed_feedback_started.connect(func(kind, side, hit): events.append([kind, side, hit]))
	await drain(fx)
	for kind in ["friendly_turret", "allied_fleet", "ion", "metal", "psionic", "solar", "solar_restore", "rift", "supply", "shield", "production", "jam"]:
		await capture(board, kind)
	await capture(board, "scheduled_fire", "enemy", {"source": "res://cards/142_automated_turret.tres"})
	await capture(board, "asteroid", "player", {"hit": true, "intercept": true})
	await capture(board, "asteroid", "enemy", {"hit": false})
	await capture(board, "nebula_miss", "enemy", {"hit": false})

	# Actual authoritative board round: compare real asteroid RNG and durability
	# with the existing detached modifier result, not a cosmetic random roll.
	board.modifier.configure(1, 915)
	board.modifier.next_round = 4
	board.turn_number = 4
	board.player_shields = 10
	board.enemy_shields = 10
	var predicted_player: Dictionary = board.ship_snapshot("player")
	var predicted_enemy: Dictionary = board.ship_snapshot("enemy")
	var reference := Mod.new()
	reference.configure(1, 915)
	reference.next_round = 4
	reference.rng.state = board.modifier.rng.state
	reference.begin_round(4)
	reference.asteroid_strike(predicted_player, predicted_enemy)
	var player_hit: bool = predicted_player.shields < 10
	var enemy_hit: bool = predicted_enemy.shields < 10
	events.clear()
	await board._begin_turn("player")
	check(board.player_shields == predicted_player.shields and board.enemy_shields == predicted_enemy.shields,
		"Live shower matches authoritative shield outcomes")
	check(board.modifier.rng.state == reference.rng.state, "Cosmetics consume no combat RNG")
	check(captured("asteroid", "player", player_hit) and captured("asteroid", "enemy", enemy_hit), "Live shower renders each actual hit or miss")
	reference.free()
	await drain(fx)

	# Real support resolver latches before dispatch. End-to-end scheduled card
	# effects come from immutable observer records, not another resolution.
	board.modifier.configure(0)
	board.battle_setup = Setup.new()
	board.battle_setup.environment = {"friendly_support": {"damage": 5, "interval": 2}}
	board.turn_number = 5
	board.enemy_shields = 12
	events.clear()
	check(board._fire_turret_support() and not board._fire_turret_support(), "One shot per due round")
	check(board.enemy_shields == 7 and captured("friendly_turret", "enemy"), "Real turret launches one visual and applies one hit")
	await drain(fx)
	board.battle_setup.environment.friendly_support.source = "allied_fleet"
	board.turn_number = 7
	events.clear()
	check(board._fire_turret_support() and captured("allied_fleet", "enemy"), "Allied support has distinct cue")
	await drain(fx)
	board.battle_setup.environment.clear()
	var actor: Dictionary = board.ship_snapshot("player")
	var target: Dictionary = board.ship_snapshot("enemy")
	Persistent.apply({"kind": "scheduled_damage", "amount": 3, "uses": 2}, "res://cards/142_automated_turret.tres", "Automated Turret", actor, target)
	Persistent.apply({"kind": "scheduled_gain", "stat": "materials", "amount": 2, "uses": 2}, "fixture", "Supply", actor, target)
	Persistent.apply({"kind": "scheduled_shields", "amount": 2, "uses": 2}, "fixture", "Screen", actor, target)
	Persistent.apply({"kind": "production_boost", "stat": "reactor", "amount": 1, "uses": 2}, "fixture", "Boost", actor, target)
	Persistent.apply({"kind": "production_jam", "stat": "quarters", "amount": 1, "uses": 2}, "fixture", "Jam", target, actor)
	board.apply_ship_snapshot("player", actor)
	board.apply_ship_snapshot("enemy", target)
	events.clear()
	board.turn_number = 8
	await board._begin_turn("player")
	check(captured("scheduled_fire", "enemy") and captured("supply", "player") and captured("shield", "player") and captured("production", "player") and captured("jam", "player"), "Live timed card effects produce distinct cues")
	await drain(fx)
	# Reset temporary effects before environment activation checks.
	actor = board.ship_snapshot("player")
	target = board.ship_snapshot("enemy")
	actor.erase(Persistent.ACTIVE)
	target.erase(Persistent.ACTIVE)
	board.apply_ship_snapshot("player", actor)
	board.apply_ship_snapshot("enemy", target)
	for kind in [2, 3, 6, 7]:
		board.modifier.configure(kind)
		board.modifier.next_round = 9
		board.turn_number = 9
		events.clear()
		await board._begin_turn("player")
		var name: String = {2: "ion", 3: "solar", 6: "metal", 7: "psionic"}[kind]
		check(board.modifier.active and captured(name, "player") and captured(name, "enemy"), "Actual activation cues " + name)
		await drain(fx)
		if kind == 3:
			board.turn_number = board.modifier.ends_round
			events.clear()
			await board._begin_turn("player")
			check(not board.modifier.active and captured("solar_restore", "player"), "Solar restoration cue after shield field actually returns")
			await drain(fx)
	board.modifier.configure(5)
	board.turn_number = 1
	events.clear()
	await board._begin_turn("player")
	check(captured("rift", "player") and captured("rift", "enemy"), "Rift entry pulse")
	await drain(fx)
	board.modifier.configure(4)
	board.modifier.miss_rate = 100
	board.player_energy = 100
	var old_enemy: int = board.enemy_hull + board.enemy_shields
	events.clear()
	board._resolve_card("player", 0, false, preload("res://cards/12_laser_burst.tres"))
	check(captured("nebula_miss", "enemy", false) and board.enemy_hull + board.enemy_shields == old_enemy, "Actual missed shot has no false damage")
	await drain(fx)

	events.clear()
	Preferences.set_ui_motion(0)
	fx.play_timed_event("asteroid", "player", {"hit": true})
	var minimal: Array = fx.imported_nodes.filter(func(node): return is_instance_valid(node) and node is TimedFX)
	check(minimal.size() == 1 and minimal[0].reduced and minimal[0].rock == null, "Reduced Motion skips flying geometry")
	await drain(fx)
	Preferences.set_battle_vfx(false)
	events.clear()
	fx.play_timed_event("friendly_turret", "enemy")
	check(events.is_empty(), "VFX disabled creates no cue")
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	fx.play_timed_event("friendly_turret", "enemy")
	Preferences.set_battle_vfx(false)
	await drain(fx)
	check(fx.imported_nodes.all(func(node): return not is_instance_valid(node) or not node is TimedFX), "Toggling VFX mid-flight cleans up")
	board.free()
	await process_frame
	print("Timed battle FX: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
