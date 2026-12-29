extends SceneTree

const Host = preload("res://scenes/expedition.tscn")
const Defense = preload("res://scripts/expedition/defense_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const Rear = preload("res://scripts/presentation/star_system/engagement_rear_pursuit.gd")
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

func fixture(state: Resource, side: bool) -> Dictionary:
	var fleet = state.defense
	var radius: float = fleet.tuning.interception_radius
	for unit in fleet.units:
		if unit.mothership: continue
		var route: Dictionary = fleet.moving_route(unit)
		if route.is_empty() or route.position.distance_to(route.target) < 8.0: continue
		var heading: Vector3 = (route.target - route.position).normalized()
		var offset := heading.cross(Vector3.UP) if side else -heading
		var from: Vector3 = route.position + offset * (radius + 3.0)
		if not state.SystemLayout.navigable(from, state.layout_expansion): continue
		var target: Vector3 = fleet.intercept_point(unit.encounter, from)
		if not Routes.clear_segment(from, target, fleet.route_obstacles()): continue
		if fleet.units.any(func(other): return other.encounter != unit.encounter and fleet.available(other) and Geometry3D.get_closest_point_to_segment(other.position, from, target).distance_to(other.position) < radius + 1.0): continue
		return {"id": unit.encounter, "from": from, "enemy": route.position, "heading": heading, "speed": route.speed}
	return {}

func angle_cases() -> void:
	var ahead := Vector3.RIGHT
	var fast := Vector3.RIGHT * 7.0
	for rear in [Vector3(-1, 0, 1), Vector3(-1, 0, -1), Vector3.LEFT]:
		var bearing: Variant = Defense.pursuit_bearing(fast, ahead, rear)
		check(bearing != null and absf(float(bearing)) >= 135.0, "Aft cone includes both signed 45-degree boundaries")
	check(Defense.pursuit_bearing(fast, ahead, Vector3(-0.99, 0, 1)) == null, "Just outside the aft cone retains existing classification")
	check(Defense.pursuit_bearing(fast, Vector3.ZERO, Vector3.LEFT) == null, "Stationary hostile has no heading")
	check(Defense.pursuit_bearing(Vector3.RIGHT * 0.5, ahead, Vector3.LEFT) == null, "Opening gap does not count as player pursuit")
	check(Defense.pursuit_bearing(ahead, ahead, Vector3.LEFT) == null, "Constant gap does not count as player pursuit")
	check(Defense.pursuit_bearing(fast, ahead, Vector3.ZERO) == null, "Coincident contact retains the existing fallback")


func flight_geometry() -> void:
	for mirror in [-1.0, 1.0]:
		for clearance in [0.4, 1.0]:
			var previous := Rear.sample_player(0.0, mirror, clearance)
			var initial_gap: float = previous.player.distance_to(previous.enemy)
			var safe := true
			var aligned := true
			var forward := true
			for i in range(1, 401):
				var time := Rear.PLAYER_SECONDS * float(i) / 400.0
				var sample := Rear.sample_player(time, mirror, clearance)
				if time < Rear.PLAYER_TURN_START: forward = forward and sample.enemy_heading.x >= 0.0
				safe = safe and sample.player.distance_to(sample.enemy) >= clearance - 0.001
				for pair in [[sample.player - previous.player, sample.heading], [sample.enemy - previous.enemy, sample.enemy_heading]]:
					if pair[0].length() > 0.0001: aligned = aligned and pair[0].normalized().dot(pair[1]) > 0.98
				previous = sample
			check(safe and aligned, "Player-led flight tangents and clearance hold for both mirrors and hull extremes")
			var turn := Rear.sample_player(Rear.PLAYER_TURN_START, mirror, clearance)
			check(forward and turn.player.distance_to(turn.enemy) < initial_gap, "Player closes a separated gap before the hostile's forward turn")
			check(previous.player.is_zero_approx() and previous.enemy.is_equal_approx(Vector3.RIGHT) and previous.heading == Vector3.RIGHT and previous.enemy_heading == Vector3.LEFT, "Player-led normalized flight ends at the classic combat poses")

func capture(name: String, sequence := false) -> void:
	if DisplayServer.get_name() == "headless" or OS.get_environment("ARCOSPACE_PLAYER_PURSUIT_CAPTURE") != "1": return
	await RenderingServer.frame_post_draw
	var directory := "res://.godot/testlogs/player-pursuit"
	DirAccess.make_dir_recursive_absolute(directory)
	var frame := root.get_texture().get_image()
	if sequence: frame.resize(640, 360, Image.INTERPOLATE_LANCZOS)
	frame.save_webp(directory + "/" + name + ".webp", true, 0.85)


func framed(board: Node, ship: Node3D) -> bool:
	var camera: Camera3D = board.battle_camera
	var rect := camera.get_viewport().get_visible_rect().grow(1.0)
	for corner in 8:
		var point: Vector3 = ship.to_global(board._ship_bounds[ship].get_endpoint(corner))
		if camera.is_position_behind(point) or not rect.has_point(camera.unproject_position(point)): return false
	return true


func authorize(host: Node, state: Resource, player_led: bool, animated: bool, record: bool) -> void:
	var board: Node = host.engagement.board
	var panel = host.engagement.panel
	var scan: Control = panel.get_node_or_null("EngagementScan")
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var p: Transform3D = board._engagement_ship_rest[player]
	var e: Transform3D = board._engagement_ship_rest[enemy]
	var field := player.get_parent()
	if player_led:
		var axis := (e.origin - p.origin).normalized()
		check(player.basis.x.normalized().dot(enemy.basis.x.normalized()) > 0.97 and (enemy.position - player.position).dot(axis) > 0.0, "Assessment presents the enemy ahead and player following the same course")
		check(framed(board, player) and framed(board, enemy), "Both pursuit vessels fit the assessment camera")
		check(state.can_withdraw_contact(state.defense.contact), "Voluntary player pursuit retains Cancel")
		check(panel.dossier_miniature.is_visible_in_tree() and not board.get_node("BattleView").visible, "Pursuit assessment presents an independent hostile miniature")
		if record: await capture("assessment")
	if record and player_led:
		panel.hide()
		board.get_node("BattleView").show()
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for sample in [0.0, 0.17, 0.34, 0.50, 0.67, 0.84, 1.0]:
			board.settle_engagement(sample, 0.0)
			for frame in 2: await process_frame
			await capture("study-%04dms" % roundi(sample * Rear.PLAYER_SECONDS * 1000.0))
			print("SHOT player_rear %.3f player=%s enemy=%s camera=%s fov=%s" % [sample, player.transform, enemy.transform, board.battle_camera.global_transform, board.battle_camera.fov])
		board.frame_engagement(0.0)
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
		board.get_node("BattleView").hide()
		panel.show()
	var before := Save.encode(state)
	host.engagement.authorize(host, 1932)
	var began := Time.get_ticks_msec()
	var frame := 0
	var settled := false
	var banked := false
	var flight_framed := true
	var hostile_framed := true
	var clear := true
	var paused := true
	var deadline := began + 20000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if record and Time.get_ticks_msec() - began >= frame * 125:
			await capture("motion-%03d" % frame, true)
			frame += 1
		if animated and board.engagement_preview and board.engagement_progress > 0.0:
			flight_framed = flight_framed and framed(board, player)
			if player_led: hostile_framed = hostile_framed and framed(board, enemy)
			clear = clear and player.position.distance_to(enemy.position) > 0.5
			if absf(enemy.basis.y.normalized().dot(Vector3.UP)) < 0.97: banked = true
			if board.engagement_progress >= 1.0:
				settled = player.transform.is_equal_approx(p) and enemy.transform.is_equal_approx(e) and board.battle_camera.global_transform.is_equal_approx(board._classic_pose) and board.hand.cards.is_empty() and state.active_battle < 0
			else:
				paused = paused and state.defense.snapshot() == before.defense and state.active_battle < 0
		if is_instance_valid(host.battle) and host.battle._ui_turn_ready: break
	check(host.battle == board and board._ui_turn_ready and player.get_parent() == field and enemy.get_parent() == field, "Authorization promotes the original battlefield and usable hand")
	check(player.rest_position.is_equal_approx(p.origin) and enemy.rest_position.is_equal_approx(e.origin) and player.basis.is_equal_approx(p.basis) and enemy.basis.is_equal_approx(e.basis) and board.battle_camera.global_transform.is_equal_approx(board._classic_pose), "Exact authored combat poses and camera survive the pursuit")
	check(not player.engine_boost and not enemy.engine_boost, "Cinematic thrust releases on combat")
	check(not is_instance_valid(scan) or not scan.is_visible_in_tree(), "Optical scan releases before the active hand")
	if animated:
		check(settled and banked and flight_framed and clear and paused, "Live enemy banks away, player stays framed and both settle before the hand without gameplay")
		if player_led: check(hostile_framed, "The turning hostile stays fully visible during player pursuit")
	if record: await capture("combat")

func contact(side: bool, resume := false, animated := false, record := false) -> void:
	var host = Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	root.size = Vector2i(1600, 720) if OS.get_environment("ARCOSPACE_SHOT_ULTRAWIDE") == "1" else Vector2i(1280, 720)
	root.add_child(host)
	for frame in 8: await process_frame
	var state: Resource = host.state
	var map = host.star_map
	var found := fixture(state, side)
	check(not found.is_empty(), "Generated fleet supplies a clear moving-hostile approach")
	if found.is_empty():
		host.queue_free()
		await process_frame
		return
	var radius: float = state.defense.tuning.interception_radius
	check(found.from.distance_to(found.enemy) > radius + 2.0 and found.speed < state.defense.tuning.player_speed, "Player begins outside contact and is faster than the moving hostile")
	state.navigation.checkpoint_position(Defense.wire(found.from))
	map.apply_navigation_position(found.from)
	map.travel(found.id)
	var ready := await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel))
	check(ready and state.defense.contact == found.id, "Normal selected-target travel reaches the intended moving hostile")
	if ready:
		var enemy: Vector3 = state.defense.unit_for(found.id).position
		var player := Defense.point(state.navigation.position)
		var heading: Vector3 = found.heading
		var behind := rad_to_deg(heading.angle_to((player - enemy).normalized()))
		check(enemy.distance_to(found.enemy) > 0.1 and player.distance_to(found.from) > 1.0, "Both units actually moved before the swept contact")
		check(absf(player.distance_to(enemy) - radius) < 0.03, "Contact stops at the actual swept radius")
		check(behind < 135.0 if side else behind >= 135.0, "Actual enemy-relative approach angle %.2f" % behind)
		var board = host.engagement.board
		print("Real pursuit: side=%s, enemy-relative=%.2f, old player bearing=%s, profile=%s" % [side, behind, state.defense.contact_bearing, board.engagement_profile.name])
		check(board.engagement_profile.name != "player_rear" if side else board.engagement_profile.name == "player_rear", "Side approach stays distinct; player overtaking selects player-led rear")
		var profile: Dictionary = board.engagement_profile.duplicate()
		var wire: Dictionary = JSON.parse_string(JSON.stringify(Save.encode(state)))
		var restored: Resource = Save.new().decode(wire, state.rules)
		check(restored != null and restored.defense.contact_pursuit_bearing == state.defense.contact_pursuit_bearing, "Signed pursuit variant survives the optional save field")
		if resume and restored != null:
			var legacy := wire.duplicate(true)
			legacy.defense.erase("contact_pursuit_bearing")
			var old: Resource = Save.new().decode(legacy, state.rules)
			check(old != null and old.defense.contact_pursuit_bearing == null, "Older contact save still loads with the existing bearing fallback")
			var withdrawn: Resource = Save.new().decode(wire, state.rules)
			check(withdrawn != null and withdrawn.withdraw_contact(found.id) and withdrawn.defense.contact_pursuit_bearing == null, "Withdrawal clears the encounter-specific pursuit selection")
			host.queue_free()
			await process_frame
			host = Host.instantiate()
			host.persistence_enabled = false
			host.play_system_intro = false
			host.resume_data = {"state": restored}
			root.add_child(host)
			ready = await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel))
			check(ready and host.engagement.board.engagement_profile == profile, "Actual Continue reconstructs the original pursuit variant")
			if not ready:
				host.queue_free()
				await process_frame
				return
			state = host.state
		await authorize(host, state, not side, animated, record)
	host.queue_free()
	await process_frame

func run() -> void:
	angle_cases()
	flight_geometry()
	var skip := Preferences.skip_cinematics()
	var motion := Preferences.ui_motion()
	var drift := Preferences.cinematic_drift()
	var rendered := DisplayServer.get_name() != "headless"
	Preferences.set_cinematic_drift(false)
	Preferences.set_ui_motion(1)
	Preferences.set_skip_cinematics(not rendered)
	var record := rendered and OS.get_environment("ARCOSPACE_PLAYER_PURSUIT_CAPTURE") == "1"
	if record:
		var directory := DirAccess.open("res://.godot/testlogs/player-pursuit")
		if directory != null:
			for file in directory.get_files():
				if file.begins_with("motion-") and file.ends_with(".webp"): directory.remove(file)
	await contact(false, true, rendered, record)
	Preferences.set_ui_motion(0)
	await contact(false)
	Preferences.set_skip_cinematics(true)
	await contact(true)
	Preferences.set_skip_cinematics(skip)
	Preferences.set_ui_motion(motion)
	Preferences.set_cinematic_drift(drift)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Starfront player pursuit: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
