extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
var checks := 0
var failures := 0
var capture_directory := "res://.godot/testlogs/defense-strategic-pois"
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)
func _initialize() -> void: call_deferred("run")
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(capture_directory+"/"+label+"-"+RenderingServer.get_current_rendering_method()+".png") == OK, "Production capture saved")
func fresh() -> Resource:
	var state := State.new()
	var rules: Resource = Rules.duplicate(true)
	rules.starfront_rules = null # Historical defense rules fixture.
	rules.game_mode = "defense"
	rules.log_rolls = false
	state.start(0,rules,1042)
	return state
func host_for(state: Resource) -> Node:
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.resume_data = {"state":state,"battle":{}}
	root.add_child(host)
	return host
func derelict_arrival() -> void:
	var preferences = preload("res://scripts/ui/menu_preferences.gd")
	var initial_motion: int = preferences.ui_motion()
	var skip: bool = preferences.skip_cinematics()
	preferences.set_ui_motion(1)
	preferences.set_skip_cinematics(false)
	var state := fresh()
	var index := -1
	for slot in state.encounters.size():
		if state.encounters[slot].kind == "poi":
			index = slot
			break
	check(index >= 0, "Derelict test has a destination")
	if index < 0: return
	var derelict = preload("res://encounters/derelict_starship.tres")
	state.decoys = state.DECOY_CAPACITY
	state.encounters[index].poi = derelict
	state.encounters[index].title = derelict.title
	var host = host_for(state)
	for frame in range(8): await process_frame
	host.inspecting = true
	host.show_poi(index)
	check(not is_instance_valid(host.screen.derelict_arrival), "Map inspection never launches the derelict vignette")
	check(host.header.encounter_caption.is_empty(), "Remote inspection keeps the original header")
	host.inspecting = false
	host.show_system()
	await travel_to_derelict(host, index)
	await capture("derelict-opening")
	var arrival: Control = host.screen.derelict_arrival
	check(is_instance_valid(arrival) and host.phase == host.Phase.DESTINATION, "Ordinary derelict arrival opens the vignette")
	check(host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The live Starfront render is parked before the wreck renders")
	check(host.screen.allows_activation(), "The approach options can be used before the reveal completes")
	var saved_pressure: float = state.defense.pressure
	var saved_rng: int = state.rng.state
	var option: Button
	for button in host.approach_buttons:
		if not button.disabled:
			option = button
			break
	check(is_instance_valid(option), "An existing derelict choice remains enabled")
	if is_instance_valid(option):
		option.pressed.emit()
		check(host.confirmation.shade.visible, "Immediate selection opens the normal confirmation panel")
		host.screen.cancel_approach()
	await create_timer(0.9).timeout
	if is_instance_valid(arrival):
		check(arrival.wreck_picture.get_global_rect().end.x <= host.screen.sidebar.get_global_rect().position.x + 1.0,
			"The wreck stays to the left of the existing options")
		check(arrival.wreck_view.size == Vector2i(768, 432) and arrival.get_children().any(func(node): return node is SubViewport and node.size == Vector2i(384, 216)),
			"The sharper wreck stays bounded without increasing the map blur pass")
		check(arrival.wreck_picture.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
			"The wreck uses linear scaling without changing the panel or map")
	check(host.return_button.text == "Leave" and host.return_button.size.y >= 48
		and host.header.encounter_caption == "DERELICT SIGNAL" and not host.header.image.visible,
		"The wreck uses the same labeled, banner-free encounter header")
	check(host.return_button.get_global_rect().position.x >= host.header.title.get_global_rect().end.x,
		"Leave does not overlap the wreck title")
	var salvage_tile = host.approach_buttons[0]
	check(is_instance_valid(salvage_tile.encounter_price) and not salvage_tile.encounter_price.visible
		and salvage_tile.details.text.contains("+10 Salvage")
		and salvage_tile.encounter_terms.text == "2 strategic seconds",
		"The free salvage option separates its reward from the time and shows no price")
	var decoy = host.approach_buttons[3]
	check(decoy.disabled and is_instance_valid(decoy.encounter_terms)
		and decoy.encounter_terms.text == "Tactical Decoy inventory full" and not decoy.details.visible,
		"The locked wreck choice keeps its exact eligibility reason without exposing its outcome")
	await capture("derelict-arrival")
	check(state.defense.pressure == saved_pressure and state.rng.state == saved_rng,
		"Vignette animation and selecting/canceling never advance strategy")
	host.return_button.pressed.emit()
	check(host.view_kind == "system" and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Leave restores the live Starfront renderer immediately")
	check(host.header.encounter_caption.is_empty(), "Leaving clears the encounter styling")
	await travel_to_derelict(host, index)
	arrival = host.screen.derelict_arrival
	var repeat_camera: Camera3D = arrival.wreck_view.get_camera_3d()
	var repeat_pose := repeat_camera.transform
	await process_frame
	check(repeat_camera.transform == repeat_pose and host.screen.allows_activation(),
		"Repeat arrival keeps the wreck camera still and the choices active")
	host.return_button.pressed.emit()
	check(host.view_kind == "system" and host.star_map.interactive
		and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Leave during the repeat fade immediately restores the interactive map")
	var fade_deadline := Time.get_ticks_msec() + 3000
	while is_instance_valid(arrival) and Time.get_ticks_msec() < fade_deadline:
		await process_frame
	check(not is_instance_valid(arrival), "Departure releases the wreck and its render targets")

	for settings in [[0, false], [1, true]]:
		preferences.set_ui_motion(settings[0])
		preferences.set_skip_cinematics(settings[1])
		await travel_to_derelict(host, index)
		arrival = host.screen.derelict_arrival
		check(is_instance_valid(arrival) and not arrival.animate and host.screen.allows_activation()
			and arrival.wreck_view.render_target_update_mode != SubViewport.UPDATE_ALWAYS,
			"Either accessibility setting presents a static, immediately interactive wreck")
		host.return_button.pressed.emit()
		check(host.view_kind == "system" and host.star_map.interactive, "Static visit returns to an interactive map")

	preferences.set_ui_motion(1)
	preferences.set_skip_cinematics(false)
	await travel_to_derelict(host, index)
	arrival = host.screen.derelict_arrival
	var salvage: int = state.salvage
	var reward: Dictionary = state.poi_approaches(index)[0].get_meta("strategic_reward")
	var expected: int = salvage + int(reward.salvage)
	host.approach_buttons[0].pressed.emit()
	check(host.confirmation.shade.visible, "A choice can open confirmation during arrival")
	host.confirm_button.pressed.emit()
	host.confirm_button.pressed.emit()
	var resolve_deadline := Time.get_ticks_msec() + 10000
	while (host.presenting_outcome or not state.encounters[index].completed) and Time.get_ticks_msec() < resolve_deadline:
		await process_frame
	check(state.encounters[index].completed and state.salvage == expected,
		"Confirming during arrival grants the normal completion and reward exactly once")
	host.show_system()
	check(host.view_kind == "system" and host.star_map.interactive
		and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Resolved visit returns to a live and interactive map")
	check(not host.star_map.markers.has(index) or host.star_map.markers[index].completed,
		"The live map reflects the completed Derelict")
	host.free()
	preferences.set_skip_cinematics(skip)
	preferences.set_ui_motion(initial_motion)
	await process_frame

func travel_to_derelict(host: Node, index: int) -> void:
	var map = host.star_map
	# Start near the target so this fixture only exercises the approach leg.
	var position: Vector3 = map.objects[index].position + Vector3(3.0, 0.0, 0.0)
	host.state.navigation.checkpoint_position([position.x, position.y, position.z])
	map.apply_navigation_position(position)
	map.travel(index)
	var deadline := Time.get_ticks_msec() + 12000
	while host.phase == host.Phase.TRAVELING and Time.get_ticks_msec() < deadline:
		await process_frame
	check(host.state.navigation_origin == index and host.phase == host.Phase.DESTINATION,
		"The live map travel leg arrives at the wreck")


func run() -> void:
	root.size = Vector2i(960,432) if "--phone" in OS.get_cmdline_user_args() else Vector2i(1280,720)
	if "--baseline" in OS.get_cmdline_user_args(): capture_directory += "-baseline"
	DirAccess.make_dir_recursive_absolute(capture_directory)
	if "--derelict-only" in OS.get_cmdline_user_args():
		await derelict_arrival()
		print("Derelict visit: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return
	for id in ["mining_operation","research_station","spatial_anomaly"]:
		var state := fresh()
		var index := -1
		for slot in state.encounters.size():
			if state.encounters[slot].kind == "poi":
				index = slot
				break
		check(index >= 0, "Special PoI fixture has a generated anchor")
		if index < 0: continue
		state.encounters[index].poi = load("res://encounters/"+id+".tres")
		state.encounters[index].title = state.encounters[index].poi.title
		state.navigation_origin = index
		var host = host_for(state)
		for frame in range(8): await process_frame
		host.map_destination = index
		var rng_before: int = state.rng.state
		var marker: CanvasItem = host.star_map.feedback.player_marker
		var marker_alpha: float = marker.modulate.a
		var direction: CanvasItem = host.star_map.feedback.direction_arrow
		var direction_alpha: float = direction.modulate.a
		host.show_poi(index)
		for frame in range(16): await process_frame
		check(is_instance_valid(host.screen.poi_miniature), "Starfront PoI mounts a destination miniature")
		check(state.rng.state == rng_before, "Miniature creation does not consume gameplay RNG")
		check(is_zero_approx(marker.modulate.a), "Map ship marker does not overlap the miniature")
		check(is_zero_approx(direction.modulate.a), "Map direction arrow does not overlap the miniature")
		check(is_instance_valid(host.screen.poi_intro) and host.screen.poi_intro.get_parent() == host.screen.sidebar,
			"Description belongs above the independently scrolling actions")
		check(host.screen.poi_intro.get_global_rect().end.y <= host.screen.scroll.get_global_rect().position.y + 1,
			"Description and action scroll do not overlap")
		var panel_rect: Rect2 = host.screen.focus_backing.get_global_rect()
		check(panel_rect.encloses(host.screen.model_space.get_global_rect())
			and panel_rect.encloses(host.screen.sidebar.get_global_rect()),
			"One dossier frame encloses the miniature and actions")
		if id == "research_station":
			var former = host.screen.poi_miniature
			var render_view: SubViewport = former.viewport
			host.screen.hide_for_battle()
			check(render_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,
				"Battle entry disables the miniature render immediately")
			check(former.get_parent() == null, "Battle entry detaches the miniature")
			host.show_poi(index)
			for frame in range(16): await process_frame
			check(is_instance_valid(host.screen.poi_miniature), "PoI can reopen after miniature teardown")
		check(host.approach_buttons.size() == (5 if id in ["mining_operation", "research_station"] else 4), "Special PoI shows all choices in existing interface")
		for button in host.approach_buttons:
			if not button.disabled:
				check(button.details.text.contains("strategic seconds"), "Accessible action displays its time cost")
			check(not button.details.text.contains("% —") and not button.details.text.contains("failure"), "No random failure presentation")
		check(host.return_button.is_visible_in_tree(), "Back remains accessible")
		var focus_deadline := Time.get_ticks_msec() + 8000
		while host.screen.focus_transition and Time.get_ticks_msec() < focus_deadline: await process_frame
		check(not host.screen.focus_transition, "PoI input transition completes")
		var action: Control = host.approach_buttons[0]
		for pressed in [true,false]:
			var touch := InputEventScreenTouch.new()
			touch.index = 0
			touch.position = action.get_global_rect().get_center()
			touch.pressed = pressed
			root.push_input(touch,true)
			await process_frame
		check(host.confirmation.shade.visible, "Touch selects a guaranteed approach using existing confirmation")
		host.confirmation.dismiss()
		await capture(id)
		if id == "mining_operation":
			check(state.resolve_approach(index,2), "Mining choice installs free platform")
			var miniature_id: int = host.screen.poi_miniature.get_instance_id()
			host.show_system()
			for frame in range(8): await process_frame
			check(not is_instance_id_valid(miniature_id), "Returning to the map frees the miniature and viewport")
			check(is_equal_approx(marker.modulate.a, marker_alpha), "Returning restores the map ship marker")
			check(is_equal_approx(direction.modulate.a, direction_alpha), "Returning restores the map direction arrow")
			var key: String = State.Defense.Installations.FREE_PREFIX + str(index)
			var construction = host.star_map.defense_effects.construction
			check(construction.rings.has(key), "Existing renderer displays the free PoI turret and ring")
			if construction.rings.has(key):
				check(construction.rings[key].global_position == state.defense.anchors[index], "Displayed free turret remains exactly at the PoI anchor")
			await capture("free-mining-turret")
		root.size = Vector2i(960,540)
		for frame in range(8): await process_frame
		if host.view_kind == "poi": check(root.get_visible_rect().encloses(host.screen.sidebar.get_global_rect()), "Small viewport retains a bounded existing PoI sidebar")
		root.size = Vector2i(960,432) if "--phone" in OS.get_cmdline_user_args() else Vector2i(1280,720)
		host.free()
		await process_frame
	await derelict_arrival()
	# A real production journey crosses the fuel boundary in one travel command.
	var state := fresh()
	state.poi_effects.fuel = 2
	var profile: Array[Vector2] = state.travel_speed_profile(4)
	check(profile == [Vector2(2,1.5),Vector2(2,1)], "One command plans boosted and normal segments")
	var host = host_for(state)
	for frame in range(8): await process_frame
	var origin: Vector3 = host.star_map.ship.position
	var destination: Vector3 = origin + Vector3.RIGHT * 4
	var pressure: float = state.defense.pressure
	host.star_map.travel_to_position(destination)
	var deadline := Time.get_ticks_msec() + 10000
	while host.star_map.traveling and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not host.star_map.traveling and host.star_map.ship.position.distance_to(destination) < 0.001, "Production journey finishes past fuel exhaustion")
	check(state.poi_effects.fuel == 0, "Actual movement consumes finite fuel and returns to normal speed")
	check(absf(state.defense.pressure-pressure-4*state.defense.tuning.seconds_per_distance) < 0.001, "Faster physical travel does not discount strategic time per distance")
	host.free()
	print("Defense PoI presentation and propulsion: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
