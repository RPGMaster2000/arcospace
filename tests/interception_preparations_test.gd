extends SceneTree
# Generated contacts must reconstruct their exact choices from the active
# reinforcement's saved launch identity without consuming any gameplay RNG.
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Preparations = State.InterceptionPreparations
const Assessment = preload("res://scripts/ui/engagement_assessment.gd")
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 30: push_error(message)

func fresh() -> Resource:
	var state := State.new()
	var rules = Rules.duplicate(true)
	rules.log_rolls = false
	state.start(1, rules, 1042, {}, State.SkillProgress.GRID)
	return state

func generated_contact(state: Resource) -> Dictionary:
	# A focused saved-contact fixture on a real reserve identity. The
	# dedicated pursuit behavior/launch probability is tested separately.
	for unit in state.defense.units:
		if not unit.get("reinforcement", false) or unit.status != "reserve": continue
		var point: Vector3 = state.defense.start
		unit.status = "active"
		unit.spawned = true
		unit.position = point
		unit.route_origin = point
		unit.player_pursuit = true
		unit.pursuit_launches = 1
		unit.pursuit_goal = State.Defense.wire(point)
		state.defense.contact = int(unit.encounter)
		state.defense.contact_voluntary = false
		return unit
	return {}

func test_pool() -> void:
	var seen: Dictionary = {}
	var emp_slots: Dictionary = {}
	var launch_variation := false
	for seed_value in range(120):
		var hand := Preparations.hand(seed_value, 2, 10, 1)
		check(hand.size() == 4 and hand[3].id == "hold_course" and hand[3].modifiers.is_empty(), "Three tradeoffs, always followed by Hold Course")
		var unique: Dictionary = {}
		for i in range(3):
			var option := hand[i]
			unique[option.id] = true
			seen[option.id] = true
			var has_gain := false
			var has_cost: bool = int(option.hull) < 0
			for value in option.modifiers.values():
				has_gain = has_gain or value > 0
				has_cost = has_cost or value < 0
			check(has_gain and has_cost and not option.modifiers.is_empty(), "Every generated option has a concrete gain and a concrete drawback")
			var is_emp: bool = option.modifiers.has("emp_pulse_charge")
			check(Preparations.caps_emp(option, i) == is_emp, "EMP cap follows option identity, not display position")
			if is_emp: emp_slots[i] = true
		check(unique.size() == 3, "No repeated preparation in one encounter")
		check(hand == Preparations.hand(seed_value, 2, 10, 1), "Repeated reads recreate exactly the same hand")
		launch_variation = launch_variation or hand != Preparations.hand(seed_value, 2, 10, 2)
		# A UI caller cannot mutate the underlying deck or future hand.
		hand[0].title = "changed"
		check(Preparations.hand(seed_value, 2, 10, 1)[0].title != "changed", "Returned choices are detached copies")
	check(seen.size() == Preparations.POOL_V1.size() and emp_slots.size() == 3 and launch_variation, "All seven choices and EMP slots are reachable; relaunch may change the hand")

func test_legacy() -> void:
	var state := fresh()
	var initial: Dictionary = state.defense.units[0]
	var index: int = initial.encounter
	state.defense.contact = index
	check(state.contact_countermeasures(index) == state.rules.chasedown_responses, "Historical forced contact has the exact original fixed choices")
	for i in range(4):
		var setup = state.preview_battle_setup(index, null, {}, i)
		check(setup.chasedown_charge_cap == (i == 1), "Historical committed response indices retain their original semantics")
	state.defense.contact_voluntary = true
	check(state.contact_countermeasures(index).is_empty(), "Voluntary contact offers no interception preparation")
	state.defense.contact_voluntary = false
	state.guided["encounter"] = index
	check(state.contact_countermeasures(index).is_empty(), "Authored guided opening keeps its original starting values")

func test_generated() -> void:
	var state := fresh()
	var unit := generated_contact(state)
	check(not unit.is_empty(), "Real generated Starfront includes a reserve identity")
	if unit.is_empty(): return
	var index: int = unit.encounter
	# Select a deterministic launch hand containing a new option and an EMP
	# option in a nonlegacy slot to exercise the actual preview/UI paths.
	for launch in range(1, 200):
		unit.pursuit_launches = launch
		var hand: Array[Dictionary] = state.contact_countermeasures(index)
		if hand.size() == 4 and hand.any(func(option): return option.id in ["emergency_muster", "rapid_fabrication", "reroute_power", "pulse_priming"]) \
			and (hand[0].emp_cap or hand[2].emp_cap) and not hand[1].emp_cap:
			break
	var choices: Array[Dictionary] = state.contact_countermeasures(index)
	check(choices.size() == 4 and (choices[0].emp_cap or choices[2].emp_cap) and not choices[1].emp_cap, "Generated fixture exercises EMP cap outside legacy slot")
	var before := Save.encode(state)
	var base = state.preview_battle_setup(index, null, {}, -1)
	for i in range(choices.size()):
		var option: Dictionary = choices[i]
		var setup = state.preview_battle_setup(index, null, {}, i)
		for key in State.RESOURCES + ["shields"]:
			check(setup.player_state.get(key) - base.player_state.get(key) == state.starting_value(state.ship(), key, int(option.modifiers.get(key, 0))) - state.starting_value(state.ship(), key), "Preview applies real starting-resource delta for " + option.title)
		check(setup.player_state.hull == maxi(1, base.player_state.hull + int(option.hull)), "Preview applies real Hull cost for " + option.title)
		check(setup.emp_charge - base.emp_charge == int(option.modifiers.get("emp_pulse_charge", 0)) and setup.chasedown_charge_cap == option.emp_cap, "Actual EMP bonus and cap follow option identity")
	check(Save.encode(state) == before, "Generating and previewing preparations cannot advance or mutate strategic/encounter RNG or resources")
	var resumed = Save.new().decode(JSON.parse_string(JSON.stringify(before)), state.rules)
	check(resumed != null and resumed.contact_countermeasures(index) == choices and resumed.defense.contact_response == -1, "Continue rebuilds identical generated choices before selection")
	if resumed == null: return
	var chosen := 0 if choices[0].emp_cap else 2
	var saved: Dictionary = Save.encode(resumed)
	saved.defense.contact_response = chosen
	var committed = Save.new().decode(JSON.parse_string(JSON.stringify(saved)), resumed.rules)
	check(committed != null and committed.contact_countermeasures(index) == choices, "Committed response index resolves to the same generated identity on Continue")
	var rejected := saved.duplicate(true)
	rejected.defense.contact_response = 4
	check(Save.new().decode(rejected, resumed.rules) == null, "Codec rejects a response outside the generated four choices")
	if committed != null:
		var projected = committed.preview_battle_setup(index, null, {}, chosen)
		var authorized = committed.prepare_battle(index)
		check(authorized != null and authorized.player_state.snapshot() == projected.player_state.snapshot() and authorized.emp_charge == projected.emp_charge and authorized.chasedown_charge_cap, "Authorization uses the same exclusive generated tradeoff as the preview")
	# The actual dossier uses the same generated response names, captions and
	# cap tooltip; the compact lower strip stays at four touch-sized controls.
	var panel := Assessment.new()
	root.size = Vector2i(804, 360)
	root.add_child(panel)
	panel.configure(state, index, base, "", "")
	var picture := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color.BLACK)
	panel.present_dossier(ImageTexture.create_from_image(picture), base.enemy_profile, false)
	await panel.reveal(false)
	for frame in range(8): await process_frame
	check(panel.options.size() == 4 and panel.cancel == null, "Generated forced contact has four options and cannot withdraw")
	for i in range(choices.size()):
		var button: Button = panel.options[i]
		check(button.text.begins_with(choices[i].title + "\n") and button.tooltip_text.contains("capped") == choices[i].emp_cap, "Button identity and cap tooltip reflect the generated choice")
		button.pressed.emit()
		check(panel.selected == i and panel.countermeasure_caption.text.contains(choices[i].title) and panel.countermeasure_caption.text.contains("capped") == choices[i].emp_cap, "Selection caption follows actual generated identity")
		check(root.get_visible_rect().encloses(button.get_global_rect()), "Preparation stays visible at compact landscape size")
	check(Save.encode(state) == before, "Selecting a preview does not prematurely commit the preparation")
	panel.queue_free()
	await process_frame

func run() -> void:
	test_pool()
	test_legacy()
	await test_generated()
	print("Interception preparations: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
