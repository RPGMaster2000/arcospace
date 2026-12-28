extends SceneTree
## Opening reinforcement schedule and post-mothership cleanup use the shipped
## expedition entry point and committed result transaction.
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Result = preload("res://scripts/combat/battle_result.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func fresh(seed_value: int) -> State:
	var state := State.new()
	state.start(0, Rules, seed_value, {}, State.SkillProgress.GRID)
	return state

func advance(state: State, seconds: float) -> Dictionary:
	var at: Vector3 = state.defense.start
	return state._advance_strategy(seconds, at, at, true)

func win_mother(state: State, emp: bool) -> Result:
	var mother: int = state.defense.mothership_index()
	state.defense.contact = mother
	check(state.prepare_battle(mother) != null, "Mothership can still be engaged immediately")
	var result := Result.new()
	result.encounter_index = mother
	result.system_number = state.system_number
	result.result_id = 10000
	result.winner = "player"
	result.escaped_by_ftl = emp
	result.player_hull = state.hull
	result.battles_won = state.battles_won + 1
	check(state.record_battle(result), "Boss victory commits through expedition result")
	state.active_battle = -1
	return result

func check_liberation_checkpoint(seed_value: int, expected: String, full := false) -> void:
	var state := fresh(seed_value)
	if full:
		state.salvage = 500
		check(state.purchase_progression_service("random", state.service_revision), "Paid offer can be left pending")
		for id in state.arsenal.inventory:
			if id not in state.arsenal.random_offers:
				state._deck.grant(state.SkillGraph.cards()[id], state.ship(), state.rules)
			if state.player_pool().size() == state.deck_limit(): break
		check(state.player_pool().size() == state.deck_limit(), "Liberation fixture fills the equipped deck")
	var index := int(state.defense.invasion.planets.keys()[0])
	state.update_navigation_position(State.Defense.wire(state.defense.anchors[index]))
	state.arrive_destination(index)
	state.active_battle = index
	check(state.record_planetary_result(index, true) and state.pending_choice == expected, "Seed %d grants %s" % [seed_value, expected])
	var store := Save.new()
	store.path = "user://liberation-reward-test.json"
	store.clear_run()
	var balance := state.salvage
	var pending := JSON.parse_string(JSON.stringify(Save.encode(state))) as Dictionary
	var saved := store.save_run(state)
	check(saved, "Pending %s saves before reward input" % expected)
	if not saved: return
	var restored: State = store.load_run().state
	check(JSON.parse_string(JSON.stringify(Save.encode(restored))) == pending and restored.salvage == balance and not restored.record_planetary_result(index, true),
		"Continue preserves exact pending choice without replaying liberation")
	var invalid := Save.encode(restored)
	invalid.navigation_origin = -1
	check(store.decode(invalid) == null, "Reject pending grid reward without its liberated origin")
	if expected == "card":
		invalid = Save.encode(restored)
		invalid.offers[0] = restored.player_pool()[0].identity_key()
		check(store.decode(invalid) == null, "Owned cards cannot be injected into the reward")
		for offer in restored.card_offers:
			check(offer.identity_key() not in restored.arsenal.random_offers, "Keep paid Arsenal choices distinct")
		var incoming: String = restored.card_offers[0].identity_key()
		check(restored.choose_card(0) and not restored.choose_card(0) and restored.owns_card(incoming), "Card is granted once")
		if full:
			var resumed: State = store.load_run().state
			var host = load("res://scenes/expedition.tscn").instantiate()
			host.persistence_enabled = false
			host.play_system_intro = false
			host.resume_data = {"state": resumed, "battle": {}}
			root.add_child(host)
			for frame in 4: await process_frame
			var modal = host.card_management
			check(modal.shade.visible and modal.mode == "card", "Continue reopens liberation selection")
			modal.select_card(resumed.card_offers[0])
			modal._confirm()
			check(modal.mode == "equip" and modal.shade.visible, "Offer an optional swap on a full deck")
			modal._decline()
			await create_timer(0.5).timeout
			check(resumed.owns_card(incoming) and not resumed.card_equipped(incoming) and not modal.shade.visible
				and host.screen.process_mode != Node.PROCESS_MODE_DISABLED, "Keeping the reward restores input")
			host.queue_free()
			await process_frame
			check(not restored.card_equipped(incoming) and restored.player_pool().size() == restored.deck_limit(), "Full deck archives without deletion")
			var outgoing: String = restored.equipment_swap_candidates()[0].identity_key()
			check(restored.set_card_equipped(incoming, true, outgoing) and restored.owns_card(outgoing), "Optional equipment swap preserves ownership")
	else:
		invalid = Save.encode(restored)
		invalid.upgrades_remaining = 2
		check(store.decode(invalid) == null, "Reject an extra liberation upgrade")
		var key: String = restored.upgrade_candidates()[0].identity_key()
		check(restored.choose_upgrade(key) and not restored.choose_upgrade(key), "Upgrade is consumed once")
	check(restored.pending_choice.is_empty() and store.save_run(restored) and store.load_run().state.salvage == balance,
		"Resolved liberation remains loadable without a second payout")
	store.clear_run()


func run() -> void:
	await check_liberation_checkpoint(1, "card")
	await check_liberation_checkpoint(5, "upgrade")
	await check_liberation_checkpoint(1, "card", true)
	var report = preload("res://scripts/ui/system_details.gd")
	var opening := fresh(42)
	var starting_text: String = report.text(opening)
	check(starting_text.contains("optional") and starting_text.contains("Missile in") and starting_text.contains("Possible fighter"),
		"System Status separates optional liberation from the live planetary clocks")
	opening.defense.invasion.rules = opening.defense.invasion.rules.duplicate()
	opening.defense.invasion.rules.interception_seconds = 2.0
	check(is_equal_approx(opening.interception_seconds("direct"), 2.0)
		and is_equal_approx(opening.interception_seconds("precision"), 1.0)
		and is_equal_approx(opening.interception_seconds("emp"), 0.5), "All interception quotes use the sector time scale")
	var later: Resource = Rules.starfront_rules.for_sector(2)
	check(later.initial_fighters == 4 and later.first_fighter == Vector2(4, 8)
		and later.first_missile == Vector2(8, 12) and later.fighter_interval == Vector2(35, 45)
		and later.missile_interval == Vector2(15, 20), "Later sectors retain their original deployment schedule")
	var previous_rules: Resource = Rules.duplicate(true)
	previous_rules.starfront_rules = Rules.starfront_rules.duplicate(true)
	previous_rules.starfront_rules.opening_initial_fighters = 0
	var previous := State.new()
	previous.start(0, previous_rules, 42, {}, State.SkillProgress.GRID)
	var old_wire := JSON.stringify(Save.encode(previous))
	var restored := Save.new().decode(JSON.parse_string(old_wire), Rules) as State
	check(restored != null and restored.defense.active_attackers() == 4
		and JSON.stringify(Save.encode(restored)) == old_wire,
		"Existing saves retain their committed roster and exact launch countdowns")
	for seed_value in [1, 2, 5, 7, 9, 12, 16, 19, 23, 26, 31, 35, 38, 42, 67, 85]:
		var state := fresh(seed_value)
		var fleet = state.defense
		var ids: Array = []
		for post in fleet.invasion.planets.values(): ids.append(post.fighters[0])
		check(fleet.active_attackers() == 3 and fleet.available(fleet.unit_for(fleet.mothership_index())),
			"Seed %d: three initial roaming fighters and visible mothership" % seed_value)
		var early := advance(state, 3.99)
		check(early.spawned.is_empty() and fleet.missiles.active.is_empty(),
			"Seed %d: brief orientation window before planetary production" % seed_value)
		var first := advance(state, 2.01)
		check(ids.size() == 2 and first.spawned.has(ids[0]) and not first.spawned.has(ids[1]),
			"Seed %d: one early fighter by six strategic seconds, second remains a reserve" % seed_value)
		var second := advance(state, 6.0)
		check(second.spawned.has(ids[1]), "Seed %d: later planet deploys by twelve strategic seconds" % seed_value)
		check(fleet.missiles.active.is_empty(), "Seed %d: missiles follow the first reinforcement wave" % seed_value)
		advance(state, 4.0)
		check(fleet.missiles.next_id == fleet.missiles.FIRST_ID + 2, "Seed %d: both occupied planets launch by sixteen strategic seconds" % seed_value)
		for post in fleet.invasion.planets.values():
			check(post.fighter >= 33.99 and post.fighter <= 60.0 and post.missile >= 17.99 and post.missile <= 28.0,
				"Seed %d: subsequent launch clocks have the gentler first-sector cadence" % seed_value)
	for emp in [false, true]:
		var state := fresh(42)
		var fleet = state.defense
		advance(state, 12.0)
		var mother: Dictionary = fleet.unit_for(fleet.mothership_index())
		fleet.missiles.launch_from(mother.position, fleet)
		var missile: int = fleet.missiles.next_id - 1
		var before: Array = fleet.units.filter(func(u): return u.status == "active" and not u.mothership).map(func(u): return u.encounter)
		var result := win_mother(state, emp)
		check(fleet.mothership_destroyed() and not fleet.complete and not state.can_jump() and not state.run_ended,
			"Mothership victory alone does not secure the system")
		check(before.any(func(id): return fleet.available(fleet.unit_for(id))) and fleet.missiles.active.has(missile),
			"Existing deployed ships and an in-flight missile remain live after boss victory")
		check(not result.salvage_rewards.has("secured") and not fleet.secured_reward_claimed,
			"No early completion reward")
		check(fleet.units.filter(func(u): return u.reinforcement and u.status == "reserve").is_empty(),
			"Undeployed reserves are stood down")
		var saved := Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), Rules) as State
		check(saved != null and not saved.defense.complete and saved.defense.mothership_destroyed(),
			"Post-boss cleanup checkpoint can be resumed")
		var cleanup: String = report.text(state)
		check(cleanup.contains("Launches stopped") and not cleanup.contains("Possible fighter") and cleanup.contains("Next impact"),
			"Cleanup shows surviving missiles without stale launch clocks")
		var next_missile: int = fleet.missiles.next_id
		for post in fleet.invasion.planets.values():
			post.fighter = 0.0
			post.missile = 0.0
		if emp: fleet.integrity = 1
		var settle := advance(state, 75.0)
		check(settle.get("spawned", []).is_empty() and fleet.missiles.next_id == next_missile,
			"Neither planet can launch new threats after mothership neutralization")
		if emp:
			check(state.run_ended and fleet.failed() and not fleet.complete and not fleet.secured_reward_claimed,
				"Surviving enemy force can still destroy Homeworld")
		else:
			check(fleet.integrity > 0 and fleet.integrity < 100 and fleet.complete and fleet.secured_reward_claimed,
				"Cleanup resolves only after surviving threats strike or are cleared")
			check(not fleet.invasion.all_liberated(), "Full planetary liberation remains optional")
			var balance := state.salvage
			advance(state, 12.0)
			check(state.salvage == balance, "System completion reward is not paid twice")
			check(Save.new().decode(Save.encode(state), Rules) != null, "Completed cleanup saves")
	# A final missile can impact during the boss battle's committed return.
	# In that case the result must pay and display the secured reward exactly once.
	var last := fresh(42)
	var last_fleet = last.defense
	for unit in last_fleet.units:
		if unit.mothership or unit.status != "active": continue
		last.encounters[unit.encounter].completed = true
		last_fleet.neutralize(unit.encounter, false)
	last_fleet.missiles.launch_from(last_fleet.home - Vector3.RIGHT, last_fleet)
	var opening_balance := last.salvage
	var final := win_mother(last, false)
	check(last_fleet.integrity == 95 and last_fleet.complete and last_fleet.secured_reward_claimed,
		"Final in-flight missile still impacts during the committed boss return")
	var secured_reward := roundi(last_fleet.tuning.secured_salvage * 1.15)
	check(final.salvage_rewards.get("secured", 0) == secured_reward
		and not final.salvage_rewards.has("extraction") and last.salvage == opening_balance + secured_reward,
		"Final threat resolution awards system completion in the result exactly once")
	opening_balance_checks()
	opening_poi_receipts()
	print("Starfront invasion pressure: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func opening_balance_checks() -> void:
	var state := fresh(42)
	var fleet = state.defense
	var enemy: Dictionary = fleet.units[0]
	var index: int = enemy.encounter
	var entry: Dictionary = state.encounters[index]
	var original_record: Dictionary = entry.enemy_development.duplicate(true)
	var rules = fleet.invasion
	check(state.opening_relief_active(), "New normal opening uses balance revision")
	# Compare the same committed profile without changing deterministic development.
	rules.opening_relief = false
	var original: Resource = state.enemy_profile(entry)
	var original_speed: float = fleet._speed(enemy)
	rules.opening_relief = true
	var adjusted: Resource = state.enemy_profile(entry)
	for key in ["hull_capacity", "materials", "energy", "crew"]:
		check(adjusted.get(key) == maxi(1, int(original.get(key)) - maxi(1, roundi(original.get(key) * .05))) if int(original.get(key)) > 0 else adjusted.get(key) == 0,
			"Opening reduction is rounded once: " + key)
	for key in ["shields", "synthesizer", "reactor", "quarters", "starting_cards", "tactical_weights"]:
		check(adjusted.get(key) == original.get(key), "Opening leaves " + key + " intact")
	check(entry.enemy_development == original_record, "No mutation of developed encounter stats")
	var preview := state.preview_battle_setup(index)
	check(preview.enemy_state.hull_capacity == adjusted.hull_capacity and preview.enemy_state.materials == adjusted.materials,
		"Preview uses the actual adjusted encounter profile")
	check(state.preview_battle_setup(index, adjusted).enemy_state.hull_capacity == adjusted.hull_capacity,
		"Passing an already adjusted profile does not apply the reduction twice")
	check(state.opening_salvage(10) == 12 and state.opening_salvage(20) == 23 and state.opening_salvage(20, true) == 17,
		"Opening salvage uplift and collapse discount round once")
	check(state.opening_salvage(0) == 0 and state.opening_salvage(-5) == -5, "No reward from zero or costs")
	var ground := preload("res://scripts/prototypes/planetary_checkpoints.gd")
	check(ground.deploy(0, true)[0].hull == 8 and ground.deploy(0)[0].hull == 9, "Opening applies to ground checkpoints alone")
	var derelict: Resource = State.DefensePois.invasion_definitions("derelict_starship")[0].approach
	State.DefensePois.apply_opening_salvage(derelict)
	check(derelict.get_meta("strategic_reward").salvage == 12 and derelict.get_meta("strategic_description") == "+12 Salvage",
		"Fixed PoI quote and committed reward agree")
	var range_offer: Resource = State.DefensePois.invasion_definitions("pirate_debris_field")[0].approach
	State.DefensePois.apply_opening_salvage(range_offer)
	check(range_offer.get_meta("strategic_reward").salvage_range == [9, 14] and range_offer.get_meta("strategic_description") == "+9–14 Salvage",
		"Range PoI quote is derived from the same raw range")
	check(state.opening_salvage(12) == 14 and state.opening_salvage(3) + (state.opening_salvage(12) - state.opening_salvage(3)) == 14,
		"Cumulative extraction rounding preserves total")
	var old_wire := Save.encode(state)
	old_wire.defense.invasion.erase("opening_relief")
	var legacy := Save.new().decode(old_wire, Rules) as State
	check(legacy != null and not legacy.opening_relief_active() and legacy.opening_salvage(10) == 10,
		"Old saves retain the existing balance and ledger")
	win_mother(state, false)
	check(state.command_collapse(index) and not fleet.complete, "Boss defeat activates disarray without deleting units")
	var collapsed: Resource = state.enemy_profile(entry)
	check(is_equal_approx(fleet._speed(enemy), original_speed * .8), "Survivor movement slowed 20 percent")
	check(collapsed.shields == roundi(adjusted.shields * .75), "Survivor starting Shields reduced")
	for key in State.PRODUCTION:
		check(collapsed.get(key) == (maxi(1, roundi(adjusted.get(key) * .75)) if adjusted.get(key) > 0 else 0), "Survivor production: " + key)
	var restored := Save.new().decode(Save.encode(state), Rules) as State
	check(restored != null and restored.command_collapse(index) and restored.enemy_profile(restored.encounters[index]).shields == collapsed.shields,
		"Command Collapse survives disk-shaped round trip")
	if fleet.available(enemy):
		fleet.contact = index
		var setup := state.prepare_battle(index)
		check(setup != null and setup.enemy_state.shields == collapsed.shields, "Collapsed combat entry matches preview")
		var result := Result.new()
		result.encounter_index = index
		result.system_number = state.system_number
		result.result_id = 10001
		result.winner = "player"
		result.player_hull = state.hull
		result.battles_won = state.battles_won + 1
		var normal := state.victory_salvage(result)
		check(state.record_battle(result) and result.salvage_rewards.get("standard") == roundi(normal * 1.15 * .75),
			"Committed post-collapse combat pays the reduced actual reward")
		check(not state.record_battle(result), "Replaying collapsed result awards nothing")

func opening_poi_receipts() -> void:
	var seen := {"fixed": false, "range": false}
	for seed_value in [1, 2, 5, 7, 42]:
		for kind in seen:
			if seen[kind]: continue
			var state := fresh(seed_value)
			for index in state.encounters.size():
				if state.encounters[index].kind != "poi" or state.planet_occupied(index): continue
				var approaches := state.poi_approaches(index)
				var slot := approaches.find_custom(func(approach):
					var reward: Dictionary = approach.get_meta("strategic_reward")
					return reward.has("salvage" if kind == "fixed" else "opening_raw_range") and state.locked_reason(approach).is_empty())
				if slot < 0: continue
				var approach: Resource = approaches[slot]
				var reward: Dictionary = approach.get_meta("strategic_reward")
				var expected: int = reward.get("salvage", 0)
				if kind == "range":
					var rng := state._defense_poi_reward_rng(index)
					expected += state.opening_salvage(rng.randi_range(reward.opening_raw_range[0], reward.opening_raw_range[1]))
				var before := state.salvage
				var duration: float = approach.get_meta("strategic_seconds")
				state.navigation.checkpoint_position(fleet_position(state, index))
				state.navigation_origin = index
				var spent := [0.0]
				var present := func(activity, finish):
					spent[0] = activity.duration
					activity.advance_to(activity.duration)
					finish.call()
				check(state.resolve_approach(index, slot, -1, present), "Opening PoI commits through actual operation")
				check(state.salvage == before + expected - approach.salvage_cost and state.last_outcome.contains("+%d Salvage" % expected),
					"Actual opening PoI receipt pays the quoted reward once: " + kind)
				check(is_equal_approx(spent[0], duration) and not state.resolve_approach(index, slot),
					"Opening payout preserves strategic duration and cannot be claimed twice")
				seen[kind] = true
				break
	check(seen.fixed and seen.range, "Both fixed and range rewards exercised on fresh generated maps")

func fleet_position(state: State, index: int) -> Array:
	return State.Defense.wire(state.defense.anchors[index])
