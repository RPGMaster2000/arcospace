extends RefCounted
## Repeatable production exchanges for the Bench and native capture harness.
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Adaptive = preload("res://cards/75_adaptive_command.tres")
const Discharge = preload("res://cards/57_emergency_discharge.tres")
const Power = preload("res://cards/82_power_siphon.tres")
const Theft = preload("res://cards/22_energy_siphon.tres")
const Fortress = preload("res://cards/124_fortress_salvo.tres")
const Upgrade = preload("res://cards/11_reactor_upgrade.tres")
const Sabotage = preload("res://cards/67_sabotage_operation.tres")
const Jam = preload("res://cards/145_reactor_blackout.tres")
const Repair = preload("res://cards/03_hull_patch.tres")
const Cargo = preload("res://cards/23_cargo_raid.tres")
const CrewCapture = preload("res://cards/24_crew_capture.tres")

const CASES := [
	{"id": "adaptive", "label": "Adaptive Command +2", "card": Adaptive, "level": 2,
		"self": {"shields": 0}},
	{"id": "discharge", "label": "Emergency Discharge +1", "card": Discharge, "level": 1,
		"self": {"shields": 3}, "target": {"shields": 18}},
	{"id": "power", "label": "Power Siphon", "card": Power, "target": {"shields": 8}},
	{"id": "theft", "label": "Energy Siphon · partial transfer", "card": Theft, "target": {"energy": 3}},
	{"id": "fortress-repair", "label": "Fortress Salvo · damaged Hull", "card": Fortress, "self": {"hull": 12}},
	{"id": "fortress-field", "label": "Fortress Salvo · intact Hull", "card": Fortress},
	{"id": "reactor", "label": "Reactor Upgrade", "card": Upgrade},
	{"id": "sabotage", "label": "Sabotage Operation · Reactor offline", "card": Sabotage, "target": {"reactor": 1}},
	{"id": "jam", "label": "Reactor Blackout · persistent disruption", "card": Jam},
	{"id": "repair-block", "label": "Emergency Repairs · spend repair block", "card": Repair,
		"self": {"hull": 17}, "effect": {"kind": "repair_block", "amount": 1}},
	{"id": "skill", "label": "Reactor Upgrade · Industrial Reserve", "card": Upgrade,
		"self": {"skill_passives": {"industrial_reserve": 4}}},
	{"id": "cargo", "label": "Cargo Raid · Materials collection", "card": Cargo, "target": {"materials": 2}},
	{"id": "crew", "label": "Crew Capture · communications transfer", "card": CrewCapture, "target": {"crew": 3}},
]
const WEAPON_CASES := [
	{"id": "rail-light", "label": "Kinetic Salvage · full Shield absorption",
		"card": preload("res://cards/126_kinetic_salvage.tres"), "target": {"shields": 12}},
	{"id": "rail-heavy", "label": "Siege Driver · collapse and Hull overflow",
		"card": preload("res://cards/30_siege_driver.tres"), "target": {"shields": 9}, "ship": 2},
	{"id": "plasma", "label": "Plasma Strike · direct Hull impact",
		"card": preload("res://cards/13_plasma_strike.tres"), "target": {"shields": 0}},
	{"id": "cutting-beam", "label": "Siege Lance · sustained beam",
		"card": preload("res://cards/85_siege_lance.tres"), "target": {"shields": 26}, "ship": 3},
	{"id": "missile", "label": "Missile Barrage · guided salvo",
		"card": preload("res://cards/27_missile_barrage.tres"), "target": {"shields": 12}, "actor": "enemy"},
	{"id": "pulse-overflow", "label": "Laser Burst · overflow and second volley",
		"card": preload("res://cards/12_laser_burst.tres"), "target": {"shields": 4}, "actor": "enemy", "ship": 4},
	{"id": "siphon", "label": "Power Siphon · projectile and reserve recovery",
		"card": Power, "target": {"shields": 8}},
	{"id": "blocked", "label": "Plasma Strike · Hull guard absorbs the hit",
		"card": preload("res://cards/13_plasma_strike.tres"), "target": {"shields": 0},
		"effect": {"kind": "hull_guard", "amount": 10}},
]


static func card_for(sample: Dictionary) -> Resource:
	return sample.card.with_upgrade(int(sample.get("level", 0)))


static func prepare(board: Node, sample: Dictionary, side: String, slot: int) -> Resource:
	var other := "enemy" if side == "player" else "player"
	var actor: Dictionary = board.ship_snapshot(side)
	var target: Dictionary = board.ship_snapshot(other)
	for state in [actor, target]:
		state.merge({"hull": state.hull_capacity, "shields": 11, "materials": 50, "energy": 50, "crew": 50,
			"reactor": 3, "synthesizer": 3, "quarters": 3}, true)
		for key in ["skill_passives", "used_skill_passives", "armed_trap", Persistent.ACTIVE, Persistent.HISTORY]:
			state.erase(key)
	actor.merge(sample.get("self", {}).duplicate(true), true)
	target.merge(sample.get("target", {}).duplicate(true), true)
	if sample.has("effect"):
		Persistent.apply(sample.effect, "bench-condition", "Bench condition", target, actor)
	board.apply_ship_snapshot(side, actor)
	board.apply_ship_snapshot(other, target)
	var hand: Node = board.hand if side == "player" else board.enemy_hand
	var prepared := card_for(sample)
	hand.forget_slot(slot)
	hand.cards[slot] = prepared
	board.current_actor = side
	board.enemy_timer.paused = true
	board.refresh_display()
	return prepared
