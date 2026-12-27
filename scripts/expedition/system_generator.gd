extends RefCounted

const Variation = preload("res://scripts/expedition/system_variation.gd")
const VariedLayout = preload("res://scripts/expedition/varied_system_layout.gd")
const Warfare = preload("res://scripts/expedition/defense_warfare.gd")
const DeveloperLaunch = preload("res://scripts/expedition/developer_launch.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")

# Encounter construction only. ExpeditionState validates transitions and owns all generated state.
const Factions = preload("res://scripts/expedition/faction_catalog.gd")
const Profiles = preload("res://scripts/expedition/system_profile.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const DEPOT = preload("res://encounters/fuel_depot.tres")
const RELAY = preload("res://encounters/sensor_relay.tres")
const ARRAY = preload("res://encounters/ancient_navigation_array.tres")

static func generate(state: Resource) -> void:
	if state.is_defense():
		_generate_defense(state)
		state.defense_poi_version = 1
		return
	var rules: Resource = state.rules
	var rng: RandomNumberGenerator = state.rng
	state.system_profile = Profiles.IDS[rng.randi_range(0, Profiles.IDS.size() - 1)]
	var profile: Resource = Profiles.for_id(state.system_profile)
	var ordinary: Array = []
	var hazardous: Array = []
	for poi in rules.pois:
		if poi.hazardous:
			hazardous.append(poi)
		else:
			ordinary.append(poi)
	var enemies: Array = rules.enemy_ships.duplicate()
	if enemies.is_empty():
		enemies.assign(Ships.ENEMIES)
	var count: int = maxi(2, rules.encounters_per_system)
	var compositions: Array[Dictionary] = []
	var total_weight: float = 0.0
	for battles in range(1, count + 1):
		for hazards in range(count - battles + 1):
			var normal: int = count - battles - hazards
			if battles < rules.minimum_battles or battles > rules.maximum_battles:
				continue
			if normal < rules.minimum_ordinary or normal > rules.maximum_ordinary:
				continue
			if hazards < rules.minimum_hazardous or hazards > rules.maximum_hazardous:
				continue
			if (normal > 0 and ordinary.is_empty()) or (hazards > 0 and hazardous.is_empty()):
				continue
			var weight: float = (
				pow(maxf(.01, rules.battle_weight * profile.battle_weight), battles)
				* pow(maxf(.01, rules.ordinary_weight * profile.ordinary_weight), normal)
				* pow(maxf(.01, rules.hazardous_weight * profile.hazardous_weight), hazards)
			)
			total_weight += weight
			compositions.append({"battle": battles, "ordinary": normal, "hazardous": hazards, "weight": weight})
	var composition: Dictionary
	if compositions.is_empty():
		push_warning("Encounter bounds cannot fill system; using safe fallback with objective access.")
		composition = {"battle": 1, "ordinary": count - 1, "hazardous": 0}
	else:
		var roll: float = rng.randf() * total_weight
		composition = compositions.back()
		for candidate in compositions:
			roll -= candidate.weight
			if roll <= 0:
				composition = candidate
				break
	state.system_number += 1
	state.pressure = 0
	state.ftl_access = false
	var names = ["Arco", "Kepler", "Vela", "Orion", "Lyra", "Perseus"]
	state.system_name = "%s %d" % [names[rng.randi_range(0, names.size() - 1)], state.system_number]
	state.navigation_origin = -1
	state.travel_destination = -1
	state.pending_destination = -1
	state.chasedown_index = -1
	state.chasedowns_this_system = 0
	state.encounters.clear()
	state.service = {}
	# Separate station RNG preserves loot/encounter draws and never adds duplicate services.
	if rules.trading_outpost != null and state.station_rng.randf() < profile.outpost_chance:
		state.service = {"kind": "service", "poi": rules.trading_outpost,
			"title": rules.trading_outpost.title, "completed": false}
		state.station_production_purchases = 0
	state.service_revision += 1
	var boss_system: bool = rules.progression.is_boss_system(state.system_number)
	var boss_added: bool = false
	if boss_system:
		var ordinary_enemies: Array = []
		for enemy in enemies:
			if enemy.enemy_rank != 2:
				ordinary_enemies.append(enemy)
		if not ordinary_enemies.is_empty():
			enemies = ordinary_enemies
	for category in ["ordinary", "hazardous", "battle"]:
		var library: Array = enemies if category == "battle" else (ordinary if category == "ordinary" else hazardous)
		var available: Array = library.duplicate()
		for slot in range(int(composition[category])):
			if available.is_empty():
				available = library.duplicate()
			var mandatory: bool = category == "battle" and boss_system and not boss_added
			var entry: Resource
			if mandatory:
				entry = rules.progression.mandatory_boss_profile()
				boss_added = true
			elif category == "ordinary" and available.is_empty():
				entry = DEPOT
			else:
				entry = available.pop_at(state._enemy_index(available) if category == "battle" else _poi_index(available, profile, rng))
			var encounter: Dictionary
			if category == "battle":
				entry = DeveloperLaunch.enemy(state, entry, slot)
				encounter = {"kind": "battle", "enemy": maxi(0, Ships.ENEMIES.find(entry)),
					"enemy_data": entry, "system_number": state.system_number, "mandatory_boss": mandatory,
					"modifier": state._roll_battle_modifier(), "title": entry.ship_name, "completed": false}
			else:
				encounter = _poi(entry)
			encounter.pressure_tolerance = rng.randi_range(profile.tolerance_min, profile.tolerance_max)
			encounter.pressure_sensitive = category != "battle" and rng.randf() < profile.sensitive_chance
			state.encounters.append(encounter)
	# Objective routes replace ordinary slots, preserving category bounds and reward values elsewhere.
	# One unconditional, free route always exists, even for unusual custom registries.
	var objective_slots: Array[int] = []
	for index in state.encounters.size():
		if state.encounters[index].kind == "poi" and not state.encounters[index].poi.hazardous:
			objective_slots.append(index)
	if objective_slots.is_empty():
		state.encounters.append(_objective(DEPOT, "access", "direct"))
	else:
		state.encounters[objective_slots[0]] = _objective(DEPOT, "access", "direct")
		if objective_slots.size() >= 3 and rng.randf() < 0.5:
			state.encounters[objective_slots[1]] = _objective(RELAY, "prerequisite", "relay")
			state.encounters[objective_slots[2]] = _objective(ARRAY, "access", "array")
	for index in range(state.encounters.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var swap: Dictionary = state.encounters[index]
		state.encounters[index] = state.encounters[other]
		state.encounters[other] = swap
	var relay_index: int = -1
	for index in state.encounters.size():
		if state.encounters[index].get("_objective_id", "") == "relay":
			relay_index = index
	for encounter in state.encounters:
		if encounter.get("_objective_id", "") == "array":
			encounter.objective_prerequisite = relay_index
		encounter.erase("_objective_id")

static func _poi(entry: Resource) -> Dictionary:
	return {"kind": "poi", "poi": entry, "title": entry.title, "completed": false}

static func _objective(entry: Resource, role: String, key: String) -> Dictionary:
	var encounter: Dictionary = _poi(entry)
	encounter.merge({"objective_role": role, "objective_prerequisite": -1, "objective_known": false,
		"pressure_sensitive": false, "pressure_tolerance": -1, "_objective_id": key})
	return encounter

static func _poi_index(items: Array, profile: Resource, rng: RandomNumberGenerator) -> int:
	var total: float = 0.0
	for item in items:
		total += _poi_weight(item, profile)
	var roll: float = rng.randf() * total
	for index in items.size():
		roll -= _poi_weight(items[index], profile)
		if roll <= 0:
			return index
	return items.size() - 1

static func _poi_weight(item: Resource, profile: Resource) -> float:
	var key: String = item.resource_path.get_file().get_basename()
	return maxf(0.01, item.encounter_weight * float(profile.poi_weights.get(key, 1.0)))

# One concrete defense roster, preserving existing PoI/profile registries and scaling.
static func _generate_defense(state: Resource) -> void:
	var previous: String = state.defense.military.get("formation", "") if state.defense != null else ""
	state.system_number += 1
	state.system_name = "Starfront %d" % state.system_number
	var historical_test: bool = not state.developer_test.get("formation", "").is_empty() or state.developer_test.has("convoy_integrity") or state.developer_test.get("convoy_force_pursuit", false)
	var invasion: bool = state.rules.defense_v2 and state.rules.starfront_rules != null and not historical_test
	if invasion:
		state.system_name = Names.system_name(state.seed_used, state.system_number)
	var variety: Resource = state.rules.system_variety
	if invasion and state.layout_expansion > 0.0 and variety != null:
		variety = variety.duplicate()
		# Ordinary openings retain the same bounded archetypes, but less
		# often choose the conventional arrangement.
		variety.layout_weights *= Vector4(0.64, 1.60, 1.0, 1.0)
	var legacy_environment := Variation.generate(state.seed_used, state.system_number, variety) if state.rules.defense_v2 and state.layout_expansion > 0.0 else {}
	var overrides: Dictionary = state.developer_test if state.system_number == state.developer_test.get("stage") else {}
	state.system_variation = Variation.later(legacy_environment.duplicate(true), state.seed_used,
		state.system_number, state.rules.system_variety, state.previous_defense_environment, overrides)
	var later: bool = state.system_variation.get("version") == 2
	if later:
		state.layout_expansion *= float(state.system_variation.geometry_scale)
	var faction: Resource = Factions.select(state)
	state.faction_id = faction.id
	state.system_profile = "industrial"
	state.pressure = 0
	state.ftl_access = false
	state.navigation_origin = -1
	state.travel_destination = -1
	state.pending_destination = -1
	state.chasedown_index = -1
	state.chasedowns_this_system = 0
	state.encounters.clear()
	state.service = {}
	var ordinary: Array = []
	var enemy_pool: Array = state.rules.enemy_ships if not state.rules.enemy_ships.is_empty() else Ships.ENEMIES
	for profile in enemy_pool:
		if profile.enemy_rank == 0: ordinary.append(profile)
	if ordinary.is_empty():
		for profile in Ships.ENEMIES:
			if profile.enemy_rank == 0: ordinary.append(profile)
	var v2: bool = state.rules.defense_v2
	if invasion and state.layout_expansion > 0.0:
		state.orbit_clearance = maxf(state.orbit_clearance, 0.80)
	var opening_spacing: float = state.rules.opening_invasion_spacing if invasion and state.system_number == 1 and state.layout_expansion > 0.0 else 1.0
	state.layout_expansion = minf(state.layout_expansion * opening_spacing, state.SystemLayout.MAX_GEOMETRY if later else state.SystemLayout.MAX_EXPANSION)
	var attackers: int = state.rules.starfront_rules.for_sector(state.system_number).initial_fighters if invasion else (_starting_attackers(state) if v2 else 2)
	# Consume the original opening roster's draws even if an attacker is omitted.
	# This avoids perturbing the subsequent PoI selection and orientation RNG.
	var draws: int = maxi(attackers, state.rules.starfront_rules.initial_fighters) if invasion else attackers
	for i in range(draws + 1):
		var mother := i == draws
		# Retain the old draw site so unrelated gameplay RNG remains exact.
		var legacy: Resource = state.rules.progression.mandatory_boss_profile() if mother else ordinary[state._enemy_index(ordinary)]
		if not mother and i >= attackers:
			state._roll_battle_modifier()
			continue
		var profile: Resource = legacy if mother else Factions.enemy(state, faction, i)
		if mother and state.system_number >= faction.mothership_minimum_system and faction.mothership is ShipData and faction.mothership.enemy_rank == 2 and not faction.mothership.resource_path.is_empty():
			profile = faction.mothership
		profile = DeveloperLaunch.enemy(state, profile, i, faction)
		state.encounters.append({"kind": "battle", "enemy": maxi(0, Ships.ENEMIES.find(profile)), "enemy_data": profile,
			"system_number": state.system_number, "modifier": state._roll_battle_modifier(), "title": "Mothership" if mother else profile.ship_name, "completed": false})
	var pois: Array = state.rules.pois.filter(func(poi): return poi.resource_path.get_file().get_basename() != "unstable_wormhole")
	var selected: Array = []
	# Consume exactly the historical eight selection draws, regardless of new count.
	for i in range(mini(8, pois.size())):
		selected.append(pois.pop_at(state.rng.randi_range(0, pois.size()-1)))
	if not state.system_variation.is_empty():
		var local := preload("res://scripts/expedition/system_variation.gd").rng_for(state.seed_used, state.system_number, "poi-selection")
		var count: int = state.system_variation.poi_count
		if count < selected.size(): selected.resize(count)
		# Extra destinations are installations/phenomena, keeping planetary orbit
		# packing feasible without increasing the number of celestial bodies.
		var independent: Array = state.rules.pois.filter(func(poi): return poi.resource_path.get_file().get_basename() not in ["unstable_wormhole", "mining_operation", "gas_giant", "research_station", "quarantined_colony"])
		while selected.size() < count and not independent.is_empty():
			selected.append(independent[local.randi_range(0, independent.size() - 1)])
	if later:
		selected = VariedLayout.select_pois(state, selected)
	if invasion:
		var invasion_model = preload("res://scripts/expedition/starfront_invasion.gd")
		var suitable: Array = selected.filter(func(poi): return invasion_model.suitable(poi))
		for poi in state.rules.pois:
			if suitable.size() >= 2: break
			if not invasion_model.suitable(poi) or poi in selected: continue
			var replacement := selected.find_custom(func(item): return not invasion_model.suitable(item))
			if replacement >= 0: selected[replacement] = poi
			else: selected.append(poi)
			suitable.append(poi)
	var slots: Array = []
	for poi in selected:
		slots.append(state.encounters.size())
		state.encounters.append(_poi(poi))
	if state.rules.trading_outpost != null:
		state.service = {"kind": "service", "poi": state.rules.trading_outpost, "title": state.rules.trading_outpost.title, "completed": false}
		slots.append(state.SERVICE_INDEX)
	state.station_production_purchases = 0
	state.service_revision += 1
	var reserves: Array = []
	var reserve_count: int = 0 if invasion else (clampi(state.rules.defense_tuning.v2_maximum_reinforcements, 0, 3) if v2 else state.rules.defense_tuning.maximum_reinforcements)
	for i in range(reserve_count):
		state._enemy_index(ordinary) # Preserve the historical reserve selection draw.
		var slot: int = attackers + 1 + i
		var profile := DeveloperLaunch.enemy(state, Factions.enemy(state, faction, slot), slot, faction)
		reserves.append(state.encounters.size())
		state.encounters.append({"kind": "battle", "enemy": maxi(0, Ships.ENEMIES.find(profile)), "enemy_data": profile,
			"system_number": state.system_number, "modifier": state._roll_battle_modifier(), "title": profile.ship_name, "completed": false})
	var facing: float = state.rng.randf_range(0, TAU)
	var flank: float = state.rng.randf_range(0.85, 1.05) * (-1.0 if state.rng.randi_range(0, 1) == 0 else 1.0)
	var poi_phase: float = state.rng.randf_range(0.2, 0.5)
	if later:
		var orbit_rng := Variation.rng_for(state.seed_used, state.system_number, "planet-sizes")
		for index in state.SystemLayout.planetary_indices(state.encounters):
			var poi: Resource = state.encounters[index].poi
			state.system_variation.planet_types[str(index)] = state.SystemLayout.PLANETARY[poi.resource_path.get_file().get_basename()]
			state.system_variation.planet_scales[str(index)] = orbit_rng.randf_range(0.85, 1.20)
		if state.system_variation.archetype in ["asymmetric", "crowded", "scattered"]:
			facing = float(state.system_variation.axis) + orbit_rng.randf_range(-0.35, 0.35)
		state.system_variation = Variation.canonical(state.system_variation)
	var initial := range(attackers)
	var placed := false
	if not invasion and v2 and state.system_number >= 3 and state.rules.defense_tuning.procedural_warfare:
		placed = _deploy_warfare(state, faction, initial, reserves, attackers, slots, facing, flank, poi_phase, previous)
	if later and (invasion or not state.rules.defense_tuning.procedural_warfare):
		for attempt in 3:
			state.system_variation.placement_attempt = float(attempt)
			placed = _deploy_defense(state, initial + [attackers], reserves, slots, facing, flank, poi_phase, v2)
			if placed: break
	if not placed:
		if later:
			# The old geometry is the final fallback. Keep the doctrine whenever it fits.
			if not overrides.is_empty():
				print("Starfront environment fallback: no fair deployment in ", state.system_variation.archetype,
					" · seed ", state.seed_used)
			state.system_variation = legacy_environment
			state.layout_expansion = minf(state.rules.system_expansion * opening_spacing, state.SystemLayout.MAX_EXPANSION)
			if not invasion and state.rules.defense_tuning.procedural_warfare:
				placed = _deploy_warfare(state, faction, initial, reserves, attackers, slots, facing, flank, poi_phase, previous)
		if not placed:
			_deploy_defense(state, initial + [attackers], reserves, slots, facing, flank, poi_phase, v2)
	if invasion:
		if state.layout_expansion > 0.0:
			# Only new sectors: optimize chart clearance before invasion
			# reserves, obstacles and environmental records are committed.
			preload("res://scripts/presentation/star_system/chart_placement.gd").rephase(state)
			state.defense.construction_sites = state.defense.Installations.sites(
				state.defense.home, state.defense.anchors, state.encounters, state.layout_expansion)
		state.defense.invasion = preload("res://scripts/expedition/starfront_invasion.gd").new()
		state.defense.invasion.configure(state)
		state.defense.planet_layout_version = 5 if state.layout_expansion > 0.0 else 0
	state.previous_defense_environment = state.system_variation.get("archetype", "")
	if not overrides.is_empty() and state.system_variation.get("version") == 2:
		print("Starfront environment seed=%d system=%d %s / %s / %s / %s / %s" % [state.seed_used,
			state.system_number, Variation.system_title(state.system_variation), Variation.SIZE_CLASSES[int(state.system_variation.size_class)],
			Variation.HOME_REGIONS[int(state.system_variation.home_region)], Variation.STARS[int(state.system_variation.star)][0],
			Warfare.describe(state.defense.military.get("formation", ""))])

# All original draw sites run before the scenario replaces or appends fleet slots.
# Faction, PoI, loot and existing modifier RNG channels keep their previous draws.
static func _deploy_warfare(state: Resource, faction: Resource, legacy_opening: Array,
		legacy_reserves: Array, mother: int, slots: Array, facing: float, flank: float,
		poi_phase: float, previous: String) -> bool:
	var entries: Array = state.encounters.duplicate(true)
	var plan := Warfare.plan(state, faction, previous)
	var preferred: String = plan.formation
	var alternatives := Warfare.FORMATIONS.filter(func(formation):
		return formation != preferred and formation != previous and Warfare.available_formation(formation, state.system_number))
	for formation in [preferred] + alternatives:
		plan.formation = formation
		plan.waves = range(plan.reserves).map(func(ordinal): return Warfare.wave_delay(plan, ordinal))
		state.encounters.assign(entries.duplicate(true))
		var opening := legacy_opening.duplicate()
		var reserves := legacy_reserves.slice(0, plan.reserves)
		var template: Dictionary = entries[legacy_opening[0]]
		while opening.size() < plan.opening:
			opening.append(state.encounters.size())
			state.encounters.append(template.duplicate())
		while reserves.size() < plan.reserves:
			reserves.append(state.encounters.size())
			state.encounters.append(template.duplicate())
		Warfare.roster(state, faction, plan, opening, reserves, mother)
		var later: bool = state.system_variation.get("version") == 2
		for attempt in (3 if later else 1):
			if later:
				state.system_variation.placement_attempt = float(attempt)
				state.system_variation.military_fallback = formation != preferred
			if not _deploy_defense(state, opening + [mother], reserves, slots, facing, flank, poi_phase, true, plan):
				continue
			if not Warfare.place(state, state.defense, plan): continue
			state.system_name += " · " + Warfare.describe(formation)
			if not state.developer_test.is_empty():
				print("Starfront test seed=%d system=%d formation=%s faction=%s" % [state.seed_used, state.system_number, formation, faction.id])
			return true
	state.encounters.assign(entries)
	if not state.developer_test.is_empty():
		print("Starfront test seed=%d system=%d formation=%s rejected by placement" % [state.seed_used, state.system_number, preferred])
	return false


static func _deploy_defense(state: Resource, opening: Array, reserves: Array, slots: Array,
		facing: float, flank: float, poi_phase: float, v2: bool, plan: Dictionary = {}) -> bool:
	state.defense = preload("res://scripts/expedition/defense_state.gd").new()
	state.defense.military = Variation.canonical(plan)
	if state.system_variation.get("version") == 2: state.defense.geometry = state.system_variation
	state.defense.deploy(state.rules.defense_tuning, facing, opening, slots, flank, poi_phase,
		state.layout_expansion, state.SystemLayout.planetary_indices(state.encounters),
		hash("%d:%d:defense-orbits:v1" % [state.seed_used, state.system_number]), v2,
		state.SystemLayout.planetary_radii(state.encounters, state.defense.geometry.get("planet_scales", {})), state.orbit_clearance)
	state.defense.add_reserves(reserves)
	state.defense.encounter_ledger = state.encounters
	if not VariedLayout.apply(state): return false
	state.defense.construction_sites = state.defense.Installations.sites(
		state.defense.home, state.defense.anchors, state.encounters, state.layout_expansion)
	return true


static func _starting_attackers(state: Resource) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:starting-fleet:v2" % [state.seed_used, state.system_number])
	var weights: Vector2 = state.rules.defense_tuning.starting_fleet_weights.max(Vector2.ZERO)
	return 2 if rng.randf() * (weights.x + weights.y) < weights.x else 3
