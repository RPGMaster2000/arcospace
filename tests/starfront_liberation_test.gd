extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Result = preload("res://scripts/combat/battle_result.gd")
const Cards = preload("res://scripts/cards/card_effects.gd")
const Laser = preload("res://cards/12_laser_burst.tres")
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

func run() -> void:
	for two in [false, true]:
		var state := fresh(two)
		var fleet = state.defense
		var invasion = fleet.invasion
		check(invasion != null and invasion.planets.size() == (2 if two else 1), "Configured number of occupied planets")
		check(fleet.revealed and fleet.available(fleet.unit_for(fleet.mothership_index())) and fleet.active_attackers() == 4, "Four fighters and visible mothership at start")
		check(fleet.snapshot() == fresh(two).defense.snapshot(), "Seed controls occupation, deck, environment and schedules")
		var loaded: Resource = Save.new().decode(Save.encode(state), state.rules)
		check(loaded != null, "New invasion roundtrips through expedition codec")
		if loaded != null:
			check(loaded.defense.invasion.snapshot() == invasion.snapshot(), "Planet assignments and launch clocks roundtrip")

	for seed_value in range(1, 21):
		var varied := State.new()
		varied.start(0, Rules, seed_value)
		check(varied.defense.invasion.planets.size() in [1, 2] and Save.new().decode(Save.encode(varied), Rules) != null, "Seed %d generates a saveable occupied sector" % seed_value)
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
	for ordinal in range(2):
		source.fighter = 0.0
		advance(state, 0.01)
		var spawned: int = int(source.fighters[0])
		state.encounters[spawned].completed = true
		fleet.neutralize(spawned)
		if ordinal == 0: check(invasion.defeats == 5 and not fleet.mothership_advancing, "Five ship defeats do not trigger advancement")
	check(invasion.defeats == 6 and fleet.mothership_advancing and invasion.warning_pending, "Six ship defeats trigger advancement")
	fleet.unit_for(mother).position = fleet.target_for(fleet.unit_for(mother))
	var integrity: int = fleet.integrity
	advance(state, 0.1)
	check(fleet.integrity == integrity and not fleet.failed(), "Mothership arrival leaves an interception window")
	advance(state, 5.0)
	check(fleet.integrity == integrity - 15, "Stationed mothership inflicts periodic damage")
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
	advance(state, 10.1)
	check(fleet.integrity == 87, "Stationed fighters inflict eight percent after their attack interval")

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
	check(state.record_battle(result) and fleet.complete and not fleet.failed() and not fleet.invasion.all_liberated(), "Early mothership defeat secures Starfront without full liberation")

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
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state": state, "battle": {}}
	root.add_child(host)
	await process_frame
	var halo = host.star_map.objects[index].get_node_or_null("OccupationHalo")
	check(halo != null and halo.material_override.albedo_color == Color("ff4050"), "Occupied strategic planet has a red halo")
	check(not host.screen.overview_hud.pressure_bar.visible, "Invasion HUD removes the pressure meter")
	host.show_poi(index)
	host._start_planetary(index)
	await process_frame
	check(is_instance_valid(host.ground_assault), "Planet encounter opens the actual Planetary Assault scene")
	if is_instance_valid(host.ground_assault):
		var assault = host.ground_assault
		check(assault.planet_name == invasion.planet(index).name and assault.model.hands.player.card_pool == state.player_pool(), "Scene uses strategic planet and equipped deck")
		check(assault.environment_index == invasion.planet(index).environment and assault.enemy_profile == State.Ships.ENEMIES[int(invasion.planet(index).deck)], "Scene uses persisted environment and enemy deck")
		var before_clock: Dictionary = invasion.snapshot()
		await create_timer(0.1).timeout
		check(invasion.snapshot() == before_clock, "Turn-based thinking and paused scene do not advance strategy")
		assault.model.outcome = "VICTORY"
		assault._exit()
		await create_timer(3.65).timeout
		check(state.active_battle < 0 and not is_instance_valid(host.ground_assault) and invasion.planet(index).liberated, "Assault victory commits ownership and restores strategic control")
		var allied_halo = host.star_map.objects[index].get_node_or_null("OccupationHalo")
		check(allied_halo != null and allied_halo.material_override.albedo_color == Color("44b7ff"), "Liberated strategic planet has a blue halo")
	host.queue_free()
	await process_frame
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
