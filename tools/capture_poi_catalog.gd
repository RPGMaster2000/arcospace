extends "res://tools/capture_poi_dossier.gd"
## Real map and dossier captures for the existing ordinary sites. Cosmetic
## fixture selection is separate from the expedition's gameplay RNG.
func run() -> void:
	capture_directory = "res://.godot/testlogs/poi-catalog"
	DirAccess.make_dir_recursive_absolute(capture_directory)
	var ids := ["ancient_navigation_array", "derelict_starship", "distress_signal", "fuel_depot", "gas_giant", "mining_operation", "pirate_debris_field", "quarantined_colony", "radiation_nebula", "raider_cache", "research_station", "sensor_relay", "spatial_anomaly", "unstable_wormhole"]
	var seeds := [1, 38, 1042]
	for ordinal in ids.size():
		var id: String = ids[ordinal]
		var state := State.new()
		var rules: Resource = Rules.duplicate(true)
		rules.game_mode = "defense"
		rules.log_rolls = false
		state.start(0, rules, seeds[ordinal % seeds.size()], {}, State.SkillProgress.GRID)
		var index := -1
		for slot in state.encounters.size():
			if state.encounters[slot].kind == "poi" and not state.planet_occupied(slot):
				index = slot
				break
		check(index >= 0, id + " has a capture slot")
		if index < 0: continue
		var poi: Resource = load("res://encounters/%s.tres" % id)
		state.encounters[index].poi = poi
		state.encounters[index].title = poi.title
		state.navigation_origin = index
		var host = host_for(state)
		for frame in range(12): await process_frame
		host.star_map.focus(index)
		await create_timer(1.0).timeout
		await capture(id + "-map")
		host.map_destination = index
		host.show_poi(index)
		while host.screen.focus_transition: await process_frame
		await create_timer(1.0).timeout
		await capture(id + "-dossier")
		host.free()
		await process_frame
	# Occupation and liberation use the real planetary ledger and site routing.
	var planet_state := _current_starfront()
	var planet_index := int(planet_state.defense.invasion.planets.keys()[0])
	planet_state.navigation_origin = planet_index
	var planet_host = host_for(planet_state)
	for frame in range(12): await process_frame
	planet_host.star_map.focus(planet_index)
	await create_timer(1.0).timeout
	await capture("occupied-planet-map")
	planet_host.show_poi(planet_index)
	await create_timer(1.0).timeout
	await capture("occupied-planet-dossier")
	planet_host.free()
	await process_frame
	var liberated := _current_starfront()
	var liberated_index := int(liberated.defense.invasion.planets.keys()[0])
	liberated.planetary_post(liberated_index).liberated = true
	liberated.navigation_origin = liberated_index
	var liberated_host = host_for(liberated)
	for frame in range(12): await process_frame
	liberated_host.star_map.focus(liberated_index)
	await create_timer(1.0).timeout
	await capture("liberated-planet-map")
	liberated_host.show_poi(liberated_index)
	await create_timer(1.0).timeout
	await capture("liberated-planet-service")
	liberated_host.free()
	await process_frame
	var port_state := _current_starfront()
	port_state.navigation_origin = port_state.SERVICE_INDEX
	var port_host = host_for(port_state)
	for frame in range(12): await process_frame
	port_host.star_map.focus(port_state.SERVICE_INDEX)
	await create_timer(1.0).timeout
	await capture("trading-outpost-map")
	port_host.show_outpost(true)
	await create_timer(1.0).timeout
	await capture("trading-outpost-dossier")
	port_host.free()
	await process_frame
	print("PoI catalog capture: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
