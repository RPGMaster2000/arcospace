extends RefCounted
## Deterministic production cards and starting conditions shared by the Combat Bench and captures.
const TRAPS = preload("res://scripts/cards/card_library.gd").TRAP_CARDS
const TRIGGER_SLOT := 0
const TRAP_SLOT := 5
const TRIGGERS := {
	"screen": preload("res://cards/28_breach_charge.tres"),
	"plating": preload("res://cards/13_plasma_strike.tres"),
	"salvo": preload("res://cards/12_laser_burst.tres"),
	"pursuit": preload("res://cards/02_shield_array.tres"),
	"emergency": preload("res://cards/13_plasma_strike.tres"),
	"reserve": preload("res://cards/14_energy_surge.tres"),
	"salvage": preload("res://cards/14_energy_surge.tres"),
	"reclaim": preload("res://cards/13_plasma_strike.tres"),
	"absorb": preload("res://cards/12_laser_burst.tres"),
	"reflect": preload("res://cards/12_laser_burst.tres"),
	"agent": preload("res://cards/22_energy_siphon.tres"),
	"counter": preload("res://cards/67_sabotage_operation.tres"),
}
const SHIELDS := {"screen": 7, "plating": 1, "emergency": 3, "reclaim": 2}


static func fixture(trap: Resource) -> Resource:
	return TRIGGERS[trap.effects.trap.kind]


static func install(board: Node, trap: Resource, holder: String, trigger: Resource,
		legacy := false, condition := 0, reset_stats := true) -> void:
	var actor := "enemy" if holder == "player" else "player"
	var receiver: Dictionary = board.ship_snapshot(holder)
	var initiator: Dictionary = board.ship_snapshot(actor)
	var kind: String = trap.effects.trap.kind
	if reset_stats:
		for ship in [receiver, initiator]:
			ship.hull = ship.hull_capacity
			ship.shields = 10
			ship.materials = 25
			ship.energy = 20
			ship.crew = 24
			ship.reactor = 3
			ship.synthesizer = 3
			ship.quarters = 3
		receiver.shields = SHIELDS.get(kind, 10)
		if kind == "plating": initiator.shields = 2
		if condition in [3, 4]:
			initiator.hull = 2
			initiator.shields = 1 if condition == 4 else 0
		if condition == 4:
			receiver.hull = 2
			receiver.shields = 1
	var execution = board.Execution
	execution.Traps.arm(trap, receiver, TRAP_SLOT, board.turn_number)
	if legacy:
		receiver.armed_trap.erase("strike")
		receiver.armed_trap.amount = execution.Traps.PREVIOUS_AMOUNTS[kind]
	if condition in [1, 2]:
		var effect := "shield_suppression" if condition == 1 else "production_guard"
		execution.Persistent.apply({"kind": effect, "amount": 20}, "", "Bench condition", initiator, receiver)
	var holding_hand: Node = board.hand if holder == "player" else board.enemy_hand
	var acting_hand: Node = board.hand if actor == "player" else board.enemy_hand
	holding_hand.forget_slot(TRAP_SLOT)
	holding_hand.cards[TRAP_SLOT] = trap
	acting_hand.forget_slot(TRIGGER_SLOT)
	acting_hand.cards[TRIGGER_SLOT] = trigger
	board.apply_ship_snapshot(holder, receiver)
	board.apply_ship_snapshot(actor, initiator)
	board.enemy_timer.paused = true
	board.current_actor = actor
	board.refresh_display()
