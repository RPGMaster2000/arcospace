extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Tracks = preload("res://scripts/presentation/star_system/engagement_choreography.gd")
const Defense = preload("res://scripts/expedition/defense_state.gd")
const Host = preload("res://scenes/expedition.tscn")
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
var checks := 0
var failures := 0
var _first_contact := true


func _initialize() -> void: run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func until(condition: Callable, budget_msec := 20000) -> bool:
	var deadline := Time.get_ticks_msec() + budget_msec
	while not condition.call() and Time.get_ticks_msec() < deadline: await process_frame
	return condition.call()


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/angle-entrances")
	root.get_texture().get_image().save_webp("res://.godot/testlogs/angle-entrances/" + name + ".webp")


func rear_trajectory() -> void:
	for mirror in [-1.0, 1.0]:
		for clearance in [0.4, 0.75, 1.0]:
			var aligned := true
			var separated := true
			var previous := Tracks.Rear.sample(0.0, mirror, clearance)
			for i in range(1, 501):
				var time := Tracks.Rear.SECONDS * float(i) / 500.0
				var next := Tracks.Rear.sample(time, mirror, clearance)
				var displacement: Vector3 = next.player - previous.player
				if displacement.length() > 0.0001:
					aligned = aligned and displacement.normalized().dot(next.heading) > 0.985
				separated = separated and next.player.distance_to(next.enemy) >= clearance - 0.001
				previous = next
			check(aligned and separated, "Rear tangent aligns with actual flight and conservative clearance, mirror %s, radius %s" % [mirror, clearance])
			check(previous.player.is_zero_approx() and previous.heading == Vector3.RIGHT and previous.enemy.is_equal_approx(Vector3.RIGHT) and is_zero_approx(previous.bank), "Rear trajectory arrives at authored normalized poses")
	for join in [Tracks.Rear.BUILDUP, Tracks.Rear.TURN_START, Tracks.Rear.REVEAL_START]:
		var before := Tracks.Rear.sample(join - 0.001, 1.0, 0.8)
		var at := Tracks.Rear.sample(join, 1.0, 0.8)
		var after := Tracks.Rear.sample(join + 0.001, 1.0, 0.8)
		var left: Vector3 = (at.player - before.player) / 0.001
		var right: Vector3 = (after.player - at.player) / 0.001
		check(left.distance_to(right) < 0.04, "Rear flight speed is continuous through join %.2f" % join)


func rear_capture(label: String, name: String, sequence := false) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("ARCOSPACE_REAR_CAPTURE") != "1": return
	await RenderingServer.frame_post_draw
	var directory := "res://.godot/testlogs/rear-pursuit/" + label
	DirAccess.make_dir_recursive_absolute(directory)
	var frame := root.get_texture().get_image()
	if sequence: frame.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	frame.save_webp(directory + "/" + name + ".webp", true, 0.86)


func hull_visible(board: Node, ship: Node3D, all_corners: bool) -> bool:
	var camera: Camera3D = board.battle_camera
	var rect := camera.get_viewport().get_visible_rect().grow(1.0)
	var count := 0
	for corner in 8:
		var point: Vector3 = ship.to_global(board._ship_bounds[ship].get_endpoint(corner))
		if not camera.is_position_behind(point) and rect.has_point(camera.unproject_position(point)): count += 1
	return count == 8 if all_corners else count > 0


func assessment_hulls_clear(board: Node, panel: Control) -> bool:
	var camera: Camera3D = board.battle_camera
	var viewport := camera.get_viewport().get_visible_rect()
	var top: float = panel.title_band.get_global_rect().end.y - 4.0
	var bottom: float = panel.lower.get_global_rect().position.y + 4.0
	var band := Rect2(0.0, top, viewport.size.x, bottom - top)
	for ship in [board.cinematic_director.player, board.cinematic_director.enemy]:
		for corner in 8:
			var point: Vector3 = ship.to_global(board._ship_bounds[ship].get_endpoint(corner))
			if camera.is_position_behind(point) or not band.has_point(camera.unproject_position(point)): return false
	return true

func record_rear(board: Node, label: String, state: Resource, wire: Dictionary) -> Vector2i:
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var p: Transform3D = board._engagement_ship_rest[player]
	var e: Transform3D = board._engagement_ship_rest[enemy]
	var separation := p.origin.distance_to(e.origin)
	var axis := (e.origin - p.origin).normalized()
	var stages := [[0.35, "02-buildup"], [1.00, "03-vertical-pass"], [2.28, "04-turn-begin"],
		[3.65, "05-mid-turn"], [5.85, "06-enemy-reveal"]]
	var stage := 0
	var frame := 0
	var start_msec := Time.get_ticks_msec()
	var sequence := label == "rear" and OS.get_environment("ARCOSPACE_REAR_CAPTURE") == "1"
	if sequence:
		var directory := DirAccess.open("res://.godot/testlogs/rear-pursuit/" + label)
		if directory != null:
			for file in directory.get_files():
				if file.begins_with("motion-") and file.ends_with(".webp"): directory.remove(file)
	var previous_time := -1.0
	var safe := true
	var player_framed := true
	var enemy_hidden := true
	var hidden_frames := 0
	var pass_seen := false
	var buildup_seen := false
	var reveal_seen := false
	# On CI llvmpipe the actual rear tween advanced only 5.471 seconds
	# during a 20s wall-clock sample. Allow bounded renderer overhead while
	# retaining every stage, visibility, clearance and completion assertion.
	var software_mobile := RenderingServer.get_current_rendering_method() == "mobile" \
		and RenderingServer.get_video_adapter_name().to_lower().contains("llvmpipe")
	var deadline := Time.get_ticks_msec() + (45000 if software_mobile else 20000)
	while board.engagement_progress < 1.0 and Time.get_ticks_msec() < deadline:
		await process_frame
		if sequence and Time.get_ticks_msec() - start_msec >= frame * 125:
			await rear_capture(label, "motion-%03d" % frame, true)
			frame += 1
		var time: float = board.engagement_progress * Tracks.Rear.SECONDS
		if time <= previous_time or time <= 0.0: continue
		previous_time = time
		player_framed = player_framed and hull_visible(board, player, true)
		safe = safe and player.position.distance_to(enemy.position) > 0.5
		if time < Tracks.Rear.BUILDUP and player.propulsion.requested_thrust > 0.26: buildup_seen = true
		var passing := time > Tracks.Rear.BUILDUP and time < Tracks.Rear.TURN_START and player.position.y > enemy.position.y + separation * 0.20 and absf((player.position - enemy.position).dot(axis)) < separation * 0.42 and hull_visible(board, enemy, false)
		if passing: pass_seen = true
		if time >= Tracks.Rear.TURN_START + 0.92 and time <= Tracks.Rear.TURN_START + 1.95:
			hidden_frames += 1
			enemy_hidden = enemy_hidden and not hull_visible(board, enemy, false)
		if time > Tracks.Rear.REVEAL_START and hull_visible(board, enemy, false): reveal_seen = true
		if stage < stages.size() and time >= float(stages[stage][0]) and (stage != 1 or passing):
			await rear_capture(label, stages[stage][1])
			stage += 1
	check(stage == stages.size() and buildup_seen and pass_seen,
		label + ": live buildup and vertical pass recorded (stage=%d/%d, buildup=%s, pass=%s, last timeline=%.3fs)" % [stage, stages.size(), buildup_seen, pass_seen, previous_time])
	check(player_framed and safe, label + ": player hull remains framed and clear throughout flight")
	check(hidden_frames > 0 and enemy_hidden and reveal_seen, label + ": central turn loses enemy and settlement reveals it")
	check(state.defense.snapshot() == wire.defense and state.active_battle < 0, label + ": no combat mechanics during rear maneuver")
	await rear_capture(label, "07-settled")
	return Vector2i(frame, start_msec)

func run() -> void:
	await run_cases("animated" if "--split-angle" in OS.get_cmdline_user_args() else "all")


func run_cases(group: String) -> void:
	print("Angle fixture group: " + group)
	if group in ["all", "animated"]:
		rear_trajectory()
		var front: Dictionary = Tracks.sample(Tracks.select(0.0), 0.0)
		var front_middle: Dictionary = Tracks.sample(Tracks.select(0.0), 0.5)
		check(front.player.x < front_middle.player.x and front.enemy.x > front_middle.enemy.x,
			"Head-on ships begin separated and close toward their combat positions")
		var port: Dictionary = Tracks.sample(Tracks.select(-90.0), 0.25)
		var starboard: Dictionary = Tracks.sample(Tracks.select(90.0), 0.25)
		check(is_equal_approx(port.enemy.y, -starboard.enemy.y) and is_equal_approx(port.enemy.z, -starboard.enemy.z),
			"Flank crossing and heading mirror around the battle axis")
		for angle in [0.0, -90.0, 90.0]:
			var finish: Dictionary = Tracks.sample(Tracks.select(angle), 1.0)
			check(finish.player.is_equal_approx(Vector4.ZERO) and finish.enemy.is_equal_approx(Vector4.ZERO),
				"Front and flank tracks finish at the authored ship transforms")
		for example in [[0.0, "front"], [45.0, "front"], [-45.0, "front"], [45.0001, "flank"],
			[-134.9999, "flank"], [135.0, "rear"], [-135.0, "rear"], [180.0, "rear"], [null, "neutral"]]:
			check(Tracks.select(example[0]).name == example[1], "Angle boundary " + str(example[0]))
		check(Tracks.select(-90.0).mirror == -1.0 and Tracks.select(90.0).mirror == 1.0, "Signed flanks mirror")
		check(Defense.approach_bearing(Vector3.ZERO, Vector3.RIGHT) == null and Defense.approach_bearing(Vector3.RIGHT, Vector3.ZERO) == null, "Stationary/coincident contact has neutral fallback")
		var rear := Tracks.Rear.sample(0.0, 1.0, 0.7)
		var buildup := Tracks.Rear.sample(0.35, 1.0, 0.7)
		check(buildup.player == rear.player and buildup.enemy != rear.enemy, "Forced pursuer closes before the player boosts")
	var motion := Preferences.ui_motion()
	var skip := Preferences.skip_cinematics()
	var drift := Preferences.cinematic_drift()
	Preferences.set_cinematic_drift(false)
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(false)
	if group in ["all", "animated", "rear"]:
		var fixtures := [["front", 0.0, "front", true], ["flank-right", 90.0, "flank", false], ["flank-left", -90.0, "flank", false], ["rear", 165.0, "rear", false], ["fallback", null, "neutral", false]]
		if OS.get_environment("ARCOSPACE_REAR_CAPTURE_ONLY") == "1": fixtures = [["rear", 165.0, "rear", false]]
		for fixture in fixtures:
			if group == "animated" and fixture[2] == "rear": continue
			if group == "rear" and fixture[2] != "rear": continue
			await contact(fixture[0], fixture[1], fixture[2], fixture[3], true)
	if group in ["all", "controls"] and DisplayServer.get_name() != "headless":
		await contact("front-mid-skip", 0.0, "front", false, false)
		await contact("flank-mid-skip", -90.0, "flank", false, false)
	if group in ["all", "rear"] and DisplayServer.get_name() != "headless" and OS.get_environment("ARCOSPACE_REAR_CAPTURE") == "1":
		await contact("rear-large", -165.0, "rear", false, true, 2, preload("res://ships/enemy/sentinel_dreadnought.tres"))
		await contact("rear-small", 165.0, "rear", false, true, 1, preload("res://ships/enemy/scrap_skiff.tres"))
		await contact("rear-mid-skip", -165.0, "rear", false, false)
	if group in ["all", "controls"]:
		Preferences.set_ui_motion(0)
		await contact("reduced", -90.0, "flank", false, false)
		await contact("rear-reduced", -165.0, "rear", false, false)
		Preferences.set_ui_motion(1)
		Preferences.set_skip_cinematics(true)
		await contact("skip", 165.0, "rear", false, false)
		if DisplayServer.get_name() == "headless" and group == "all":
			await contact("large hulls", 90.0, "flank", false, false, 2, preload("res://ships/enemy/sentinel_dreadnought.tres"))
			await contact("small hulls", -90.0, "flank", false, false, 1, preload("res://ships/enemy/scrap_skiff.tres"))
			for index in [0, 3, 4, 5]:
				await contact("fleet %d" % index, 90.0, "flank", false, false, index, preload("res://ships/enemy/sentinel_dreadnought.tres"))
	Preferences.set_cinematic_drift(drift)
	Preferences.set_ui_motion(motion)
	Preferences.set_skip_cinematics(skip)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Starfront angle entrances: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func contact(label: String, bearing: Variant, expected: String, voluntary: bool, record: bool, player_index := 0, enemy_profile: Resource = null) -> void:
	root.size = Vector2i(1600, 720) if OS.get_environment("ARCOSPACE_SHOT_ULTRAWIDE") == "1" else Vector2i(1280, 720)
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
	var contact_index: int = 0 if voluntary or bearing == null else preload("res://tests/starfront_pursuit_fixture.gd").launch(state.defense)
	check(contact_index >= 0, label + ": actual hunter fixture")
	if contact_index < 0:
		host.queue_free()
		await process_frame
		return
	if enemy_profile != null: state.encounters[contact_index].enemy_data = enemy_profile
	var unit: Dictionary = state.defense.unit_for(contact_index)
	var start: Vector3 = unit.position
	if label == "rear":
		# Use a real strategic orbit for the main rear capture, while the
		# mirrored hull fixtures still exercise open space.
		var obstacles: Array = state.defense.route_obstacles()
		for planet in map.visual_data.planets:
			var model: Node3D = map.planet_nodes.get(planet.index)
			if model == null: continue
			for flank in [-1.0, 1.0]:
				var candidate: Vector3 = model.global_position + Vector3.BACK * (4.8 * flank)
				var destination := candidate + Vector3.RIGHT * 4.0
				if Routes.clear_segment(candidate, destination, obstacles) and state.SystemLayout.navigable(candidate, state.layout_expansion):
					start = candidate
					break
			if start != unit.position: break
	var angle := deg_to_rad(float(bearing) if bearing != null else 0.0)
	unit.position = start + Vector3(cos(angle), 0.0, sin(angle)) * 1.4
	state.navigation.checkpoint_position(Defense.wire(start))
	map.apply_navigation_position(start)
	map.sync_defense(state.defense_map_view())
	if bearing == null:
		# A historical committed contact carries no approach field.
		state.defense.contact = contact_index
		host.show_system()
	elif voluntary:
		map.travel(contact_index)
	else:
		map.travel_to_position(start + Vector3.RIGHT * 4.0)
	# First cold Vulkan assessment builds the production board and waits for
	# real rendered frames. On CI llvmpipe this same front-only assertion has
	# failed on unrelated pre-balance commits. Diagnose the authoritative
	# contact independently, so renderer overhead cannot excuse bad navigation.
	var started := Time.get_ticks_msec()
	var cold_software := _first_contact and DisplayServer.get_name() != "headless" \
		and RenderingServer.get_current_rendering_method() == "mobile" \
		and RenderingServer.get_video_adapter_name().to_lower().contains("llvmpipe")
	_first_contact = false
	var committed := true
	if cold_software:
		committed = await until(func(): return state.defense.contact >= 0)
		check(committed and state.defense.contact == contact_index, label + ": authoritative contact commits within normal 20s bound")
		print("Angle %s contact [%d ms]: contact=%d phase=%d" % [label, Time.get_ticks_msec() - started, state.defense.contact, host.phase])
	var ready := false
	if committed:
		ready = await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel), 45000 if cold_software else 20000)
	print("Angle %s assessment [%d ms]: ready=%s contact=%d phase=%d board=%s panel=%s" % [label, Time.get_ticks_msec() - started, ready, state.defense.contact, host.phase, is_instance_valid(host.engagement.board), is_instance_valid(host.engagement.panel)])
	check(ready and state.defense.contact == contact_index, label + ": actual contact reaches assessment")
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
	check(panel.dossier_frame.is_visible_in_tree() and panel.dossier_miniature.is_visible_in_tree()
		and not board.get_node("BattleView").visible, label + ": dossier hides the staged battlefield")
	if record:
		await capture(label + "-assessment")
		if expected == "rear": await rear_capture(label, "01-assessment")
	if record and OS.get_environment("ARCOSPACE_SHOT_STUDY") == "1" and expected in ["front", "flank"]:
		panel.hide()
		board.get_node("BattleView").show()
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_ALWAYS
		board.initialize_engagement_entrance()
		for sample in [0.0, 0.17, 0.34, 0.50, 0.67, 0.84, 1.0]:
			board.settle_engagement(sample, 0.0)
			for frame in 2: await process_frame
			# The production tween uses sine in/out easing; label wall-clock time.
			var seconds := acos(1.0 - 2.0 * sample) / PI * Tracks.duration(profile)
			await capture("%s-study-%04dms" % [label, roundi(seconds * 1000.0)])
			print("SHOT %s %.3f player=%s enemy=%s camera=%s fov=%s" % [label, sample, player.transform, enemy.transform, board.battle_camera.global_transform, board.battle_camera.fov])
		board.frame_engagement(0.0)
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
		board.get_node("BattleView").hide()
		panel.show()
	host.engagement.authorize(host, 1932)
	if label.ends_with("-mid-skip"):
		# This path also waits for an actual first battlefield frame and the iris.
		# Use the same established cold-software limit as the recorded maneuver.
		var skip_started := Time.get_ticks_msec()
		var moving := await until(func(): return board.engagement_progress >= 0.32 and board.engagement_preview, 45000 if cold_software else 20000)
		print("Angle %s skip maneuver [%d ms]: progress=%.3f preview=%s" % [label, Time.get_ticks_msec() - skip_started, board.engagement_progress, board.engagement_preview])
		check(moving, label + ": live skip reaches the actual maneuver")
		if moving: panel.skip_requested.emit()
	var animate := record and DisplayServer.get_name() != "headless"
	var sequence := Vector2i.ZERO
	if animate and expected == "rear":
		sequence = await record_rear(board, label, state, wire)
	elif animate:
		# Cold software Vulkan can spend most of a wall-clock budget on
		# the first real battlefield render. Keep exactly the same live
		# midpoint and final-pose requirements as other renderer paths;
		# only allow the already-established cold-render wall-clock bound.
		var maneuver_started := Time.get_ticks_msec()
		var mid := await until(func(): return board.engagement_progress >= 0.42 and board.engagement_progress < 0.80, 45000 if cold_software else 20000)
		print("Angle %s maneuver [%d ms]: progress=%.3f preview=%s" % [label, Time.get_ticks_msec() - maneuver_started, board.engagement_progress, board.engagement_preview])
		check(mid and board.engagement_preview, label + ": live maneuver reaches middle")
		if mid:
			check(player.transform != initial_player and enemy.transform != initial_enemy and player.position.distance_to(enemy.position) > 0.5, label + ": both ships move while separated")
			check(state.defense.snapshot() == wire.defense and state.active_battle < 0, label + ": strategic ships and combat remain paused during maneuver")
			await capture(label + "-maneuver")
	if animate:
		var landed := await until(func(): return board.engagement_progress >= 1.0 and board.engagement_preview)
		check(landed and player.transform.is_equal_approx(p) and enemy.transform.is_equal_approx(e), label + ": exact final transforms before opening hand boot")
	var begun := false
	if sequence.x > 0:
		var deadline := Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < deadline:
			await process_frame
			if Time.get_ticks_msec() - sequence.y >= sequence.x * 125:
				await rear_capture(label, "motion-%03d" % sequence.x, true)
				sequence.x += 1
			if is_instance_valid(host.battle) and host.battle._ui_turn_ready:
				begun = true
				await rear_capture(label, "motion-%03d" % sequence.x, true)
				break
	else:
		begun = await until(func(): return is_instance_valid(host.battle) and host.battle._ui_turn_ready)
	check(begun and host.battle == board and player.get_parent() == field and enemy.get_parent() == field, label + ": same battle world")
	if begun:
		check(not board._battle_stardust._cinematic, label + ": entering combat or skipping clears the cinematic dust emphasis")
		check(player.rest_position.is_equal_approx(p.origin) and enemy.rest_position.is_equal_approx(e.origin) and player.basis.is_equal_approx(p.basis) and enemy.basis.is_equal_approx(e.basis) and not player.engagement_pose_owned and not enemy.engagement_pose_owned, label + ": exact authored combat rest poses with normal idle restored")
		check(board.battle_camera.global_transform.is_equal_approx(board._classic_pose) and is_equal_approx(board.battle_camera.fov, board._classic_fov), label + ": exact authored camera")
		check(map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and board.hand.cards.size() == 6, label + ": single viewport and usable hand")
		check(not is_instance_valid(scan) or not scan.is_visible_in_tree(), label + ": optical scan releases before combat")
		if expected == "rear": check(not player.engine_boost and not enemy.engine_boost and is_zero_approx(player.propulsion.audio_level), label + ": cinematic propulsion releases at combat")
		if record:
			await capture(label + "-combat")
			if expected == "rear": await rear_capture(label, "08-combat")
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
	var hostile_visible := true
	board.initialize_engagement_entrance()
	check(board._battle_stardust._cinematic == (not Preferences.skip_cinematics()), label + ": entrance activates foreground dust only for cinematic motion")
	for angle in [0.0, 90.0, -90.0, 165.0, -165.0]:
		board.engagement_profile = Tracks.select(angle)
		for step in range(25):
			board.settle_engagement(float(step) / 24.0, 0.0)
			clear = clear and player.position.distance_to(enemy.position) >= minimum - 0.01
			var area := camera.get_viewport().get_visible_rect().grow(1.0)
			var framed := [player] if step < 24 and (absf(angle) < Tracks.REAR_LIMIT or step > 0) else [player, enemy]
			for ship in framed:
				for corner in 8:
					var point: Vector3 = ship.to_global(board._ship_bounds[ship].get_endpoint(corner))
					fits = fits and not camera.is_position_behind(point) and area.has_point(camera.unproject_position(point))
			if absf(angle) < Tracks.REAR_LIMIT and (absf(angle) > Tracks.FRONT_LIMIT or step >= 9):
				hostile_visible = hostile_visible and hull_visible(board, enemy, false)
	check(clear, label + ": all mirrored tracks preserve measured clearance")
	check(fits, label + ": intentionally framed hull corners stay in the camera frustum")
	check(hostile_visible, label + ": opposing hull remains visible through the flank and head-on reveal")
	board.engagement_profile = profile
	board.frame_engagement(0.0)
	check(not board._battle_stardust._cinematic, label + ": parked dossier restores quiet dust")
