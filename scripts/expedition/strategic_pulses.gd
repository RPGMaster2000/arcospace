extends RefCounted
## Pure strategic-second ledger. Affect only ship travel, not missiles, cooldowns,
## combat stats or homeworld attack clocks.
const DISRUPTION := "disruption"
const ION := "ion"
const KINDS := [DISRUPTION, ION]
const CAPACITY := 2
const PRICE := {DISRUPTION: 10, ION: 8}
const TITLES := {DISRUPTION: "Disruption Pulse", ION: "Ion Pulse"}
const SLOW_SECONDS := 12.0
const SLOW_FACTOR := 0.6
const ION_SECONDS := 10.0
const ION_RANGE := 14.0
const EPS := 0.00000001
var slow := 0.0
var ion: Dictionary = {}

func factor(index: int) -> float:
	if ion.has(str(index)): return 0.0
	return SLOW_FACTOR if slow > 0.0 else 1.0

func next_boundary() -> float:
	var result := slow if slow > 0.0 else INF
	for remaining in ion.values():
		result = minf(result, float(remaining))
	return result

func advance(seconds: float) -> bool:
	var changed := slow > 0.0 and slow <= seconds + EPS
	slow = maxf(0.0, slow - seconds)
	if slow <= EPS: slow = 0.0
	for key in ion.keys():
		var remaining: float = float(ion[key]) - seconds
		if remaining <= EPS:
			ion.erase(key)
			changed = true
		else: ion[key] = remaining
	return changed

func remove(index: int) -> void:
	ion.erase(str(index))

func clear() -> void:
	slow = 0.0
	ion.clear()

func snapshot() -> Dictionary:
	return {} if slow <= 0.0 and ion.is_empty() else {"slow":slow, "ion":ion.duplicate()}

static func valid_seconds(value: Variant, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.0 and value <= maximum

func restore(value: Variant, fleet: RefCounted) -> bool:
	clear()
	if not value is Dictionary: return false
	if value.is_empty(): return true
	if fleet.invasion == null or fleet.complete or value.size() != 2 or not valid_seconds(value.get("slow"), SLOW_SECONDS) or not value.get("ion") is Dictionary:
		return false
	for key in value.ion:
		if not key is String or not key.is_valid_int() or str(int(key)) != key: return false
		var unit: Dictionary = fleet.unit_for(int(key))
		if unit.is_empty() or not fleet.available(unit) or not valid_seconds(value.ion[key], ION_SECONDS) or value.ion[key] <= 0:
			return false
		ion[key] = float(value.ion[key])
	slow = float(value.slow)
	return true

# Exact arrival forecast across the two overlapping expiry clocks.
func route_seconds(distance: float, base_speed: float, index: int) -> float:
	if base_speed <= 0: return INF
	var frozen: float = float(ion.get(str(index), 0.0))
	var slow_after := maxf(0.0, slow - frozen)
	var slow_distance := base_speed * SLOW_FACTOR * slow_after
	if distance <= slow_distance: return frozen + distance / (base_speed * SLOW_FACTOR)
	return frozen + slow_after + (distance - slow_distance) / base_speed
