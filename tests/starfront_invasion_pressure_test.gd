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

func run() -> void:
	for seed_value in [1, 2, 5, 7, 9, 12, 16, 19, 23, 26, 31, 35, 38, 42, 67, 85]:
		var state := fresh(seed_value)
		var fleet = state.defense
		var ids: Array = []
		for post in fleet.invasion.planets.values(): ids.append(post.fighters[0])
		var events := advance(state, 8.0)
		check(ids.size() == 2 and ids.all(func(id): return events.spawned.has(id)),
			"Seed %d: both occupied planets deploy their first fighter within eight strategic seconds" % seed_value)
	for emp in [false, true]:
		var state := fresh(42)
		var fleet = state.defense
		advance(state, 8.0)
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
			advance(state, 10.0)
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
	check(final.salvage_rewards.get("secured", 0) == last_fleet.tuning.secured_salvage
		and not final.salvage_rewards.has("extraction") and last.salvage == opening_balance + last_fleet.tuning.secured_salvage,
		"Final threat resolution awards system completion in the result exactly once")
	print("Starfront invasion pressure: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
