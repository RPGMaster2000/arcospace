extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Expedition = preload("res://scenes/expedition.tscn")
const Iris = preload("res://scripts/presentation/opening/optical_iris.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)


func until(condition: Callable, message: String) -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	var success: bool = condition.call()
	check(success, message)
	return success


func check_iris_frame(transition: CanvasLayer, openness: float, anchor: Vector2, message: String) -> void:
	var material: ShaderMaterial = transition.curtain.material as ShaderMaterial
	check(material != null and material.shader == Iris.SHADER and transition.curtain.visible,
		message + " uses its original single curtain")
	if material == null: return
	check(is_equal_approx(float(material.get_shader_parameter("openness")), openness)
		and (material.get_shader_parameter("anchor") as Vector2).is_equal_approx(anchor),
		message + " samples the projected anchor and exact aperture state")
	check(is_equal_approx(float(material.get_shader_parameter("aspect")), transition.curtain.size.aspect()),
		message + " uses the actual curtain aspect")


func iris_contract() -> void:
	check(Iris.DURATION_SCALE >= 1.2 and Iris.DURATION_SCALE <= 1.4, "Iris duration is modestly extended, not a long loading animation")
	var background := ColorRect.new()
	background.color = Color("e94220")
	root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1608, 720)
		for frame in 3: await process_frame
	var transition := preload("res://scripts/presentation/star_system/white_transition.gd").new()
	root.add_child(transition)
	var anchor := Vector2(0.31, 0.62)
	transition.optical_iris(false, 1.0, func(): return anchor)
	check_iris_frame(transition, 1.0, anchor, "Departure endpoint")
	transition.motion.pause()
	transition.motion.custom_step(0.5 * Iris.DURATION_SCALE)
	check_iris_frame(transition, 0.5, anchor, "Mid-close")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var center := frame.get_pixelv(Vector2i(Vector2(frame.get_size()) * anchor))
		var covered := frame.get_pixelv(frame.get_size() - Vector2i(5, 5))
		check(center.r > 0.6 and center.r > center.b * 2.0 and covered.r < 0.2,
			"Actual renderer reveals the off-axis source and covers the opposite corner")
	transition.motion.custom_step(0.6 * Iris.DURATION_SCALE)
	check(transition.iris_covered(), "A fully closed iris stays opaque for the scene swap")
	anchor = Vector2(0.73, 0.40)
	transition.optical_iris(true, 1.0, func(): return anchor)
	check_iris_frame(transition, 0.0, anchor, "Arrival endpoint")
	transition.motion.pause()
	transition.motion.custom_step(0.5 * Iris.DURATION_SCALE)
	check_iris_frame(transition, 0.5, anchor, "Mid-open")
	transition.motion.custom_step(0.6 * Iris.DURATION_SCALE)
	check(not transition.curtain.visible and transition.curtain.material == null,
		"Opened iris removes its shader and input blocker")
	transition.optical_iris(false, 1.0, func(): return anchor)
	transition.cancel()
	check(not transition.curtain.visible and transition.curtain.material == null,
		"Cancelled iris cannot strand a curtain or stale shader")
	transition.fade(1.0, 1.0)
	check(transition.curtain.material == null, "Ordinary transitions remain uniform fades")
	transition.cancel()
	transition.free()
	background.free()
	await process_frame


func run() -> void:
	await iris_contract()
	var loading_script = preload("res://scripts/presentation/opening/loading_cover.gd")
	var gate: CanvasLayer = loading_script.mount(root, "PLANETARY ASSAULT", "Preparing terrain and ground forces")
	check(gate.visible and gate.process_mode == Node.PROCESS_MODE_ALWAYS
		and gate.plate.color.a == 1.0 and gate.plate.mouse_filter == Control.MOUSE_FILTER_STOP,
		"Loading plate is opaque, blocks pointer input, and survives a paused scene handoff")
	gate.advance("Preparing troops")
	check(gate.caption.text == "Preparing troops" and gate.heading.text == "PLANETARY ASSAULT",
		"Loading shows real phases without invented percentages")
	check(is_instance_valid(gate.get_node_or_null("InputBarrier/HolographicInstruments"))
		and gate.get_node("InputBarrier/HolographicInstruments").mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Loading instruments preserve the opaque input barrier")
	gate.dismiss()
	await process_frame
	check(not is_instance_valid(gate), "Cancelled loading cover cannot remain over the next scene")
	var handoff := preload("res://scripts/presentation/star_system/combat_handoff.gd").new()
	root.add_child(handoff)
	handoff.reveal_assessment(true, 0.78)
	check(not handoff.material.get_shader_parameter("sweep"), "Frozen contact reveal uses uniform alpha")
	handoff.motion.custom_step(0.39)
	check(handoff.material.get_shader_parameter("progress") > 0.0
		and handoff.material.get_shader_parameter("progress") < 1.0, "Contact fade is gradual")
	handoff.free()
	var skip := Preferences.skip_cinematics()
	var motion := Preferences.ui_motion()
	root.size = Vector2i(800, 450)
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	# A loading cover is UI, not simulation: even a stalled render or slow
	# simulation must not retain an input barrier after its wall-clock fade.
	gate = loading_script.mount(root, "PLANETARY ASSAULT", "Preparing terrain")
	var instruments: Control = gate.get_node_or_null("InputBarrier/HolographicInstruments")
	var previous_clock: float = instruments.clock if is_instance_valid(instruments) else -1.0
	if DisplayServer.get_name() != "headless":
		await create_timer(0.14).timeout
		check(is_instance_valid(instruments) and instruments.animated and instruments.clock > previous_clock,
			"Loading instruments animate by elapsed presentation time")
		await capture("loading-holographic")
	# Exercise the exact fade on a separate cover, independently of the
	# renderer's first-frame cost. The next check still drives real release.
	var probe: CanvasLayer = loading_script.mount(root, "PLANETARY ASSAULT", "Checking fade")
	probe._start_reveal(0.22)
	check(probe.plate.material == null, "Loading cover releases without a sweep shader")
	probe._reveal_start_usec = Time.get_ticks_usec() - 110000
	probe._process(0.0)
	check(probe.plate.modulate.a > 0.0 and probe.plate.modulate.a < 1.0,
		"Loading cover fades its entire opaque plate uniformly")
	probe.dismiss()
	await process_frame
	var old_scale := Engine.time_scale
	Engine.time_scale = 0.01
	if DisplayServer.get_name() == "headless":
		# Headless release intentionally dismisses immediately; exercise its
		# shared rendered reveal routine directly to test the clock contract.
		gate._start_reveal(0.22)
	else:
		gate.release()
		await process_frame
		await process_frame
	OS.delay_msec(350)
	for frame in 4: await process_frame
	check(not is_instance_valid(gate), "Loading reveal releases at real elapsed time despite slow simulation")
	Engine.time_scale = old_scale
	if is_instance_valid(gate): gate.dismiss()
	await process_frame
	for skip_animations in [false, true]:
		Preferences.set_skip_cinematics(skip_animations)
		Preferences.set_ui_motion(1 if skip_animations else 0)
		gate = loading_script.mount(root, "ENTERING STAR SYSTEM", "Preparing chart")
		var field: Control = gate.get_node_or_null("InputBarrier/HolographicInstruments")
		check(is_instance_valid(field) and not field.is_processing(), "Reduced Motion and Skip keep holographic instruments static")
		gate.dismiss()
		await process_frame
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(1)
	var host := await fresh()
	if await arrive(host, 0, true):
		await capture("assessment")
		if await enter(host, true):
			await capture("combat")
			if await finish_victory(host, 0):
				await capture("return")
				var next := next_contact(host)
				check(next >= 0, "The same expedition has another contact")
				if next >= 0 and await arrive(host, next, false):
					await enter(host, false)
	host.queue_free()
	await process_frame
	for reduced in [true, false]:
		Preferences.set_skip_cinematics(not reduced)
		Preferences.set_ui_motion(0 if reduced else 1)
		host = await fresh()
		if await arrive(host, 0, false) and await enter(host, true):
			if reduced: await resume_battle(host)
			else: await finish_victory(host, host.state.active_battle)
		if is_instance_valid(host): host.queue_free()
		await process_frame
	# Real boss engagement enters and returns through the same map controller.
	# Reduced motion keeps the additional full-board scenario inexpensive.
	Preferences.set_skip_cinematics(true)
	Preferences.set_ui_motion(0)
	host = await fresh()
	var boss_index: int = host.state.defense.mothership_index()
	host.state.defense.revealed = true
	host.star_map.sync_defense(host.state.defense_map_view())
	if await arrive(host, boss_index, true) and await enter(host, true):
		await finish_victory(host, boss_index)
	host.queue_free()
	await process_frame
	Preferences.set_skip_cinematics(skip)
	Preferences.set_ui_motion(motion)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Starfront combat handoff: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func fresh() -> Node:
	var host = Expedition.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	host.rules.log_rolls = false
	root.add_child(host)
	for frame in 8: await process_frame
	return host


func next_contact(host: Node) -> int:
	for unit in host.state.defense.units:
		if host.state.defense.available(unit) and not unit.mothership: return unit.encounter
	return -1


func arrive(host: Node, index: int, voluntary: bool) -> bool:
	var map = host.star_map
	if not voluntary:
		index = preload("res://tests/starfront_pursuit_fixture.gd").launch(host.state.defense)
		check(index >= 0, "Forced contact has a real post-opening hunter")
		if index < 0: return false
		map.sync_defense(host.state.defense_map_view())
	var unit: Dictionary = host.state.defense.unit_for(index)
	var enemy: Vector3 = unit.position
	var start := enemy + Vector3(1.0, 0, 0)
	host.state.navigation.checkpoint_position([start.x, start.y, start.z])
	map.apply_navigation_position(start)
	if voluntary: map.travel(index)
	else: map.travel_to_position(start + Vector3(4, 0, 1))
	if DisplayServer.get_name() != "headless":
		if await until(func(): return is_instance_valid(host.engagement.cover) or is_instance_valid(host.loading_cover), "Contact paints its original frozen chart before boarding"):
			var frozen: CanvasLayer = host.engagement.cover
			check(is_instance_valid(frozen) and frozen.visible and not is_instance_valid(host.loading_cover)
				and not is_instance_valid(host.engagement.board) and host.transitioning,
				"The frozen Starfront chart, not conventional loading, covers assessment-board construction")
			if is_instance_valid(frozen):
				check(frozen.plate.texture == map.viewport.get_texture() and map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
					"Contact freezes the original Starfront render target with no live map redraw")
	var observed := {"loading": is_instance_valid(host.loading_cover)}
	if not await until(func():
		observed.loading = observed.loading or is_instance_valid(host.loading_cover)
		return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel), "The contact cinematic settles"):
		return false
	var summary: Control = host.engagement.panel
	check(not observed.loading, "No generic loading overlay appears anywhere in enemy contact")
	check(host.transition.curtain.material == null, "Contact acquisition never triggers the optical iris")
	check(host.state.defense.contact == index and host.state.defense.contact_voluntary == voluntary,
		"Actual navigation records the contact and its real origin")
	check(summary.context.text.contains("HOSTILE CONTACT" if voluntary else "FORCED INTERCEPTION"), "Assessment communicates encounter intent")
	check(summary.dossier_frame.is_visible_in_tree() and summary.dossier_miniature.is_visible_in_tree()
		and not host.engagement.board.get_node("BattleView").visible
		and host.engagement.board.get_node("BattleView/Viewport").render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"Contact shows its miniature while the prepared battle viewport is parked")
	return true


func enter(host: Node, first: bool) -> bool:
	var action: Button = host.engagement.panel.enter
	var scan: Control = host.engagement.scan
	var board: Node = host.engagement.board
	var field: Node = board.get_node("BattleView/Viewport/Battlefield")
	if not host.engagement.panel.options.is_empty(): tap(host.engagement.panel.options[1])
	tap(action)
	if DisplayServer.get_name() != "headless" and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics():
		check(host.phase == host.Phase.BATTLE_ENTRY, "Touch starts the authorization cinematic")
		check(host.engagement.panel.locked, "Engage locks the dossier during the transition")
		var closing: Tween = host.transition.motion
		check_iris_frame(host.transition, 1.0, Iris.control_uv(host.engagement.panel.dossier_miniature), "Engage close")
		closing.pause()
		closing.custom_step(0.26 * Iris.DURATION_SCALE)
		check_iris_frame(host.transition, 0.5, Iris.control_uv(host.engagement.panel.dossier_miniature), "Engage closes around dossier ship")
		if first: await capture("engage-iris-close")
		closing.play()
		if await until(func(): return host.transition.motion != closing and host.transition.curtain.material is ShaderMaterial and board.get_node("BattleView").visible, "Battle opens under the ship-centered iris"):
			var opening: Tween = host.transition.motion
			opening.pause()
			# One rendered frame may already have advanced the opening;
			# sample its actual progress instead of relying on wall time.
			opening.custom_step(0.16)
			var progress: float = host.transition.curtain.material.get_shader_parameter("openness")
			check(progress > 0.0 and progress < 1.0, "Combat iris is visibly intermediate")
			check_iris_frame(host.transition, progress, Iris.battle_ship_uv(board), "Combat iris follows actual visible hull")
			if first: await capture("engage-iris-open")
			opening.play()
		if await until(func(): return host.engagement.camera_motion != null, "Maneuver starts only after the iris clears"):
			await capture("maneuver-first" if first else "maneuver-repeat")
	host._enter_battle(host.state.defense.contact)
	if not await until(func(): return host.phase == host.Phase.BATTLE and board._ui_turn_ready, "Entry settles into the normal live turn"):
		return false
	check(not is_instance_valid(scan) or not scan.is_visible_in_tree(), "The scan never overlays active combat")
	check(host.transition.curtain.material == null and not host.transition.curtain.visible, "No iris remains on live combat")
	check(board == host.battle and field == board.get_node("BattleView/Viewport/Battlefield") and not board.cinematic_director.active, "Authorization promotes the original battlefield exactly once")
	check(not host.star_map.visible and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "The map is parked while combat renders")
	check(root.get_node("Music").current_context == ("mothership" if host.state.defense.unit_for(host.state.active_battle).get("mothership", false) else "space"), "Actual authorized contact selects its soundtrack context")
	return true


func finish_victory(host: Node, index: int) -> bool:
	var board: Node = host.battle
	var map = host.star_map
	var start: Vector3 = map.ship.position
	var yaw: float = map.camera.overview_yaw
	var zoom: float = map.camera.zoom_target
	board.enemy_hull = 0
	board._check_winner()
	board.refresh_display()
	var result: Control = board.get_node("MatchResult")
	var action: Button = result.get_node("Panel/Continue")
	if not await until(func(): return result.visible and action.is_visible_in_tree() and not action.disabled and not board._presentation_locked() and not board.battle_effects.busy, "The actual victory result is readable before return"):
		return false
	if host.state.defense.unit_for(index).get("mothership", false):
		check(is_instance_valid(result.mothership_panel) and not result.running
			and result.command_seal.progress == 1.0, "Mothership receipt settles before returning to Starfront")
	tap(action)
	if DisplayServer.get_name() != "headless" and Preferences.ui_motion() > 0 and not Preferences.skip_cinematics():
		check(host.phase == host.Phase.BATTLE_ENTRY and host.battle == board, "Continue closes over the actual battle before retiring it")
		var closing: Tween = host.transition.motion
		check_iris_frame(host.transition, 1.0, Iris.battle_ship_uv(board), "Victory close")
		closing.pause()
		closing.custom_step(0.23 * Iris.DURATION_SCALE)
		check_iris_frame(host.transition, 0.5, Iris.battle_ship_uv(board), "Victory closes around real ship")
		await capture("return-iris-close")
		closing.play()
		if await until(func(): return host.transition.motion != closing and host.transition.curtain.material is ShaderMaterial and host.star_map.visible, "Chart opens under the ship-centered iris"):
			check(not host.star_map.interactive and not is_instance_valid(host.battle), "Only the chart renders during its locked reveal")
			var opening: Tween = host.transition.motion
			opening.pause()
			opening.custom_step(0.18)
			var progress: float = host.transition.curtain.material.get_shader_parameter("openness")
			check(progress > 0.0 and progress < 1.0, "Return iris is visibly intermediate")
			check_iris_frame(host.transition, progress, Iris.map_ship_uv(map), "Arrival follows actual map ship")
			await capture("return-iris-open")
			opening.play()
	if not await until(func(): return host.phase == host.Phase.OVERVIEW and host.star_map.visible and host.star_map.interactive, "Continue returns to a live, responsive Starfront"):
		return false
	check(host.star_map == map and map.ship.position.is_equal_approx(start), "The same map restores the ship at the actual encounter position")
	check(host.transition.curtain.material == null and not host.transition.curtain.visible, "Return leaves no iris or blocked input")
	check(map.camera.viewing == &"overview" and map.camera.overview_yaw == yaw and map.camera.zoom_target == zoom,
		"Return restores the overview camera context")
	check(host.state.encounters[index].completed and host.state.defense.contact < 0 and not host.state.navigation.leg_active,
		"Resolved contact clears from the map without a new strategic leg")
	check(not is_instance_valid(host.battle) and not is_instance_valid(host._return_board)
		and is_instance_valid(host._starfront_handoff), "The outcome appears without a retained battle renderer")
	if is_instance_valid(host._starfront_handoff):
		var notice := host._starfront_handoff.get_node_or_null("ContactOutcome") as Label
		check(notice != null and notice.text.contains("NEUTRALIZED"), "The return identifies the defeated contact")
	return true


func resume_battle(host: Node) -> void:
	var store := Save.new()
	store.path = "user://starfront-handoff-test.json"
	var original: Node = host.battle
	var hand: Array = original.hand.cards.duplicate()
	var rng_state: int = original.hand.rng.state
	var emp_charge: int = original.ftl.charge
	var bank: int = original.battle_environment.get("starfront_cloud", -1)
	var cloud: Texture2D = original.backdrop.material_override.get_shader_parameter("system_cloud_texture")
	var response: int = host.state.defense.contact_response
	host.persistence.store = store
	host.persistence_enabled = true
	check(host._save_progress(), "The unfinished battle writes its ordinary checkpoint")
	var saved: Dictionary = store.load_run()
	check(not saved.is_empty() and not saved.get("battle", {}).is_empty(), "Continue has a real battle checkpoint")
	if saved.is_empty(): return
	host.queue_free()
	await process_frame
	var restored = Expedition.instantiate()
	restored.persistence_enabled = false
	restored.play_system_intro = false
	restored.resume_data = saved
	root.add_child(restored)
	if await until(func(): return is_instance_valid(restored.battle) and restored.battle._ui_turn_ready,
		"Continue restores a usable battle without an entry overlay"):
		check(restored.battle.hand.cards == hand and restored.battle.hand.rng.state == rng_state,
			"Continue preserves the exact hand and gameplay RNG")
		check(bank >= 0 and restored.battle.battle_environment.get("starfront_cloud", -1) == bank
			and restored.battle.backdrop.material_override.get_shader_parameter("system_cloud_texture") == cloud,
			"Continue preserves the exact frozen system cloud through a new battlefield")
		check(restored.state.defense.contact_response == response and restored.battle.ftl.charge == emp_charge, "Resume preserves one interception response and EMP charge")
		check(not is_instance_valid(restored._starfront_handoff) and not restored.battle.cinematic_director.active,
			"Resume does not replay the assessment sweep or the generic intro")
	restored.queue_free()
	store.clear_run()
	await process_frame


func tap(button: Button) -> void:
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = button.get_global_rect().get_center()
		touch.pressed = pressed
		root.push_input(touch, true)


func capture(stage: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var folder := "res://.godot/testlogs/starfront-handoff"
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_webp("%s/%s-%s.webp" % [folder, RenderingServer.get_current_rendering_method(), stage])
