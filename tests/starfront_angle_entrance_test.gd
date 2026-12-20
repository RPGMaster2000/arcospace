extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Tracks = preload("res://scripts/presentation/star_system/engagement_choreography.gd")
const Defense = preload("res://scripts/expedition/defense_state.gd")
const Host = preload("res://scenes/expedition.tscn")
var checks := 0
var failures := 0


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline: await process_frame
	return condition.call()


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/angle-entrances")
	root.get_texture().get_image().save_webp("res://.godot/testlogs/angle-entrances/" + name + ".webp")


func run() -> void:
	for example in [[0.0, "front"], [45.0, "front"], [-45.0, "front"], [45.0001, "flank"],
		[-134.9999, "flank"], [135.0, "rear"], [-135.0, "rear"], [180.0, "rear"], [null, "neutral"]]:
		check(Tracks.select(example[0]).name == example[1], "Angle boundary " + str(example[0]))
	check(Tracks.select(-90.0).mirror == -1.0 and Tracks.select(90.0).mirror == 1.0, "Signed flanks mirror")
	check(Defense.approach_bearing(Vector3.ZERO, Vector3.RIGHT) == null and Defense.approach_bearing(Vector3.RIGHT, Vector3.ZERO) == null, "Stationary/coincident contact has neutral fallback")
	var rear := Tracks.select(170.0)
	check(Tracks.sample(rear, 0.06, true).player == Tracks.sample(rear, 0.0, true).player and Tracks.sample(rear, 0.06, true).enemy != Tracks.sample(rear, 0.0, true).enemy, "Forced pursuer moves before the player")
	var motion := Preferences.ui_motion()
	var skip := Preferences.skip_cinematics()
	var drift := Preferences.cinematic_drift()
	Preferences.set_cinematic_drift(false)
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(false)
	for fixture in [["front", 0.0, "front", true], ["flank-right", 90.0, "flank", false], ["flank-left", -90.0, "flank", false], ["rear", 165.0, "rear", false], ["fallback", null, "neutral", false]]:
		await contact(fixture[0], fixture[1], fixture[2], fixture[3], true)
	Preferences.set_ui_motion(0)
	await contact("reduced", -90.0, "flank", false, false)
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(true)
	await contact("skip", 165.0, "rear", false, false)
	if DisplayServer.get_name() == "headless":
		await contact("large hulls", 90.0, "flank", false, false, 2, preload("res://ships/enemy/sentinel_dreadnought.tres"))
		await contact("small hulls", -90.0, "flank", false, false, 1, preload("res://ships/enemy/scrap_skiff.tres"))
	Preferences.set_cinematic_drift(drift)
	Preferences.set_ui_motion(motion)
	Preferences.set_skip_cinematics(skip)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Starfront angle entrances: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func contact(label: String, bearing: Variant, expected: String, voluntary: bool, record: bool, player_index := 0, enemy_profile: Resource = null) -> void:
	root.size = Vector2i(1280, 720)
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	host.rules.log_rolls = false
	host.selected_ship = player_index
	root.add_child(host)
	for frame in 6: await process_frame
	var state: Resource = host.state
	var map = host.star_map
	if enemy_profile != null: state.encounters[0].enemy_data = enemy_profile
	var unit: Dictionary = state.defense.unit_for(0)
	var start: Vector3 = unit.position
	var angle := deg_to_rad(float(bearing) if bearing != null else 0.0)
	unit.position = start + Vector3(cos(angle), 0.0, sin(angle)) * 1.4
	state.navigation.checkpoint_position(Defense.wire(start))
	map.apply_navigation_position(start)
	map.sync_defense(state.defense_map_view())
	if bearing == null:
		# A historical committed contact carries no approach field.
		state.defense.contact = 0
		host.show_system()
	elif voluntary:
		map.travel(0)
	else:
		map.travel_to_position(start + Vector3.RIGHT * 4.0)
	var ready := await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel))
	check(ready and state.defense.contact == 0, label + ": actual contact reaches assessment")
	if not ready:
		host.queue_free()
		await process_frame
		return
	var board: Node = host.engagement.board
	var panel = host.engagement.panel
	# PR #302 can be merged independently. When available, verify the live
	# projected scan on each angle's actual enemy pose and its removal at entry.
	var scan: Control = panel.get_node_or_null("EngagementScan")
	var profile: Dictionary = board.engagement_profile.duplicate()
	check(profile.name == expected, label + ": correct contact profile, bearing " + str(state.defense.contact_bearing))
	if expected in ["flank", "rear"]: check(profile.mirror == (-1.0 if float(bearing) < 0 else 1.0), label + ": correct signed mirror")
	check(state.defense.contact_voluntary == voluntary, label + ": correct encounter intent")
	var wire := Save.encode(state)
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(wire)), state.rules)
	check(restored != null and restored.defense.contact_bearing == state.defense.contact_bearing, label + ": bearing persists")
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var p: Transform3D = board._engagement_ship_rest[player]
	var e: Transform3D = board._engagement_ship_rest[enemy]
	var initial_player := player.transform
	var initial_enemy := enemy.transform
	var field := player.get_parent()
	check(initial_player != p or initial_enemy != e, label + ": assessment has a distinct deployment")
	check(board.hand.cards.is_empty() and board.hud == null and state.active_battle < 0, label + ": no combat initialization")
	if not panel.options.is_empty(): panel.options[0].pressed.emit()
	for frame in 8: await process_frame
	check(Save.encode(state) == wire and player.transform == initial_player and enemy.transform == initial_enemy and profile == board.engagement_profile, label + ": assessment and selection retain contact, pose, and gameplay")
	if enemy_profile != null: stress_geometry(board, label)
	if is_instance_valid(scan):
		check(scan.is_visible_in_tree() and scan.mouse_filter == Control.MOUSE_FILTER_IGNORE and scan.frame.has_area(), label + ": optical scan tracks the authored assessment pose")
	if record: await capture(label + "-assessment")
	host.engagement.authorize(host, 1932)
	var animate := record and DisplayServer.get_name() != "headless"
	if animate:
		var mid := await until(func(): return board.engagement_progress >= 0.42 and board.engagement_progress < 0.80)
		check(mid and board.engagement_preview, label + ": live maneuver reaches middle")
		if mid:
			check(player.transform != initial_player and enemy.transform != initial_enemy and player.position.distance_to(enemy.position) > 0.5, label + ": both ships move while separated")
			check(state.defense.snapshot() == wire.defense and state.active_battle < 0, label + ": strategic ships and combat remain paused during maneuver")
			await capture(label + "-maneuver")
		var landed := await until(func(): return board.engagement_progress >= 1.0 and board.engagement_preview)
		check(landed and player.transform.is_equal_approx(p) and enemy.transform.is_equal_approx(e), label + ": exact final transforms before opening hand boot")
	var begun := await until(func(): return is_instance_valid(host.battle) and host.battle._ui_turn_ready)
	check(begun and host.battle == board and player.get_parent() == field and enemy.get_parent() == field, label + ": same battle world")
	if begun:
		check(player.rest_position.is_equal_approx(p.origin) and enemy.rest_position.is_equal_approx(e.origin) and player.basis.is_equal_approx(p.basis) and enemy.basis.is_equal_approx(e.basis) and not player.engagement_pose_owned and not enemy.engagement_pose_owned, label + ": exact authored combat rest poses with normal idle restored")
		check(board.battle_camera.global_transform.is_equal_approx(board._classic_pose) and is_equal_approx(board.battle_camera.fov, board._classic_fov), label + ": exact authored camera")
		check(map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and board.hand.cards.size() == 6, label + ": single viewport and usable hand")
		check(not is_instance_valid(scan) or not scan.is_visible_in_tree(), label + ": optical scan releases before combat")
		if record: await capture(label + "-combat")
	host.queue_free()
	await process_frame


func stress_geometry(board: Node, label: String) -> void:
	var profile: Dictionary = board.engagement_profile.duplicate()
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var p: Transform3D = board._engagement_ship_rest[player]
	var e: Transform3D = board._engagement_ship_rest[enemy]
	var separation := p.origin.distance_to(e.origin)
	var minimum := minf(separation, (board._ship_bounds[player].size.length() * player.scale.abs().length() / sqrt(3.0) + board._ship_bounds[enemy].size.length() * enemy.scale.abs().length() / sqrt(3.0)) * 0.5 + 0.25)
	var camera: Camera3D = board.battle_camera
	var fits := true
	var clear := true
	for angle in [0.0, 90.0, -90.0, 165.0, -165.0]:
		board.engagement_profile = Tracks.select(angle)
		for step in range(25):
			board.settle_engagement(float(step) / 24.0, 0.0)
			clear = clear and player.position.distance_to(enemy.position) >= minimum - 0.01
			var area := camera.get_viewport().get_visible_rect().grow(1.0)
			for ship in [player, enemy]:
				for corner in 8:
					var point: Vector3 = ship.to_global(board._ship_bounds[ship].get_endpoint(corner))
					fits = fits and not camera.is_position_behind(point) and area.has_point(camera.unproject_position(point))
	check(clear, label + ": all mirrored tracks preserve measured clearance")
	check(fits, label + ": all hull corners stay in the camera frustum")
	board.engagement_profile = profile
	board.frame_engagement(0.0)
