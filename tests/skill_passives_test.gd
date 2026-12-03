extends SceneTree

const Execution = preload("res://scripts/combat/combat_execution.gd")
const Passives = Execution.Skills
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const State = preload("res://scripts/combat/ship_combat_state.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const Card = preload("res://scripts/cards/card_data.gd")

var failures := 0


func _initialize() -> void:
	var actor := ship({"opening_volley": 2, "shield_breach": 3, "boarding_supplies": 2,
		"system_shock": 3, "production_dividend": 3, "coordinated_action": 2})
	var enemy := ship({"impact_dampening": 2, "capacitor_absorption": 3, "last_stand": 5})
	enemy.shields = 3
	var attack := card({"damage": 7})
	var forecast := Forecast.predict(attack, actor, enemy)
	var played = Execution.resolve(attack, false, actor, enemy)
	check(played != null and enemy.hull == 26 and enemy.energy == 23 and actor.energy == 21, "Shield break, absorption, opening attack and Hull guard resolve together")
	check(forecast.outcomes[0].actor == actor and forecast.outcomes[0].target == enemy, "Detached forecasts use the same passive resolution")
	Execution.resolve(attack, false, actor, enemy)
	check(enemy.hull == 19 and actor.energy == 19, "Attack and guards consumed once")
	var sabotage := card({"enemy_production": {"reactor": -1}, "steal": {"crew": 2}, "reactor": 1})
	Execution.resolve(sabotage, false, actor, enemy)
	check(enemy.reactor == 1 and enemy.hull == 16 and actor.crew == 24 and actor.materials == 23, "Actual theft, production gain and reduction trigger")
	Execution.resolve(sabotage, false, actor, enemy)
	check(enemy.hull == 16 and actor.materials == 23, "System Shock is bounded and non-recursive")
	Execution.resolve(attack, false, actor, enemy)
	check(enemy.hull == 9 and enemy.shields == 5, "Last Stand activates on crossing half Hull")
	_test_traps()
	_test_shields()
	_test_success()
	print("Skill passives: %d failures" % failures)
	quit(1 if failures else 0)


func _test_traps() -> void:
	var defender := ship({"rapid_deployment": 1, "reactive_payload": 2, "battlefield_recovery": 3,
		"reactive_recovery": 3, "reactive_capacitors": 3})
	var attacker := ship({"reserve_recovery": 2})
	defender.hull = 18
	defender.shields = 0
	var trap: Resource = Cards.TRAP_CARDS[2]
	var armed = Execution.resolve(trap, false, defender, attacker, null, null, "", false, 1)
	check(armed != null and armed.armed and armed.paid == trap.cost - 1, "First armed Trap uses shared discount")
	var attack := card({"damage": 4})
	attacker.shields = 0
	var exchange = Execution.resolve(attack, false, attacker, defender)
	check(exchange.hull_damage.has("trap") and exchange.hull_damage.trap_damage == int(trap.effects.trap.strike) + 2,
		"Reactive Payload adds to the authoritative retaliation result")
	check(defender.hull == 17 and defender.shields == 3 and defender.materials == 23 - trap.cost + 1,
		"Trap recovery and barrier triggers stay in the exchange")
	var rearm = Execution.resolve(trap, false, defender, attacker, null, null, "", false, 1)
	check(rearm.paid == trap.cost, "Second trap pays normal cost")
	var disarm = Execution.resolve(trap, true, defender, attacker, null, null, "", false, 1)
	check(disarm.disarmed and not defender.get(Passives.USED, {}).has("reserve_recovery"), "Disarming does not count as discard")
	var resumed := Checkpoint._normalized_ship(JSON.parse_string(JSON.stringify(defender)))
	check(Passives.valid_state(resumed) and Passives.available(resumed, "battlefield_recovery") == 0,
		"JSON-restored battle state retains consumed passives")


func _test_shields() -> void:
	var actor := ship({"shield_amplification": 3, "discharge_recovery": 2, "repair_efficiency": 3})
	var target := ship({})
	var modifier := preload("res://scripts/combat_modifier.gd").new()
	modifier.configure(3)
	modifier.active = true
	var defense := card({"shields": 4})
	Execution.resolve(defense, false, actor, target, modifier)
	check(actor.shields == 5 and Passives.available(actor, "shield_amplification") == 3, "Solar Flare suppresses the restoration trigger")
	modifier.active = false
	Execution.resolve(defense, false, actor, target, modifier)
	check(actor.shields == 12, "First restored Shields receive the skill amount")
	actor.hull = 14
	Execution.resolve(card({"hull": 4, "shield_sacrifice": 3}), false, actor, target, modifier)
	check(actor.hull == 21 and actor.crew == 22, "Actual repair and Shield sacrifice qualify")
	modifier.free()


func _test_success() -> void:
	var actor := ship({"production_dividend": 3, "system_shock": 3, "reserve_recovery": 2,
		"signal_analysis": 2, "interference_protocol": 3, "adaptive_supplies": 2, "tactical_intelligence": 2})
	var target := ship({})
	target.reactor = 0
	Execution.resolve(card({"enemy_production": {"reactor": -2}}), false, actor, target)
	check(Passives.available(actor, "system_shock") == 3, "Ineffective sabotage does not consume System Shock")
	Passives.after_tactic(actor, "empty")
	Passives.after_tactic(actor, "seek")
	check(actor.energy == 18 and actor.materials == 20, "Failed tactical effect and pending Seek do not trigger")
	for event in ["scan", "jam", "replace", "seek_success"]:
		Passives.after_tactic(actor, event)
	check(actor.energy == 22 and actor.materials == 22 and actor.crew == 23, "Only the specific successful hand event triggers each passive")
	actor.materials = 0
	Execution.resolve(card({}), true, actor, target)
	check(actor.materials == 2, "Ordinary discard grants the actual lowest resource")


func card(effects: Dictionary) -> Resource:
	var definition := Card.new()
	definition.family = "energy"
	definition.cost = 2
	definition.effects = effects
	return definition


func ship(passives: Dictionary) -> Dictionary:
	var side := State.new()
	side.shields = 5
	side.crew = 20
	side.energy = 20
	side.materials = 20
	side.skill_passives = passives
	return side.snapshot()


func check(condition: bool, issue: String) -> void:
	if not condition:
		failures += 1
		push_error(issue)
