extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Result = preload("res://scripts/combat/battle_result.gd")
const Cards = preload("res://scripts/cards/card_effects.gd")
const Laser = preload("res://cards/12_laser_burst.tres")
const Visual = preload("res://scripts/presentation/star_system/visual_system.gd")
const DefenseVisual = preload("res://scripts/presentation/star_system/defense_presentation.gd")
const Settings = preload("res://resources/presentation/star_system_settings.tres")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
const Chart = preload("res://scripts/presentation/star_system/chart_labels.gd")
const Clearance = preload("res://scripts/expedition/environment_clearance.gd")
const Environments = preload("res://scripts/prototypes/planetary_environments.gd")
const Licensed = preload("res://scripts/presentation/star_system/licensed_planets.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func fresh(two := true, retries := true) -> State:
	var rules: Resource = Rules.duplicate(true)
	rules.starfront_rules = Rules.starfront_rules.duplicate(true)
	rules.starfront_rules.two_planets_chance = float(two)
	rules.starfront_rules.retries_enabled = retries
	var state := State.new()
	state.start(0, rules, 42, {}, State.SkillProgress.GRID)
	return state


func opening_flagship_balance() -> void:
	var tuned := fresh()
	var rules: Resource = tuned.rules.duplicate(true)
	rules.starfront_rules = tuned.rules.starfront_rules.duplicate(true)
	rules.starfront_rules.opening_mothership_limits = {}
	var original := State.new()
	original.start(0, rules, 42, {}, State.SkillProgress.GRID)
	var index: int = tuned.defense.mothership_index()
	var before: Dictionary = original.encounters[index].enemy_development.duplicate(true)
	var after: Dictionary = tuned.encounters[index].enemy_development.duplicate(true)
	check(after.stats.hull_capacity == 44 and after.stats.shields == 14 and after.stats.materials == 12
		and after.stats.energy == 12 and after.stats.crew == 12 and after.stats.synthesizer == 2
		and after.stats.reactor == 2 and after.stats.quarters == 2, "Opening mothership uses the bounded battle-start stats")
	check(before.stats.hull_capacity > after.stats.hull_capacity and before.stats.shields > after.stats.shields,
		"The tuning reduces the actual flagship durability from the former opening")
	var expected: Dictionary = before.duplicate(true)
	for key in tuned.rules.starfront_rules.opening_mothership_limits:
		expected.stats[key] = mini(expected.stats[key], tuned.rules.starfront_rules.opening_mothership_limits[key])
	check(expected == after, "Flagship card pool, passives, rank, doctrine and RNG-derived choices are unchanged")
	for slot in tuned.encounters.size():
		if slot != index and tuned.encounters[slot].kind == "battle":
			check(tuned.encounters[slot].enemy_development == original.encounters[slot].enemy_development,
				"Regular and reserve enemy development is unchanged")
	check(tuned.defense.invasion.planets.size() == 2 and tuned.can_visit(index), "Two occupied worlds and an immediately available mothership")
	var setup = tuned.preview_battle_setup(index)
	check(setup.enemy_state.hull_capacity == 42 and setup.enemy_state.hull == 42 and setup.enemy_state.shields == 14
		and setup.enemy_state.materials == 11 and setup.enemy_state.energy == 11 and setup.enemy_state.crew == 11,
		"Actual detached combat setup receives the recorded limits followed by the opening reduction")
	check(not setup.environment.has("mothership_advantage"), "No liberation is required to engage the tuned mothership")
	for sector in [tuned, original]:
		var wire := JSON.stringify(Save.encode(sector))
		var loaded := Save.new().decode(JSON.parse_string(wire), tuned.rules) as State
		check(loaded != null and loaded.encounters[index].enemy_development == sector.encounters[index].enemy_development,
			"Saved new and pre-tuning sectors retain their committed flagship stats")

func advance(state: State, seconds: float) -> void:
	var position: Vector3 = state.defense.start
	state._advance_strategy(seconds, position, position, true)

func quiet(state: State) -> void:
	for unit in state.defense.units:
		if not unit.mothership and unit.status == "active":
			state.encounters[unit.encounter].completed = true
			state.defense.neutralize(unit.encounter, false)

func arrive(state: State, index: int) -> void:
	state.update_navigation_position(State.Defense.wire(state.defense.anchors[index]))
	state.arrive_destination(index)


func planet_layout(state: State) -> Dictionary:
	var solar := Clearance.solar_clearance(state.environmental_instances)
	var data := Visual.generate(state.seed_used, state.system_number, [], Settings, state.system_profile,
		state.layout_expansion, state.orbit_clearance, solar)
	DefenseVisual.layout(data, state.defense.snapshot(), State.SystemLayout.planetary_indices(state.encounters),
		state.layout_expansion, state.orbit_clearance, State.SystemLayout.planetary_radii(state.encounters, state.system_variation.get("planet_scales", {})),
		solar, state.system_variation, state.environmental_instances, State.SystemLayout.planetary_types(state.encounters))
	return data


func check_planet_layout(state: State, loaded: State) -> void:
	var data := planet_layout(state)
	check(data == planet_layout(state), "Seed %d reconstructs identical planet appearances and positions" % state.seed_used)
	check(loaded != null and data == planet_layout(loaded), "Seed %d restores the new planet layout from a saved system" % state.seed_used)
	var decorative: Array = data.planets.slice(1).filter(func(body): return body.encounter == -1)
	check(decorative == state.defense.decorative_bodies, "Map and strategic clearance use identical decorative bodies")
	var kinds := {}
	if state.layout_expansion > 0.0:
		check(state.defense.planet_layout_version == 5, "New expanded generation uses the revised spacing policy")
		check(data.planets.size() <= 6, "New sector has at most six planets including Homeworld")
		check(state.orbit_clearance >= 0.80, "New authoritative orbits have wider clearance")
		for a in data.planets:
			for b in data.planets:
				if a.index >= b.index: continue
				check(absf(a.distance - b.distance) >= Visual.planet_extent(a) + Visual.planet_extent(b) + state.orbit_clearance - 0.001, "Every pair of new planet shells has increased clearance")
		check(data.planets.filter(func(body): return body.encounter >= 0).size() == State.SystemLayout.planetary_indices(state.encounters).size(), "All service and liberation worlds are retained")
	for body in data.planets:
		var extent := Visual.planet_extent(body)
		check(body.position.length() - extent >= State.SystemLayout.stellar_clearance(state.system_variation), "Planet surface clears the star")
		check(not state.environmental_instances.any(func(item):
			return item.type == "ASTEROID_FIELD" and Clearance.intersects_sphere(item, body.position, extent)), "Planet surface clears asteroid formations")
		if body.encounter >= 0:
			check(body.position == state.defense.anchors[body.encounter], "Occupied or service planet retains its authoritative anchor")
		elif body.index > 0:
			for other in data.planets:
				if other.index == body.index: continue
				check(absf(body.distance - other.distance) >= extent + Visual.planet_extent(other) + (maxf(state.orbit_clearance, 1.10) if state.defense.planet_layout_version >= 3 else state.orbit_clearance) - 0.001, "Decorative orbital shells remain disjoint")
			check(not kinds.has(body.type), "Decorative planets have distinct material families")
			kinds[body.type] = true

# Exercise real first-run seeds, not a forced storm fixture. Validate the
# user's density/variety request without sacrificing the new orbit clearance.
func opening_generation_variety() -> void:
	var storms := 0
	var clear_labels := 0
	var styles := {}
	var outer := 0
	for seed_value in range(1, 124):
		var state := State.new()
		state.start(seed_value % 6, Rules, seed_value, {}, State.SkillProgress.GRID)
		var data := planet_layout(state)
		var chart_data := data.duplicate(true)
		Chart.name_planets(chart_data,state.seed_used,state.system_number,state.defense.snapshot().invasion)
		var names := {}
		check(state.system_name == data.name and data.name == Names.system_name(state.seed_used,state.system_number),
			"Modern system identity is exactly its sun")
		for body in chart_data.planets:
			if body.index == 0: continue
			check(Names.PLANET_NAMES.has(body.name) and body.name != data.name and not names.has(body.name),
				"Every planet has a unique compact name distinct from the sun")
			names[body.name] = true
			var post := state.planetary_post(body.encounter)
			if not post.is_empty(): check(post.name == body.name,"Persisted invasion name exactly matches chart")
		var chart := preload("res://scripts/presentation/star_system/chart_placement.gd").new(data.name)
		var conflict: float = chart.layout_conflict(data.planets,state.defense.snapshot().invasion,state.defense.stellar_clearance())
		if conflict < 0.001: clear_labels += 1
		if seed_value == 31: check(conflict < 0.001, "Previously clustered Tusizuo has clear authored name corridors")
		if state.environmental_instances.any(func(item): return item.type == "SPACE_STORM"): storms += 1
		styles[state.system_variation.get("archetype", "")] = true
		check(data.planets.size() <= 6 and state.defense.invasion.planets.size() == 2, "Opening variety retains six-planet maximum and both liberation objectives")
		for body in data.planets:
			var extent := Visual.planet_extent(body)
			if body.index > 0 and body.encounter == -1 and body.distance > data.planets[0].distance: outer += 1
			check(body.distance - extent >= State.SystemLayout.stellar_clearance(state.system_variation) - 0.001, "Varied planets remain outside the star")
			check(not state.environmental_instances.any(func(item): return item.type == "ASTEROID_FIELD" and Clearance.intersects_sphere(item, body.position, extent)), "Varied worlds avoid asteroid fields")
			for other in data.planets:
				if body.index >= other.index: continue
				check(absf(body.distance - other.distance) >= extent + Visual.planet_extent(other) + state.orbit_clearance - 0.001, "Varied orbital shells retain the increased clearance")
	check(clear_labels >= 114, "At least 92% of 123 fresh openings clear conservative chart footprints")
	check(storms >= 60 and storms <= 88, "Storms appear in a majority but not all of 123 fresh openings")
	check(styles.size() >= 5 and outer >= 8, "Opening layouts retain diverse archetypes and genuine outer decorative worlds")
	var disabled := Rules.duplicate(true)
	disabled.space_storm_chance = 0.0
	for seed_value in [3, 21, 54]:
		var state := State.new()
		state.start(0, disabled, seed_value, {}, State.SkillProgress.GRID)
		check(not state.environmental_instances.any(func(item): return item.type == "SPACE_STORM"), "Explicit storm disable still wins")
	print("Opening variety: ", storms, "/123 with storms; ", styles.size(), " archetypes; ", outer, " outer decorative worlds; ", clear_labels, "/123 clear chart envelopes")


func _invasion_decoy() -> void:
	var state := fresh()
	var fleet = state.defense
	for unit in fleet.units:
		if not unit.mothership and unit.status == "active" and unit.encounter != 0:
			state.encounters[unit.encounter].completed = true
			fleet.neutralize(unit.encounter, false)
	var at: Vector3 = fleet.start + Vector3.RIGHT * 4.0
	var attacker: Dictionary = fleet.unit_for(0)
	attacker.position = at + Vector3.RIGHT * 2.0
	var home_target: Vector3 = fleet.target_for(attacker)
	fleet.place_decoy(at)
	check(fleet.decoy.affected == [0] and fleet.target_for(attacker) == at, "New invasion decoy redirects a live fighter")
	var loaded := Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
	check(loaded != null and loaded.defense.decoy.affected == [0], "Invasion decoy survives save/load")
	advance(state, 1.5)
	check(fleet.decoy.is_empty() and fleet.target_for(attacker) == home_target and fleet.integrity == 100,
		"Diverted fighter resumes its original homeworld approach without a premature strike")

func _invasion_weather() -> void:
	var a := State.new()
	var b := State.new()
	var config := {"mode": "defense", "stage": 5, "rank": -1, "environment": "unstable"}
	a.start(0, Rules, 214, config)
	b.start(0, Rules, 214, config)
	advance(a, 18.75)
	for step in range(150): advance(b, 0.125)
	var live := State.TemporalRift.active_all(a.environmental_instances)
	var split := State.TemporalRift.active_all(b.environmental_instances)
	var schedule_a: Dictionary = a.rifts.snapshot()
	var schedule_b: Dictionary = b.rifts.snapshot()
	check(is_equal_approx(schedule_a.remaining, schedule_b.remaining), "Weather clock is partition-independent")
	schedule_a.remaining = schedule_b.remaining
	check(schedule_a == schedule_b and a.defense.integrity == b.defense.integrity,
		"Invasion weather scheduler and homeworld damage agree across time partitions")
	check(live.size() == split.size() and not live.is_empty(), "Moving invasion routes produce a live rift")
	for i in mini(live.size(), split.size()):
		var record: Dictionary = live[i].duplicate(true)
		# Fractional spans can produce a sub-picosecond floating-point difference.
		check(is_equal_approx(record.simulation.remaining, split[i].simulation.remaining), "Rift lifetime is partition-independent")
		record.simulation.remaining = split[i].simulation.remaining
		check(record == split[i], "Rift geometry, ID and RNG-derived attributes are partition-independent")
	var loaded := Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(a))), Rules)
	check(loaded != null and State.TemporalRift.active_all(loaded.environmental_instances).size() == live.size(),
		"Live invasion weather survives save/load")

func liberated_service() -> void:
	var state := fresh()
	quiet(state)
	var index := int(state.defense.invasion.planets.keys()[0])
	arrive(state,index)
	var before := Save.encode(state)
	check(state.planet_occupied(index) and not state.resolve_approach(index,0,0.0) and Save.encode(state)==before,
		"Occupied planet cannot resolve the concealed service, with no committed changes")
	for post in state.defense.invasion.planets.values():
		post.missile=100.0
		post.fighter=100.0
	state.active_battle=index
	check(state.record_planetary_result(index,true), "Existing assault transaction liberates the site")
	# The fixture's normal bonus is an upgrade; finish the real reward
	# flow before visiting another destination. Never bypass that gate.
	if state.pending_choice == "upgrade":
		check(not state.resolve_approach(index,0,0.0), "Pending liberation upgrade must be resolved first")
		check(state.choose_upgrade(state.upgrade_candidates()[0].identity_key()), "Choose the actual liberation reward")
	check(state.pending_choice.is_empty(), "Liberation reward selection finishes before site redemption")
	check(not state.planet_occupied(index) and not state.encounters[index].completed and not state.can_assault(index),
		"Liberation reveals an unspent ordinary service but cannot repeat the assault")
	check(state.resolve_approach(index,0,0.0) and state.encounters[index].completed,
		"Underlying service becomes redeemable using the existing approach transaction")
	var settled := Save.encode(state)
	check(not state.resolve_approach(index,0,0.0) and Save.encode(state)==settled,
		"Liberated site cannot award its service twice")
	var loaded := Save.new().decode(settled,state.rules) as State
	check(loaded != null and loaded.planetary_post(index).liberated and loaded.encounters[index].completed,
		"Liberated and redeemed service preserves both ledgers after save/load")


func historical_planet_names() -> void:
	var state := fresh()
	var original := Save.encode(state)
	var old_data: Dictionary = JSON.parse_string(JSON.stringify(original))
	old_data.system_name = "Starfront 1"
	var sun := Names.system_name(state.seed_used,state.system_number)
	for key in old_data.defense.invasion.planets:
		old_data.defense.invasion.planets[key].name = "%s %s" % [sun,key]
	var old := Save.new().decode(old_data,state.rules) as State
	check(old != null,"Historical named sector still loads")
	if old == null: return
	check(old.system_name == "Starfront 1","Historical save preserves its committed system name")
	for key in old.defense.invasion.planets:
		check(old.planetary_post(int(key)).name == "%s %s" % [sun,key],"Historical save preserves its committed invasion name")
	var wire := JSON.stringify(Save.encode(old))
	var chart_data := planet_layout(old)
	Chart.name_planets(chart_data,old.seed_used,old.system_number,old.defense.snapshot().invasion)
	var worlds: Array = chart_data.planets.filter(func(body): return body.index != 0)
	worlds.sort_custom(func(a,b): return int(a.index) < int(b.index) if is_equal_approx(float(a.distance),float(b.distance)) else float(a.distance) < float(b.distance))
	for i in worlds.size():
		check(worlds[i].name == "%s %s" % [sun.to_upper(),Chart.roman_number(i+1)],"Historical chart keeps its original Roman naming")
	check(JSON.stringify(Save.encode(old)) == wire,"Reading legacy chart names never changes saved name, IDs or strategic data")


func ground_formation_independence() -> void:
	var model_type = preload("res://scripts/prototypes/planetary_lanes.gd")
	for ship_index in State.Ships.PLAYERS.size():
		var state := State.new()
		state.start(ship_index, Rules, 42, {}, State.SkillProgress.GRID)
		var ship: Resource = state.ship()
		state.hull = maxi(1, state.hull_capacity() / 2)
		state.add_modifiers({"shields": 12, "energy": 7})
		state.add_modifiers({"shields": -3})
		state.arsenal.shields = 10
		var expected := State.BattleSetup.new()
		state.configure_player_start(expected)
		var before := expected.player_state.snapshot()
		var values := state.planetary_start_values()
		var model = model_type.new()
		root.add_child(model)
		model.configure(ship, State.Ships.ENEMIES[0], state.player_pool(), 42, values, state.acquired_draw_weights())
		for lane in model.lanes:
			check(lane.player.hull == 36 and lane.player.hull_capacity == 36 and lane.player.shields == 8,
				"Ship %d: orbital Hull and Shield preparation do not alter ground formation durability" % ship_index)
		var opening_wallet: Dictionary = before.duplicate(true)
		preload("res://scripts/match_rules.gd").income(opening_wallet)
		for key in model_type.GLOBAL_KEYS:
			check(model.shared.player[key] == opening_wallet[key], "Ground commander retains current ship resource/production: " + key)
		model.free()
		check(state.modifier_value("energy") == 0 and state.modifier_value("shields") == 9 and state.arsenal.shields == 10,
			"Ground entry spends resource preparation once but preserves positive/negative orbital Shield preparation")
		state = Save.new().decode(Save.encode(state), state.rules)
		check(state != null and state.modifier_value("shields") == 9 and state.arsenal.shields == 10,
			"Unspent orbital Shield preparation survives save/Continue")
		if state == null: continue
		var mothership: int = state.defense.mothership_index()
		state.defense.contact = mothership
		var setup = state.prepare_battle(mothership)
		check(setup != null and setup.player_state.shields == before.shields,
			"Next space battle receives the retained orbital Shield preparation")
		check(state.modifier_value("shields") == 0 and state.arsenal.shields == 0,
			"Space battle consumes orbital Shield preparation once")


func full_clear_reward() -> void:
	# Paired sectors have identical strategic state and bonus RNG. Only the
	# number of secured roads changes, with the same single assault time cost.
	for weights in [Vector4(0,0,1,0), Vector4(1,0,0,0), Vector4(0,1,0,0), Vector4(0,0,0,1)]:
		var pair: Array[State] = []
		var gains: Array[int] = []
		var healing: Array[int] = []
		for count in [2,3]:
			var state := fresh()
			var invasion = state.defense.invasion
			invasion.rules = invasion.rules.duplicate()
			invasion.rules.bonus_weights = weights
			# Keep the normal strategic clock and prevent random contact during
			# this exact reward/persistence fixture.
			quiet(state)
			var index := int(invasion.planets.keys()[0])
			arrive(state, index)
			state.hull = 1
			var before_hull := state.hull
			var before_salvage := state.salvage
			var before_upgrades := state.skills.upgrades
			var before_points := state.skills.unspent
			var report := {}
			state.active_battle = index
			check(state.record_planetary_result(index, true, count, report), "Secured %d lanes commits a victory" % count)
			check(state.skills.upgrades == before_upgrades + int(count == 3), "Only a full clear grants one banked card upgrade")
			check(state.last_outcome.contains("Full liberation") == (count == 3), "Receipt distinguishes full liberation")
			check(report.salvage == state.salvage - before_salvage and report.hull == state.hull - before_hull
				and report.skill_points == state.skills.unspent - before_points
				and report.card_upgrades == state.skills.upgrades - before_upgrades
				and report.full_clear == (count == 3)
				and report.card_selection == (state.pending_choice == "card")
				and report.immediate_upgrade == (state.pending_choice == "upgrade"),
				"Presentation receives exact committed gains and choice, never parsed sentences")
			gains.append(state.salvage - before_salvage)
			healing.append(state.hull - before_hull)
			var snapshot := Save.encode(state)
			check(not state.record_planetary_result(index, true, count) and Save.encode(state) == snapshot, "No repeated full-clear payment or strategic time")
			var loaded: State = Save.new().decode(JSON.parse_string(JSON.stringify(snapshot)), state.rules)
			check(loaded != null and loaded.skills.upgrades == state.skills.upgrades and loaded.pending_choice == state.pending_choice
				and loaded.salvage == state.salvage, "Continue preserves the extra entitlement and weighted pending reward")
			if loaded != null:
				if loaded.pending_choice == "card": check(loaded.choose_card(0), "Pending card choice survives full-clear grant")
				elif loaded.pending_choice == "upgrade": check(loaded.choose_upgrade(loaded.upgrade_candidates()[0].identity_key()), "Pending ordinary upgrade survives full-clear grant")
				if count == 3:
					check(loaded.spend_card_upgrade(loaded.upgrade_candidates()[0].identity_key())
						and loaded.skills.upgrades == before_upgrades, "Extra entitlement can be spent exactly once")
			pair.append(state)
		var ordinary: int = State.Ships.ENEMIES[int(pair[0].planetary_post(pair[0].navigation_origin).deck)].destruction_salvage_reward + maxi(0, pair[0].defense.tuning.victory_salvage_bonus.x)
		var ruleset: Resource = pair[0].defense.invasion.rules
		var expected := roundi(pair[0].opening_salvage(ordinary * ruleset.liberation_salvage_multiplier, pair[0].command_collapse(pair[0].navigation_origin)) * 1.30)
		if weights.z > 0.0:
			expected += roundi(pair[0].opening_salvage(ordinary * ruleset.additional_salvage_multiplier, pair[0].defense.invasion.collapsed(pair[0].defense)) * 1.30)
		check(gains[1] == expected and gains[1] > gains[0], "Full clear scales actual salvage including a salvage bonus")
		if weights.x > 0.0:
			check(healing[1] == mini(pair[0].hull_capacity() - 1, roundi(pair[0].hull_capacity() * ruleset.restoration_fraction * 1.30)), "Full clear scales actual repair with normal hull cap")
		var normal_clock: Dictionary = pair[0].defense.invasion.snapshot()
		var full_clock: Dictionary = pair[1].defense.invasion.snapshot()
		for key in normal_clock.planets:
			normal_clock.planets[key].erase("reward")
			full_clock.planets[key].erase("reward")
		check(normal_clock == full_clock, "Full clear changes rewards, not committed strategic time or RNG")

	# Old non-grid expeditions still restore their pending card offer and
	# collect their extra upgrade after the offer, without a new save field.
	var legacy_rules: Resource = Rules.duplicate(true)
	var legacy := State.new()
	legacy.start(0, legacy_rules, 42, {}, State.SkillProgress.LEGACY)
	legacy.defense.invasion.rules = legacy.defense.invasion.rules.duplicate()
	legacy.defense.invasion.rules.bonus_weights = Vector4(0,0,0,1)
	var index := int(legacy.defense.invasion.planets.keys()[0])
	arrive(legacy, index)
	legacy.active_battle = index
	check(legacy.record_planetary_result(index, true, 3) and legacy.pending_choice == "card" and legacy.upgrades_remaining == 1,
		"Legacy full clear queues one upgrade behind ordinary card selection")
	var restored: State = Save.new().decode(Save.encode(legacy), legacy.rules)
	check(restored != null and restored.pending_choice == "card" and restored.upgrades_remaining == 1,
		"Legacy pending extra upgrade is preserved by existing save codec")
	if restored != null:
		check(restored.choose_card(0) and restored.pending_choice == "upgrade" and restored.upgrades_remaining == 1,
			"Legacy card selection resumes the queued full-clear upgrade")
		check(restored.choose_upgrade(restored.upgrade_candidates()[0].identity_key()) and restored.pending_choice.is_empty(),
			"Legacy full-clear upgrade settles once")
	legacy = State.new()
	legacy.start(0, legacy_rules, 42, {}, State.SkillProgress.LEGACY)
	legacy.defense.invasion.rules = legacy.defense.invasion.rules.duplicate()
	legacy.defense.invasion.rules.bonus_weights = Vector4(0,1,0,0)
	index = int(legacy.defense.invasion.planets.keys()[0])
	arrive(legacy, index)
	legacy.active_battle = index
	check(legacy.record_planetary_result(index, true, 3) and legacy.pending_choice == "upgrade" and legacy.upgrades_remaining == 2,
		"Legacy ordinary upgrade and extra upgrade stack without losing either")
	restored = Save.new().decode(Save.encode(legacy), legacy.rules)
	check(restored != null and restored.upgrades_remaining == 2, "Legacy two-upgrade event survives Continue")
	if restored != null:
		var first: String = restored.upgrade_candidates()[0].identity_key()
		check(restored.choose_upgrade(first) and restored.upgrades_remaining == 1 and not restored.choose_upgrade(first),
			"Existing per-event identity upgrade constraint remains intact")
		check(restored.choose_upgrade(restored.upgrade_candidates()[0].identity_key()) and restored.pending_choice.is_empty(),
			"Second eligible legacy upgrade completes the reward")


func biome_mapping() -> void:
	var classes := ["frozen", "desert", "volcanic", "terrestrial", "barren", "terrestrial"]
	for theme in range(classes.size()):
		check(Environments.chart_theme(classes[theme], theme == 5, "", theme) == theme,
			"Public procedural fallback retains each of the six authored landfall themes")
	for kind in Licensed.FAMILIES:
		if kind == "gas_giant": continue
		for skin in Licensed.FAMILIES[kind]:
			check(Environments.SURFACE_THEMES.has(skin), "Every supported solid exterior has a ground mapping: " + skin)
	check(Environments.chart_theme("terrestrial", true, "eyeball", 5) == 0
		and Environments.chart_theme("terrestrial", true, "swamp", 5) == 3
		and Environments.chart_theme("volcanic", false, "irradiated", 2) == 4
		and Environments.chart_theme("barren", false, "red", 4) == 1
		and Environments.chart_theme("terrestrial", false, "coral", 3) == 5,
		"Visible solid texture overrides its broad orbital family with the closest existing biome")


func liberation_receipt_variants() -> void:
	var Prefs = preload("res://scripts/ui/menu_preferences.gd")
	var Receipt = preload("res://scripts/ui/liberation_receipt.gd")
	var previous_motion: int = Prefs.ui_motion()
	var previous_skip: bool = Prefs.skip_cinematics()
	Prefs.set_skip_cinematics(false)
	Prefs.set_ui_motion(2)
	for won in [true, false]:
		var state := fresh()
		quiet(state)
		var invasion = state.defense.invasion
		invasion.rules = invasion.rules.duplicate()
		invasion.rules.bonus_weights = Vector4(0,0,0,1)
		var index := int(invasion.planets.keys()[0])
		arrive(state, index)
		state.active_battle = index
		var report: Dictionary = {}
		check(state.record_planetary_result(index, won, 3 if won else 1, report), "Real full-clear or defeat result commits")
		report["mothership_warning"] = true
		var before := Save.encode(state)
		var receipt = Receipt.new()
		root.add_child(receipt)
		receipt.present_liberation(report, "Proxima Centauri", ["secured", "secured", "secured"] if won else ["lost", "secured", "lost"],
			null, 42, null, func(): pass, func(): pass)
		await process_frame
		check(receipt.warning.text == "MOTHERSHIP ADVANCING ON HOMEWORLD", "Critical warning visible independently of rewards")
		check(receipt._revealing and receipt.reveal_motion != null, "Cinematic motion starts a bounded result reveal")
		receipt._finish_reveal()
		check(not receipt._revealing and receipt.quantity_labels[0].text == Receipt._number(report.salvage if won else report.hull),
			"Skipping the reveal immediately settles actual quantities")
		check(receipt.result_data == report and Save.encode(state) == before, "Presentation never mutates the committed transaction")
		if won:
			check(receipt.bonus_label.text.contains("+30% REWARDS") and receipt.lane_labels[5].text == "SECURED"
				and receipt.reward_names.any(func(item): return item.text == "CARD CHOICE")
				and receipt.reward_names.any(func(item): return item.text == "CARD UPGRADES"),
				"Full-clear bonus, extra upgrade and actual card selection are distinct")
		else:
			check(not is_instance_valid(receipt.bonus_label) and receipt.consequence.text == "PLANET REMAINS OCCUPIED"
				and receipt.reward_names.size() == 1 and receipt.reward_names[0].text == "SHIP HULL LOST"
				and receipt.lane_labels[1].text == "LOST" and receipt.lane_labels[3].text == "SECURED",
				"Defeat shows only actual hull loss and correctly distinguishes lost lanes")
		var old_size := root.size
		for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
			root.size = dimensions
			for frame in 5: await process_frame
			check(root.get_visible_rect().encloses(receipt.panel.get_global_rect())
				and receipt.panel.get_global_rect().encloses(receipt.actions[0].get_global_rect()),
				"Full/defeat receipt and Continue fit " + str(dimensions))
			var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(receipt)
			check(receipt.actions[0].size.y * metrics.scale >= 39.0, "Full/defeat Continue remains touch-sized")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("res://.godot/testlogs/liberation-%s-%dx%d-%s.png" %
					["full" if won else "defeat", dimensions.x, dimensions.y, RenderingServer.get_current_rendering_method()])
		root.size = old_size
		receipt.queue_free()
		await process_frame
	Prefs.set_ui_motion(0)
	var static_receipt = Receipt.new()
	root.add_child(static_receipt)
	static_receipt.present_liberation({"won": true, "full_clear": false, "secured": 2, "salvage": 14, "hull": 0,
		"skill_points": 2, "card_upgrades": 0, "immediate_upgrade": false, "card_selection": false, "mothership_warning": false},
		"Test world", ["secured", "", "secured"], null, 42, null, func(): pass, func(): pass)
	check(static_receipt.reveal_motion == null and static_receipt.quantity_labels[0].text == "+14"
		and not static_receipt.portrait.is_processing(), "Reduced Motion shows settled rewards and a static world")
	static_receipt.queue_free()
	await process_frame
	Prefs.set_ui_motion(previous_motion)
	Prefs.set_skip_cinematics(previous_skip)


func run() -> void:
	biome_mapping()
	full_clear_reward()
	await liberation_receipt_variants()
	ground_formation_independence()
	historical_planet_names()
	opening_generation_variety()
	liberated_service()
	opening_flagship_balance()
	_invasion_decoy()
	_invasion_weather()
	for two in [false, true]:
		var state := fresh(two)
		var fleet = state.defense
		var invasion = fleet.invasion
		check(invasion != null and invasion.planets.size() == (2 if two else 1), "Configured number of occupied planets")
		check(fleet.revealed and fleet.available(fleet.unit_for(fleet.mothership_index())) and fleet.active_attackers() == 3, "Three fighters and visible mothership at start")
		check(fleet.snapshot() == fresh(two).defense.snapshot(), "Seed controls occupation, deck, environment and schedules")
		var wire := JSON.stringify(Save.encode(state))
		var loaded: Resource = Save.new().decode(JSON.parse_string(wire), state.rules)
		check(loaded != null, "New invasion roundtrips through expedition codec")
		if loaded != null:
			check(JSON.stringify(Save.encode(loaded)) == wire, "Planet assignments, numeric types and clocks roundtrip exactly")
		if not two:
			var historical: Dictionary = JSON.parse_string(wire)
			historical.defense.erase("planet_layout_version")
			var legacy_one := Save.new().decode(historical, Rules) as State
			check(legacy_one != null and legacy_one.defense.invasion.planets.size() == 1 and legacy_one.defense.planet_layout_version == 0,
				"An existing single-occupation save remains valid under the new shipping default")

	for seed_value in range(1, 41) + [178]:
		var varied := State.new()
		varied.start(0, Rules, seed_value)
		var loaded := Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(varied))), Rules) as State
		check(varied.defense.invasion.planets.size() == 2 and loaded != null, "Seed %d generates exactly two occupied worlds in a saveable sector" % seed_value)
		check_planet_layout(varied, loaded)
		if seed_value in [26, 31, 35]:
			var twin := State.new()
			twin.start(0, Rules, seed_value)
			check(twin.defense.anchors == varied.defense.anchors and twin.environmental_instances == varied.environmental_instances
				and planet_layout(twin) == planet_layout(varied) and twin.rng.state == varied.rng.state,
				"Independent runs reproduce the same planet and environment generation")
			var legacy: Dictionary = JSON.parse_string(JSON.stringify(Save.encode(varied)))
			legacy.defense.erase("planet_layout_version")
			var old := Save.new().decode(legacy, Rules) as State
			check(old != null and old.defense.planet_layout_version == 0 and not old.defense.snapshot().has("planet_layout_version"), "Legacy system retains its original layout version")
			if old != null:
				check(old.defense.anchors == varied.defense.anchors and planet_layout(old).planets.all(func(body): return not body.has("starfront_variant")), "Legacy system retains saved anchors and previous planet presentation")
	for fixture in [[4, 104], [5, 38], [5, 67]]:
		var compact := State.new()
		compact.start(fixture[1] % 6, Rules, fixture[1], {"mode": "defense", "stage": fixture[0], "rank": -1})
		var bounds := State.SystemLayout.bounds(compact.layout_expansion)
		check(compact.defense.units.all(func(unit): return bounds.has_point(Vector2(unit.position.x, unit.position.z))), "Compact weather fleet remains in navigable bounds")
		var wire := JSON.stringify(Save.encode(compact))
		var decoded := Save.new().decode(JSON.parse_string(wire), Rules)
		check(decoded != null and JSON.stringify(Save.encode(decoded)) == wire, "Compact weather sector roundtrips exactly")
		if decoded != null: check_planet_layout(compact, decoded as State)
	var state := fresh()
	var fleet = state.defense
	var invasion = fleet.invasion
	quiet(state)
	var index := int(invasion.planets.keys()[0])
	var post: Dictionary = invasion.planet(index)
	post.missile = 1.0
	post.fighter = 2.0
	for key in invasion.planets:
		if int(key) == index: continue
		invasion.planets[key].missile = 100.0
		invasion.planets[key].fighter = 100.0
	advance(state, 2.1)
	check(fleet.missiles.active.size() == 1 and fleet.active_attackers() == 1, "Planet launches a missile and fighter independently")
	check(Save.new().decode(Save.encode(state), state.rules) != null, "In-flight missiles and deployed fighter survive save/load")
	var launched: int = int(post.fighters[0])
	var missile_id: int = int(fleet.missiles.active.keys()[0])
	arrive(state, index)
	check(state.can_assault(index), "Planet is accessible on arrival")
	var before_salvage := state.salvage
	# Isolate ownership settlement from natural arrival during the configured five-second return.
	# The remaining scenarios exercise the default strategic time cost.
	var assault_time: float = invasion.rules.assault_seconds
	invasion.rules.assault_seconds = 0.1
	state.active_battle = index
	check(state.record_planetary_result(index, true), "Successful assault resolves existing expedition transaction")
	check(post.liberated and not state.can_assault(index) and state.salvage >= before_salvage + state.rules.destruction_salvage * 3, "Ownership and liberation reward committed")
	check(not state.record_planetary_result(index, true), "Duplicate result rejected")
	check(fleet.unit_for(launched).status == "active" and fleet.missiles.active.has(missile_id), "Already launched entities survive liberation")
	invasion.rules.assault_seconds = assault_time
	var missile_next: int = fleet.missiles.next_id
	post.missile = 0.0
	post.fighter = 0.0
	advance(state, 5)
	check(fleet.missiles.next_id == missile_next and fleet.unit_for(int(post.fighters[1])).status == "reserve", "Liberated source stops both launch types even when due")
	var second := int(invasion.planets.keys()[1])
	state.pending_choice = ""
	arrive(state, second)
	state.active_battle = second
	var before_hull := state.hull
	check(state.record_planetary_result(second, false), "Assault defeat returns to strategy")
	check(state.hull == before_hull - roundi(state.hull_capacity() * 0.15) and not state.run_ended, "Defeat applies ship hull penalty")
	check(not state.can_assault(second) and invasion.planet(second).cooldown == 10.0, "Retry cooldown begins after assault time")
	var restored := Save.new().decode(Save.encode(state), state.rules)
	check(restored != null, "Failed encounter saves")
	if restored != null:
		check(restored.defense.invasion.planet(second).cooldown == 10.0, "Retry cooldown survives save/load")
	advance(state, 4)
	check(is_equal_approx(invasion.planet(second).cooldown, 6.0), "Cooldown advances in strategic seconds")
	advance(state, 6)
	check(state.can_assault(second), "Cooldown expires")
	state.active_battle = second
	check(state.record_planetary_result(second, true), "Retry can liberate same environment")
	check(invasion.all_liberated() and fleet.mothership_advancing, "Full liberation triggers permanent mothership advance")
	var superior := Save.new().decode(Save.encode(state), state.rules)
	check(superior != null and superior.defense.invasion.all_liberated() and superior.defense.mothership_advancing, "Liberated ownership and advancement survive save/load")
	var mother: int = fleet.mothership_index()
	var env := state.battle_environment(mother)
	check(env.get("mothership_advantage", "") == "orbital_superiority:0.3:", "Mothership receives exclusive damage bonus")
	check(not state.battle_environment(0).has("mothership_advantage"), "Ordinary ships do not receive bonus")
	var actor := state.planetary_start_values()
	actor.energy = 100
	var target := state.planetary_start_values()
	target.hull = 100
	target.hull_capacity = 100
	target.shields = 10
	var plain := target.duplicate(true)
	var boosted := target.duplicate(true)
	Cards.play(Laser, actor.duplicate(true), plain, null, false)
	Cards.play(Laser, actor.duplicate(true), boosted, null, false, {}, -1, null, env.mothership_advantage)
	check(plain.shields == 4 and boosted.shields == 2, "Existing resolver applies +30% and rounds once")

	state = fresh(false, false)
	fleet = state.defense
	invasion = fleet.invasion
	quiet(state)
	index = int(invasion.planets.keys()[0])
	arrive(state, index)
	state.active_battle = index
	state.record_planetary_result(index, false)
	advance(state, 10)
	check(not state.can_assault(index), "Retry-disabled planet remains occupied")
	check(not invasion.planet(index).liberated, "Defeat preserves ownership")
	state.salvage = 50
	state.hull -= 2
	state.navigation_origin = state.SERVICE_INDEX
	var before_service: Dictionary = invasion.snapshot()
	check(state.purchase_service(0, state.service_revision, 1) and invasion.snapshot() == before_service, "Actual station purchase pauses strategic time")
	var locked_state := Save.new().decode(Save.encode(state), Rules)
	check(locked_state != null and not locked_state.defense.invasion.can_assault(index), "Retry-disabled eligibility persists independently of later configuration")

	state = fresh()
	fleet = state.defense
	invasion = fleet.invasion
	mother = fleet.mothership_index()
	fleet.contact = mother
	check(state.can_engage(mother) and state.prepare_battle(mother) != null, "Mothership may be engaged immediately")
	state.active_battle = -1
	fleet.contact = -1
	for unit in fleet.units:
		if not unit.mothership and unit.status == "active":
			state.encounters[unit.encounter].completed = true
			fleet.neutralize(unit.encounter)
	var source: Dictionary = invasion.planets.values()[0]
	for ordinal in range(3):
		source.fighter = 0.0
		advance(state, 0.01)
		var spawned: int = int(source.fighters[0])
		state.encounters[spawned].completed = true
		fleet.neutralize(spawned)
		if ordinal == 1: check(invasion.defeats == 5 and not fleet.mothership_advancing, "Five ship defeats do not trigger advancement")
	check(invasion.defeats == 6 and fleet.mothership_advancing and invasion.warning_pending, "Six ship defeats trigger advancement")
	fleet.unit_for(mother).position = fleet.target_for(fleet.unit_for(mother))
	var integrity: int = fleet.integrity
	advance(state, 0.1)
	check(fleet.integrity == integrity - 15 and not fleet.failed(), "Mothership strikes immediately and remains interceptable")
	advance(state, 5.0)
	check(fleet.integrity == integrity - 30, "Stationed mothership inflicts periodic damage")
	fleet.integrity = 10
	advance(state, 5)
	check(state.run_ended and fleet.failed() and not fleet.complete, "Homeworld destruction is a terminal failure")

	state = fresh(false)
	fleet = state.defense
	quiet(state)
	invasion = fleet.invasion
	var source_post: Dictionary = invasion.planets.values()[0]
	source_post.missile = 100.0
	source_post.fighter = 100.0
	fleet.missiles.launch_from(fleet.home - Vector3.RIGHT, fleet)
	advance(state, 1.0)
	check(fleet.integrity == 95, "Missile impact inflicts five percent damage")
	var stationed: Dictionary = fleet.unit_for(int(source_post.fighters[0]))
	stationed.status = "active"
	stationed.spawned = true
	stationed.position = fleet.target_for(stationed)
	state.encounters[stationed.encounter].completed = false
	var defeats_before: int = invasion.defeats
	var salvage_before: int = state.salvage
	advance(state, 0.1)
	check(fleet.integrity == 87 and stationed.status == "arrived" and not fleet.available(stationed), "Fighter strikes immediately and disappears")
	check(state.encounters[stationed.encounter].completed and invasion.defeats == defeats_before and state.salvage == salvage_before, "Homeworld defense grants no player victory or salvage")
	advance(state, 10.1)
	check(fleet.integrity == 87, "Destroyed fighter cannot strike twice")
	check(Save.new().decode(Save.encode(state), state.rules) != null, "Fighter impact survives save/load")
	source_post.fighter = 0.0
	advance(state, 0.01)
	check(stationed.status == "active" and not state.encounters[stationed.encounter].completed, "Occupied planet can replace a destroyed fighter")
	check(is_equal_approx(invasion.speed(fleet, stationed), 1.4) and is_equal_approx(fleet.missiles.speed(fleet.tuning, invasion), 2.1), "Calibrated fighter and missile speeds")

	state = fresh()
	fleet = state.defense
	var before_defeats: int = fleet.invasion.defeats
	fleet.missiles.launch_from(fleet.start, fleet)
	fleet.missiles.pending = int(fleet.missiles.active.keys()[0])
	check(state.resolve_missile(fleet.missiles.pending, "direct") and fleet.invasion.defeats == before_defeats, "Missile interception does not count as a ship defeat")
	mother = fleet.mothership_index()
	fleet.contact = mother
	state.prepare_battle(mother)
	var result := Result.new()
	result.encounter_index = mother
	result.system_number = state.system_number
	result.result_id = 10000
	result.winner = "player"
	result.player_hull = state.hull
	result.battles_won = state.battles_won + 1
	check(state.record_battle(result) and fleet.mothership_destroyed() and not fleet.complete and not fleet.failed() and not fleet.invasion.all_liberated(), "Early mothership defeat stops production but leaves deployed forces active")
	check(not result.salvage_rewards.has("standard") and not result.salvage_rewards.has("victory") and not result.salvage_rewards.has("engineering") and result.skill_points == 0 and state.pending_choice.is_empty(), "Mothership does not grant ordinary battle loot")
	check(fleet.tuning.turret_salvage_cost == 24, "Purchased turret price is calibrated to 24 Salvage")

	state = fresh(false)
	fleet = state.defense
	invasion = fleet.invasion
	index = int(invasion.planets.keys()[0])
	arrive(state, index)
	var disk := Save.new()
	disk.path = "res://.godot/starfront-liberation-marker.json"
	disk.clear_run()
	var marker := {"index": index, "seed": invasion.planet(index).seed, "planetary": true}
	check(disk.save_run(state, marker), "Planetary entry checkpoint writes through the existing save store")
	var checkpoint := disk.load_run()
	check(not checkpoint.is_empty() and checkpoint.battle.planetary and int(checkpoint.battle.index) == index, "Planetary entry marker restores from disk")
	disk.clear_run()
	root.content_scale_size = Vector2i(1608, 720)
	root.size = Vector2i(1608, 720)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state": state, "battle": {}}
	root.add_child(host)
	await process_frame
	# Seed 42's occupied world is temperate. The licensed terrestrial family
	# includes a visibly coral/pink variant, whose local landfall is alien.
	# Public CI exercises the identical metadata contract without distributing
	# the private JPEG. An installed pack exercises the actual material as well.
	var planet_model: Node3D = host.star_map.objects[index]
	var original_environment := int(invasion.planet(index).environment)
	check(original_environment == 3, "Landfall fixture retains its saved temperate environment")
	var prior_skin := str(planet_model.get_meta("licensed_skin", ""))
	if prior_skin.is_empty():
		check(host.star_map.planet_assault_theme(index, original_environment) == original_environment,
			"Missing private surface uses the saved procedural class")
	else:
		check(host.star_map.planet_assault_theme(index, original_environment) == Environments.chart_theme("terrestrial", false, prior_skin, original_environment),
			"The actual seeded private exterior selects the matching landfall")
	var coral := Licensed.surface("terrestrial", "coral", false)
	if coral != null: planet_model.get_node("Surface").material_override = coral
	planet_model.set_meta("licensed_skin", "coral")
	check(host.star_map.planet_assault_theme(index, original_environment) == 5,
		"Actual occupied chart surface metadata selects alien landfall instead of saved temperate")
	var halo = host.star_map.objects[index].get_node_or_null("OccupationHalo")
	check(halo != null and halo.material_override is ShaderMaterial and halo.material_override.get_shader_parameter("ring_color") == Color("ff6978"), "Occupied strategic planet has a red halo")
	check(not host.screen.overview_hud.pressure_bar.visible, "Invasion HUD removes the pressure meter")
	var first_fighter: int = int(invasion.planet(index).fighters[0])
	check(not host.star_map.objects[first_fighter].visible, "Undeployed fighter starts hidden on the map")
	invasion.planet(index).fighter = 0.0
	advance(state, 0.01)
	check(host.star_map.objects[first_fighter].visible and not host.star_map.markers[first_fighter].disabled,
		"Planetary fighter launch becomes a visible, interactable map contact")

	host.show_poi(index)
	check(host.header.visible and host.header.title.text == host.star_map.planet_display_name(index, invasion.planet(index).name),
		"Occupied dossier identifies the world in its visible header")
	for frame in range(6): await process_frame
	check(is_instance_valid(host.screen.poi_miniature) and is_instance_valid(host.screen.dossier_backdrop),
		"Occupied world opens the same cinematic dossier as other sites")
	var globe: Node3D = host.screen.poi_miniature.model
	var globe_rotation := globe.rotation
	host.screen.poi_miniature._motion_changed(1)
	host.screen.poi_miniature._process(1.0)
	check(globe.rotation.is_equal_approx(globe_rotation) and not host.screen.poi_miniature.is_processing(),
		"Occupied globe stays fixed beneath the assault schematic even with motion enabled")
	check(host.return_button.text == "Cancel" and host.view.find_children("*", "Button", true, false).any(
		func(button): return button.text == "Engage Liberation" and not button.disabled),
		"Liberation offers only the existing assault and cancel intents")
	var mission_labels: Array = host.view.find_children("*", "Label", true, false)
	check(mission_labels.any(func(label): return label.text == "Landfall · Alien badlands"),
		"Liberation briefing describes the visible surface's landfall rather than the old ledger theme")
	var objective: Label = host.view.find_child("LiberationObjective", true, false)
	var bonus: Label = host.view.find_child("FullVictoryBonus", true, false)
	var full_details: Label = host.view.find_child("FullVictoryDetails", true, false)
	check(is_instance_valid(objective) and objective.text.contains("2 / 3")
		and is_instance_valid(bonus) and bonus.text.contains("3 / 3")
		and is_instance_valid(full_details) and full_details.text.contains("+30% rewards")
		and full_details.text.contains("+1 card upgrade"),
		"Liberation dossier displays the actual victory threshold and full-clear reward")
	var missile_time: Label = host.view.find_child("MissileLaunchTime", true, false)
	var fighter_time: Label = host.view.find_child("FighterLaunchTime", true, false)
	check(is_instance_valid(missile_time) and missile_time.text == "%.1fs" % invasion.planet(index).missile
		and is_instance_valid(fighter_time) and fighter_time.text == "%.1fs" % invasion.planet(index).fighter
		and mission_labels.any(func(label): return label.text == "Possible fighter"),
		"Threat dashboard shows the actual clocks and marks fighter deployment as possible")
	var corridors: HBoxContainer = host.view.find_child("SchematicCorridors", true, false)
	check(is_instance_valid(corridors) and corridors.get_child_count() == 3
		and mission_labels.any(func(label): return label.accessibility_name == "North schematic corridor")
		and mission_labels.any(func(label): return label.accessibility_name == "Central schematic corridor")
		and mission_labels.any(func(label): return label.accessibility_name == "South schematic corridor"),
		"All three schematic lanes are identified and accessible")
	var cost: Label = host.view.find_child("AssaultTime", true, false)
	var risk: Label = host.view.find_child("AssaultHullRisk", true, false)
	check(is_instance_valid(cost) and cost.text.contains(str(float(invasion.rules.assault_seconds)).trim_suffix(".0"))
		and is_instance_valid(risk) and (risk.text.contains(str(state.assault_hull_loss())) if state.assault_hull_loss() > 0 else risk.text.contains("No Hull loss"))
		and risk.text.contains("withdrawal"), "Dashboard retains the actual time and defeat or withdrawal Hull risk")
	var initial_size := root.size
	for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(2560, 1080)]:
		root.size = dimensions
		for tick in 8: await process_frame
		var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(host.screen)
		for label in mission_labels:
			if label.has_meta("planetary_info_size"):
				check(label.get_theme_font_size("font_size") * metrics.scale >= 11.5,
					"Liberation intelligence remains readable at " + str(dimensions))
			if label.accessibility_name.ends_with(" schematic corridor"):
				check(label.get_parent().get_parent().get_global_rect().encloses(label.get_global_rect()),
					"Schematic lane label fits its plate at " + str(dimensions))
		var engage: Button
		for button in host.view.find_children("*", "Button", true, false):
			if button.text == "Engage Liberation": engage = button
		check(is_instance_valid(engage) and host.screen.scroll.get_global_rect().encloses(engage.get_global_rect())
			and engage.size.y * metrics.scale >= 39.0,
			"Liberation action remains visible and touch-sized at " + str(dimensions))
	root.size = initial_size
	for tick in 4: await process_frame
	if DisplayServer.get_name() != "headless":
		await create_timer(1.2).timeout
		DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
		var old_size := root.size
		for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
			root.size = dimensions
			for tick in 8: await process_frame
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			if frame != null and not frame.is_empty():
				frame.save_png("res://.godot/testlogs/occupied-world-%dx%d-%s.png" % [dimensions.x, dimensions.y, RenderingServer.get_current_rendering_method()])
		root.size = old_size
	# Keep the entire pre-boss dossier/launch-clock matrix above. Then commit
	# a real boss result and enter the remaining garrison with FTL already ready.
	quiet(state)
	var boss: int = fleet.mothership_index()
	fleet.contact = boss
	check(state.prepare_battle(boss) != null, "Remaining garrison fixture can engage the mothership")
	var boss_result := Result.new()
	boss_result.encounter_index = boss
	boss_result.system_number = state.system_number
	boss_result.result_id = 10001
	boss_result.winner = "player"
	boss_result.player_hull = state.hull
	boss_result.battles_won = state.battles_won + 1
	check(state.record_battle(boss_result) and fleet.complete and fleet.secured_reward_claimed, "Real boss result secures space without liberating the planet")
	state.active_battle = -1
	# Honour any ordinary system-completion choice rather than bypassing it.
	for boon in state.boons.pending.duplicate(): check(state.assign_boon_resource(boon, "energy"), "System-completion boon resolves through the ordinary choice")
	invasion.rules = invasion.rules.duplicate()
	invasion.rules.bonus_weights = Vector4(0, 0, 1, 0)
	arrive(state, index)
	check(state.can_assault(index) and state.can_jump() and state.planet_occupied(index), "Orbital FTL and optional post-clear assault are both available")
	host.show_poi(index)
	for frame in 8: await process_frame
	var after_boss_action: Button
	for button in host.view.find_children("*", "Button", true, false):
		if button.text == "Engage Liberation": after_boss_action = button
	check(is_instance_valid(after_boss_action) and not after_boss_action.disabled
		and host.view.find_child("LaunchThreats", true, false) == null
		and host.view.find_child("AssaultTime", true, false).text.contains("no strategic time"),
		"Post-clear briefing retains the real assault action without misleading launch clocks or time")
	if DisplayServer.get_name() != "headless":
		var old_size := root.size
		root.size = Vector2i(804, 360)
		for frame in 8: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/testlogs/occupied-world-post-clear-804x360-%s.png" % RenderingServer.get_current_rendering_method())
		root.size = old_size
		for frame in 4: await process_frame
	# A dossier reveal may span many frames on software Vulkan or only a
	# fraction of a wall-clock tenth in headless mode. Wait for its actual gate.
	var action_deadline := Time.get_ticks_msec() + 5000
	while not host.screen.allows_activation() and Time.get_ticks_msec() < action_deadline: await process_frame
	check(host.screen.allows_activation(), "Post-clear dossier releases its actual action gate")
	if is_instance_valid(after_boss_action): after_boss_action.pressed.emit()
	else: check(false, "Post-clear assault action missing")
	var entry_revision: int = host.screen.view_revision
	host.show_poi(index)
	check((host.transitioning or host.phase == host.Phase.BATTLE) and host.screen.view_revision == entry_revision, "Repeated planet tap cannot replace an assault in transit")
	if DisplayServer.get_name() != "headless":
		var loading: CanvasLayer = host.loading_cover
		check(is_instance_valid(loading) and loading.visible and host.transitioning
			and not is_instance_valid(host.ground_assault),
			"Planetary approach raises its loading cover before procedural terrain is constructed")
		host._start_planetary(index)
		check(host.loading_cover == loading and state.active_battle < 0,
			"Repeated assault entry during preparation cannot write a second checkpoint")
		var deadline := Time.get_ticks_msec() + 20000
		# The cover must become fully opaque before construction (not merely exist).
		while is_instance_valid(loading) and not loading.covered and Time.get_ticks_msec() < deadline:
			await process_frame
		check(is_instance_valid(loading) and loading.covered and loading.plate.modulate.a >= 0.99
			and not is_instance_valid(host.ground_assault),
			"The painted loading plate hides the slow procedural build")
		if is_instance_valid(loading):
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			var frame := root.get_texture().get_image()
			if frame != null and not frame.is_empty(): frame.save_png("res://.godot/testlogs/planetary-assault-loading.png")
		# Readback and procedural mesh construction can consume the whole paint
		# budget on a software renderer. Verify construction and reveal separately;
		# neither a stuck construction nor a stuck opaque cover may pass.
		var construction_deadline := Time.get_ticks_msec() + 20000
		while not is_instance_valid(host.ground_assault) and Time.get_ticks_msec() < construction_deadline:
			await process_frame
		check(is_instance_valid(host.ground_assault), "Ground scene is constructed under the loading cover")
		var reveal_deadline := Time.get_ticks_msec() + 8000
		# The destination's first frame and the wall-clock fade completion
		# need process callbacks even if the first software-rendered frame
		# itself exceeds the wall budget. CI still bounds the whole suite.
		for frame in 3: await process_frame
		while is_instance_valid(loading) and Time.get_ticks_msec() < reveal_deadline:
			await process_frame
		check(not is_instance_valid(loading), "Loading input barrier releases after ground scene is ready")
	await process_frame
	check(is_instance_valid(host.ground_assault), "Planet encounter opens the actual Planetary Assault scene")
	var themed_checkpoint: Dictionary = {}
	if is_instance_valid(host.ground_assault):
		var assault = host.ground_assault
		check(not host.capture_hud.notice_label.visible, "Map reinforcement notices retire before assault reveal")
		check(assault.planet_name == host.star_map.planet_display_name(index, invasion.planet(index).name) and assault.model.hands.player.card_pool == assault.model.GroundCards.battle_pool(state.player_pool(), state.ship().starting_cards)
			and assault.player_pool == state.player_pool(), "Scene uses strategic planet and compatible equipped deck without changing ownership")
		var enemy_profile: Resource = State.Ships.ENEMIES[int(invasion.planet(index).deck)]
		check(assault.environment_index == 5 and assault.enemy_profile.starting_cards == enemy_profile.starting_cards
			and assault.enemy_profile.ship_name == enemy_profile.ship_name and assault.model.shared.enemy.materials <= enemy_profile.materials
			and assault.model.lanes[0].checkpoints[0].hull == 8 and assault.command_collapse,
			"Scene uses the displayed surface theme and persisted enemy deck with reduced opening checkpoint Health and reserves")
		check(is_instance_valid(assault.terrain.valley) and assault._terrain_theme() == 5 and assault.terrain.valley.field.theme_id == 5
			and assault.daylight_controller.biome == 5 and int(invasion.planet(index).environment) == original_environment,
			"Actual occupied world generates the matching terrain and light without rewriting its strategic ledger")
		check(host.ground_marker.terrain_theme == 5 and host.ground_marker.seed == invasion.planet(index).seed,
			"Entry marker freezes the visual landfall independently of strategic seed")
		check(disk.save_data(host.persistence.battle_checkpoint, host.ground_marker), "Resolved landfall writes through the existing save store")
		themed_checkpoint = disk.load_run()
		check(not themed_checkpoint.is_empty() and themed_checkpoint.battle.terrain_theme == 5
			and int(themed_checkpoint.state.planetary_post(index).environment) == original_environment,
			"Saved marker retains the chosen biome without changing the saved invasion class")
		var invalid_marker: Dictionary = host.ground_marker.duplicate()
		invalid_marker.terrain_theme = 6
		check(not disk.save_data(host.persistence.battle_checkpoint, invalid_marker), "Corrupt landfall theme is rejected")
		disk.clear_run()
		check(assault.daylight_button == null, "Normal assault does not show developer daylight control")
		for frame in range(3): await process_frame
		var left: Rect2 = assault.resource_rows.player.heading.get_parent().get_global_rect()
		var right: Rect2 = assault.resource_rows.enemy.heading.get_parent().get_global_rect()
		var full: Rect2 = assault.get_global_rect()
		check(full.encloses(left) and full.encloses(right) and not left.intersects(right),
			"20:9 assault HUD fits both resource-only readouts")
		var strip: Rect2 = assault.lane_stack.get_global_rect()
		check(full.encloses(strip) and strip.position.y <= full.position.y + 48.0
			and not left.intersects(strip) and not right.intersects(strip),
			"Checkpoint strip anchors to the top without overlapping combat reserves")
		var allocation: Rect2 = assault.allocation_button.get_global_rect()
		check(full.encloses(allocation) and allocation.position.y >= full.position.y + full.size.y * .75
			and not allocation.intersects(assault.tray.get_global_rect()),
			"Normal assault power allocation is at the lower edge and clear of cards")
		if DisplayServer.get_name() != "headless":
			assault.bookends.cancel()
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
			var frame := root.get_texture().get_image()
			check(frame != null and not frame.is_empty(), "20:9 procedural assault HUD renders a frame")
			if frame != null and not frame.is_empty():
				frame.save_png("res://.godot/testlogs/planetary-assault-ultrawide.png")

		var before_clock: Dictionary = invasion.snapshot()
		# Save & Quit now keeps the scene alive while the loading plate paints.
		# A late assault result emitted in that interval must not commit rewards.
		host.phase = host.Phase.EXITED
		host._finish_planetary(true, index)
		check(is_instance_valid(host.ground_assault) and invasion.snapshot() == before_clock
			and state.active_battle == index, "A late ground result during departure cannot capture a planet")
		host.phase = host.Phase.BATTLE
		await create_timer(0.1).timeout
		check(invasion.snapshot() == before_clock, "Turn-based thinking and paused scene do not advance strategy")
		var result_camera: Transform3D = host.star_map.camera.transform
		var result_zoom: float = host.star_map.camera.zoom_scale
		for lane in [0, 1]:
			assault.model.lanes[lane].conquered = 2
			assault.model.local_values("enemy", lane).hull = 0
		assault.model._settle_lanes()
		assault._refresh(false)
		check(assault.model.can_claim_victory() and assault.model.active_lane(2) and assault.model.outcome.is_empty()
			and assault.exit_button.text == "CLAIM" and not assault.exit_button.disabled,
			"Actual assault offers the optional claim button without ending the active third lane")
		assault._present_reinforcements()
		for lane in [0, 1]:
			var withdrawal: Tween = assault.groups[lane].withdrawal
			withdrawal.pause()
			withdrawal.custom_step(.70)
		check(not assault.groups[0].player.visible and not assault.groups[1].player.visible
			and assault.groups[2].player.visible, "Secured formations withdraw, leaving the final formation present")
		await process_frame
		check(full.encloses(assault.exit_button.get_global_rect())
			and not assault.tray.get_global_rect().intersects(assault.exit_button.get_global_rect()),
			"Optional finish button remains clear of the hand")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var victory_frame := root.get_texture().get_image()
			check(victory_frame != null and not victory_frame.is_empty(), "Optional full-clear choice renders a frame")
			if victory_frame != null and not victory_frame.is_empty():
				victory_frame.save_png("res://.godot/testlogs/planetary-assault-victory-guaranteed.png")
		assault._request_exit()
		await create_timer(5.15).timeout
		check(state.active_battle < 0 and not is_instance_valid(host.ground_assault) and invasion.planet(index).liberated and state.defense.complete and state.defense.secured_reward_claimed, "Post-clear assault victory commits ownership and restores strategic control")
		var receipt = host.find_child("LiberationReceipt", true, false)
		check(is_instance_valid(receipt) and receipt.heading.text == "PLANET LIBERATED"
			and receipt.lane_summary.text == "2 / 3 LANES SECURED"
			and not host.star_map.interactive, "Result shows the actual lane count and blocks the chart")
		if is_instance_valid(receipt):
			check(receipt.reward_names[0].text == "SALVAGE" and receipt.quantities[0] == receipt.result_data.salvage
				and receipt.quantities[0] > 0, "Liberation leads with the actual committed salvage")
			check(receipt.lane_labels[1].text == "SECURED" and receipt.lane_labels[3].text == "SECURED"
				and receipt.lane_labels[5].text == "UNSECURED", "Actual North, Central and South outcomes shown")
			check(not is_instance_valid(receipt.bonus_label) and receipt.consequence.text == "GARRISON SECURED",
				"Ordinary post-clear victory has no false full-clear bonus or claim of stopping existing launches")

		check(host.star_map.camera.transform.is_equal_approx(result_camera)
			and is_equal_approx(host.star_map.camera.zoom_scale, result_zoom),
			"Liberation receipt preserves the chart camera and zoom")
		if is_instance_valid(receipt):
			var committed := Save.encode(state)
			receipt.settings_action.pressed.emit()
			check(host.settings_button.menu.shade.visible, "Result retains Settings and Save & Quit access")
			host.settings_button.menu.dismiss()
			if DisplayServer.get_name() != "headless":
				var old_size := root.size
				for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
					root.size = dimensions
					for frame in 8: await process_frame
					var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(receipt)
					check(receipt.actions[0].size.y * metrics.scale >= 39.0,
						"Result action keeps a touch-sized height after physical resize")
					check(root.get_visible_rect().encloses(receipt.panel.get_global_rect())
						and receipt.panel.get_global_rect().encloses(receipt.actions[0].get_global_rect()),
						"Liberation receipt fits the physical output and Continue remains within it")
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("res://.godot/testlogs/liberation-result-%dx%d-%s.png" % [dimensions.x, dimensions.y, RenderingServer.get_current_rendering_method()])
				root.size = old_size
			receipt.actions[0].pressed.emit()
			await process_frame
			await process_frame
			check(Save.encode(state) == committed, "Dismissing the result does not repeat the committed rewards")
		await create_timer(3.2).timeout
		var allied_halo = host.star_map.objects[index].get_node_or_null("OccupationHalo")
		check(allied_halo != null and allied_halo.material_override is ShaderMaterial and allied_halo.material_override.get_shader_parameter("ring_color") == Color("44b7ff"), "Liberated strategic planet has a blue halo")
		host.show_poi(index)
		await process_frame
		check(host.header.title.text == state.poi_display_name(index) and not host.approach_buttons.is_empty(),
			"Liberated world opens the actual service panel rather than repeating the assault report")
	host.queue_free()
	await process_frame
	if DisplayServer.get_name() == "headless":
		# The real staged Continue path enters before constructing any chart.
		# Check both additive new markers and old markers, with no private
		# texture needed to recover an already-selected active landfall.
		for resume_case in [themed_checkpoint, checkpoint]:
			if resume_case.is_empty():
				check(false, "An assault checkpoint was not saved")
				continue
			var resumed = preload("res://scenes/expedition.tscn").instantiate()
			resumed.persistence_enabled = false
			resumed.staged = true
			resumed.resume_data = resume_case
			root.add_child(resumed)
			await resumed.prepare_covered()
			var expected := int(resume_case.battle.get("terrain_theme", original_environment))
			check(not is_instance_valid(resumed.star_map) and is_instance_valid(resumed.ground_assault)
				and resumed.ground_assault._terrain_theme() == expected
				and resumed.ground_marker == resume_case.battle,
				"Continue restores the committed or legacy landfall theme and exact checkpoint")
			resumed.queue_free()
			await process_frame
	var catalogue = preload("res://scripts/expedition/defense_poi_approaches.gd")
	check(catalogue.invasion_definitions("derelict_starship")[1].reward.next_battle.shields == 10, "Derelict offers starting Shields")
	check(catalogue.invasion_definitions("radiation_nebula")[1].reward.hull == -4 and catalogue.invasion_definitions("radiation_nebula")[1].reward.next_battle.energy == 18, "Radiation offers explicit Hull tradeoff")
	check(catalogue.invasion_definitions("quarantined_colony")[2].approach.requirement.is_empty(), "Colony repair has no production gate")
	check(catalogue.definitions("derelict_starship")[1].reward.has("cards"), "Historical reward catalogue unchanged")
	# Layout v3 caps and spaces scenery. Both prior versions must still
	# reconstruct the original scenery for existing active expedition saves.
	var legacy_layout := fresh(false)
	if legacy_layout.defense.planet_layout_version > 0:
		check(legacy_layout.defense.planet_layout_version == 5, "New expanded invasion uses the capped spacious scenery layout")
		var anchors_before: Dictionary = legacy_layout.defense.anchors.duplicate(true)
		for version in [1,2,3,4]:
			legacy_layout.defense.planet_layout_version = version
			legacy_layout.refresh_defense_bodies()
			var old_layout := planet_layout(legacy_layout)
			var old_reload := Save.new().decode(Save.encode(legacy_layout), legacy_layout.rules)
			check(old_reload != null and old_reload.defense.planet_layout_version == version
				and old_layout == planet_layout(old_reload) and old_reload.defense.anchors == anchors_before,
				"Historical version %d retains original scenery and strategic anchors" % version)
	var palettes := {}
	for environment_index in range(6):
		var assault = preload("res://scenes/prototypes/planetary_assault.tscn").instantiate()
		assault.environment_index = environment_index
		if environment_index == 0: assault.player_values = {"energy": 50, "skill_passives": {"opening_volley": 3}}
		root.add_child(assault)
		await process_frame
		palettes[assault.terrain.palette.ground] = true
		check(assault.terrain.curves.size() == 3 and assault.model.lanes[0].player.hull == 36, "Environment preserves the three-road combat model")
		if environment_index == 0:
			assault.model.hands.player.cards[0] = Laser
			assault.model.play("player", 0, 0, false)
			check(assault.model.snapshot("player", 1).get("used_skill_passives", {}).has("opening_volley"), "Skill usage is shared across fronts")
		assault.queue_free()
		await process_frame
	check(palettes.size() == 6, "All six environment palettes are visually distinct")
	var music = root.get_node_or_null("Music")
	if music != null: music.play_track("", true)
	await create_timer(0.2).timeout
	print("Starfront liberation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
