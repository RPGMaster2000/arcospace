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
	# Freeze just the presentation veil at a representative point for an
	# actual renderer artifact; neither the map nor the transaction is advanced.
	var veil: ColorRect = host.screen.dossier_veil
	check(is_instance_valid(veil) and veil.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"The live dossier mounts the common non-intercepting transition")
	if is_instance_valid(veil):
		veil.play(0.76, Color("7cb6c9"))
		veil.animation.pause()
		veil.progress = 0.48
		await capture("derelict-transition-mid")
		veil.cancel()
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
		and salvage_tile.encounter_duration.text == "(2s)" and salvage_tile.encounter_duration.tooltip_text == "2 strategic seconds",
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
		check(not is_instance_valid(host.screen.dossier_veil) or not host.screen.dossier_veil.visible,
			"Reduced Motion or Skip leaves no scan overlay")
		host.return_button.pressed.emit()
		check(host.view_kind == "system" and host.star_map.interactive, "Static visit returns to an interactive map")

	preferences.set_ui_motion(1)
	preferences.set_skip_cinematics(false)
	await travel_to_derelict(host, index)
	arrival = host.screen.derelict_arrival
	var pre_reward_pose: Transform3D = host.star_map.camera.transform
	var pre_reward_zoom: float = host.star_map.camera.zoom_scale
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
	for frame in range(8): await process_frame
	var receipt: Control = host.screen.get("poi_reward_receipt")
	check(is_instance_valid(receipt) and host.phase == host.Phase.REWARD
		and not host.screen.ui.visible and not host.screen.compact_focus,
		"A completed PoI uses the dedicated receipt, not the old split HUD")
	check(host.star_map.camera.transform.is_equal_approx(pre_reward_pose)
		and is_equal_approx(host.star_map.camera.zoom_scale, pre_reward_zoom)
		and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"The reward reveal preserves the camera pose and parks the map")
	var post_reward_pressure: float = state.defense.pressure
	var blur_id := 0
	if is_instance_valid(receipt):
		if is_instance_valid(receipt._blur_view): blur_id = receipt._blur_view.get_instance_id()
		check(receipt.detail_labels.size() == 1 and receipt.detail_labels[0].text == state.last_outcome,
			"The receipt reports the exact committed outcome")
		check(is_instance_valid(receipt.hero_label) and receipt.hero_label.text == state.last_outcome
			and receipt.emblem.kind == "salvage", "The committed salvage amount and its glyph form the reward hero")
		check(is_instance_valid(receipt._blur_view) and receipt._blur_view.size == Vector2i(384, 216)
			and receipt._blur_view.render_target_update_mode in [SubViewport.UPDATE_ONCE, SubViewport.UPDATE_DISABLED],
			"Receipt blurs the parked chart once within the existing miniature budget")
		check(receipt.actions.size() == 1 and receipt.actions[0].text == "CONTINUE" and not host._map_input_allowed(),
			"Continue is the single reward action; underlying map input is blocked")
		var original_size := root.size
		for resolution in [Vector2i(1280,720), Vector2i(804,360)]:
			root.size = resolution
			for frame in range(6): await process_frame
			check(root.get_visible_rect().encloses(receipt.panel.get_global_rect())
				and receipt.panel.get_global_rect().encloses(receipt.actions[0].get_global_rect()),
				"Receipt and primary action fit desktop and ultrawide mobile")
		root.size = original_size
		await create_timer(0.65).timeout
		check(is_equal_approx(receipt.panel.modulate.a, 1.0) and receipt.detail_labels.all(func(label): return is_equal_approx(label.modulate.a, 1.0))
			and receipt.get_node_or_null("HolographicScreenReveal") == null,
			"Reward reveal settles without a continuous animation")
		await capture("poi-reward-receipt")
		if DisplayServer.get_name() != "headless":
			for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
				root.size = dimensions
				for frame in 8: await process_frame
				await capture("poi-reward-%dx%d" % [dimensions.x, dimensions.y])
			root.size = original_size
			for frame in 4: await process_frame
		receipt.settings_action.pressed.emit()
		check(host.settings_button.menu.shade.is_visible_in_tree() and paused
			and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"Receipt Settings opens the existing modal without resuming the parked map")
		host.settings_button.menu.dismiss()
		check(not paused and receipt.is_visible_in_tree(), "Settings dismissal leaves the same receipt")
		var back := InputEventAction.new()
		back.action = &"ui_cancel"
		back.pressed = true
		root.push_input(back, true)
		await process_frame
		check(host.settings_button.menu.shade.is_visible_in_tree(), "Android Back / Desktop Escape opens Settings from the receipt")
		host.settings_button.menu.dismiss()
		var continue_button: Button = receipt.actions[0]
		continue_button.pressed.emit()
		continue_button.pressed.emit()
	else:
		host.show_system()
	check(is_equal_approx(state.defense.pressure, post_reward_pressure) and state.salvage == expected,
		"Viewing and dismissing the receipt never advances strategic time or grants a second reward")
	check(not is_instance_valid(host.screen.get("poi_reward_receipt")), "Continuing releases the receipt")
	check(host.view_kind == "system" and host.star_map.interactive
		and host.star_map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
		"Resolved visit returns to a live and interactive map")
	check(not host.star_map.markers.has(index) or host.star_map.markers[index].completed,
		"The live map reflects the completed Derelict")
	host.free()
	preferences.set_skip_cinematics(skip)
	preferences.set_ui_motion(initial_motion)
	await process_frame
	check(blur_id != 0 and not is_instance_id_valid(blur_id), "Closing the receipt releases the frozen blur viewport")

func invasion_receipt() -> void:
	var preferences = preload("res://scripts/ui/menu_preferences.gd")
	var motion: int = preferences.ui_motion()
	var skip: bool = preferences.skip_cinematics()
	var strategic: bool = preferences.strategic_time_overview()
	preferences.set_ui_motion(0)
	preferences.set_skip_cinematics(false)
	preferences.set_strategic_time_overview(false)
	var rules: Resource = Rules.duplicate(true)
	rules.game_mode = "defense"
	rules.log_rolls = false
	var state := State.new()
	state.start(0, rules, 1042, {}, State.SkillProgress.GRID)
	var index := -1
	for slot in state.encounters.size():
		if (state.encounters[slot].kind == "poi" and not state.planet_occupied(slot)
				and not state.poi_approaches(slot).is_empty() and state.locked_reason(state.poi_approaches(slot)[0]).is_empty()):
			index = slot
			break
	check(state.defense.invasion != null and index >= 0, "Normal Starfront seed has an available PoI")
	if index >= 0:
		var host = host_for(state)
		for frame in range(8): await process_frame
		await travel_to_derelict(host, index)
		var deadline := Time.get_ticks_msec() + 3000
		while host.screen.focus_transition and Time.get_ticks_msec() < deadline: await process_frame
		await create_timer(host.star_system_settings.camera_duration + 0.08).timeout
		var pose: Transform3D = host.star_map.camera.transform
		var miniature_id: int = host.screen.poi_miniature.get_instance_id() if is_instance_valid(host.screen.poi_miniature) else 0
		if state.encounters[index].poi.resource_path != "res://encounters/derelict_starship.tres":
			check(miniature_id != 0, "Invasion operation begins with Terra's ordinary dossier miniature")
		host.approach_buttons[0].pressed.emit()
		check(host.confirmation.shade.visible, "Normal invasion PoI can confirm an operation")
		host.confirm_button.pressed.emit()
		deadline = Time.get_ticks_msec() + 5000
		while host.phase != host.Phase.REWARD and Time.get_ticks_msec() < deadline: await process_frame
		var receipt: Control = host.screen.get("poi_reward_receipt")
		check(is_instance_valid(receipt) and state.encounters[index].completed and state.pending_choice.is_empty(),
			"Normal Starfront operation commits and presents the receipt")
		for frame in range(2): await process_frame
		check(not is_instance_valid(host.screen.poi_miniature) and not is_instance_valid(host.screen.dossier_backdrop)
			and not is_instance_valid(host.screen.poi_intro),
			"Switching from the dossier to the frozen reward receipt clears its miniature and controls")
		if miniature_id != 0:
			check(not is_instance_id_valid(miniature_id), "Reward transition releases the ordinary miniature viewport")

		if is_instance_valid(receipt):
			check(receipt.reveal_motion == null and receipt.panel.modulate.a == 1.0 and receipt.emblem.modulate.a == 1.0
				and receipt.get_node_or_null("HolographicScreenReveal") == null,
				"Reduced Motion shows a settled, immediately usable receipt")
			check(host.star_map.camera.transform.is_equal_approx(pose), "Normal PoI receipt does not reframe the camera")
			check(receipt.detail_labels[0].text == state.last_outcome, "Normal invasion outcome keeps mechanical qualifiers")
			await capture("poi-reward-invasion")
			preferences.set_ui_motion(1)
			preferences.set_skip_cinematics(true)
			var before: int = state.salvage
			host.show_outcome()
			receipt = host.screen.get("poi_reward_receipt")
			check(is_instance_valid(receipt) and receipt.reveal_motion == null, "Skip Cinematics also presents a static receipt")
			check(state.salvage == before, "Rebuilding the receipt never repeats its transaction")
			# A freshly created static receipt can open Settings before its deferred
			# focus work runs. It must not steal the modal's keyboard focus.
			if is_instance_valid(receipt):
				receipt.settings_action.pressed.emit()
				var menu = host.settings_button.menu
				await process_frame
				check(menu.shade.is_visible_in_tree() and menu.close_button.has_focus(),
					"Deferred receipt focus cannot steal Settings focus")
				menu.dismiss()
				# Recreate again and allow immediate Continue before the next deferred
				# frame: no focus may be requested on the detached receipt.
				host.show_outcome()
				receipt = host.screen.get("poi_reward_receipt")
			var Save = preload("res://scripts/persistence/expedition_save.gd")
			var restored = Save.new().decode(Save.encode(state), state.rules)
			check(restored != null and restored.salvage == before and restored.encounters[index].completed
				and restored.last_outcome == state.last_outcome, "Existing checkpoint codec retains the committed reward")
			if is_instance_valid(receipt): receipt.actions[0].pressed.emit()
		check(host.view_kind == "system" and host.star_map.interactive, "Normal Starfront resumes its live interactive map")
		host.free()
		await process_frame
	preferences.set_ui_motion(motion)
	preferences.set_skip_cinematics(skip)
	preferences.set_strategic_time_overview(strategic)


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
		"The live map travel leg arrives at the PoI")


func card_receipt() -> void:
	var rules: Resource = Rules.duplicate(true)
	rules.game_mode = "defense"
	rules.log_rolls = false
	var state := State.new()
	state.start(0, rules, 1042, {}, State.SkillProgress.LEGACY)
	var index := -1
	for slot in state.encounters.size():
		if state.encounters[slot].kind == "poi" and not state.planet_occupied(slot):
			index = slot
			break
	check(index >= 0, "Card receipt fixture has an available PoI")
	if index < 0: return
	state.encounters[index].poi = preload("res://encounters/research_station.tres")
	state.encounters[index].title = state.encounters[index].poi.title
	var host := host_for(state)
	for frame in 8: await process_frame
	await travel_to_derelict(host, index)
	var focus_deadline := Time.get_ticks_msec() + 5000
	while host.screen.focus_transition and Time.get_ticks_msec() < focus_deadline: await process_frame
	check(not host.screen.focus_transition, "Card reward dossier settles before confirmation")
	host.approach_buttons[0].pressed.emit()
	host.confirm_button.pressed.emit()
	var deadline := Time.get_ticks_msec() + 10000
	while host.phase != host.Phase.REWARD and Time.get_ticks_msec() < deadline: await process_frame
	check(state.encounters[index].completed and not state.pending_choice.is_empty(),
		"Committed research approach creates the card entitlement")
	var saved_entitlement := preload("res://scripts/persistence/expedition_save.gd").encode(state)
	var restored = preload("res://scripts/persistence/expedition_save.gd").new().decode(
		JSON.parse_string(JSON.stringify(saved_entitlement)), state.rules)
	check(restored != null and not restored.pending_choice.is_empty(),
		"A saved pending card choice remains available")
	var before := preload("res://scripts/persistence/expedition_save.gd").encode(state)
	var receipt = host.screen.poi_reward_receipt
	check(is_instance_valid(receipt) and not host.card_management.shade.visible,
		"Card rewards show the committed receipt before the existing gallery")
	if is_instance_valid(receipt):
		if DisplayServer.get_name() != "headless":
			await create_timer(0.65).timeout
			var old_size := root.size
			for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
				root.size = dimensions
				for frame in 8: await process_frame
				await capture("card-reward-fixture-%dx%d" % [dimensions.x, dimensions.y])
			root.size = old_size
			for frame in 4: await process_frame
		receipt.actions[0].pressed.emit()
		await process_frame
		await process_frame
		check(host.card_management.shade.visible and not state.pending_choice.is_empty()
			and not is_instance_valid(host.screen.poi_reward_receipt),
			"Continue opens the original pending card choice")
		if DisplayServer.get_name() != "headless":
			await create_timer(0.35).timeout
			await capture("card-reward-gallery")
		check(preload("res://scripts/persistence/expedition_save.gd").encode(state) == before,
			"Receipt does not grant, consume or reroll a card choice")
	host.free()
	await process_frame
	if restored != null:
		var resumed := host_for(restored)
		for frame in 8: await process_frame
		resumed.show_outcome()
		await process_frame
		check(is_instance_valid(resumed.screen.poi_reward_receipt) and not restored.pending_choice.is_empty(),
			"Resume retains the committed card receipt and pending entitlement")
		resumed.free()
		await process_frame


# Real production dossier captures of the nebula and depot, not isolated
# asset previews. Keep the existing deterministic visit and authoritative costs.
func capture_additional_dossiers() -> void:
	for id in ["radiation_nebula", "fuel_depot"]:
		var state := fresh()
		var index := -1
		for slot in state.encounters.size():
			if state.encounters[slot].kind == "poi":
				index = slot
				break
		if index < 0: continue
		var poi: Resource = load("res://encounters/" + id + ".tres")
		state.encounters[index].poi = poi
		state.encounters[index].title = poi.title
		state.navigation_origin = index
		var host := host_for(state)
		for frame in range(12): await process_frame
		host.map_destination = index
		host.show_poi(index)
		for frame in range(10): await process_frame
		check(is_instance_valid(host.screen.poi_miniature) and is_instance_valid(host.screen.dossier_backdrop),
			"The additional location uses a full cinematic model and parked backdrop: " + id)
		check(not host.header.get_node("Overlay/Caption").visible, "Ordinary dossier has no redundant Point of Interest caption")
		check(is_zero_approx(host.star_map.modulate.a), "All projected chart overlays are suppressed beneath the dossier")
		if is_instance_valid(host.screen._dossier_blur):
			var input: TextureRect = host.screen._dossier_blur.get_child(0)
			check(input.size.is_equal_approx(Vector2(host.screen._dossier_blur.size)),
				"Blur input fills the offscreen viewport rather than painting an empty texture")
		if DisplayServer.get_name() != "headless":
			await create_timer(1.2).timeout
			await RenderingServer.frame_post_draw
			var still: Image = host.screen.dossier_backdrop.texture.get_image()
			var deviation := 0.0
			if still != null and not still.is_empty():
				var origin := still.get_pixel(0, 0)
				for y in range(0, still.get_height(), 8):
					for x in range(0, still.get_width(), 8):
						var pixel := still.get_pixel(x, y)
						deviation = maxf(deviation, absf(pixel.r-origin.r) + absf(pixel.g-origin.g) + absf(pixel.b-origin.b))
			check(deviation > 0.025, "Blurred chart contains scene information, not a uniform blank fill")
		await capture(id)
		host.free()
		await process_frame


func run() -> void:
	var Receipt = preload("res://scripts/ui/poi_reward_receipt.gd")
	check(Receipt._primary_reward_index(PackedStringArray(["MISSION COMPLETE", "+10 Salvage"])) == 1,
		"Reward hero selects the committed amount rather than a status heading")
	check(Receipt._primary_reward_index(PackedStringArray(["Full liberation · +30% rewards", "+1 Card Upgrade Available"])) == 1,
		"Reward hero does not mistake a bonus percentage for a committed amount")
	check(Receipt._primary_reward_index(PackedStringArray(["Navigation survey completed. No Salvage or other rewards."])) == -1,
		"A no-reward outcome does not become a reward hero")
	for pair in [["+10 Salvage", "salvage"], ["Ion Pulse acquired", "emp"], ["+5 Shields", "shields"],
			["Hull repaired", "hull"], ["Free Kinetic Turret", "offense"], ["+1 Skill Point", "boons"], ["Free card upgrade", "card_upgrade"]]:
		check(Receipt._reward_glyph(pair[0]) == pair[1], "Reward uses its existing matching glyph: " + pair[0])
	var long_state := fresh()
	long_state.last_poi_success = 1
	long_state.last_outcome = "+5 Shields for your next battle\n+3 Materials production · 3 battles\nA deliberately long operational condition remains visible in the outcome without changing its committed wording."
	var long_receipt = Receipt.new()
	root.add_child(long_receipt)
	long_receipt.present(long_state, "Research Station", null, func(_key): pass, func(): pass, func(): pass)
	for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		root.size = dimensions
		for frame in 4: await process_frame
		check(long_receipt.detail_labels.size() == 3 and long_receipt.hero_label.text == "+5 Shields for your next battle"
			and long_receipt.emblem.kind == "shields" and root.get_visible_rect().encloses(long_receipt.panel.get_global_rect())
			and long_receipt.panel.get_global_rect().encloses(long_receipt.actions[0].get_global_rect()),
			"Long multi-reward receipt preserves content and action bounds at " + str(dimensions))
	long_receipt.free()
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
		var camera_pose: Transform3D = host.star_map.camera.transform
		var zoom: float = host.star_map.camera.zoom_scale
		host.show_poi(index)
		for frame in range(16): await process_frame
		check(host.star_map.camera.transform.is_equal_approx(camera_pose) and is_equal_approx(host.star_map.camera.zoom_scale, zoom),
			"PoI arrival preserves exact chart camera position and zoom")
		check(is_instance_valid(host.screen.poi_miniature), "Starfront PoI mounts a destination miniature")
		check(state.rng.state == rng_before, "Miniature creation does not consume gameplay RNG")
		check(is_zero_approx(marker.modulate.a), "Map ship marker does not overlap the miniature")
		check(is_zero_approx(direction.modulate.a), "Map direction arrow does not overlap the miniature")
		check(is_instance_valid(host.screen.poi_intro) and host.screen.poi_intro.get_parent() == host.screen.sidebar,
			"Description belongs above the independently scrolling actions")
		check(host.screen.poi_intro.get_global_rect().end.y <= host.screen.scroll.get_global_rect().position.y + 1,
			"Description and action scroll do not overlap")
		var panel_rect: Rect2 = host.screen.focus_backing.get_global_rect()
		if is_instance_valid(host.screen.dossier_veil) and host.screen.dossier_veil.visible:
			check(host.screen.dossier_veil.get_global_rect().is_equal_approx(panel_rect), "Sweep stays inside the actual dossier frame")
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
				check(is_instance_valid(button.encounter_duration) and button.encounter_duration.visible
					and button.encounter_duration.tooltip_text.contains("strategic seconds")
					and button.encounter_duration.text.ends_with("s)"), "Accessible action displays its time cost at the right")
				check(button.encounter_duration.get_global_rect().position.x >= button.heading.get_global_rect().end.x - 1,
					"Duration does not overlap the action title")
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
		if DisplayServer.get_name() != "headless": await create_timer(1.2).timeout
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
	await capture_additional_dossiers()
	await derelict_arrival()
	await invasion_receipt()
	await card_receipt()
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
	var inventory_button: Button = host.screen.overview_hud.inventory_button
	check(inventory_button.is_visible_in_tree() and not inventory_button.disabled, "Inventory available on the stationary chart")
	host.star_map.travel_to_position(destination)
	await process_frame
	check(host.star_map.traveling and host.phase == host.Phase.TRAVELING and inventory_button.is_visible_in_tree()
		and inventory_button.disabled, "Inventory remains mounted, but cannot open while travelling")
	var deadline := Time.get_ticks_msec() + 10000
	while host.star_map.traveling and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not host.star_map.traveling and host.star_map.ship.position.distance_to(destination) < 0.001, "Production journey finishes past fuel exhaustion")
	await process_frame
	check(inventory_button.is_visible_in_tree() and not inventory_button.disabled, "Inventory automatically re-enables after arrival")
	check(state.poi_effects.fuel == 0, "Actual movement consumes finite fuel and returns to normal speed")
	check(absf(state.defense.pressure-pressure-4*state.defense.tuning.seconds_per_distance) < 0.001, "Faster physical travel does not discount strategic time per distance")
	host.free()
	print("Defense PoI presentation and propulsion: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
