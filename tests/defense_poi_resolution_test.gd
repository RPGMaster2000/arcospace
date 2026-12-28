extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Text = preload("res://scripts/ui/expedition_text.gd")
var checks := 0
var failures := 0
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)
func fresh(id: String, seed_value: int = 1042) -> Resource:
	var state := State.new()
	var rules: Resource = Rules.duplicate(true)
	rules.starfront_rules = null # Historical defense rules fixture.
	rules.game_mode = "defense"
	rules.log_rolls = false
	state.start(0,rules,seed_value)
	state.defense_poi_version = 1 # Not enabled in live generation until all integrations finish.
	state.defense.tuning = state.defense.tuning.duplicate(true)
	state.defense.tuning.enemy_speed = 0
	for index in state.encounters.size():
		if state.encounters[index].kind == "poi":
			state.encounters[index].poi = load("res://encounters/"+id+".tres")
			state.navigation_origin = index
			break
	return state
func check_rebalance() -> void:
	var state := fresh("distress_signal")
	var index: int = state.navigation_origin
	state.defense.pressure = 20.0
	check(state.resolve_approach(index, 3) and state.defense.pressure == 15.0
		and state.modifier_value("energy") == -3, "Common relief pays time and a next-battle penalty")
	state = fresh("research_station")
	index = state.navigation_origin
	state.salvage = 14
	check(not state.resolve_approach(index, 4) and state.defense.pressure == 0.0,
		"Unfunded pressure pause spends nothing")
	state.salvage = 15
	check(state.resolve_approach(index, 4) and state.salvage == 0 and state.defense.pressure == 5.0
		and state.poi_effects.pause == 25.0, "Signal mask spends Salvage and activates after its time cost")
	state = fresh("radiation_nebula")
	index = state.navigation_origin
	state.hull = 5
	check(not state.resolve_approach(index, 3) and state.hull == 5, "Nebula refuses lethal Hull sacrifice")
	state.hull = 12
	state.defense.pressure = state.defense.reveal_threshold()
	state.defense.revealed = true
	check(state.resolve_approach(index, 3) and state.hull == 7
		and state.defense.pressure == state.defense.reveal_threshold() - 14.0
		and state.defense.revealed, "Large relief costs Hull and keeps the mothership revealed")
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
	check(restored != null and restored.defense.revealed and restored.defense.pressure == state.defense.pressure,
		"Pressure below the reveal threshold can be saved after reveal")
	state.defense.mothership_advancing = true
	state.defense.relieve_pressure(1000.0)
	check(state.defense.mothership_advancing and state.defense.pressure == 0.0,
		"Relief clamps to zero and never stops an advancing mothership")
	state = fresh("gas_giant")
	check(state.resolve_approach(state.navigation_origin, 0) and state.modifier_value("energy") == 9,
		"Atmospheric sampling grants nine Energy")
	state = fresh("pirate_debris_field")
	check(state.resolve_approach(state.navigation_origin, 1) and state.modifier_value("materials") == 12,
		"Munitions grant twelve Materials")
	state = fresh("spatial_anomaly")
	state.production_upgrades.reactor = 1
	var permanent: int = state.production("reactor")
	check(state.resolve_approach(state.navigation_origin, 3)
		and state.poi_effects.production.get("reactor", {}) == {"amount": 3, "battles": 2}
		and state.production("reactor") == permanent, "Reactor synchronization grants temporary +3 production")


func check_current_quotes() -> void:
	var state := State.new()
	state.start(0, Rules, 1042, {}, State.SkillProgress.GRID)
	var index := -1
	for slot in state.encounters.size():
		if state.encounters[slot].kind == "poi" and not state.planet_occupied(slot):
			index = slot
			break
	check(index >= 0, "Opening seed has a visitable site")
	if index < 0: return
	state.navigation_origin = index
	state.navigation.checkpoint_position(State.Defense.wire(state.defense.anchors[index]))
	state.encounters[index].poi = preload("res://encounters/research_station.tres")
	var discovery: Resource = state.poi_approaches(index)[0]
	check(discovery.get_meta("strategic_description") == "+1 Skill Point" and discovery.success.blurb == "+1 Skill Point",
		"Guaranteed discovery states the real grid benefit on both surfaces")
	state.encounters[index].poi = preload("res://encounters/gas_giant.tres")
	state.poi_effects.grant_production("reactor", 3, 1)
	check(state.poi_effects.summary().contains("+3 Energy production · 1 battle") and not state.poi_effects.summary().contains("1 battles"),
		"Production reports resource and singular remaining duration")
	var boost: Resource = state.poi_approaches(index)[1]
	check(boost.get_meta("strategic_description").contains("+3 Energy production · 2 battles") and state.poi_effects.production.reactor.battles == 1,
		"Overlapping production previews the stronger amount and longer duration without applying it")
	state.encounters[index].poi = preload("res://encounters/derelict_starship.tres")
	var repair: Resource = state.poi_approaches(index)[2]
	check(state.locked_reason(repair) == "Hull already full", "Full Hull repair remains gated")
	state.hull -= 1
	repair = state.poi_approaches(index)[2]
	check(Text.approach_text(state, repair, true, index).contains("Repair 1 Hull") and repair.success.blurb == "Repair 1 Hull",
		"A near-full Hull quotes the missing point, not the maximum")
	check(state.resolve_approach(index, 2) and state.hull == state.hull_capacity() and state.last_outcome == "Repair 1 Hull"
		and not state.resolve_approach(index, 2), "The receipt matches the one-time capped repair")


func run_resolution_checks() -> void:
	check_current_quotes()
	check_rebalance()
	var state := fresh("mining_operation")
	var index: int = state.navigation_origin
	var rng: int = state.rng.state
	check(state.resolve_approach(index,0,1.0), "Guaranteed outcome succeeds even with a forced failure roll")
	check(state.salvage == 12 and state.defense.pressure == 2, "Exact Salvage and strategic cost")
	check(state.rng.state == rng, "Guaranteed fixed reward does not draw a success roll")
	check(not state.resolve_approach(index,0) and state.salvage == 12 and state.defense.pressure == 2, "Repeated interaction cannot spend time or claim loot")
	state = fresh("spatial_anomaly")
	index = state.navigation_origin
	check(state.resolve_approach(index,0), "Pressure pause resolves")
	check(state.defense.pressure == 3 and state.poi_effects.pause == 12, "Acquisition cost occurs before the new effect activates")
	state = fresh("mining_operation")
	index = state.navigation_origin
	check(state.resolve_approach(index,2), "Free turret resolves through ordinary PoI entry")
	check(state.salvage == 0 and State.Defense.Installations.free_count(state.defense.turrets) == 1 and state.defense.pressure == 5, "Free turret transaction applies cost once and charges no Salvage")
	var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))),state.rules)
	check(restored != null and restored.defense_poi_version == 1 and restored.encounters[index].completed, "Rule version and completed reward persist")
	state = fresh("research_station")
	index = state.navigation_origin
	var reward_entry_rng: int = state.rng.state
	check(state.resolve_approach(index,0) and state.pending_choice == "card_batch", "Research reward generates two-card confirmation")
	check(state.rng.state == reward_entry_rng, "Two-card PoI reward never changes future encounter RNG")
	check(state.defense.pressure == 4 and state.card_offers.size() == 2, "Card confirmation does not defer or repeat strategic cost")
	var saved := Save.encode(state)
	restored = Save.new().decode(JSON.parse_string(JSON.stringify(saved)),state.rules)
	check(restored != null and restored.pending_choice == "card_batch", "Completed PoI and unconfirmed cards survive restoration")
	state = fresh("mining_operation")
	index = state.navigation_origin
	state.production_upgrades.synthesizer = 0
	# Use explicit actual requirements so ships with different base profiles remain valid.
	var gated: Resource = state.poi_approaches(index)[3]
	var allowed: bool = state.production("synthesizer") >= 3
	check(state.resolve_approach(index,3) == allowed, "Production prerequisite is enforced by authoritative resolver")
	var quantities := {}
	for seed_value in range(20):
		state = fresh("pirate_debris_field",seed_value+1)
		var generation_rng: int = state.rng.state
		index = state.navigation_origin
		check(state.resolve_approach(index,0) and state.salvage >= 8 and state.salvage <= 12, "Randomized guaranteed reward stays in its stated range")
		check(state.rng.state == generation_rng, "Loot quantity never consumes future-generation RNG")
		quantities[state.salvage] = true
		var exact: int = state.salvage
		check(not state.resolve_approach(index,0) and state.salvage == exact, "Resolved range reward never rerolls")
	check(quantities.size() > 1, "Different expedition seeds produce reward variation")
	state = fresh("research_station")
	index = state.navigation_origin
	for approach in state.poi_approaches(index):
		var preview: String = Text.approach_text(state,approach)
		check(preview.contains("strategic seconds") and not preview.contains("% —") and not preview.contains("failure"), "Defense preview shows cost without probability or failure branches")
	saved = Save.encode(state)
	saved.erase("defense_poi_version")
	restored = Save.new().decode(saved,state.rules)
	check(restored != null and restored.defense_poi_version == 0, "Unmarked saved system retains historical PoI rules")
	if restored != null:
		check(restored.poi_approaches(index) == restored.encounters[index].poi.approaches, "Legacy system uses original resource approach list")
	var exploration := State.new()
	var rules: Resource = Rules.duplicate(true)
	rules.game_mode = "exploration"
	rules.log_rolls = false
	exploration.start(0,rules,1042)
	for slot in exploration.encounters.size():
		if exploration.encounters[slot].kind == "poi":
			check(exploration.poi_approaches(slot) == exploration.encounters[slot].poi.approaches, "Exploration approach resources remain original")
	print("Defense PoI transactions: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
func _initialize() -> void: call_deferred("run_resolution_checks")
