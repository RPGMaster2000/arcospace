extends SceneTree
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Marker = preload("res://scripts/presentation/star_system/poi_marker.gd")
var failures := 0
var started_msec := 0

func stage(label: String) -> void:
	print("Starfront presentation stage [%d ms]: %s" % [Time.get_ticks_msec() - started_msec, label])
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

# A fixed timer does not guarantee completion of the first-turn modifier,
# income, damage and presentation jobs, especially under software rendering.
func wait_until(condition: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	var ready: bool = condition.call()
	check(ready, message)
	return ready


func emp_input_ready(board: Node) -> bool:
	return is_instance_valid(board) and board.card_input_ready(false)


func emp_result_ready(board: Node) -> bool:
	return (is_instance_valid(board) and not board._presentation_locked()
		and not board.resolving_card and not board.battle_effects.busy)


func overview_ready(host: Node) -> bool:
	return is_instance_valid(host) and host.battle == null and host.phase == host.Phase.OVERVIEW


func authorize_contact(host: Node, index: int, battle_seed: int) -> bool:
	if not await wait_until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel), "Contact assessment settles"):
		return false
	check(host.engagement.index == index, "Assessment retains the contacted hostile")
	host.engagement.authorize(host, battle_seed)
	return await wait_until(func(): return is_instance_valid(host.battle) and host.phase == host.Phase.BATTLE, "Combat authorization settles")


func resolve_emp(board: Node, context: String) -> bool:
	if not await wait_until(emp_input_ready.bind(board), context + ": first turn reaches the normal input-ready boundary"):
		return false
	board.ftl.disabled_turns = 0
	board.ftl.charge = board.ftl.charge_target
	board.current_actor = "player"
	board._warp_out()
	var committed: bool = board.result_recorded and board.escaped_by_ftl and board.expedition_result_committed
	check(committed, context + ": EMP commits the actual expedition result")
	if not committed: return false
	return await wait_until(emp_result_ready.bind(board), context + ": committed result reaches its continuation boundary")


func abort_fixture(host: Node) -> void:
	host.queue_free()
	await process_frame
	await process_frame
	print("Starfront presentation: %d failures" % failures)
	quit(1)


func run() -> void:
	started_msec = Time.get_ticks_msec()
	stage("setup")
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.warzone_campaign_enabled = false
	host.rules.defense_v2 = false
	host.rules.debug_seed = 42042
	root.add_child(host)
	await process_frame
	await process_frame
	var map = host.star_map
	stage("map ready")
	if DisplayServer.get_name() != "headless":
		for size in [Vector2i(960,540), Vector2i(1280,720), Vector2i(1680,720)]:
			root.size = size
			await create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			root.get_texture().get_image().save_png("res://.godot/testlogs/starfront-%s-%d.png" % [RenderingServer.get_current_rendering_method(), size.x])
		root.size = Vector2i(1280,720)
	stage("initial viewport samples complete")
	check(host.state.is_defense() and map.planet_nodes.size() >= 2, "Playable defense homeworld rendered")
	check(not map.objects[2].visible and map.objects[0].visible and map.objects[1].visible, "Hidden mothership and two visible attackers")
	check(absf(map.objects[2].scale.x / map.objects[0].scale.x - 2.5) < 0.001 and is_equal_approx(host.state.rules.defense_tuning.interception_radius, 2.5), "Mothership is 2.5 times larger without altering collision tuning")
	check(map.ship.position.distance_to(host.state.defense.start) < 0.001, "Ship begins at authoritative home deployment")
	check(map.defense_effects.integrity_text.text.contains("100 / 100"), "Homeworld integrity is visible")
	var contact: Button = map.markers[0]
	check(contact.contrast and contact.category == "contact" and not contact.planet_name.visible,
		"Resting enemy marker is identifiable without a permanent nameplate")
	contact.grab_focus()
	check(contact.planet_name.is_visible_in_tree() and not contact.planet_name.text.is_empty(),
		"Focused enemy marker has a readable name and contrast")
	contact.release_focus()
	check(map.defense_effects.plumes.has(-999) and map.feedback.get("engines") == null, "New player propulsion remains without legacy engine assembly")
	var player_model = map.ship.get_child(0)
	check(map.ship.get_child_count() == 1 and player_model.propulsion.requested_thrust == 0.0
		and player_model.propulsion.mode == Propulsion.Mode.OFFLINE and not map.defense_effects.plumes[-999].visible,
		"Idle player ship has no legacy beacons, exhaust power or travel plume")
	for original in [Color("ff6978"), Color("92dec9"), Color("c2abed")]:
		var saturated := Marker.saturated_ink(original)
		check(saturated.s > original.s and is_equal_approx(saturated.h, original.h)
			and is_equal_approx(saturated.v, original.v) and is_equal_approx(saturated.a, original.a),
			"Marker saturation rises without changing role hue, brightness or opacity")
	for index in [0, 2]:
		var ship_transform: Transform3D = map.ship.global_transform
		var enemy_transform: Transform3D = map.objects[index].global_transform
		map.tactical_focus(index)
		check(map.ship.global_transform == ship_transform and map.objects[index].global_transform == enemy_transform, "Tactical focus preserves both world transforms")
		map.overview()
	await create_timer(0.4).timeout
	map.travel_to_position(map.ship.position + Vector3(5,0,0))
	await create_timer(0.15).timeout
	var enemy: Vector3 = host.state.defense.units[0].position
	check(host.phase == host.Phase.TRAVELING, "Free travel starts")
	check(player_model.propulsion.requested_thrust > 0.0, "Moving player still uses real propulsion")
	host.settings_button.menu.shade.show()
	await process_frame
	var stopped: Vector3 = map.ship.position
	await create_timer(0.15).timeout
	check(map.ship.position == stopped, "Menu pauses actual ship travel")
	check(host.state.defense.units[0].position == enemy, "Menu freezes enemies")
	host.settings_button.menu.shade.hide()
	await create_timer(0.9).timeout
	check(host.phase == host.Phase.OVERVIEW, "Arrival ends physical travel")
	check(host.state.defense.units[0].position != enemy, "Moving ship advances rendered enemy")
	enemy = host.state.defense.units[0].position
	await create_timer(0.1).timeout
	check(host.state.defense.units[0].position == enemy, "Idle overview freezes strategic movement")
	check(map.defense_effects.histories[-999].size() > 1, "Player history records actual travel")
	stage("travel and pause checks complete")
	await create_timer(1.0).timeout
	var chosen: int = 0 if map.markers[0].visible else 1
	check(map.markers[chosen].visible, "At least one attacker has a visible touch target")
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = map.markers[chosen].get_global_rect().get_center()
	var camera_before: Vector3 = map.camera.position
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = touch.position + Vector2(25, 10)
	drag.relative = Vector2(25, 10)
	root.push_input(drag, true)
	touch.position = drag.position
	touch.pressed = false
	root.push_input(touch, true)
	check(host.state.travel_destination == -1 and map.camera.position != camera_before, "Dragging over a hostile pans without selecting it")
	await create_timer(0.25).timeout
	touch.position = map.markers[chosen].get_global_rect().get_center()
	touch.pressed = true
	root.push_input(touch, true)
	await process_frame
	touch.pressed = false
	root.push_input(touch, true)
	await process_frame
	check(host.state.travel_destination == chosen, "One touch travels to the hostile target")
	for frame in range(400):
		await create_timer(0.02).timeout
		if host.state.defense.contact >= 0: break
	check(host.state.defense.contact >= 0, "Moving attacker triggers battle assessment")
	if not await wait_until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel), "Battle-quality assessment is ready"):
		await abort_fixture(host)
		return
	check((host.engagement.panel.cancel != null) == host.state.defense.contact_voluntary, "Only deliberately selected contact can be withdrawn from")
	check(not map.traveling and not host.state.navigation.leg_active and host.state.travel_destination == -1, "Interception cancels journey permanently")
	if host.state.defense.contact >= 0:
		var index: int = host.state.defense.contact
		if not await authorize_contact(host, index, 123):
			await abort_fixture(host)
			return
		check(is_instance_valid(host.battle), "Existing card battle starts from moving contact")
		var board = host.battle
		stage("first combat authorized")
		var normal_threshold: int = board.ftl.charge_target
		var battle_positions: Dictionary = host.state.defense.snapshot()
		check(normal_threshold == host.state.ship().ftl_turns, "Ordinary encounter retains authored EMP threshold")
		await create_timer(0.6).timeout
		check(host.state.defense.snapshot() == battle_positions, "Card battle freezes every strategic unit")
		if not await resolve_emp(board, "Initial attacker"):
			await abort_fixture(host)
			return
		var rank: int = host.state.enemy_profile(host.state.encounters[index]).enemy_rank
		check(board.result_recorded and host.state.defense.revealed and host.state.salvage == host.state.defense.tuning.emp_recovery_salvage[rank], "Actual EMP combat result neutralizes attacker and pays recovery")
		check(not map.defense_effects.histories.has(index) and not map.defense_effects.plumes.has(index), "EMP immediately releases hostile trail and exhaust")
		board._continue_encounter()
		stage("first EMP committed")
		# The result return iris and then the reveal animation both own the map.
		if not await wait_until(func(): return map.objects[2].visible and not host.state.defense.reveal_pending and overview_ready(host), "Post-combat mothership reveal completes once"):
			await abort_fixture(host)
			return
		check(not host.transition.iris_covered(), "Mothership reveal never strands the return curtain")
		map.travel(2)
		for frame in range(400):
			await create_timer(0.02).timeout
			if host.state.defense.contact == 2: break
		# A surviving attacker may cross the chosen route. Resolve that valid
		# interception, then continue manually toward the stationary mothership.
		if host.state.defense.contact >= 0 and host.state.defense.contact != 2:
			if not await authorize_contact(host, host.state.defense.contact, 125):
				await abort_fixture(host)
				return
			board = host.battle
			if not await resolve_emp(board, "Intercepting attacker"):
				await abort_fixture(host)
				return
			board._continue_encounter()
			if not await wait_until(overview_ready.bind(host), "Intercepting attacker returns to overview"):
				await abort_fixture(host)
				return
			map.travel(2)
			for frame in range(400):
				await create_timer(0.02).timeout
				if host.state.defense.contact == 2: break
		check(host.state.defense.contact == 2, "Revealed mothership can be intercepted")
		if not await authorize_contact(host, 2, 124):
			await abort_fixture(host)
			return
		board = host.battle
		stage("mothership combat authorized")
		check(is_instance_valid(board), "Mothership existing card battle starts")
		if is_instance_valid(board):
			check(board.ftl.charge_target == normal_threshold + 2, "Actual mothership combat enforces flat EMP resistance")
			board.refresh_display()
			check(board.get_node("FTLPanel/Charge").tooltip_text.contains("/ %d" % board.ftl.charge_target), "Combat HUD displays adjusted EMP requirement")
			board.ftl.charge = normal_threshold
			check(not board.ftl.can_warp(), "Normal threshold cannot neutralize mothership")
			if not await resolve_emp(board, "Mothership"):
				await abort_fixture(host)
				return
			board._continue_encounter()
			if not await wait_until(overview_ready.bind(host), "Mothership returns to overview"):
				await abort_fixture(host)
				return
			check(not host.state.can_jump() and host.state.defense.mothership_destroyed(), "Mothership EMP leaves remaining forces and FTL locked")
			# Complete the remaining objective in this presentation fixture.
			for unit in host.state.defense.units:
				if not unit.mothership and unit.status == "active":
					host.state.defense.neutralize(unit.encounter)
					host.state.encounters[unit.encounter].completed = true
			host.state.defense.missiles.active.clear()
			host.state.defense.missiles.pending = -1
			host.state.defense.update_clear()
			host.state._secure_defense()
			if not host.state.boons.pending.is_empty():
				check(host.state.assign_boon_resource(host.state.boons.pending.front(), "materials"), "Assign the System 1 boon before departure")
			host.show_system()
			check(host.state.can_jump() and host.state.defense.complete, "FTL becomes available after all remaining threats are cleared")
			var departure_origin: Vector3 = map.ship.position
			host._jump()
			stage("FTL departure authorized")
			await create_timer(2.4).timeout
			check(map.ship.position.distance_to(departure_origin) > 0.1, "FTL presentation animates departure without advancing defense")
			for frame in range(500):
				await create_timer(0.02).timeout
				if host.state.system_number == 2 and host.phase == host.Phase.OVERVIEW: break
			check(host.state.system_number == 2 and host.state.defense.integrity == 100 and not host.state.defense.revealed and host.state.defense.units[0].status == "active", "FTL cinematic generates next playable defense loop")
	stage("combat and FTL checks complete")
	host.queue_free()
	await process_frame
	await process_frame
	var defeated = preload("res://scenes/expedition.tscn").instantiate()
	defeated.rules = defeated.rules.duplicate(true)
	defeated.rules.defense_v2 = false
	defeated.persistence_enabled = false
	defeated.play_system_intro = false
	defeated.use_star_map = false
	defeated.use_3d_star_map = false
	root.add_child(defeated)
	await process_frame
	check(defeated.star_map.has_method("sync_defense"), "Defense uses its physical 3D map even when legacy fallback is selected")
	defeated.state.defense.units[0].position = defeated.state.defense.home
	defeated.state.defense.units[1].position = defeated.state.defense.home
	defeated.state.navigation.checkpoint_position([0,100,0])
	defeated.state.begin_free_travel([1,100,0])
	defeated.phase = defeated.Phase.TRAVELING
	defeated.state.navigation.report_movement([1,100,0])
	check(defeated.state.run_ended and defeated.star_map.visible and defeated.homeworld_sequence.terminal and not defeated._map_input_allowed(), "Failed objective preserves rendered map under terminal defeat and blocks navigation")
	await create_timer(0.6).timeout
	var labels: Array = defeated.homeworld_sequence.overlay.find_children("*", "Label", true, false)
	check(labels.any(func(label): return label.text.to_lower().contains("all attackers reached")), "Defeat explains why the mothership is unreachable")
	stage("defeat checks complete")
	defeated.queue_free()
	await process_frame
	var exploring = preload("res://scenes/expedition.tscn").instantiate()
	exploring.persistence_enabled = false
	exploring.play_system_intro = false
	exploring.rules = exploring.rules.duplicate(true)
	exploring.rules.defense_v2 = false
	exploring.rules.debug_seed = 42042
	root.add_child(exploring)
	await create_timer(1.0).timeout
	var poi_index: int = -1
	var nearest: float = INF
	for i in range(3, exploring.state.encounters.size()):
		if exploring.star_map.markers[i].visible:
			var distance: float = exploring.state.defense.anchors[i].distance_to(exploring.star_map.ship.position)
			if distance < nearest:
				nearest = distance
				poi_index = i
	check(poi_index >= 0, "Ordinary PoI has a visible touch target")
	if poi_index >= 0:
		var poi_touch := InputEventScreenTouch.new()
		poi_touch.index = 0
		poi_touch.position = exploring.star_map.markers[poi_index].get_global_rect().get_center()
		poi_touch.pressed = true
		root.push_input(poi_touch, true)
		await process_frame
		poi_touch.pressed = false
		root.push_input(poi_touch, true)
		await process_frame
		check(exploring.state.travel_destination == poi_index, "One touch travels to the PoI")
		for frame in range(300):
			await create_timer(0.02).timeout
			if exploring.phase == exploring.Phase.DESTINATION: break
		check(exploring.selected_encounter == poi_index, "Physical PoI arrival opens its existing interaction")
		var paused_units: Dictionary = exploring.state.defense.snapshot()
		await create_timer(0.3).timeout
		check(exploring.state.defense.snapshot() == paused_units, "PoI interaction freezes strategic movement")
		await create_timer(0.7).timeout
		var poi_map = exploring.star_map
		var leave: Button = exploring.return_button
		check(leave.is_visible_in_tree() and not leave.disabled and leave.get_parent() == exploring.header.get_node("Overlay")
			and leave.text == "×",
			"Actual PoI arrival has a visible inline destination exit")
		check(poi_map.point_is_reserved(leave.get_global_rect().get_center()), "Map reserves the Leave button")
		# The cinematic dossier now occupies both the model space and action
		# sidebar; fixed coordinates from the old half-width card hit its frame.
		var dossier_rect: Rect2 = exploring.screen.focus_backing.get_global_rect()
		var miniature_center: Vector2 = exploring.screen.model_space.get_global_rect().get_center()
		check(dossier_rect.has_point(miniature_center) and not poi_map._outside_destination(miniature_center),
			"Cinematic dossier protects its miniature from outside dismissal")
		poi_touch.position = miniature_center
		poi_touch.pressed = true
		root.push_input(poi_touch, true)
		await process_frame
		poi_touch.pressed = false
		root.push_input(poi_touch, true)
		await process_frame
		check(exploring.phase == exploring.Phase.DESTINATION and exploring.state.defense.snapshot() == paused_units,
			"Touching the miniature keeps the same paused destination")
		var outside := Vector2(-1, -1)
		var bounds: Rect2 = poi_map.get_global_rect().grow(-12.0)
		for y_pos in range(ceili(bounds.position.y), floori(bounds.end.y), 12):
			for x_pos in range(ceili(bounds.position.x), floori(bounds.end.x), 12):
				var point := Vector2(x_pos, y_pos)
				if not dossier_rect.has_point(point) and poi_map._outside_destination(point):
					outside = point
					break
			if outside.x >= 0: break
		check(outside.x >= 0, "Find unoccupied space outside the arrived PoI")
		if outside.x >= 0:
			poi_touch.position = outside
			poi_touch.pressed = true
			root.push_input(poi_touch, true)
			await process_frame
			poi_touch.pressed = false
			root.push_input(poi_touch, true)
			await process_frame
			check(exploring.phase == exploring.Phase.OVERVIEW and exploring.state.travel_destination == -1
				and not exploring.state.navigation.leg_active, "Outside touch leaves the arrived PoI without travelling")
			check(not exploring.state.encounters[poi_index].completed and exploring.state.defense.snapshot() == paused_units,
				"Leaving does not spend strategic time or resolve the PoI")
	stage("PoI checks complete")
	exploring.queue_free()
	await process_frame
	print("Starfront presentation: %d failures" % failures)
	quit(1 if failures else 0)
