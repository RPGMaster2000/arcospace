extends "res://tests/defense_poi_presentation_test.gd"
## The dossier only presents intent. These checks use the real controller and ledger.

func run() -> void:
	var state := fresh()
	var index := -1
	for slot in state.encounters.size():
		if state.encounters[slot].kind == "poi":
			index = slot
			break
	check(index >= 0, "A PoI is available")
	if index < 0:
		quit(1)
		return
	var poi: Resource = preload("res://encounters/mining_operation.tres")
	state.encounters[index].poi = poi
	state.encounters[index].title = poi.title
	state.navigation_origin = index
	var host := host_for(state)
	for frame in range(12): await process_frame
	for dimensions in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1440, 720), Vector2i(1680, 720)]:
		root.size = dimensions
		host.map_destination = index
		host.show_poi(index)
		for frame in range(20): await process_frame
		check(not host.confirmation.shade.visible,
			"No redundant disabled confirmation occupies the dossier before a choice")
		check(is_instance_valid(host.screen.dossier_backdrop) and host.star_map.report_suspended,
			"The frozen blurred chart is displayed without rerendering Starfront")
		check(is_zero_approx(host.star_map.modulate.a), "Map overlay cannot bleed through the modal dossier")
		var frozen_size: Vector2i = host.star_map.viewport.size
		var before: int = state.salvage
		# The real focus transition owns activation. On a fast machine a
		# fixed frame count can land before the Cinematic profile settles.
		var deadline := Time.get_ticks_msec() + 5000
		while not host.screen.allows_activation() and Time.get_ticks_msec() < deadline:
			await process_frame
		check(host.screen.allows_activation(), "Dossier becomes interactive after its actual presentation transition")
		host.approach_buttons[0].pressed.emit()
		for frame in range(8): await process_frame
		check(host.confirmation.shade.visible and state.salvage == before,
			"Selection presents confirmation without committing")
		check(host.screen.sidebar.get_global_rect().grow(1).encloses(host.confirmation.panel.get_global_rect()),
			"PoI confirmation stays in the dossier")
		root.size = Vector2i(1680, 720) if dimensions != Vector2i(1680, 720) else Vector2i(960, 540)
		for frame in range(16): await process_frame
		check(host.screen.sidebar.get_global_rect().grow(1).encloses(host.confirmation.panel.get_global_rect()),
			"Open confirmation follows the dossier when the viewport changes")
		check(host.star_map.viewport.size == frozen_size, "Responsive dossier never resizes the parked source viewport")
		root.size = dimensions
		for frame in range(8): await process_frame
		host.screen.cancel_approach()
		check(not host.confirmation.shade.visible and state.salvage == before,
			"Cancel leaves the ledger unchanged")
		host.show_system()
		for frame in range(8): await process_frame
		check(not is_instance_valid(host.screen.dossier_backdrop) and not host.star_map.report_suspended,
			"Leaving releases the blurred still and restores live rendering")
		check(is_equal_approx(host.star_map.modulate.a, 1.0), "Leaving restores all chart-overlay opacity")
	state.salvage = 100
	state.hull = maxi(1, state.hull_capacity() - 5)
	state.navigation_origin = state.SERVICE_INDEX
	host.show_outpost()
	for frame in range(20): await process_frame
	var station = host.outpost_screen
	check(is_instance_valid(station.action_scroll), "Station service rows have an independent scroll")
	station.action_scroll.blocked_until = Time.get_ticks_msec() + 1000
	station.buttons[0].pressed.emit()
	check(not station.confirmation.shade.visible, "A service drag cannot activate a purchase")
	station.action_scroll.blocked_until = 0
	var initial_hull: int = state.hull
	var initial_salvage: int = state.salvage
	var cost: int = state.service_cost(0, 2)
	station.select_service(0)
	station.selector.value = 2
	for frame in range(8): await process_frame
	check(station.confirmation.shade.visible and state.hull == initial_hull and state.salvage == initial_salvage,
		"Repair preview does not spend or repair")
	check(root.get_visible_rect().encloses(station.confirmation.panel.get_global_rect()), "Repair confirmation fits the viewport")
	check(host.screen.sidebar.get_global_rect().grow(1).encloses(station.confirmation.panel.get_global_rect()), "Repair confirmation stays in the dossier")
	station.confirm_purchase()
	station.confirm_purchase()
	for frame in range(8): await process_frame
	check(state.hull == initial_hull + 2 and state.salvage == initial_salvage - cost,
		"Repair confirmation commits the exact purchase once")
	host.free()
	await process_frame
	var grid_state := State.new()
	var grid_rules: Resource = Rules.duplicate(true)
	grid_rules.game_mode = "defense"
	grid_rules.log_rolls = false
	grid_state.start(0, grid_rules, 1042, {}, State.SkillProgress.GRID)
	grid_state.salvage = 1000
	grid_state.navigation_origin = grid_state.SERVICE_INDEX
	host = host_for(grid_state)
	for frame in range(12): await process_frame
	host._inspect_marker(grid_state.SERVICE_INDEX)
	for frame in range(6): await process_frame
	var preview = host.outpost_screen
	check(host.inspecting and preview._sections[1].get_child(0).disabled and not preview._section_buttons[1].disabled,
		"Remote inspection allows tab browsing without purchases")
	check(not preview.find_children("*", "Label", true, false).any(func(label): return label.text.contains("supplies take")),
		"Remote and docked outposts agree that invasion services are immediate")
	host._dismiss_inspection()
	for frame in range(6): await process_frame
	host.show_outpost()
	await create_timer(0.35).timeout
	for frame in range(12): await process_frame
	station = host.outpost_screen
	check(grid_state.uses_skill_grid() and station._sections.size() == 3, "Grid progression keeps all three service tabs")
	check(station._sections.all(func(section): return section.get_parent() == station.action_scroll.get_child(0)),
		"Every service tab uses the action scroll")
	station.select_section(1)
	check(station._sections[1].visible and not station._sections[0].visible, "Research tab selects its real offers")
	var research_cost: int = grid_state.station_progression_price("research")
	var earned: int = grid_state.skills.earned
	var funds: int = grid_state.salvage
	var research: Button = station._sections[1].get_child(0)
	check(not research.disabled, "Research is affordable in the fixture")
	research.pressed.emit()
	for frame in range(12): await process_frame
	check(grid_state.skills.earned == earned + 1 and grid_state.salvage == funds - research_cost,
		"Research tab commits its exact existing service once")
	host.free()
	print("PoI dossier flow: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
