extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Expedition = preload("res://scenes/expedition.tscn")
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


func run() -> void:
	var skip := Preferences.skip_cinematics()
	var motion := Preferences.ui_motion()
	root.size = Vector2i(800, 450)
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
			else: await finish_victory(host, 0)
		if is_instance_valid(host): host.queue_free()
		await process_frame
	Preferences.set_skip_cinematics(skip)
	Preferences.set_ui_motion(motion)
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
	var unit: Dictionary = host.state.defense.unit_for(index)
	var enemy: Vector3 = unit.position
	var start := enemy + Vector3(1.0, 0, 0)
	host.state.navigation.checkpoint_position([start.x, start.y, start.z])
	map.apply_navigation_position(start)
	if voluntary: map.travel(index)
	else: map.travel_to_position(start + Vector3(4, 0, 1))
	if not await until(func(): return host.phase != host.Phase.TRAVELING, "The travel leg settles"):
		return false
	var summary: Control = host.screen.contact_summary
	var correct: bool = is_instance_valid(summary) and host.state.defense.contact == index
	check(correct, "Actual navigation opens the committed assessment")
	if not correct: return false
	var context: Label = summary.get_node("ContactContext")
	check(context.text.contains("CONTACT YOU SELECTED" if voluntary else "INTERCEPTED IN TRANSIT"),
		"The assessment records the real origin of each contact")
	for frame in 4: await process_frame
	return true


func enter(host: Node, first: bool) -> bool:
	var action: Button = host.screen.sidebar.get_node("CombatEntry")
	tap(action)
	check(is_instance_valid(host.battle), "The first tap commits combat")
	if not is_instance_valid(host.battle): return false
	var board: Node = host.battle
	host._enter_battle(host.state.defense.contact)
	check(board == host.battle and not board.cinematic_director.active, "Duplicate entry does not stack a board or the generic intro")
	check(not host.star_map.visible and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The map is parked while combat renders")
	if DisplayServer.get_name() != "headless":
		var overlay: CanvasLayer = host._starfront_handoff
		check(is_instance_valid(overlay) and overlay.plate.texture == host.star_map.viewport.get_texture(),
			"The entry starts with the actual parked assessment viewport")
		if overlay != null:
			await until(func(): return overlay.motion != null, "The parked frame reveals live combat")
			var animate: bool = Preferences.ui_motion() > 0 and not Preferences.skip_cinematics()
			check(overlay.material.get_shader_parameter("sweep") == (first and animate),
				"Only standard-motion first entry uses the diagonal sweep")
			if first and animate:
				await until(func(): return not is_instance_valid(overlay) or float(overlay.material.get_shader_parameter("progress")) > 0.62,
					"The sweep uncovers the first live shot")
				await capture("sweep")
	return await until(func(): return host.phase == host.Phase.BATTLE and not is_instance_valid(host._starfront_handoff) and board._ui_turn_ready, "Entry settles into the normal live turn")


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
	tap(action)
	if not await until(func(): return host.phase == host.Phase.OVERVIEW and host.star_map.visible and host.star_map.interactive, "Continue returns to a live, responsive Starfront"):
		return false
	check(host.star_map == map and map.ship.position.is_equal_approx(start), "The same map restores the ship at the actual encounter position")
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
