extends RefCounted

const FIRST_ID = 1000
const EPSILON = 0.000001
const PRIORITY = {"": 0, "waypoint": 1, "launch": 2, "impact": 3, "intercept": 4, "shot": 5}
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const Navigation = preload("res://scripts/expedition/navigation_state.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
var active: Dictionary = {}
var pending := -1
var next_id := FIRST_ID
var countdown := 0.0
var cooldowns: Dictionary = {}

static func point(wire: Array) -> Vector3:
	return Vector3(wire[0], wire[1], wire[2])

func position(missile: Dictionary, home: Vector3) -> Vector3:
	if missile.has("path"): return Routes.leg(missile.path, float(missile.remaining)).position
	var origin: Vector3 = missile.origin
	return home + (origin - home).normalized() * float(missile.remaining)

func remaining_path(missile: Dictionary, home: Vector3) -> PackedVector3Array:
	if not missile.has("path"): return PackedVector3Array([position(missile, home), home])
	var points: PackedVector3Array = missile.path
	var leg := Routes.leg(points, float(missile.remaining))
	var result := PackedVector3Array([leg.position])
	result.append_array(points.slice(leg.index))
	return result

func speed(tuning: Resource, invasion: RefCounted = null) -> float:
	if invasion != null: return maxf(0.01, tuning.player_speed * invasion.rules.missile_speed)
	return float(tuning.enemy_speed) * float(tuning.missile_speed_multiplier)

func event(fleet: RefCounted, player: Vector3, velocity: Vector3, span: float, carry: bool,
		sweep: Callable) -> Dictionary:
	var best := {"time": span, "kind": ""}
	if fleet.invasion == null and fleet.revealed and not fleet.mothership_destroyed() and speed(fleet.tuning, fleet.invasion) > 0.0 and countdown <= span + EPSILON:
		best = {"time": minf(span, countdown), "kind": "launch"}
	var missile_speed := speed(fleet.tuning, fleet.invasion)
	var sites: Array = fleet.turrets.keys()
	sites.sort()
	for id in active:
		var missile: Dictionary = active[id]
		var at: Vector3
		var next: Vector3 = fleet.home
		var distance: float = missile.remaining
		var kind := "impact"
		if missile.has("path"):
			var leg := Routes.leg(missile.path, distance)
			at = leg.position
			next = leg.target
			distance = at.distance_to(next)
			if leg.index < missile.path.size() - 1: kind = "waypoint"
		else: at = position(missile, fleet.home)
		var motion: Vector3 = (next - at).normalized() * missile_speed
		var arrival := distance / missile_speed if missile_speed > 0.0 else INF
		if _before(arrival, kind, best):
			best = {"time": minf(arrival, span), "kind": kind, "id": id}
		if not carry:
			var hit: float = sweep.call(player - at, velocity - motion,
				fleet.tuning.interception_radius, minf(span, arrival))
			if _before(hit, "intercept", best):
				best = {"time": hit, "kind": "intercept", "id": id}
		for site in sites:
			var turret: Dictionary = fleet.turrets[site]
			var ready := float(cooldowns.get(site, 0.0))
			var window := minf(span, arrival) - ready
			if window < -EPSILON: continue
			var radius: float = turret.radius
			var relative := at - point(turret.position) + motion * ready
			var enter: float = 0.0 if relative.length_squared() <= (radius + EPSILON) ** 2 \
				else sweep.call(relative, motion, radius, maxf(0.0, window))
			var fire := enter + ready
			if _before(fire, "shot", best):
				best = {"time": minf(fire, span), "kind": "shot", "id": id, "site": site}
	return best

static func _before(time: float, kind: String, best: Dictionary) -> bool:
	return time < float(best.time) - EPSILON or (absf(time - float(best.time)) <= EPSILON
		and int(PRIORITY[kind]) > int(PRIORITY[best.kind]))

func advance(seconds: float, fleet: RefCounted) -> void:
	if fleet.invasion == null and fleet.revealed: countdown = maxf(0.0, countdown - seconds)
	for missile in active.values():
		missile.remaining = maxf(0.0, float(missile.remaining) - speed(fleet.tuning, fleet.invasion) * seconds)
	for site in cooldowns:
		cooldowns[site] = maxf(0.0, float(cooldowns[site]) - seconds)

func resolve(action: Dictionary, fleet: RefCounted) -> void:
	var id: int = action.get("id", -1)
	match action.kind:
		"launch":
			countdown = maxf(0.1, fleet.tuning.missile_interval)
			if active.size() >= fleet.tuning.maximum_missiles: return
			var origin: Vector3 = fleet.unit_for(fleet.mothership_index()).position
			if origin.distance_to(fleet.home) <= EPSILON: return
			active[next_id] = {"origin": origin, "remaining": origin.distance_to(fleet.home), "hull": fleet.tuning.missile_hull}
			next_id += 1
		"impact":
			active.erase(id)
			var damage: int = roundi(fleet.tuning.base_integrity * fleet.invasion.rules.missile_damage) if fleet.invasion != null else fleet.tuning.missile_home_damage
			fleet.integrity = maxi(0, fleet.integrity - damage)
		"shot":
			cooldowns[action.site] = fleet.tuning.turret_missile_interval
			active[id].hull -= fleet.tuning.turret_missile_damage
			if active[id].hull <= 0: active.erase(id)
		"intercept":
			pending = id

func launch_from(origin: Vector3, fleet: RefCounted) -> void:
	var path: PackedVector3Array = fleet.navigation_path(origin, fleet.home)
	var distance := Routes.length(path)
	if distance <= EPSILON: return
	active[next_id] = {"origin": origin, "remaining": distance, "hull": fleet.tuning.missile_hull}
	if fleet.invasion != null: active[next_id].path = path
	next_id += 1

func snapshot(home: Vector3) -> Dictionary:
	var records: Array = []
	for id in active:
		var missile: Dictionary = active[id]
		var origin: Vector3 = missile.origin
		var at := position(missile, home)
		var record := {"id": id, "origin": [origin.x, origin.y, origin.z], "position": [at.x, at.y, at.z],
			"remaining": missile.remaining, "hull": missile.hull}
		if missile.has("path"):
			var wire: Array = []
			for p in missile.path: wire.append([p.x, p.y, p.z])
			record.path = wire
		records.append(record)
	return {"active": records, "pending": pending, "next_id": next_id, "countdown": countdown,
		"cooldowns": cooldowns.duplicate()}

func restore(data: Variant, fleet: RefCounted) -> bool:
	if not data is Dictionary or not data.get("active") is Array or data.active.size() > (128 if fleet.invasion != null else 8): return false
	if not _integer(data.get("next_id"), FIRST_ID, 2147483647) or not _number(data.get("countdown"), 120.0): return false
	next_id = int(data.next_id)
	countdown = float(data.countdown)
	if not _integer(data.get("pending"), -1, next_id - 1) or not data.get("cooldowns") is Dictionary: return false
	pending = int(data.pending)
	for record in data.active:
		if not record is Dictionary or not _integer(record.get("id"), FIRST_ID, next_id - 1): return false
		var id := int(record.id)
		if active.has(id) or not Navigation.valid_point(record.get("origin"), false): return false
		var origin := point(record.origin)
		if not Layout.bounds(fleet.layout_expansion).has_point(Vector2(origin.x, origin.z)): return false
		var path := PackedVector3Array([origin, fleet.home])
		if record.has("path"):
			if fleet.invasion == null or not record.path is Array or record.path.size() < 2 or record.path.size() > 256: return false
			path.clear()
			for p in record.path:
				if not Navigation.valid_point(p, false): return false
				path.append(point(p))
			if not path[0].is_equal_approx(origin) or not path[-1].is_equal_approx(fleet.home): return false
			for i in range(1, path.size()):
				if not Layout.bounds(fleet.layout_expansion).has_point(Routes.flat(path[i])): return false
				if not Routes.clear_segment(path[i - 1], path[i], fleet.route_obstacles(), i == 1, i == path.size() - 1): return false
		if not _number(record.get("remaining"), Routes.length(path) + EPSILON): return false
		if not _integer(record.get("hull"), 1, 100): return false
		var missile := {"origin": origin, "remaining": float(record.remaining), "hull": int(record.hull)}
		if record.has("path"): missile.path = path
		if not Navigation.valid_point(record.get("position"), false): return false
		if point(record.position).distance_to(position(missile, fleet.home)) > 0.001: return false
		if fleet.invasion != null and not record.has("path"):
			var new_path: PackedVector3Array = fleet.navigation_path(point(record.position), fleet.home)
			if new_path.size() > 1:
				missile.origin = new_path[0]
				missile.path = new_path
				missile.remaining = Routes.length(new_path)
		active[id] = missile
	for site in data.cooldowns:
		if not fleet.turrets.has(site) or not _number(data.cooldowns[site], 30.0): return false
		cooldowns[site] = float(data.cooldowns[site])
	if not fleet.revealed or fleet.complete:
		return pending == -1 and active.is_empty() and countdown == 0.0 and cooldowns.is_empty()
	return pending == -1 or active.has(pending)

static func _number(value: Variant, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.0 and value <= high

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == floor(value)
