extends RefCounted
# Scene-free strategic authority. Units reference the existing encounter ledger.
const Convoy = preload("res://scripts/expedition/evacuation_convoy.gd")
var convoy: Convoy
const Navigation = preload("res://scripts/expedition/navigation_state.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
const Warfare = preload("res://scripts/expedition/defense_warfare.gd")
var military: Dictionary = {}
var geometry: Dictionary = {}
const Missiles = preload("res://scripts/expedition/defense_missiles.gd")
const Invasion = preload("res://scripts/expedition/starfront_invasion.gd")
var invasion: Invasion
var v2 := false
var missiles := Missiles.new()
var tuning: Resource
# Borrow the encounter ledger; never copy profiles or serialize a second set of attributes.
var encounter_ledger: Array = []
var layout_expansion: float = 0.0
var decorative_bodies: Array = []
# Older saved systems reconstruct their original planet layout.
var planet_layout_version := 0
var decoy: Dictionary = {}
var home: Vector3
var start: Vector3
var anchors: Dictionary = {}
var units: Array[Dictionary] = []
var integrity: int = 100
var revealed: bool = false
var reveal_pending: bool = false
var complete: bool = false
var secured_reward_claimed := false
var pressure: float = 0.0
var mothership_advancing: bool = false
var construction_sites: Dictionary = {}
var turrets: Dictionary = {}
const Pulses = preload("res://scripts/expedition/strategic_pulses.gd")
var pulses := Pulses.new()
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const Installations = preload("res://scripts/expedition/defense_installations.gd")
const POI_RADII = [19.0, 10.0, 16.0, 7.0, 16.0, 10.0, 19.0, 13.0]

var contact: int = -1
# Contact intent and authorization survive the existing pre-battle checkpoint.
var contact_voluntary := false
# Signed map-plane contact bearing, captured at the swept hit. Null denotes an unknown heading.
var contact_bearing: Variant = null
var contact_pursuit_bearing: Variant = null
const PURSUIT_REAR_LIMIT := 135.0
const PLAYER_PURSUIT_INTERVAL := 0.5
var pursuit_refresh_remaining := 0.0
var contact_response := -1
var withdrawn_contact := -1
var reinforcement_remaining: float = 0.0
var reinforcements_spawned: int = 0
var deferred_seconds: float = 0.0
static func point(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
static func wire(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
func deploy(configuration: Resource, angle: float, indices: Array, poi_indices: Array,
		hostile_offset: float = 0.7, poi_phase: float = 0.35, expansion: float = 0.0,
		planetary: Array = [], orbit_seed: int = 0, diversified: bool = false,
		planet_sizes: Dictionary = {}, clearance: float = 0.0) -> void:
	_route_obstacles.clear()
	_pursuit_obstacles.clear()
	_unit_routes.clear()
	tuning = configuration
	v2 = diversified
	layout_expansion = expansion
	var factor := Layout.scale_factor(expansion)
	integrity = tuning.base_integrity
	home = Vector3(cos(angle), 0, sin(angle)) * (22.0 * factor * float(geometry.get("home_scale", 1.0)))
	start = home * 0.78
	var fleet_rng := RandomNumberGenerator.new()
	fleet_rng.seed = hash("%d:deployment" % orbit_seed)
	var approaches := [1.1, -2.70, -1.23, 1.75, -1.95]
	# Keep enough radial space for the existing planetary orbits and their
	# deployment clearance even when an attacker rolls a short starting distance.
	var minimum_deployment := 4.1501 + 5.55 + maxf(0.0, float(planet_sizes.size() - 1)) * clearance
	for radius in planet_sizes.values(): minimum_deployment += 2.0 * float(radius)
	var maximum_deployment := Layout.bounds(expansion).end.x - 1.0
	for i in indices.size():
		var mother: bool = i == indices.size() - 1
		# Keep all three routes on the same safe flank of the sun and opposite home.
		var flank_sign: float = 1.0 if hostile_offset >= 0.0 else -1.0
		var heading: float
		var distance: float = tuning.hostile_spawn_distance
		if v2 and not mother:
			heading = angle + flank_sign * (approaches[i] + fleet_rng.randf_range(-0.095, 0.095))
			var distance_range: Vector2 = tuning.starting_distance_range
			distance *= fleet_rng.randf_range(distance_range.x, distance_range.y)
		else:
			heading = angle + PI + hostile_offset + flank_sign * (0.35 if mother else [-0.45, 0.0][i])
		var radial_distance := distance * factor
		if v2 and not mother:
			radial_distance = clampf(radial_distance, minf(minimum_deployment, maximum_deployment), maximum_deployment)
		var origin: Vector3 = Vector3(cos(heading), 0, sin(heading)) * radial_distance
		units.append({"encounter": indices[i], "position": origin, "route_origin": origin,
			"status": "active", "mothership": mother, "reinforcement": false, "spawned": false})
	var rings := [7.0, 10.0, 13.0, 16.0, 19.0, 5.5, 8.5, 14.5]
	var orbit_rng := RandomNumberGenerator.new()
	orbit_rng.seed = orbit_seed
	var packed := _planet_radii(poi_indices, planet_sizes, factor, clearance, orbit_rng) if clearance > 0.0 else {}
	for i in poi_indices.size():
		var heading: float = angle + TAU * float(i) / maxi(1, poi_indices.size()) + poi_phase
		var radial: float = POI_RADII[i % POI_RADII.size()]
		var direction := Vector3(cos(heading), 0, sin(heading))
		var anchor := direction * (radial * factor)
		if packed.has(poi_indices[i]):
			anchor = direction.rotated(Vector3.UP, orbit_rng.randf_range(-0.065, 0.065)) * float(packed[poi_indices[i]])
		elif expansion > 0.0 and poi_indices[i] in planetary:
			direction = direction.rotated(Vector3.UP, orbit_rng.randf_range(-0.08, 0.08))
			var jitter := orbit_rng.randf_range(-0.16, 0.16)
			var best_score := INF
			var chosen := 0
			for ring in rings.size():
				var candidate := direction * ((float(rings[ring]) + jitter) * factor)
				var score: float = absf(rings[ring] - radial)
				for unit in units:
					if candidate.distance_to(unit.position) <= 5.5: score += 100.0
				if score >= best_score: continue
				chosen = ring
				best_score = score
				anchor = candidate
			rings.remove_at(chosen)
		else:
			for unit in units:
				if unit.position.distance_to(anchor) <= 5.5 * factor:
					anchor = direction * (10.0 * factor)
					break
		anchors[poi_indices[i]] = anchor

func _planet_radii(slots: Array, sizes: Dictionary, factor: float, margin: float, rng: RandomNumberGenerator) -> Dictionary:
	var planets: Array = []
	for i in slots.size():
		if sizes.has(slots[i]):
			planets.append({"id": slots[i], "wanted": POI_RADII[i % POI_RADII.size()] * factor, "radius": sizes[slots[i]]})
	planets.sort_custom(func(a, b): return a.wanted < b.wanted or (a.wanted == b.wanted and a.id < b.id))
	var outer := home.length() - 2.8 - margin
	for unit in units: outer = minf(outer, unit.position.length() - 5.55)
	var widths: Array[float] = []
	widths.resize(planets.size())
	var reserved := 0.0
	for i in range(planets.size() - 1, -1, -1):
		widths[i] = reserved
		reserved += 2.0 * float(planets[i].radius) + margin
	var edge := 4.15
	var result := {}
	for i in planets.size():
		var planet: Dictionary = planets[i]
		var low := edge + float(planet.radius)
		var high := outer - widths[i] - float(planet.radius)
		if high < low - 0.000001: return {}
		var radius := clampf(float(planet.wanted) + rng.randf_range(-0.15, 0.15), low, maxf(low, high))
		result[planet.id] = radius
		edge = radius + float(planet.radius) + margin
	return result
# Reserve units have stable encounter IDs and existing profiles, but no active
# simulation or rendered presence until the scheduler deploys them.
func add_reserves(indices: Array) -> void:
	if v2 and not indices.is_empty(): reinforcement_remaining = reserve_delay(0)
	var mother: Dictionary = unit_for(mothership_index())
	for index in indices:
		units.append({"encounter": index, "position": mother.position, "route_origin": mother.position,
			"status": "reserve", "mothership": false, "reinforcement": true, "spawned": false})

func active_attackers() -> int:
	var count: int = 0
	for unit in units:
		if not unit.mothership and unit.status == "active": count += 1
	return count

func reserve_delay(ordinal: int) -> float:
	return tuning.v2_reinforcement_seconds if military.is_empty() else float(military.waves[mini(ordinal, military.waves.size() - 1)])


func stellar_clearance() -> float:
	return Layout.stellar_clearance(geometry)


func spawn_position(player: Vector3, reserve: Dictionary = {}) -> Variant:
	var planned: bool = not reserve.is_empty() and (not military.is_empty() or reserve.get("punitive", false))
	var center: Vector3 = reserve.route_origin if planned else unit_for(mothership_index()).position
	var limit := Layout.bounds(layout_expansion).end.x - 2.0
	for distance in ([0.0, 2.0, 3.5, 5.0] if planned else [3.5, 5.0, 6.5]):
		for i in range(1 if distance == 0.0 else 24):
			var angle: float = TAU * float((i + reinforcements_spawned * 7) % 24) / 24.0
			var candidate: Vector3 = center + Vector3(cos(angle), 0, sin(angle)) * distance
			if absf(candidate.x) > limit or absf(candidate.z) > limit or candidate.length() < stellar_clearance(): continue
			if candidate.distance_to(player) < tuning.interception_radius + 1.0 or candidate.distance_to(home) < 5: continue
			if v2 and not Layout.clear_stellar_segment(candidate, home, stellar_clearance()): continue
			var clear: bool = true
			for other in units:
				if other.status == "active" and candidate.distance_to(other.position) < 3.0: clear = false
			for anchor in anchors.values():
				if candidate.distance_to(anchor) < 3.0: clear = false
			if v2:
				for body in decorative_bodies:
					if candidate.distance_to(body.position) < float(body.radius) * 1.553 + 1.2: clear = false
			if planned:
				for site in construction_sites.values():
					if candidate.distance_to(point(site.position)) < 1.7: clear = false
				var eta: float = candidate.distance_to(home) / _speed(reserve)
				var intercept: Vector3 = _intercept(candidate, home, _speed(reserve), player)
				if eta < maxf(12.0, player.distance_to(intercept) * tuning.seconds_per_distance + tuning.battle_seconds):
					clear = false
				for index in Layout.planetary_indices(encounter_ledger):
					var radius := Layout.planetary_radius(encounter_ledger[index].poi.resource_path.get_file().get_basename()) * float(geometry.get("planet_scales", {}).get(str(index), 1.0))
					if absf(candidate.length() - anchors[index].length()) < radius + 1.5: clear = false
			if clear: return candidate
	return null

func unit_for(index: int) -> Dictionary:
	for unit in units:
		if unit.encounter == index: return unit
	return {}
func mothership_index() -> int:
	for unit in units:
		if unit.mothership: return unit.encounter
	return -1
func available(unit: Dictionary) -> bool:
	return unit.status == "active" and (not unit.mothership or revealed) and not complete
func mothership_destroyed() -> bool:
	return unit_for(mothership_index()).get("status", "") == "neutralized"

# FTL unlocks only once the mothership and all deployed forces are gone.
# Undeployed reserves are stood down when their mothership falls.
func update_clear() -> void:
	if not mothership_destroyed() or integrity <= 0:
		return
	for unit in units:
		if not unit.mothership and unit.status in ["active", "reserve"]:
			return
	complete = missiles.active.is_empty() and missiles.pending < 0
	if complete:
		if convoy != null and convoy.traveling(): convoy.extract()
		# Terminal saves must not retain missile launch or turret cooldown clocks.
		missiles.countdown = 0.0
		missiles.cooldowns.clear()
		pulses.clear()

func neutralized_attackers() -> int:
	var count: int = 0
	for unit in units:
		if not unit.mothership and unit.status == "neutralized": count += 1
	return count
# With no surviving attacker and no neutralization, the only reveal condition is
# permanently unreachable. Resolve that failed objective instead of soft-locking FTL.
func mothership_arrived() -> bool:
	return unit_for(mothership_index()).get("status") == "arrived"

func failed() -> bool:
	if integrity <= 0: return true
	if invasion != null: return false
	if mothership_arrived(): return true
	if v2 or revealed or complete: return false
	for unit in units:
		if not unit.mothership and unit.status == "active": return false
	return true
func neutralize(index: int, defeated := true) -> bool:
	var unit: Dictionary = unit_for(index)
	if unit.is_empty() or not available(unit): return false
	unit.status = "neutralized"
	pulses.remove(index)
	if invasion != null:
		invasion.attacks.erase(str(index))
		if not unit.mothership and defeated: invasion.defeats += 1
		invasion.consider_advancement(self)
	if convoy != null: convoy.pursuers.erase(index)
	if not decoy.is_empty(): decoy.affected.erase(index)
	contact = -1
	contact_voluntary = false
	contact_bearing = null
	contact_pursuit_bearing = null
	contact_response = -1
	if withdrawn_contact == index: withdrawn_contact = -1
	if unit.mothership:
		clear_decoy()
		mothership_advancing = false
		deferred_seconds = 0.0
		missiles.countdown = 0.0
		# Existing enemies and in-flight missiles survive. Cancel only reserves
		# which have not entered the system; do not create new hostiles.
		for remaining in units:
			if remaining.status == "reserve" and not remaining.get("punitive", false):
				remaining.status = "secured"
				encounter_ledger[remaining.encounter].completed = true
	elif not v2 and not revealed and neutralized_attackers() >= 1:
		reinforcement_remaining = tuning.first_reinforcement_seconds
		revealed = true
		reveal_pending = true
	update_clear()
	return true
static func approach_bearing(velocity: Vector3, relative: Vector3) -> Variant:
	var heading := Vector2(velocity.x, velocity.z)
	var sight := Vector2(relative.x, relative.z)
	if heading.length_squared() < 0.000001 or sight.length_squared() < 0.0001: return null
	return roundf(rad_to_deg(heading.angle_to(sight)) * 10000.0) / 10000.0


# Enemy-relative heading is sampled from the leg used by the swept solver.
# Require approach from the aft 45-degree cone and decreasing radial distance.
static func pursuit_bearing(player_velocity: Vector3, enemy_velocity: Vector3, enemy_to_player: Vector3) -> Variant:
	var bearing: Variant = approach_bearing(enemy_velocity, enemy_to_player)
	if bearing == null or absf(float(bearing)) < PURSUIT_REAR_LIMIT: return null
	var relative := Vector2(enemy_to_player.x, enemy_to_player.z)
	var closing := Vector2(player_velocity.x - enemy_velocity.x, player_velocity.z - enemy_velocity.z)
	if relative.dot(closing) >= 0.0: return null
	return 180.0 if is_equal_approx(absf(float(bearing)), 180.0) else bearing


# Earliest swept relative-sphere contact, independent of sample length/frame rate.
static func hit_time(relative: Vector3, velocity: Vector3, radius: float, limit: float) -> float:
	var c: float = relative.length_squared() - radius * radius
	if c <= 0: return 0.0
	var a: float = velocity.length_squared()
	if a < 0.000000001: return INF
	var b: float = 2.0 * relative.dot(velocity)
	var discriminant: float = b*b - 4*a*c
	if discriminant < 0: return INF
	var t: float = (-b - sqrt(discriminant)) / (2*a)
	return t if t >= 0 and t <= limit else INF
func _record_contact(unit: Dictionary, player: Vector3, player_velocity: Vector3, enemy_velocity: Vector3) -> void:
	contact = unit.encounter
	# Modern non-pursuing contacts are optional, even if they intersect an
	# unrelated route. A dedicated hunter can force contact.
	contact_voluntary = invasion != null and target_kind(unit) != "player"
	contact_response = -1
	contact_bearing = approach_bearing(player_velocity, unit.position - player)
	contact_pursuit_bearing = pursuit_bearing(player_velocity, enemy_velocity, player - unit.position)


# The normal sweep is triggered by distance actually travelled. A selected
# target already at the player's position needs no positive-time span at all.
# Never apply this to an incidental overlap or a target outside this tolerance.
func claim_exact_arrival_contact(index: int, player: Vector3) -> bool:
	if invasion == null or complete or failed() or contact >= 0 or missiles.pending >= 0:
		return false
	if missiles.active.has(index):
		if player.distance_to(missiles.position(missiles.active[index], home)) > Routes.EPSILON:
			return false
		missiles.resolve({"kind": "intercept", "id": index}, self)
		return true
	var unit := unit_for(index)
	if unit.is_empty() or not available(unit) or player.distance_to(unit.position) > Routes.EPSILON:
		return false
	_record_contact(unit, player, Vector3.ZERO, Vector3.ZERO)
	contact_voluntary = not unit.get("punitive", false)
	return true


# Both player movement and committed activity costs use this same clock.
# Activity time advances the fleet without initiating chained stationary battles.
func target_kind(unit: Dictionary) -> String:
	if unit.get("holding", false): return "holding"
	if not decoy.is_empty() and decoy.affected.has(unit.encounter): return "decoy"
	if convoy != null and convoy.traveling() and convoy.pursuers.has(unit.encounter): return "convoy"
	if invasion != null and unit.get("player_pursuit", false): return "player"
	return "homeworld"


func target_for(unit: Dictionary) -> Vector3:
	match target_kind(unit):
		"decoy": return point(decoy.position)
		"convoy": return convoy.guidance(unit.position, _speed(unit))
		"holding": return unit.position
		"player": return point(unit.pursuit_goal)
	if invasion != null: return invasion.home_target(self, unit)
	if unit.get("punitive", false):
		return home + (unit.route_origin - home).normalized() * 4.7
	return home


func _reconsider_pursuers() -> void:
	if convoy == null or not convoy.traveling(): return
	for index in convoy.pursuers.duplicate():
		var unit := unit_for(index)
		if not available(unit) or (target_kind(unit) == "convoy" and (
			convoy.pursuit_time(unit.position, _speed(unit)) >= convoy.remaining_seconds()
			or not Layout.clear_stellar_segment(unit.position, target_for(unit), stellar_clearance()))):
			convoy.pursuers.erase(index)
			unit.route_origin = unit.position


func _offer_convoy_pursuit(unit: Dictionary) -> bool:
	if convoy == null or not convoy.traveling() or convoy.pursuers.size() >= convoy.pursuer_limit: return false
	if convoy.attackers.size() >= convoy.pursuer_limit or pressure >= tuning.pressure_maximum * 0.80: return false
	if deployment(unit).get("role", "vanguard") not in ["vanguard", "raider", "disruptor"]: return false
	var eta := convoy.pursuit_time(unit.position, _speed(unit))
	if eta < 8.0 or eta >= convoy.remaining_seconds() - 1.0: return false
	if not Layout.clear_stellar_segment(unit.position, convoy.guidance(unit.position, _speed(unit)), stellar_clearance()):
		return false
	convoy.pursuers.append(int(unit.encounter))
	return true


func _release_pursuers() -> void:
	for index in convoy.pursuers:
		var unit := unit_for(index)
		unit.route_origin = unit.position


func _punitive_pending() -> bool:
	return convoy != null and convoy.punitive_index >= 0 and unit_for(convoy.punitive_index).status == "reserve"


func _queue_punitive() -> void:
	convoy.punitive_index = encounter_ledger.size()
	convoy.punitive_remaining = convoy.dispatch_delay
	encounter_ledger.append(convoy.punitive_entry.duplicate(true))
	units.append({"encounter":convoy.punitive_index, "position":convoy.entry_point, "route_origin":convoy.entry_point,
		"status":"reserve", "mothership":false, "reinforcement":false, "spawned":false, "punitive":true})


func _punitive_spawn(player: Vector3, unit: Dictionary) -> Variant:
	# Prefer the selected formation's reserve entry. Widen the search if
	# the player, other attackers or a newly placed installation blocks it.
	var candidate: Variant = spawn_position(player, unit)
	if candidate != null: return candidate
	var safe := Layout.bounds(layout_expansion).grow(-2.1)
	var sizes := Layout.planetary_radii(encounter_ledger, geometry.get("planet_scales", {}))
	for x in range(-6, 7):
		for z in range(-6, 7):
			var at := Vector3(safe.size.x * x / 12.0, 0.0, safe.size.y * z / 12.0)
			if at.distance_to(home) < 13.0 or at.distance_to(player) < 5.5: continue
			if not Layout.clear_stellar_segment(at, home, stellar_clearance()) or not Layout.clear_orbit(at, sizes, anchors, 1.6): continue
			if anchors.values().any(func(point_at): return at.distance_to(point_at) < 3.2): continue
			if units.any(func(other): return available(other) and at.distance_to(other.position) < 3.2): continue
			if construction_sites.values().any(func(site): return at.distance_to(point(site.position)) < 2.0): continue
			if decorative_bodies.any(func(body): return at.distance_to(body.position) < float(body.radius) * 1.553 + 1.2): continue
			return at
	return null

func decoy_targets(at: Vector3, radius: float) -> Array[int]:
	var targets: Array[int] = []
	for unit in units:
		if not unit.mothership and available(unit) and _speed(unit) > 0.0 and at.distance_to(unit.position) <= radius + 0.00001:
			targets.append(unit.encounter)
	return targets

func place_decoy(at: Vector3) -> void:
	decoy = {"position": wire(at), "radius": tuning.decoy_attraction_radius,
		"remaining": tuning.decoy_lifetime, "affected": []}
	for index in decoy_targets(at, decoy.radius): _divert(index)

func _divert(index: int) -> void:
	if decoy.affected.has(index): return
	decoy.affected.append(index)

func clear_decoy() -> void:
	if decoy.is_empty(): return
	decoy.clear()
	_reconsider_pursuers()

func _restore_decoy(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if complete or not Navigation.valid_point(value.get("position"), false): return false
	var at := point(value.position)
	if absf(at.y) > 0.001 or not Layout.bounds(layout_expansion).has_point(Vector2(at.x, at.z)): return false
	for key in ["radius", "remaining"]:
		var amount: Variant = value.get(key)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or amount <= 0 or amount > 120: return false
	if not value.get("affected") is Array: return false
	var affected: Array[int] = []
	for index in value.affected:
		if not number(index, 0, 1000): return false
		var unit := unit_for(int(index))
		if unit.is_empty() or unit.mothership or not available(unit) or affected.has(int(index)): return false
		affected.append(int(index))
	decoy = {"position": wire(at), "radius": float(value.radius), "remaining": float(value.remaining), "affected": affected}
	return true

func ship_profile(unit: Dictionary) -> Resource:
	var index: int = unit.get("encounter", -1)
	if index < 0 or index >= encounter_ledger.size(): return null
	return encounter_ledger[index].get("enemy_data")

func deployment(unit: Dictionary) -> Dictionary:
	var index: int = unit.get("encounter", -1)
	return encounter_ledger[index].get("defense_deployment", {}) if index >= 0 and index < encounter_ledger.size() else {}


func speed_multiplier(unit: Dictionary) -> float:
	var info := deployment(unit)
	if not info.is_empty() and not unit.mothership:
		return float(info.movement)
	var profile := ship_profile(unit)
	return profile.strategic_speed_multiplier if profile != null else 1.0

func arrival_damage(unit: Dictionary) -> int:
	var info := deployment(unit)
	if not info.is_empty() and not unit.mothership:
		return int(info.arrival_damage)
	var profile := ship_profile(unit)
	var factor: float = profile.homeworld_damage_multiplier if profile != null else 1.0
	return maxi(1, roundi(tuning.base_attack_damage * factor))

func _speed(unit: Dictionary) -> float:
	return _base_speed(unit) * pulses.factor(int(unit.encounter))

func _base_speed(unit: Dictionary) -> float:
	if invasion != null: return invasion.speed(self, unit)
	if unit.get("holding", false): return 0.0
	if unit.mothership:
		return tuning.mothership_speed if mothership_advancing else 0.0
	return tuning.enemy_speed * speed_multiplier(unit)

# Static gameplay geometry is shared by the player and hostile units.
var _route_obstacles: Array = []
var _unit_routes: Dictionary = {}
var _pursuit_obstacles: Array = []

func pursuit_obstacles() -> Array:
	if _pursuit_obstacles.is_empty():
		_pursuit_obstacles = route_obstacles().duplicate()
		for body in decorative_bodies:
			_pursuit_obstacles.append({"position": body.position, "radius": float(body.radius) * 1.553 + Routes.MARGIN})
	return _pursuit_obstacles

func set_pursuit_goal(unit: Dictionary, player: Vector3) -> void:
	var obstacles := pursuit_obstacles()
	player.y = 0.0
	var goal := Routes.outside(player, obstacles, unit.position)
	# If neighboring disks overlap, never route to an invalid point.
	if not Layout.bounds(layout_expansion).has_point(Routes.flat(goal)) or not Routes.clear_segment(goal, goal, obstacles):
		goal = unit.position
	unit.pursuit_goal = wire(goal)

func _refresh_player_pursuits(player: Vector3) -> bool:
	var active := false
	for unit in units:
		if available(unit) and unit.get("player_pursuit", false):
			active = true
			if pursuit_refresh_remaining <= 0.000001: set_pursuit_goal(unit, player)
	if active and pursuit_refresh_remaining <= 0.000001:
		pursuit_refresh_remaining = PLAYER_PURSUIT_INTERVAL
	return active

func route_obstacles() -> Array:
	if _route_obstacles.is_empty():
		_route_obstacles = [{"position": Vector3.ZERO, "radius": stellar_clearance()},
			{"position": home, "radius": 2.8 + Routes.MARGIN}]
		var radii := Layout.planetary_radii(encounter_ledger, geometry.get("planet_scales", {}))
		for key in anchors:
			_route_obstacles.append({"position": anchors[key], "radius": float(radii.get(key, 1.2)) + Routes.MARGIN})
	return _route_obstacles

func navigation_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if invasion == null: return PackedVector3Array([from, to])
	return Routes.path(from, to, route_obstacles(), Layout.bounds(layout_expansion))

func player_path(from: Vector3, to: Vector3, index: int) -> PackedVector3Array:
	if invasion != null and index == -3:
		to = Routes.outside(to, route_obstacles(), from)
	return navigation_path(from, to)

func _unit_path(unit: Dictionary) -> PackedVector3Array:
	var target := target_for(unit)
	var at: Vector3 = unit.position
	if invasion == null: return PackedVector3Array([at, target])
	var id: int = unit.encounter
	var path: PackedVector3Array = _unit_routes.get(id, PackedVector3Array())
	# Reuse the remaining leg until it has been consumed or the target changes.
	if path.size() >= 2 and path[-1].is_equal_approx(target):
		while path.size() > 2 and at.distance_to(path[1]) < Routes.EPSILON:
			path.remove_at(0)
		if Geometry3D.get_closest_point_to_segment(at, path[0], path[1]).distance_to(at) < Routes.EPSILON:
			_unit_routes[id] = path
			return path
	path = Routes.path(at, target, pursuit_obstacles(), Layout.bounds(layout_expansion))
	if unit.get("player_pursuit", false):
		# Refuse any route with an obstructed segment. In particular no
		# allowed-end exception through the celestial target is accepted.
		for i in range(1, path.size()):
			if not Routes.clear_segment(path[i - 1], path[i], pursuit_obstacles()):
				path = PackedVector3Array([at])
				break
	_unit_routes[id] = path
	return path

func route_seconds(unit: Dictionary) -> float:
	var speed := _base_speed(unit)
	if speed <= 0.0: return INF
	var route := _unit_path(unit).duplicate()
	route[0] = unit.position
	return pulses.route_seconds(Routes.length(route), speed, int(unit.encounter))

func _unit_waypoint(unit: Dictionary) -> Vector3:
	if invasion != null and _speed(unit) <= 0.0: return unit.position
	var path := _unit_path(unit)
	return path[1] if path.size() > 1 else unit.position

func moving_route(unit: Dictionary) -> Dictionary:
	if not available(unit): return {}
	var speed := _speed(unit)
	if speed <= 0.0: return {}
	var target := _unit_waypoint(unit)
	var origin: Vector3 = _unit_path(unit)[0] if invasion != null else unit.route_origin
	# Use the original route ray to suppress rounding drift from Vector3 motion
	# samples. A repositioned unit still uses its actual route to the target.
	if Geometry3D.get_closest_point_to_segment(unit.position, origin, target).distance_squared_to(unit.position) > 0.000001:
		origin = unit.position
	return {"position": unit.position, "origin": origin, "target": target, "speed": speed}

var poi_effects: RefCounted # Borrowed state-owned ledger, never copied or serialized here.

func relieve_pressure(amount: float) -> void:
	if invasion != null: return
	# Escalation and reveal are latched. Relief only adjusts the current meter.
	pressure = maxf(0.0, pressure - maxf(0.0, amount))


func pressure_rate() -> float:
	return tuning.pressure_per_second * (tuning.pressure_rate_multiplier if v2 else 1.0) * float(military.get("pressure", 1.0)) * (poi_effects.pressure_multiplier() if poi_effects != null else 1.0)

func reveal_threshold() -> float:
	return minf(tuning.mothership_reveal_pressure, tuning.pressure_maximum)

func _advance_pressure(seconds: float) -> bool:
	if invasion != null: return false
	if mothership_destroyed(): return false
	pressure = minf(tuning.pressure_maximum, pressure + seconds * pressure_rate())
	if v2 and not revealed and pressure >= reveal_threshold() - 0.00000001:
		revealed = true
		missiles.countdown = tuning.first_missile_seconds
	if mothership_advancing or pressure < tuning.pressure_maximum - 0.00000001:
		return false
	pressure = tuning.pressure_maximum
	mothership_advancing = true
	if not revealed:
		# Reveal immediately during the current movement/activity instead of pausing it.
		revealed = true
		reinforcement_remaining = tuning.first_reinforcement_seconds
	return true

func advance_time(seconds: float, from: Vector3, to: Vector3, carry: bool = false,
		observe_span: Callable = Callable()) -> Dictionary:
	var result: Dictionary = {"position": to, "contact": -1, "missile_contact": -1, "missile_event": false,
		"missile_shots": [], "revealed": false, "arrivals": 0, "spawned": [], "escalated": false,
		"decoy_changed": false, "elapsed": 0.0, "evacuation":[], "convoy_reward":0}
	if complete or contact >= 0 or missiles.pending >= 0 or failed() or seconds <= 0 or not is_finite(seconds): return result
	var player_velocity: Vector3 = (to - from) / seconds
	var elapsed: float = 0.0
	var spawn_blocked: bool = false
	if invasion != null and invasion.warning_pending and not carry:
		result.escalated = true
		invasion.warning_pending = false
	while elapsed < seconds or ((v2 or not decoy.is_empty()) and elapsed == seconds):
		var span: float = seconds - elapsed
		var event_time: float = span
		var event_unit: Dictionary = {}
		var event_kind: String = ""
		var hunting := invasion != null and _refresh_player_pursuits(from + player_velocity * elapsed)
		if hunting and pursuit_refresh_remaining <= event_time:
			event_time = pursuit_refresh_remaining
			event_kind = "pursuit_refresh"
		var contact_velocity := Vector3.ZERO
		if pulses.next_boundary() <= event_time:
			event_time = pulses.next_boundary()
			event_kind = "pulse_expiry"
		if not decoy.is_empty() and decoy.remaining <= event_time:
			event_time = decoy.remaining
			event_kind = "decoy_end"
		if poi_effects != null and poi_effects.next_boundary() <= event_time:
			event_time = poi_effects.next_boundary()
			event_kind = "poi_expiry"
		var reserve: Dictionary = {}
		for unit in units:
			if unit.status == "reserve" and not unit.get("punitive", false):
				reserve = unit
				break
		var reinforcement_clock: bool = invasion == null and ((not mothership_destroyed() and not reserve.is_empty()) if v2 else (not mothership_destroyed() and revealed and not reveal_pending and reinforcements_spawned < tuning.maximum_reinforcements))
		var active_limit: int = int(military.get("cap", 2)) if v2 else tuning.maximum_active_attackers
		var can_spawn: bool = reinforcement_clock and active_attackers() < active_limit
		if can_spawn and not spawn_blocked and reinforcement_remaining <= event_time:
			event_time = maxf(0.0, reinforcement_remaining)
			event_kind = "spawn"
		var rate := pressure_rate()
		if invasion == null and not mothership_destroyed() and not mothership_advancing and rate > 0:
			var limit: float = reveal_threshold() if v2 and not revealed else tuning.pressure_maximum
			var threshold: float = (limit - pressure) / rate
			if threshold <= event_time:
				event_time = maxf(0.0, threshold)
				event_kind = "pressure"
		var invasion_event := {}
		if invasion != null:
			invasion_event = invasion.event(event_time, not mothership_destroyed())
			if not invasion_event.kind.is_empty():
				event_time = invasion_event.time
				event_kind = "invasion"
		var punitive_due := _punitive_pending()
		if punitive_due and active_attackers() < active_limit and convoy.punitive_remaining <= event_time:
			event_time = convoy.punitive_remaining
			event_kind = "punitive"
		var convoy_time := convoy.leg_seconds() if convoy != null else INF
		for unit in units:
			if not available(unit): continue
			var pursuing := target_kind(unit) == "convoy"
			var hunting_player := target_kind(unit) == "player"
			var final_target := target_for(unit)
			var target: Vector3 = _unit_waypoint(unit)
			var waypoint := invasion != null and not target.is_equal_approx(final_target)
			var speed: float = _speed(unit)
			var velocity: Vector3 = (target - unit.position).normalized() * speed
			var arrival: float = unit.position.distance_to(target) / speed if speed > 0 and (not waypoint or not target.is_equal_approx(unit.position)) else INF
			if hunting_player and target.is_equal_approx(unit.position): arrival = INF
			if pursuing:
				# Solve the actual relative swept contact against the live
				# convoy, limiting prediction to the current uniform leg.
				arrival = hit_time(unit.position - convoy.position(), velocity - convoy.velocity(),
					Convoy.CONTACT_RADIUS, minf(span, convoy_time))
			var relative: Vector3 = from + player_velocity * elapsed - unit.position
			var withdrawing: bool = int(unit.encounter) == withdrawn_contact and relative.length() <= tuning.interception_radius + 0.001
			# Suppress only the already-declined overlapping sphere until separation.
			if int(unit.encounter) == withdrawn_contact and not withdrawing: withdrawn_contact = -1
			var hit: float = INF if carry or withdrawing else hit_time(relative, player_velocity - velocity, tuning.interception_radius, minf(span, arrival))
			if hit <= event_time:
				event_time = hit
				event_unit = unit
				event_kind = "contact"
				contact_velocity = velocity
			elif arrival <= event_time:
				if waypoint and not event_kind.is_empty() and arrival >= event_time - 0.000001: continue
				if pursuing and event_kind == "contact" and arrival >= event_time - 0.000001: continue
				var diverted: bool = not decoy.is_empty() and decoy.affected.has(unit.encounter)
				if diverted and arrival == event_time and event_kind in ["contact", "decoy_end"]: continue
				event_time = arrival
				event_unit = unit
				event_kind = "waypoint" if waypoint else ("decoy_end" if diverted else ("convoy_attack" if pursuing else ("pursuit_wait" if hunting_player else "arrival")))
			if not decoy.is_empty() and not unit.mothership and speed > 0 and not decoy.affected.has(unit.encounter):
				var entry := hit_time(unit.position - point(decoy.position), velocity, decoy.radius, minf(event_time, arrival))
				if is_finite(entry) and (entry < event_time or event_kind.is_empty()):
					event_time = entry
					event_unit = unit
					event_kind = "decoy_entry"
		# At an equal instant player contact wins, then the convoy waypoint,
		# then any attack. Indices give deterministic ordering within a type.
		if convoy_time <= event_time + 0.000001 and not (event_kind == "contact" and event_time <= convoy_time):
			event_time = minf(convoy_time, span)
			event_kind = "convoy_leg"
		var missile_event: Dictionary = {}
		if v2:
			missile_event = missiles.event(self, from + player_velocity * elapsed, player_velocity, event_time, carry, hit_time)
			if not missile_event.kind.is_empty() and (missile_event.kind != "waypoint" or event_kind.is_empty() or missile_event.time < event_time - 0.000001):
				event_time = missile_event.time
				event_kind = "missile"
		# Observe the consumed span with the current fleet and velocities. Events
		# at its endpoint change the roster for the following span.
		if observe_span.is_valid(): observe_span.call(event_time)
		for unit in units:
			if available(unit):
				unit.position = unit.position.move_toward(_unit_waypoint(unit), _speed(unit) * event_time)
		if hunting: pursuit_refresh_remaining = maxf(0.0, pursuit_refresh_remaining - event_time)
		if pulses.advance(event_time): result.pulse_changed = true
		if convoy != null:
			convoy.travel_span(event_time)
			if punitive_due:
				convoy.punitive_remaining = maxf(0, convoy.punitive_remaining - event_time)
		if not decoy.is_empty():
			decoy.remaining = maxf(0.0, decoy.remaining - event_time)
			var center := point(decoy.position)
			if event_kind == "decoy_end" or decoy.remaining <= 0.00000001 or decoy.affected.any(func(index):
				return unit_for(index).position.distance_squared_to(center) <= 0.00000001):
				clear_decoy()
				result.decoy_changed = true
		if v2:
			missiles.advance(event_time, self)
		if invasion != null: invasion.advance(event_time)
		if reinforcement_clock:
			reinforcement_remaining = maxf(0.0, reinforcement_remaining - event_time)
		elapsed += event_time
		var was_revealed := revealed
		if _advance_pressure(event_time): result.escalated = true
		if poi_effects != null: poi_effects.advance_seconds(event_time)
		if revealed and not was_revealed: result.revealed = true
		if event_kind.is_empty(): break
		if event_kind in ["pressure", "poi_expiry", "pulse_expiry", "waypoint", "pursuit_refresh", "pursuit_wait"]: continue
		if event_kind == "invasion":
			invasion.resolve(invasion_event, self, result, from + player_velocity * elapsed)
			if failed():
				result.position = from + player_velocity * elapsed
				break
			continue
		if event_kind == "decoy_end":
			continue
		if event_kind == "decoy_entry":
			if not decoy.is_empty():
				_divert(event_unit.encounter)
				result.decoy_changed = true
			continue
		if event_kind == "missile":
			if missile_event.kind == "shot":
				var missile: Dictionary = missiles.active[missile_event.id]
				result.missile_shots.append({"from": turrets[missile_event.site].position,
					"to": wire(missiles.position(missile, home)),
					"destroyed": missile.hull <= tuning.turret_missile_damage})
			missiles.resolve(missile_event, self)
			result.missile_event = true
			if missiles.pending >= 0 or failed():
				result.missile_contact = missiles.pending
				result.position = from + player_velocity * elapsed
				break
			continue
		if event_kind == "convoy_leg":
			if convoy.finish_leg():
				_release_pursuers()
				convoy.extract()
				result.evacuation.append({"type":"extracted"})
			else: _reconsider_pursuers()
			continue
		if event_kind == "convoy_attack":
			var threatened := convoy.pursuers.duplicate()
			if not convoy.attack(int(event_unit.encounter)): continue
			event_unit.status = "arrived"
			encounter_ledger[event_unit.encounter].resolution = "convoy_strike"
			if not decoy.is_empty(): decoy.affected.erase(event_unit.encounter)
			result.evacuation.append({"type":"hit", "integrity":convoy.integrity, "damage":convoy.attack_damage})
			if convoy.activity == "destroyed":
				for index in threatened:
					var pursuer := unit_for(index)
					pursuer.route_origin = pursuer.position
				pressure = minf(tuning.pressure_maximum, pressure + convoy.pressure_penalty)
				was_revealed = revealed
				if _advance_pressure(0.0): result.escalated = true
				if revealed and not was_revealed: result.revealed = true
				_queue_punitive()
				result.evacuation.append({"type":"destroyed", "pressure":convoy.pressure_penalty})
			continue
		if event_kind == "punitive":
			var elite := unit_for(convoy.punitive_index)
			var at: Variant = _punitive_spawn(from + player_velocity * elapsed, elite)
			if at == null:
				convoy.punitive_remaining = 2.0
				continue
			elite.position = at
			elite.route_origin = at
			elite.status = "active"
			elite.spawned = true
			result.spawned.append(elite.encounter)
			result.evacuation.append({"type":"punitive"})
			continue
		if event_kind == "spawn":
			var at: Variant = spawn_position(from + player_velocity * elapsed, reserve)
			if at == null or reserve.is_empty():
				# Retry at the next scheduled v2 attempt, independent of frame size.
				if v2: reinforcement_remaining = reserve_delay(reinforcements_spawned)
				else: spawn_blocked = true
				continue
			reserve.position = at
			reserve.route_origin = at
			reserve.status = "active"
			reserve.spawned = true
			reinforcements_spawned += 1
			reinforcement_remaining = reserve_delay(reinforcements_spawned) if v2 else tuning.reinforcement_interval_seconds
			result.spawned.append(reserve.encounter)
			if _offer_convoy_pursuit(reserve): result.evacuation.append({"type":"pursuit"})
			continue
		if event_kind == "contact":
			result.position = from + player_velocity * elapsed
			_record_contact(event_unit, result.position, player_velocity, contact_velocity)
			result.contact = contact
			if carry: deferred_seconds += maxf(0.0, seconds - elapsed)
			break
		if invasion != null:
			pulses.remove(int(event_unit.encounter))
			invasion.arrive(event_unit, self, result)
			if failed():
				result.position = from + player_velocity * elapsed
				break
			continue
		if event_unit.get("punitive", false):
			event_unit.holding = true
		else:
			event_unit.status = "arrived"
		if not decoy.is_empty(): decoy.affected.erase(event_unit.encounter)
		if event_unit.mothership:
			mothership_advancing = false
			result.position = from + player_velocity * elapsed
			break
		integrity = maxi(0, integrity - arrival_damage(event_unit))
		result.arrivals += 1
		if failed():
			mothership_advancing = false
			result.position = from + player_velocity * elapsed
			break
	result.elapsed = elapsed
	update_clear()
	return result

# Predict a meeting in distance travelled by the player. Enemy speed is per
# strategic second, so conversion to player distance is independent of FPS.
func intercept_point(index: int, player: Vector3) -> Vector3:
	if index == Convoy.MARKER and convoy != null and convoy.traveling():
		return convoy.rendezvous(player, 1.0 / tuning.seconds_per_distance)
	var unit: Dictionary = unit_for(index)
	if missiles.active.has(index):
		if invasion != null:
			return _route_intercept(missiles.remaining_path(missiles.active[index], home), missiles.speed(tuning, invasion), player)
		return _intercept(missiles.position(missiles.active[index], home), home, missiles.speed(tuning, invasion), player)
	if unit.is_empty() or not available(unit): return player
	if invasion != null:
		if unit.get("player_pursuit", false): return unit.position
		if _speed(unit) <= 0.0: return unit.position
		var path := _unit_path(unit).duplicate()
		path[0] = unit.position
		return _route_intercept(path, _speed(unit), player)
	return _intercept(unit.position, target_for(unit), _speed(unit), player)

# Earliest reachable point on the moving target's remaining route; travel to
# the candidate includes the player's own detours, at the same strategic speed.
func _travel_distance(from: Vector3, to: Vector3) -> float:
	var path := navigation_path(from, to)
	return Routes.length(path) if path.size() > 1 else INF

func _route_intercept(path: PackedVector3Array, speed: float, player: Vector3) -> Vector3:
	if path.size() < 2 or speed <= 0.0: return path[0]
	if path.size() == 2:
		var direct := _intercept(path[0], path[1], speed, player)
		if Routes.clear_segment(player, direct, route_obstacles(), true, true): return direct
	var elapsed := 0.0
	for i in range(1, path.size()):
		var duration := path[i - 1].distance_to(path[i]) / speed
		var end_time := elapsed + duration
		# Faster configured enemies can briefly cross a reachable stretch and
		# then outrun it. Test interior times as well as the leg endpoint.
		var samples := 8 if speed * tuning.seconds_per_distance >= 1.0 else 1
		for sample in range(1, samples + 1):
			var high := float(sample) / samples
			var endpoint := path[i - 1].lerp(path[i], high)
			if _travel_distance(player, endpoint) * tuning.seconds_per_distance > elapsed + duration * high: continue
			var low := float(sample - 1) / samples
			for iteration in 8:
				var fraction := (low + high) * 0.5
				var candidate := path[i - 1].lerp(path[i], fraction)
				if _travel_distance(player, candidate) * tuning.seconds_per_distance <= elapsed + duration * fraction:
					high = fraction
				else: low = fraction
			return path[i - 1].lerp(path[i], high)
		elapsed = end_time
	return path[-1]

func _intercept(at: Vector3, target: Vector3, speed: float, player: Vector3) -> Vector3:
	if speed <= 0.0: return at
	var relative := at - player
	var velocity: Vector3 = (target - at).normalized() * speed * tuning.seconds_per_distance
	var a: float = velocity.length_squared() - 1.0
	var b: float = 2.0 * relative.dot(velocity)
	var c: float = relative.length_squared()
	var root: float = INF
	if absf(a) < 0.000001:
		if b < 0: root = -c / b
	else:
		var discriminant: float = b*b - 4*a*c
		if discriminant >= 0:
			var first: float = (-b - sqrt(discriminant)) / (2*a)
			var second: float = (-b + sqrt(discriminant)) / (2*a)
			if first >= 0: root = first
			if second >= 0: root = minf(root, second)
	var until_arrival: float = at.distance_to(target) / maxf(velocity.length(), 0.000001)
	if not is_finite(root) or root > until_arrival: return target
	return at + velocity * root

## Checks whether another attacker would intercept the normal course from launch.
func approach_blocked(at: Vector3, speed: float, other: Vector3, other_speed: float, margin: float = 0.5) -> bool:
	var endpoint := _intercept(at, home, speed, start)
	var seconds: float = start.distance_to(endpoint) * tuning.seconds_per_distance
	if seconds <= 0.001: return true
	var velocity := (endpoint - start) / seconds
	var opposing := (home - other).normalized() * other_speed
	return is_finite(hit_time(start - other, velocity - opposing, tuning.interception_radius + margin, seconds))


func snapshot() -> Dictionary:
	var data: Dictionary = {"home": wire(home), "start": wire(start), "integrity": integrity, "maximum_integrity": tuning.base_integrity,
		"revealed": revealed, "reveal_pending": reveal_pending, "complete": complete, "contact": contact,
		"pressure": pressure, "maximum_pressure": tuning.pressure_maximum, "mothership_advancing": mothership_advancing,
		"mothership_eta": unit_for(mothership_index()).position.distance_to(home) / tuning.mothership_speed if mothership_advancing else 0.0,
		"construction_sites": construction_sites.duplicate(true), "turrets": turrets.duplicate(true),
		"reinforcement_remaining": reinforcement_remaining, "reinforcements_spawned": reinforcements_spawned, "deferred_seconds": deferred_seconds, "units": [], "anchors": {}}
	for unit in units:
		var copy: Dictionary = unit.duplicate()
		copy.position = wire(unit.position)
		copy.route_origin = wire(unit.route_origin)
		data.units.append(copy)
	for index in anchors: data.anchors[str(index)] = wire(anchors[index])
	if v2:
		data.v2 = true
		data.missiles = missiles.snapshot(home)
	if not pulses.snapshot().is_empty(): data.pulses = pulses.snapshot()
	if invasion != null:
		data.invasion = invasion.snapshot()
		if pursuit_refresh_remaining > 0.0: data.pursuit_refresh_remaining = pursuit_refresh_remaining
		if invasion.collapsed(self): data.command_collapse = true
		if planet_layout_version > 0: data.planet_layout_version = planet_layout_version
		data.erase("pressure")
		data.erase("maximum_pressure")
		var mother := unit_for(mothership_index())
		data.mothership_eta = 0.0
		if mothership_advancing and _base_speed(mother) > 0.0:
			data.mothership_eta = route_seconds(mother)
	if convoy != null: data.convoy = convoy.snapshot()
	if not military.is_empty(): data.military = military.duplicate()
	if not decoy.is_empty(): data.decoy = decoy.duplicate(true)
	if secured_reward_claimed: data.secured_reward_claimed = true
	if contact >= 0 and contact_voluntary: data.contact_voluntary = true
	if contact >= 0 and contact_bearing != null: data.contact_bearing = contact_bearing
	if contact >= 0 and contact_pursuit_bearing != null: data.contact_pursuit_bearing = contact_pursuit_bearing
	if contact >= 0 and contact_response >= 0: data.contact_response = contact_response
	if withdrawn_contact >= 0: data.withdrawn_contact = withdrawn_contact
	return data
func restore(data: Variant, configuration: Resource, encounters: Array, expansion: float = 0.0,
		system: int = 1, punitive_profile: Resource = null, invasion_rules: Resource = null) -> bool:
	if not data is Dictionary: return false
	_route_obstacles.clear()
	_pursuit_obstacles.clear()
	_unit_routes.clear()
	if not data.get("v2", false) is bool: return false
	v2 = data.get("v2", false)
	if data.has("invasion"):
		if not v2 or invasion_rules == null: return false
		invasion = Invasion.new()
		invasion.rules = invasion_rules
	var refresh: Variant = data.get("pursuit_refresh_remaining", 0.0)
	if not (refresh is int or refresh is float) or not is_finite(float(refresh)) or refresh < 0 or refresh > PLAYER_PURSUIT_INTERVAL: return false
	if invasion == null and refresh != 0.0: return false
	pursuit_refresh_remaining = float(refresh)
	if not number(data.get("planet_layout_version", 0), 0, 5): return false
	planet_layout_version = int(data.get("planet_layout_version", 0))
	if planet_layout_version > 0 and invasion == null: return false
	military.clear()
	if data.has("military"):
		if invasion != null: return false
		if not v2 or not Warfare.valid_plan(data.military, system): return false
		military = data.military.duplicate()
	layout_expansion = expansion
	if data.has("convoy"):
		if invasion != null: return false
		if not v2: return false
		convoy = Convoy.new()
		if not convoy.restore(data.convoy, expansion, system, punitive_profile): return false
		var doctrine: Dictionary = convoy.punitive_entry.get("defense_deployment", {})
		if doctrine.is_empty() != military.is_empty(): return false
		if not doctrine.is_empty() and (not Warfare.valid_deployment(doctrine, punitive_profile)
			or doctrine.role not in ["vanguard", "disruptor"]): return false
		for i in range(1, convoy.route.size()):
			if not Layout.clear_stellar_segment(convoy.route[i - 1], convoy.route[i], stellar_clearance()): return false
	var limit := Layout.bounds(expansion).end.x
	if not Navigation.valid_point(data.get("home"), false) or not Navigation.valid_point(data.get("start"), false): return false
	for key in ["revealed", "reveal_pending", "complete"]:
		if not data.get(key) is bool: return false
	if not number(data.get("integrity"), 1, configuration.base_integrity): return false
	if not data.get("units") is Array or data.units.size() < 3 or data.units.size() > 23 or not data.get("anchors") is Dictionary: return false
	var seen: Dictionary = {}
	var bosses: int = 0
	var spawned_count: int = 0
	var reserve_count: int = 0
	var initial_count: int = 0
	for unit in data.units:
		if not unit is Dictionary or not unit.get("mothership") is bool: return false
		if unit.get("status") not in ["active", "reserve", "neutralized", "arrived", "secured"]: return false
		if not unit.get("reinforcement", false) is bool or not unit.get("spawned", false) is bool: return false
		if not unit.get("punitive", false) is bool or not unit.get("holding", false) is bool: return false
		if not unit.get("player_pursuit", false) is bool or not number(unit.get("pursuit_launches", 0), 0, 1000000): return false
		if unit.has("pursuit_launches") and (invasion == null or unit.mothership or not unit.get("reinforcement", false) or not unit.get("spawned", false)): return false
		if unit.get("player_pursuit", false):
			if int(unit.get("pursuit_launches", 0)) <= 0 or not Navigation.valid_point(unit.get("pursuit_goal"), false): return false
			if absf(float(unit.pursuit_goal[0])) > limit or absf(float(unit.pursuit_goal[2])) > limit or absf(float(unit.pursuit_goal[1])) > 0.001: return false
		elif unit.has("pursuit_goal"): return false
		var punitive: bool = unit.get("punitive", false)
		if punitive:
			if convoy == null or unit.get("encounter") != convoy.punitive_index or unit.mothership or unit.reinforcement:
				return false
			if unit.status not in ["reserve", "active", "neutralized"] or unit.spawned != (unit.status != "reserve"): return false
			if unit.status != "reserve" and convoy.punitive_remaining > 0.0: return false
			if unit.get("holding", false) and unit.status == "reserve": return false
		elif unit.has("holding"): return false
		elif unit.get("reinforcement", false):
			reserve_count += 1
			if unit.mothership or unit.status == "reserve" and unit.get("spawned", false): return false
			if unit.status in ["active", "neutralized", "arrived"] and not unit.get("spawned", false): return false
			if unit.get("spawned", false): spawned_count += 1
		elif unit.get("spawned", false) or unit.status == "reserve": return false
		if not unit.mothership and not unit.get("reinforcement", false) and not punitive: initial_count += 1
		if not number(unit.get("encounter"), 0, encounters.size()-1): return false
		var index: int = int(unit.encounter)
		if seen.has(index) or encounters[index].kind != "battle" or unit.get("status") not in ["active", "reserve", "neutralized", "arrived", "secured"]: return false
		var entry: Dictionary = encounters[index]
		if punitive != bool(entry.get("punitive", false)): return false
		if punitive and (entry.enemy_data != punitive_profile or entry.get("defense_deployment", {}) != convoy.punitive_entry.get("defense_deployment", {})):
			return false
		var info: Dictionary = encounters[index].get("defense_deployment", {})
		if military.is_empty() != info.is_empty(): return false
		if not info.is_empty() and bool(unit.mothership) != (info.role == "mothership"): return false
		if not Navigation.valid_point(unit.get("position"), false): return false
		if not Navigation.valid_point(unit.get("route_origin", unit.position), false): return false
		if not military.is_empty():
			var origin: Vector3 = point(unit.get("route_origin", unit.position))
			if absf(origin.x) > limit or absf(origin.z) > limit: return false
		if absf(float(unit.position[0])) > limit or absf(float(unit.position[2])) > limit: return false
		if unit.status == "secured" and not data.complete and not unit.get("reinforcement", false): return false
		if data.complete and unit.status in ["active", "reserve"]: return false
		if encounters[index].completed != (unit.status not in ["active", "reserve"]): return false
		if unit.mothership:
			bosses += 1
			if unit.status == "arrived" or (data.complete and unit.status != "neutralized"): return false
		seen[index] = true
	if bosses != 1 or initial_count < (1 if invasion != null else 2) or not number(data.get("contact"), -1, encounters.size()-1): return false
	if invasion != null:
		if initial_count > 5 or reserve_count > 8: return false
	elif military.is_empty():
		if initial_count > (4 if v2 else 2) or (v2 and (reserve_count > 3 or (reserve_count > 0 and initial_count > 3))): return false
	elif initial_count != military.opening or reserve_count != military.reserves \
		or data.units.filter(func(item): return item.status == "active" and not item.mothership).size() > military.cap:
		return false
	for index in encounters.size():
		if encounters[index].has("defense_deployment") and not seen.has(index): return false
	tuning = configuration
	home = point(data.home)
	start = point(data.start)
	integrity = int(data.integrity)
	revealed = data.revealed
	reveal_pending = data.reveal_pending
	complete = data.complete
	var claimed: Variant = data.get("secured_reward_claimed", complete)
	if not claimed is bool or claimed != complete: return false
	secured_reward_claimed = claimed
	contact = int(data.contact)
	if not data.get("contact_voluntary", false) is bool: return false
	if not number(data.get("contact_response", -1), -1, 100) or not number(data.get("withdrawn_contact", -1), -1, encounters.size() - 1): return false
	contact_voluntary = data.get("contact_voluntary", false)
	var bearing: Variant = data.get("contact_bearing")
	if bearing != null and (contact < 0 or not (bearing is float or bearing is int) or not is_finite(float(bearing)) or absf(float(bearing)) > 180.0): return false
	contact_bearing = float(bearing) if bearing != null else null
	var pursuit: Variant = data.get("contact_pursuit_bearing")
	if pursuit != null and (contact < 0 or not (pursuit is float or pursuit is int) or not is_finite(float(pursuit)) or absf(float(pursuit)) < PURSUIT_REAR_LIMIT or absf(float(pursuit)) > 180.0): return false
	contact_pursuit_bearing = float(pursuit) if pursuit != null else null
	contact_response = int(data.get("contact_response", -1))
	withdrawn_contact = int(data.get("withdrawn_contact", -1))
	if (contact < 0 and (contact_voluntary or contact_response >= 0)) or (contact_voluntary and contact_response >= 0): return false
	var saved_pressure: Variant = data.get("pressure", 0.0)
	if not (saved_pressure is int or saved_pressure is float) or not is_finite(float(saved_pressure)) or saved_pressure < 0 or saved_pressure > 1000.0: return false
	if not data.get("mothership_advancing", false) is bool: return false
	pressure = minf(float(saved_pressure), tuning.pressure_maximum)
	mothership_advancing = data.get("mothership_advancing", false)
	if mothership_advancing and (not revealed or complete): return false
	var remaining: Variant = data.get("reinforcement_remaining", configuration.first_reinforcement_seconds if revealed else 0.0)
	var deferred: Variant = data.get("deferred_seconds", 0.0)
	if not (remaining is int or remaining is float) or not is_finite(float(remaining)) or remaining < 0 or remaining > 60: return false
	if not (deferred is int or deferred is float) or not is_finite(float(deferred)) or deferred < 0 or deferred > 1000: return false
	if not number(data.get("reinforcements_spawned", 0), 0, int(military.get("reserves", 3)) if v2 else configuration.maximum_reinforcements): return false
	reinforcement_remaining = float(remaining)
	deferred_seconds = float(deferred)
	reinforcements_spawned = int(data.get("reinforcements_spawned", 0))
	if invasion == null and spawned_count != reinforcements_spawned: return false
	if spawned_count > 0 and not revealed and not v2: return false
	if deferred_seconds > 0 and contact < 0: return false
	units.clear()
	for unit in data.units:
		var copy: Dictionary = unit.duplicate(true)
		copy.encounter = int(copy.encounter)
		copy.position = point(copy.position)
		copy.route_origin = point(copy.get("route_origin", unit.position))
		copy.reinforcement = bool(copy.get("reinforcement", false))
		copy.spawned = bool(copy.get("spawned", false))
		units.append(copy)
	if convoy != null:
		if complete and convoy.traveling(): return false
		if convoy.punitive_index >= 0 and unit_for(convoy.punitive_index).is_empty(): return false
		for index in convoy.pursuers:
			var unit := unit_for(index)
			if unit.is_empty() or unit.mothership or unit.status != "active" or unit.get("punitive", false): return false
		for index in convoy.attackers:
			var unit := unit_for(index)
			if unit.is_empty() or unit.mothership or unit.status != "arrived" or encounters[index].get("resolution") != "convoy_strike":
				return false
	for index in encounters.size():
		if encounters[index].get("punitive", false) and (convoy == null or convoy.punitive_index != index): return false
		if encounters[index].get("resolution") == "convoy_strike" and (convoy == null or not convoy.attackers.has(index)):
			return false

	if v2:
		if reveal_pending or (not revealed and (pressure >= reveal_threshold() - 0.00000001 or complete)): return false
	else:
		if not revealed and (neutralized_attackers() >= 1 or complete or reveal_pending): return false
		if revealed and not (neutralized_attackers() >= 1 or mothership_advancing or mothership_destroyed() or complete): return false
	if contact >= 0 and (unit_for(contact).is_empty() or not available(unit_for(contact))): return false
	if withdrawn_contact >= 0 and unit_for(withdrawn_contact).is_empty(): return false
	var expected: Dictionary = {}
	for index in encounters.size():
		if encounters[index].kind == "poi": expected[index] = true
	if data.anchors.size() not in [expected.size(), expected.size() + 1]: return false
	for key in data.anchors:
		if not str(key).is_valid_int() or not Navigation.valid_point(data.anchors[key], false): return false
		var index: int = int(key)
		if not expected.has(index) and index != -2: return false
		if absf(float(data.anchors[key][0])) > limit or absf(float(data.anchors[key][2])) > limit: return false
		anchors[index] = point(data.anchors[key])
	for index in expected:
		if not anchors.has(index): return false
	construction_sites = Installations.sites(home, anchors, encounters, expansion)
	var saved_turrets: Variant = data.get("turrets", {})
	if not Installations.valid_deployments(saved_turrets, construction_sites, Installations.free_sites(anchors, encounters), expansion, home, anchors): return false
	turrets = saved_turrets.duplicate(true)
	for turret in turrets.values():
		turret.position = wire(point(turret.position))
		turret.radius = float(turret.radius)
		turret.damage = int(turret.damage)
		turret.interval = int(turret.interval)
	if invasion != null:
		if not invasion.restore(data.invasion, invasion_rules.for_sector(system), self, encounters): return false
		if invasion.opening_relief and system != 1: return false
	encounter_ledger = encounters
	if v2 and (not missiles.restore(data.get("missiles"), self) or (contact >= 0 and missiles.pending >= 0)): return false
	return _restore_decoy(data.get("decoy", {})) and pulses.restore(data.get("pulses", {}), self)
static func number(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value == floor(value) and value >= low and value <= high
