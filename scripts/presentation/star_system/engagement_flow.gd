extends RefCounted
## Owns transient Starfront assessment presentation. Expedition owns save and battle entry.
const Scan = preload("res://scripts/ui/engagement_scan.gd")
const Assessment = preload("res://scripts/ui/engagement_assessment.gd")
const Adapter = preload("res://scripts/combat/battle_adapter.gd")
const Handoff = preload("res://scripts/presentation/star_system/combat_handoff.gd")
const Guided = preload("res://scripts/tutorial/guided_battle.gd")
const Sfx = preload("res://scripts/audio/sfx.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Choreography = preload("res://scripts/presentation/star_system/engagement_choreography.gd")
const Iris = preload("res://scripts/presentation/opening/optical_iris.gd")

var board: Node
var panel: Assessment
var scan: Scan
var index := -1
var camera_receipt: Dictionary = {}
var cover: CanvasLayer
var camera_motion: Tween
var skip := false


func active() -> bool:
	return is_instance_valid(board) or index >= 0


func animated() -> bool:
	return DisplayServer.get_name() != "headless" and not Preferences.skip_cinematics() and Preferences.ui_motion() > 0


func _current(host: Node, revision: int, owner: Resource) -> bool:
	return host._presentation_current(revision, owner) and active()


func _wait(host: Node, seconds: float, revision: int, owner: Resource) -> bool:
	if not skip and seconds > 0.0:
		await host.transition.pause(seconds)
	return _current(host, revision, owner)


func _skip(host: Node) -> void:
	skip = true
	if is_instance_valid(scan): scan.skip_motion()
	if camera_motion != null and camera_motion.is_valid(): camera_motion.kill()
	host.transition.cancel()


func _cover(host: Node, texture: Texture2D) -> void:
	_clear_cover()
	if DisplayServer.get_name() == "headless": return
	cover = Handoff.new()
	host.add_child(cover)
	cover.hold(texture)


func _clear_cover() -> void:
	if is_instance_valid(cover):
		cover.hide()
		cover.queue_free()
	cover = null


func _contact_context(map: Node, state: Resource) -> Dictionary:
	var at: Vector3 = state.Defense.point(state.navigation.position)
	var closest := INF
	var name: String = map.visual_data.name
	var nearby := false
	var appearance: Dictionary = {}
	for planet in map.visual_data.get("planets", []):
		var model: Node3D = map.planet_nodes.get(planet.index)
		if model == null: continue
		var distance := at.distance_to(model.global_position) - float(planet.radius)
		if distance < closest:
			closest = distance
			nearby = distance < 6.0
			name = str(planet.name) + " / " + str(planet.type).capitalize() + " orbit" if nearby else str(map.visual_data.name) + " / Deep space"
			appearance = {"type": planet.type, "radius": planet.radius, "seed": str(planet.material_seed),
				"rotation": model.get_node("Surface").rotation.y, "alien": planet.get("alien", false)} if nearby else {}
			if nearby and model.has_meta("licensed_skin"):
				appearance["licensed_skin"] = model.get_meta("licensed_skin")
				appearance["licensed_flatten"] = model.get_node("Surface").scale.y
	# Freeze the actual service landmark's proximity, not the arena profile.
	var station: Node3D = map.objects.get(state.SERVICE_INDEX)
	var near_station: bool = not state.service.is_empty() and is_instance_valid(station) and at.distance_to(station.global_position) < 6.0
	return {"name": name, "orbit": nearby, "planet": appearance, "near_trade_station": near_station}


func _project_setup(owner: Resource, contact: int, snapshot: Dictionary, response := -1) -> RefCounted:
	var setup: RefCounted = owner.preview_battle_setup(contact, null, snapshot, response)
	if Guided.applies(owner, contact): Guided.configure(setup)
	return setup


func open(host: Node, contact: int) -> void:
	if active(): return
	index = contact
	host.tutorial.prepare_contact(contact)
	skip = not animated()
	var owner: Resource = host.state
	var revision: int = host._begin_presentation(host.Phase.BATTLE_ENTRY)
	var map: Node = host.star_map
	var camera: Camera3D = map.camera
	camera_receipt = {"pose": camera.global_transform, "zoom": camera.zoom_scale,
		"target_zoom": camera.zoom_target, "pan": camera.pan_offset, "yaw": camera.overview_yaw,
		"tilt": camera.overview_tilt, "selected": map.selected_index}
	map.interactive = false
	camera.cancel()
	owner.field_repairs_open = false
	var local := _contact_context(map, owner)
	var snapshot: Dictionary = owner.battle_environment(contact)
	if Guided.applies(owner, contact):
		snapshot = owner.EnvironmentData.evaluate(owner, snapshot.location, [], contact)
	snapshot = snapshot.duplicate(true)
	# Freeze the actual selected map art, including any artwork audition override.
	if map.background.painted_bank_id >= 0:
		snapshot.starfront_cloud = map.background.painted_bank_id
	snapshot.local_presentation = {"orbit": local.orbit, "name": local.name, "near_trade_station": local.near_trade_station,
		"star_tint": (map.visual_data.get("star_color", Color.WHITE) as Color).to_html(false)}
	if not local.planet.is_empty(): snapshot.local_presentation.planet = local.planet
	snapshot = owner.EnvironmentData.snapshot(snapshot)
	var setup := _project_setup(owner, contact, snapshot)
	if not skip:
		map._select_destination(contact)
		host.capture_hud.dismiss("HOSTILE CONTACT ACQUIRED" if owner.defense.contact_voluntary else "INTERCEPTION IN PROGRESS", "compact" if owner.defense.contact_voluntary else "warning")
		map.feedback.acknowledge(map.ship.position, 0.8, Color("f5a1a1") if not owner.defense.contact_voluntary else Color("8edbec"))
		if owner.defense.contact_voluntary: Sfx.starfront(&"contact", map, &"map_arrival", 0.64)
		else: Sfx.starfront(&"interception", map, &"", 0.75)
		if not await _wait(host, 0.60, revision, owner): return
		var location: Vector3 = map.ship.position.lerp(owner.defense.unit_for(contact).position, 0.5)
		var offset: Vector3 = camera.global_basis.z * maxf(15.0, camera.global_position.distance_to(location) * 0.80)
		camera.frame(location + offset, location, 0.76, &"contact_approach")
		if not await _wait(host, 0.78, revision, owner): return
	# The frozen map render IS the contact cover. Do not layer the generic
	# transit screen over this transition; the viewport is parked below and
	# its last texture is retained without a GPU readback.
	_cover(host, map.viewport.get_texture())
	map.set_active(false)
	host.capture_hud.dismiss()
	host.screen.hide_for_battle()
	host.screen.kind = "preview"
	if is_instance_valid(cover):
		# Paint the frozen frame before the expensive synchronous construction.
		for frame in 2:
			await host.get_tree().process_frame
			if not _current(host, revision, owner): return
	board = host.BOARD.instantiate()
	board.engagement_preview = true
	board.engagement_bearing = owner.defense.contact_bearing
	board.engagement_pursuit_bearing = owner.defense.contact_pursuit_bearing
	board.starfront_handoff = true
	Adapter.configure(board, setup)
	host.add_child(board)
	board.project_engagement(setup)
	board.frame_engagement(-1.0 if not skip else 0.0)
	panel = Assessment.new()
	board.add_child(panel)
	var faction: Resource = host._faction_profile()
	panel.configure(owner, contact, setup, faction.display_name if faction != null else "Hostile", local.name)
	board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.get_node("BattleView").hide()
	panel.present_dossier(map.viewport.get_texture(), setup.enemy_profile, not skip)
	panel.hide()
	scan = Scan.new()
	scan.camera = board.battle_camera
	scan.target = board.cinematic_director.enemy
	scan.hull = board._ship_bounds.get(scan.target, AABB())
	scan.view = board.get_node("BattleView")
	scan.readouts = panel.lower
	panel.add_child(scan)
	panel.response_selected.connect(func(choice: int):
		if panel.locked or host.phase != host.Phase.DESTINATION: return
		var projected := _project_setup(owner, contact, snapshot, choice)
		panel.project(projected)
		board.project_engagement(projected)
		Sfx.play(&"ui_select", panel, 0.6))
	panel.authorized.connect(func(): authorize(host))
	panel.withdrawn.connect(func(): withdraw(host))
	panel.skip_requested.connect(func(): _skip(host))
	panel.settings_requested.connect(func(): host.settings_button.menu.present())
	await host.get_tree().process_frame
	if not _current(host, revision, owner): return
	if is_instance_valid(cover):
		cover.reveal_assessment(not skip, 0.78)
		if not await _wait(host, 0.78, revision, owner): return
	_clear_cover()
	panel.show()
	# The dossier miniature owns the visible hero during assessment.
	board.frame_engagement(0.0)
	panel.skip.hide()
	Sfx.play(&"ui_select", panel, 0.54)
	await panel.reveal(not skip)
	if not _current(host, revision, owner): return
	host.phase = host.Phase.DESTINATION


func authorize(host: Node, battle_seed := -1) -> void:
	if not is_instance_valid(panel) or panel.locked or host.transitioning or not host.state.can_engage(index): return
	var owner: Resource = host.state
	if not owner.boons.pending.is_empty():
		host._show_major_boon()
		return
	var revision: int = host._begin_presentation(host.Phase.BATTLE_ENTRY)
	var response := panel.selected
	var choices: Array[Dictionary] = owner.contact_countermeasures(index)
	if not choices.is_empty() and response < 0: response = choices.size() - 1
	var setup := _project_setup(owner, index, panel._setup.environment, response)
	skip = not animated()
	panel.project(setup)
	board.project_engagement(setup)
	if skip: Sfx.play(&"ui_confirm", panel, 0.82)
	scan.dismiss(not skip)
	var message: String = "COMBAT AUTHORIZED" if choices.is_empty() else choices[response].title.to_upper()
	if not skip:
		# Lock the actual dossier but keep its hero visible as the aperture
		# contracts. The contact-acquisition frozen frame is not affected.
		panel.set_locked(true)
		panel.context.text = message
		await host.transition.optical_iris(false, 0.52, Iris.control_uv.bind(panel.dossier_miniature, Vector2(0.5, 0.5)))
		if not _current(host, revision, owner): return
	await panel.retract(false, message)
	if not _current(host, revision, owner): return
	panel.close_dossier()
	board.initialize_engagement_entrance()
	board.get_node("BattleView").show()
	board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Keep the opaque aperture until the already-configured battlefield
	# has had a render opportunity. No new board or checkpoint is created.
	if not skip and host.transition.iris_covered():
		for frame in 2:
			await host.get_tree().process_frame
			if not _current(host, revision, owner): return
		await host.transition.optical_iris(true, 0.55, Iris.battle_ship_uv.bind(board))
		if not _current(host, revision, owner): return
	panel.skip.show()
	if not skip:
		board.get_node("/root/Music").play_battle(1.7, "mothership" if owner.defense.unit_for(index).get("mothership", false) else "space")
		board.opening_music_prepared = true
		var duration := Choreography.duration(board.engagement_profile)
		if board.engagement_profile.name in ["rear", "player_rear"]:
			var player_led: bool = board.engagement_profile.name == "player_rear"
			duration = Choreography.Rear.PLAYER_SECONDS if player_led else Choreography.Rear.SECONDS
			var buildup := Choreography.Rear.PLAYER_BUILDUP if player_led else Choreography.Rear.BUILDUP
			var boost_at := buildup / duration
			# Rear trajectory owns easing and thrust. A linear clock preserves
			# the matched speeds through its boost, turn and braking joins.
			camera_motion = board.create_tween().set_trans(Tween.TRANS_LINEAR)
			camera_motion.tween_method(board.settle_engagement.bind(board.engagement_orbit), 0.0, boost_at, buildup)
			camera_motion.tween_callback(func(): Sfx.play(&"ship_departure", board, 0.76))
			camera_motion.tween_method(board.settle_engagement.bind(board.engagement_orbit), boost_at, 1.0, duration - buildup)
		else:
			board.cinematic_director.player.engine_boost = true
			board.cinematic_director.enemy.engine_boost = true
			Sfx.play(&"ship_departure", board, 0.64)
			camera_motion = board.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			camera_motion.tween_method(board.settle_engagement.bind(board.engagement_orbit), 0.0, 1.0, duration)
		if not await _wait(host, duration, revision, owner): return
	board.settle_engagement(1.0, board.engagement_orbit)
	board.cinematic_director.player.engine_boost = false
	board.cinematic_director.enemy.engine_boost = false
	panel.skip.hide()
	panel.context.text = "COMBAT SYSTEMS ONLINE"
	if not skip:
		board.present_engagement_shields(setup)
		Sfx.play(&"emp_charge", board, 0.40)
		if not await _wait(host, 0.48, revision, owner): return
	# Persist the exclusive choice in the pre-entry checkpoint. No modifiers
	# or RNG have been consumed during the cinematic.
	var previous: int = owner.defense.contact_response
	owner.defense.contact_response = response
	var deployment := board
	panel.hide()
	host.start_battle(index, battle_seed, setup.environment, {}, false, true, deployment)
	if host.battle != deployment:
		owner.defense.contact_response = previous
		board.opening_music_prepared = false
		board.get_node("/root/Music").crossfade_to("starsystem", 0.5)
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
		board.get_node("BattleView").hide()
		board.frame_engagement(0.0)
		panel.restore_dossier()
		panel.show()
		panel.context.text = "CONTACT ASSESSMENT"
		await panel.reveal(false)
		host.phase = host.Phase.DESTINATION
		return
	panel.queue_free()
	panel = null
	scan = null
	board = null
	index = -1
	camera_receipt.clear()
	host.phase = host.Phase.BATTLE


func withdraw(host: Node) -> void:
	if not is_instance_valid(panel) or panel.locked or host.transitioning or not host.state.can_withdraw_contact(index): return
	var owner: Resource = host.state
	var revision: int = host._begin_presentation(host.Phase.BATTLE_ENTRY)
	skip = not animated()
	scan.dismiss(not skip)
	await panel.retract(not skip, "WITHDRAWING")
	if not _current(host, revision, owner): return
	if not owner.withdraw_contact(index):
		scan.present(false)
		await panel.reveal(false)
		host.phase = host.Phase.DESTINATION
		return
	panel.close_dossier()
	_cover(host, host.star_map.viewport.get_texture())
	board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.process_mode = Node.PROCESS_MODE_DISABLED
	board.hide()
	host.show_system(true)
	var map: Node = host.star_map
	if is_instance_valid(map):
		var camera: Camera3D = map.camera
		camera.cancel()
		camera.zoom_scale = camera_receipt.zoom
		camera.zoom_target = camera_receipt.target_zoom
		camera.pan_offset = camera_receipt.pan
		camera.overview_yaw = camera_receipt.yaw
		camera.overview_tilt = camera_receipt.tilt
		camera.global_transform = camera_receipt.pose
		camera.viewing = &"overview"
		map._select_destination(camera_receipt.selected)
	await host.get_tree().process_frame
	if not _current(host, revision, owner): return
	if is_instance_valid(cover):
		cover.reveal_assessment(not skip, 0.75, -1.0)
		if not await _wait(host, 0.75, revision, owner): return
	dispose()
	host.phase = host.Phase.OVERVIEW


func dispose() -> void:
	_clear_cover()
	if camera_motion != null and camera_motion.is_valid(): camera_motion.kill()
	camera_motion = null
	if is_instance_valid(board):
		board.hide()
		board.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
		board.queue_free()
	board = null
	panel = null
	scan = null
	index = -1
	camera_receipt.clear()
