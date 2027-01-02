extends RefCounted
## Versioned preparation deck for newly launched player-pursuit fighters.
## Stable save contract: do not reorder/change this V1 pool or seed token;
## a saved response is the index in its encounter's deterministic hand.
const POOL_V1: Array[Dictionary] = [
	{"id": "red_alert", "title": "Red Alert", "modifiers": {"shields": 4, "energy": -3}, "hull": 0, "emp_cap": false},
	{"id": "evasive_maneuvers", "title": "Evasive Maneuvers", "modifiers": {"emp_pulse_charge": 3, "shields": -4}, "hull": 0, "emp_cap": true},
	{"id": "overcharge_weapons", "title": "Overcharge Weapons", "modifiers": {"energy": 5}, "hull": -3, "emp_cap": false},
	{"id": "emergency_muster", "title": "Emergency Muster", "modifiers": {"crew": 4, "materials": -3}, "hull": 0, "emp_cap": false},
	{"id": "rapid_fabrication", "title": "Rapid Fabrication", "modifiers": {"materials": 4, "crew": -3}, "hull": 0, "emp_cap": false},
	{"id": "reroute_power", "title": "Reroute Power", "modifiers": {"energy": 4, "shields": -3}, "hull": 0, "emp_cap": false},
	{"id": "pulse_priming", "title": "Pulse Priming", "modifiers": {"emp_pulse_charge": 2, "energy": -3}, "hull": 0, "emp_cap": true}
]
const HOLD_COURSE := {"id": "hold_course", "title": "Hold Course", "modifiers": {}, "hull": 0, "emp_cap": false}
const CHOICE_COUNT := 4

static func generated_for(unit: Dictionary) -> bool:
	return unit.get("player_pursuit", false) and int(unit.get("pursuit_launches", 0)) > 0

static func hand(seed_value: int, system: int, encounter: int, launch: int) -> Array[Dictionary]:
	# The hand is a pure function of already-persisted identities, independent
	# of world, launch, combat and cosmetic RNGs. Returning copies prevents
	# preview code from accidentally changing the authored deck.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%d:%d:contact-preparations-v1" % [seed_value, system, encounter, launch])
	var available: Array[Dictionary] = POOL_V1.duplicate(true)
	var options: Array[Dictionary] = []
	for pick in range(CHOICE_COUNT - 1):
		options.append(available.pop_at(rng.randi_range(0, available.size() - 1)))
	options.append(HOLD_COURSE.duplicate(true))
	return options

static func caps_emp(option: Dictionary, ordinal: int) -> bool:
	# Generated options carry their own cap as part of their immutable
	# definition. For historical fixed choices, preserve slot 1's original
	# authored contract (including custom Inspector tuning).
	return bool(option.get("emp_cap", ordinal == 1))
