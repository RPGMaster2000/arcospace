extends RefCounted
## Deterministic gameplay fixture: launch one actual reserve with a seeded
## pursuit roll, then place it in open chart space for the UI/contact test.
static func launch(fleet: RefCounted) -> int:
	for key in fleet.invasion.planets:
		var post: Dictionary = fleet.invasion.planets[key]
		for index in post.fighters:
			var unit: Dictionary = fleet.unit_for(index)
			if unit.status not in ["reserve", "neutralized", "arrived"]: continue
			var launch_number := int(unit.get("pursuit_launches", 0)) + 1
			var seed_value := 0
			while not fleet.invasion.rolls_player_pursuit(str(seed_value), index, launch_number):
				seed_value += 1
			post.seed = str(seed_value)
			var events := {"spawned": []}
			fleet.invasion.resolve({"kind": "fighter", "planet": int(key)}, fleet, events, fleet.start)
			if not events.spawned.has(index): continue
			var safe: Rect2 = fleet.Layout.bounds(fleet.layout_expansion).grow(-4.0)
			for x in range(-4, 5):
				for z in range(-4, 5):
					var at := Vector3(safe.size.x * x / 8.0, 0, safe.size.y * z / 8.0)
					if not fleet.Routes.clear_segment(at, at, fleet.pursuit_obstacles()): continue
					if fleet.units.any(func(other): return other.encounter != index and fleet.available(other) and other.position.distance_to(at) < 7.0): continue
					unit.position = at
					unit.route_origin = at
					fleet.set_pursuit_goal(unit, fleet.start)
					return index
			return index
	return -1
