extends RefCounted
## Planetary production and stationed attacks share DefenseState's swept clock.
const Ships = preload("res://scripts/ships/ship_library.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
const Names = preload("res://scripts/presentation/star_system/astronomical_names.gd")
const Factions = preload("res://scripts/expedition/faction_catalog.gd")
const EnvironmentNames := ["Frozen world", "Desert world", "Volcanic world", "Temperate world", "Barren moon", "Alien world"]
# Revision is saved per invasion; historical sectors and developer fixtures retain
# their exact economy and combat rules, even when resumed on a newer build.
const OPENING_REDUCTION := 0.05
const SALVAGE_MULTIPLIER := 1.15
const COLLAPSE_SPEED := 0.8
const COLLAPSE_PRODUCTION := 0.75
const COLLAPSE_SHIELDS := 0.75
const COLLAPSE_LOOT := 0.75
const PLAYER_PURSUIT_CHANCE := 0.20

# Independent deterministic roll per actual launch, including reused slots;
# the existing invasion production/weather/encounter RNG is untouched.
static func rolls_player_pursuit(seed_value: String, encounter: int, launch: int) -> bool:
	var roll := RandomNumberGenerator.new()
	roll.seed = hash("%s:%d:%d:player-pursuit" % [seed_value, encounter, launch])
	return roll.randf() < PLAYER_PURSUIT_CHANCE
var opening_relief := false
var rules: Resource
var planets := {}
var attacks := {}
var defeats := 0
var warning_pending := false
var rng := RandomNumberGenerator.new()

static func suitable(poi: Resource) -> bool:
	return poi.resource_path.get_file().get_basename() in ["mining_operation", "research_station", "quarantined_colony"]

func configure(state: Resource) -> void:
	rules = state.rules.starfront_rules.for_sector(state.system_number)
	opening_relief = state.system_number == 1 and state.developer_test.is_empty() and state.uses_skill_grid() and rules.opening_initial_fighters > 0
	rng.seed = hash("%d:%d:planetary-invasion" % [state.seed_used, state.system_number])
	var fleet: RefCounted = state.defense
	var staged_opening: bool = state.system_number == 1 and rules.opening_initial_fighters > 0
	var planetary := Layout.planetary_indices(state.encounters)
	var names := Names.planet_names(state.seed_used, state.system_number)
	var candidates := planetary.filter(func(i): return suitable(state.encounters[i].poi))
	var count := mini(2 if rng.randf() < rules.two_planets_chance else 1, candidates.size())
	for ordinal in range(count):
		var index: int = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
		var deck := rng.randi_range(0, 3)
		var name: String = names[planetary.find(index)]
		var post := {"name": name, "liberated": false, "locked": false, "attempts": 0, "cooldown": 0.0, "environment": rng.randi_range(0, 5),
			"deck": deck, "seed": str(rng.randi()), "reward": "", "missile": _opening_delay(rules.first_missile, ordinal, count),
			"fighter": _first_fighter_delay(ordinal, count, staged_opening), "fighters": []}
		for slot in range(rules.fighters_per_planet):
			var id: int = state.encounters.size()
			var faction: Resource = Factions.find(state.rules, state.faction_id)
			var profile: Resource = state.DeveloperLaunch.enemy(state, Factions.enemy(state, faction, id), id, faction)
			state.encounters.append({"kind": "battle", "enemy": maxi(0, Ships.ENEMIES.find(profile)), "enemy_data": profile,
				"system_number": state.system_number, "modifier": 0, "title": profile.ship_name, "completed": false})
			fleet.units.append({"encounter": id, "position": fleet.anchors[index], "route_origin": fleet.anchors[index],
				"status": "reserve", "mothership": false, "reinforcement": true, "spawned": false})
			post.fighters.append(id)
		planets[str(index)] = post
	fleet.revealed = true
	fleet.reveal_pending = false
	fleet.reinforcement_remaining = 0.0

func _first_fighter_delay(ordinal: int, count: int, staged_opening: bool) -> float:
	# One early launch remains possible even for a fast flagship rush. The
	# second planet has its own later window instead of joining the first wave.
	if staged_opening:
		return _delay(rules.first_fighter if ordinal == 0 else rules.opening_second_fighter)
	return _opening_delay(rules.first_fighter, ordinal, count)


func _opening_delay(bounds: Vector2, ordinal: int, count: int) -> float:
	var step := (bounds.y - bounds.x) / maxi(1, count)
	return _delay(Vector2(bounds.x + ordinal * step, bounds.x + (ordinal + 1) * step))

func _delay(bounds: Vector2) -> float:
	return rng.randf_range(maxf(0.1, bounds.x), maxf(0.1, bounds.y))

func planet(index: int) -> Dictionary:
	return planets.get(str(index), {})

func all_liberated() -> bool:
	return not planets.is_empty() and planets.values().all(func(post): return post.liberated)

# Securing orbital space freezes strategic time. An optional garrison
# cannot be stranded behind a retry clock that will never tick again.
func can_assault(index: int, system_secured := false) -> bool:
	var post := planet(index)
	return not post.is_empty() and not post.liberated and not post.locked \
		and (system_secured or post.cooldown <= 0.0) and (post.attempts == 0 or rules.retries_enabled)

func consider_advancement(fleet: RefCounted) -> void:
	if not fleet.mothership_advancing and not fleet.mothership_destroyed() and (defeats >= rules.advancement_defeats or all_liberated()):
		fleet.mothership_advancing = true
		warning_pending = true

func collapsed(fleet: RefCounted) -> bool:
	return opening_relief and fleet.mothership_destroyed()

static func reduced_start(value: int) -> int:
	# Round to the nearest unit; positive reserves and Hull never drop to zero.
	return maxi(1, value - maxi(1, roundi(value * OPENING_REDUCTION))) if value > 0 else value

static func collapse_production(value: int) -> int:
	return maxi(1, roundi(value * COLLAPSE_PRODUCTION)) if value > 0 else value

static func boosted_salvage(value: int) -> int:
	return roundi(value * SALVAGE_MULTIPLIER) if value > 0 else value

func reward(value: int, disarray := false) -> int:
	if not opening_relief or value <= 0: return value
	return roundi(value * SALVAGE_MULTIPLIER * (COLLAPSE_LOOT if disarray else 1.0))

func speed(fleet: RefCounted, unit: Dictionary) -> float:
	if attacks.has(str(unit.encounter)): return 0.0
	if unit.mothership: return fleet.tuning.player_speed * rules.mothership_speed if fleet.mothership_advancing else 0.0
	if unit.get("player_pursuit", false):
		return (1.0 / fleet.tuning.seconds_per_distance) * (COLLAPSE_SPEED if collapsed(fleet) else 1.0)
	return fleet.tuning.player_speed * rules.fighter_speed * (COLLAPSE_SPEED if collapsed(fleet) else 1.0)

func home_target(fleet: RefCounted, unit: Dictionary) -> Vector3:
	var direction: Vector3 = (unit.route_origin - fleet.home).normalized()
	if direction.is_zero_approx(): direction = Vector3.RIGHT
	if not unit.mothership: direction = direction.rotated(Vector3.UP, float(int(unit.encounter) % 3 - 1) * 0.23)
	# Stay outside the homeworld surface, with a larger berth for the mothership.
	return fleet.home + direction * (5.5 if unit.mothership else 3.8)

func arrive(unit: Dictionary, fleet: RefCounted, result: Dictionary) -> void:
	# Fighters make one strike and are destroyed by homeworld defenses.
	# Only the mothership remains in orbit for repeated attacks.
	var amount: float = rules.mothership_damage if unit.mothership else rules.fighter_damage
	fleet.integrity = maxi(0, fleet.integrity - roundi(fleet.tuning.base_integrity * amount))
	result.arrivals += 1
	if unit.mothership:
		attacks[str(unit.encounter)] = maxf(0.1, rules.mothership_attack_interval)
	else:
		attacks.erase(str(unit.encounter))
		unit.status = "arrived"
		fleet.encounter_ledger[unit.encounter].completed = true

func event(span: float, production_enabled: bool = true) -> Dictionary:
	var next := {"time": span, "kind": ""}
	for key in planets:
		var post: Dictionary = planets[key]
		if post.liberated or not production_enabled: continue
		for clock in ["missile", "fighter"]:
			if post[clock] < next.time - 0.000001 or (next.kind.is_empty() and post[clock] <= next.time):
				next = {"time": float(post[clock]), "kind": clock, "planet": int(key)}
	for key in attacks:
		if attacks[key] <= next.time:
			next = {"time": float(attacks[key]), "kind": "attack", "unit": int(key)}
	return next

func advance(seconds: float) -> void:
	for post in planets.values():
		for clock in ["missile", "fighter", "cooldown"]:
			post[clock] = maxf(0.0, float(post[clock]) - seconds)
	for key in attacks: attacks[key] = maxf(0.0, float(attacks[key]) - seconds)

func fighter_berth(fleet: RefCounted, index: int, preferred: Vector3) -> Variant:
	var obstacles: Array = fleet.pursuit_obstacles()
	var bounds: Rect2 = Layout.bounds(fleet.layout_expansion)
	var center: Vector3 = fleet.anchors[index]
	var direction := (preferred - center).normalized()
	var radius := 1.6
	for obstacle in obstacles:
		if obstacle.position.is_equal_approx(center):
			radius = maxf(radius, float(obstacle.radius) + 0.06)
	for alternate in range(16):
		var candidate := center + direction.rotated(Vector3.UP, TAU * float(alternate) / 16.0) * radius
		if bounds.has_point(fleet.Routes.flat(candidate)) and fleet.Routes.clear_segment(candidate, candidate, obstacles):
			return candidate
	return null

func resolve(action: Dictionary, fleet: RefCounted, result: Dictionary, player: Vector3) -> void:
	if action.kind == "attack":
		var unit: Dictionary = fleet.unit_for(action.unit)
		# Old saves may contain stationed fighters. Resolve their pending strike once.
		arrive(unit, fleet, result)
		return
	var post := planet(action.planet)
	var origin: Vector3 = fleet.anchors[action.planet]
	origin += (fleet.home - origin).normalized() * 1.6
	if action.kind == "missile":
		post.missile = _delay(rules.missile_interval)
		fleet.missiles.launch_from(origin, fleet)
		result.missile_event = true
	else:
		post.fighter = _delay(rules.fighter_interval)
		for index in post.fighters:
			var unit: Dictionary = fleet.unit_for(int(index))
			if unit.status not in ["reserve", "neutralized", "arrived"]: continue
			var launch := int(unit.get("pursuit_launches", 0)) + 1
			var hunter := rolls_player_pursuit(str(post.seed), int(index), launch)
			# A planet's old 1.6-unit berth may lie inside its scaled
			# surface. Every new fighter deploys outside celestial geometry.
			var launch_point: Variant = fighter_berth(fleet, action.planet, origin)
			if launch_point == null: continue
			unit.position = launch_point
			unit.route_origin = launch_point
			unit.pursuit_launches = launch
			unit.player_pursuit = hunter
			unit.erase("pursuit_goal")
			if hunter: fleet.set_pursuit_goal(unit, player)
			unit.status = "active"
			unit.spawned = true
			fleet.encounter_ledger[int(index)].completed = false
			fleet.encounter_ledger[int(index)].erase("resolution")
			result.spawned.append(int(index))
			return

func snapshot() -> Dictionary:
	var result := {"planets": planets.duplicate(true), "attacks": attacks.duplicate(), "defeats": defeats,
		"warning_pending": warning_pending, "rng": str(rng.state)}
	if opening_relief: result.opening_relief = true
	return result

func restore(data: Variant, config: Resource, fleet: RefCounted, entries: Array) -> bool:
	if not data is Dictionary or not data.get("planets") is Dictionary or data.planets.size() not in [1, 2]: return false
	if not data.get("attacks") is Dictionary or not data.get("rng") is String or not data.rng.is_valid_int(): return false
	if not data.get("warning_pending") is bool or not fleet.number(data.get("defeats"), 0, 1000000): return false
	rules = config
	if not data.get("opening_relief", false) is bool: return false
	opening_relief = data.get("opening_relief", false)
	var seen := {}
	for key in data.planets:
		if not str(key).is_valid_int(): return false
		var index := int(key)
		if index < 0 or index >= entries.size() or not fleet.anchors.has(index) or entries[index].kind != "poi" or not suitable(entries[index].poi): return false
		var post: Variant = data.planets[key]
		if not post is Dictionary or not post.get("name") is String or post.name.length() > 128 or not post.get("liberated") is bool or not post.get("locked") is bool or not post.get("reward") is String: return false
		if not post.get("seed") is String or not post.seed.is_valid_int(): return false
		if not fleet.number(post.get("deck"), 0, 3) or not fleet.number(post.get("environment"), 0, 5) or not fleet.number(post.get("attempts"), 0, 1000000): return false
		if not post.get("fighters") is Array or post.fighters.size() < 1 or post.fighters.size() > 4: return false
		for id in post.fighters:
			if not fleet.number(id, 0, entries.size() - 1) or seen.has(int(id)) or entries[int(id)].kind != "battle": return false
			var fighter: Dictionary = fleet.unit_for(int(id))
			if fighter.is_empty() or fighter.mothership or not fighter.reinforcement: return false
			seen[int(id)] = true
		for clock in ["missile", "fighter", "cooldown"]:
			var value: Variant = post.get(clock)
			if not (value is int or value is float) or not is_finite(float(value)) or value < 0 or value > 10000: return false
		if post.liberated != not post.reward.is_empty() or (post.locked and (post.liberated or post.attempts == 0)): return false
		var restored: Dictionary = post.duplicate(true)
		for key_name in ["attempts", "deck", "environment"]: restored[key_name] = int(restored[key_name])
		var fighters: Array = []
		for id in restored.fighters: fighters.append(int(id))
		restored.fighters = fighters
		for clock in ["missile", "fighter", "cooldown"]: restored[clock] = float(restored[clock])
		planets[str(index)] = restored
	for unit in fleet.units:
		if unit.reinforcement and not seen.has(int(unit.encounter)): return false
	for key in data.attacks:
		if not str(key).is_valid_int(): return false
		var unit: Dictionary = fleet.unit_for(int(key))
		var value: Variant = data.attacks[key]
		if unit.is_empty() or unit.status != "active" or unit.position.distance_to(home_target(fleet, unit)) > 0.01 or not (value is int or value is float) or not is_finite(float(value)) or value < 0 or value > 10000: return false
		attacks[str(key)] = float(value)
	defeats = int(data.defeats)
	warning_pending = data.warning_pending
	rng.state = int(data.rng)
	return true
