extends SceneTree
const Data = preload("res://scripts/cards/card_data.gd")
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const AI = preload("res://scripts/enemy_ai.gd")
const Modifier = preload("res://scripts/combat_modifier.gd")
const Clock = preload("res://scripts/combat/systems_failure.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const State = preload("res://scripts/expedition_state.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Rules = preload("res://encounters/expedition_rules.tres")

var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func card(values: Dictionary, cost: int = 0, again: bool = false, family: String = "energy", category: String = "offense") -> Resource:
	var item := Data.new()
	item.card_name = "Test orders"
	item.family = family
	item.allocation_category = category
	item.cost = cost
	item.play_again = again
	item.effects = values
	return item


func grant(kind: String, amount: int, details: Dictionary = {}) -> Resource:
	var spec := {"kind": kind, "amount": amount}
	spec.merge(details)
	return card({"persistent": spec})


func pair() -> Dictionary:
	return {"player": Ship.new().snapshot(), "enemy": Ship.new().snapshot()}


func test_charges() -> void:
	var ships := pair()
	var player: Dictionary = ships.player
	var enemy: Dictionary = ships.enemy
	var clock := Clock.new()
	var lock := grant("attack_bonus", 4, {"uses": 2})
	var weak := grant("attack_bonus", 3, {"uses": 4})
	var flank := grant("penetration", 25)
	check(Execution.resolve(lock, false, player, enemy).hull_damage.persistent_events == ["created"], "Create named active effect")
	check(Persistent.get_effect(player, "attack_bonus").source == lock.identity_key(), "Stable source identity")
	check(Execution.resolve(lock, false, player, enemy).hull_damage.persistent_events == ["replaced"], "Equal reapplication refreshes the same slot")
	check(Execution.resolve(weak, false, player, enemy).hull_damage.persistent_events == ["declined"], "Weak duplicate cannot stack or extend charges")
	Execution.resolve(flank, false, player, enemy)
	var branch_only := card({"conditional":{"attribute":"shields","comparison":"above","threshold":50,"then":{"damage":5}}})
	Execution.resolve(branch_only, false, player, enemy)
	check(Persistent.get_effect(player, "attack_bonus").uses == 2, "Unselected damage branch never consumes a buff")
	Execution.end_turn(ships, clock, "player", 2)
	Execution.end_turn(ships, clock, "enemy", 2)
	var multi := card({"damage":4,"pierce":0.5,"conditional":{"comparison":"above","then":{"damage":4,"conditional":{"comparison":"above","then":{"damage":3}}}}}, 2, true)
	var forecast := Forecast.predict(multi, player, enemy)
	var repeat := Forecast.predict(multi, player, enemy)
	check(forecast == repeat and enemy.hull == 30 and Persistent.get_effect(player, "attack_bonus").uses == 2, "Forecast copies state and consumes no real charges")
	var advantage := Forecast.predict(multi, player, enemy, {"attack_advantage":"penetration"})
	check(advantage.outcomes[0].damage.target == 15 and advantage.outcomes[0].target.shields == 10,
		"Forecast respects full penetration from an entry advantage")
	var resolved = Execution.resolve(multi, false, player, enemy)
	check(resolved.extra_action and resolved.hull_damage.target == 6 and enemy.shields == 1, "First hit gets +4 and +25 percentage points; nested hits remain ordinary")
	check(enemy == forecast.outcomes[0].target and player == forecast.outcomes[0].actor, "Forecast and live action resolve the same state")
	check(Persistent.get_effect(player, "penetration").is_empty() and Persistent.get_effect(player, "attack_bonus").uses == 1, "Independent effects compose and charge once per card")
	Execution.resolve(card({"energy":1}, 0, true), false, player, enemy)
	check(Persistent.get_effect(player, "attack_bonus").turn_ends == 1, "Play Again crosses no turn expiry boundary")
	var expired: Array[Dictionary] = []
	Execution.end_turn(ships, clock, "player", 2, expired)
	check(Persistent.get_effect(player, "attack_bonus").is_empty() and expired.size() == 1, "Unspent charges expire on holder's next turn end")
	Execution.resolve(flank, false, player, enemy)
	Execution.resolve(card({"damage":1,"pierce":1.0}), false, player, enemy)
	check(not Persistent.get_effect(player, "penetration").is_empty(), "Full penetration does not waste the temporary modifier")

	Execution.resolve(grant("attack_bonus", 4, {"turns":2}), false, player, enemy)
	Execution.end_turn(ships, clock, "player", 2)
	Execution.end_turn(ships, clock, "player", 2)
	check(Persistent.get_effect(player, "attack_bonus").turn_ends == 1, "Authored setup can last two additional own turns")
	Execution.end_turn(ships, clock, "player", 2)
	check(Persistent.get_effect(player, "attack_bonus").is_empty(), "Longer setup still expires on its precise own-turn boundary")


func test_discounts() -> void:
	var ships := pair()
	var player: Dictionary = ships.player
	var enemy: Dictionary = ships.enemy
	var routing := grant("discount", 3, {"family":"energy","uses":2})
	Execution.resolve(routing, false, player, enemy)
	player.energy = 2
	var priced := card({"damage":1}, 5)
	var expensive := card({"damage":1}, 6)
	var wrong := card({"damage":1}, 3, false, "materials")
	var illegal := card({"shield_sacrifice":20}, 3)
	check(Execution.can_play(priced, false, player) and priced.cost == 5 and not Execution.can_play(expensive, false, player), "Affordability uses effective costs without touching printed costs")
	var snapshot := player.duplicate(true)
	check(Execution.resolve(illegal, false, player, enemy) == null and player == snapshot, "Rejected sacrifice is atomic and consumes nothing")
	var flare := Modifier.new()
	flare.kind = 3
	flare.active = true
	var shields := card({"shield_sacrifice":1}, 4)
	check(Execution.resolve(shields, false, player, enemy, flare) == null and player == snapshot, "Disabled Shield cost rejects before discount or RNG")
	flare.free()
	Execution.resolve(wrong, false, player, enemy)
	check(Persistent.get_effect(player, "discount").uses == 2, "Other families leave the discount intact")
	Execution.resolve(priced, true, player, enemy)
	check(player.energy == 3 and Persistent.get_effect(player, "discount").uses == 2, "Discard credits printed return and leaves charges intact")
	check(Execution.resolve(priced, false, player, enemy).paid == 2 and player.energy == 1, "Charged play pays the exact reduced price")
	var chain := card({"energy":2}, 2, true)
	check(Execution.resolve(chain, false, player, enemy).paid == 1 and player.energy == 2, "Printed positive Play Again cannot become free")
	check(Persistent.get_effect(player, "discount").is_empty(), "Last discounted action consumes the last charge")
	Execution.resolve(grant("discount", 8, {"category":"defense"}), false, player, enemy)
	check(Persistent.cost(priced, player) == 5 and Persistent.cost(card({}, 2, false, "energy", "defense"), player) == 0, "Primary category restricts discount and normal pay never becomes negative")


func test_defense() -> void:
	var ships := pair()
	var player: Dictionary = ships.player
	var enemy: Dictionary = ships.enemy
	var clock := Clock.new()
	player.combat_history = Persistent.history()
	player.shields = 2
	Execution.resolve(grant("hull_guard", 4), false, player, enemy)
	Execution.resolve(grant("production_guard", 3), false, player, enemy)
	Execution.end_turn(ships, clock, "player", 2)
	var strike := card({"damage":8,"sabotage":2}, 0, true)
	var first = Execution.resolve(strike, false, enemy, player)
	check(first.hull_damage.target == 2 and player.shields == 0 and player.hull == 28, "Hull guard only mitigates unabsorbed damage")
	check(player.synthesizer == 2 and player.reactor == 1 and player.quarters == 0, "One sabotage budget is shared across systems")
	Execution.resolve(card({"damage":4}), false, enemy, player)
	Execution.end_turn(ships, clock, "enemy", 2)
	check(player.combat_history.previous_incoming == {"raw":12,"shields":2,"hull":6,"prevented":4}, "History separates raw, absorbed, actual and prevented damage")
	enemy.shields = 0
	Execution.resolve(card({"damage":4,"retaliation":5}), false, player, enemy)
	check(enemy.hull == 21, "Counterattack uses previous enemy-turn Hull loss and respects the cap")
	Execution.resolve(grant("repair_block", 1), false, player, enemy)
	Execution.resolve(grant("shield_suppression", 4), false, player, enemy)
	Execution.resolve(grant("shield_bonus", 5), false, enemy, player)
	Execution.resolve(card({"hull":9,"shields":3,"conditional":{"comparison":"above","then":{"hull":4}}},0,true),false,enemy,player)
	check(enemy.hull == 21 and enemy.shields == 4, "Repair denial covers the first qualifying card and Shield modifiers resolve additively")
	Execution.resolve(card({"hull":5}), false, enemy, player)
	check(enemy.hull == 26, "Next Hull repair is available again")
	Execution.resolve(grant("repair_block", 1), false, player, enemy)
	enemy.combat_history = Persistent.history()
	Execution.resolve(card({}), true, enemy, player)
	check(enemy.combat_history.last_discard, "Bounded history records the last action separately from incoming damage")
	Execution.end_turn(ships, clock, "enemy", 2)
	check(Persistent.get_effect(enemy, "repair_block").is_empty(), "Discard finishes the affected turn even with an unused debuff")


func test_schedule() -> void:
	var ships := pair()
	var player: Dictionary = ships.player
	var enemy: Dictionary = ships.enemy
	var clock := Clock.new()
	enemy.hull = 6
	enemy.shields = 1
	Execution.resolve(grant("production_boost", 2, {"stat":"synthesizer","uses":2}), false, player, enemy)
	Execution.resolve(grant("production_boost", 1, {"stat":"reactor"}), false, player, enemy)
	Execution.resolve(grant("production_jam", 5, {"stat":"quarters"}), false, enemy, player)
	Execution.resolve(grant("scheduled_damage", 5, {"uses":2}), false, player, enemy)
	Execution.resolve(grant("scheduled_gain", 3, {"stat":"crew"}), false, player, enemy)
	Execution.resolve(grant("scheduled_shields", 3, {"uses":2}), false, player, enemy)
	check(enemy.hull == 6 and player.crew == 16, "Scheduled effects wait and never run during card resolution")
	var tick := Execution.begin_turn(player, enemy)
	check(tick.income == {"materials":4,"energy":3,"crew":0} and player.crew == 19, "Temporary income changes are bounded and precede the extra grant")
	check(player.synthesizer == 2 and player.quarters == 2 and not player.has("systems_failure_remaining"), "Production changes never alter installed systems")
	check(tick.target == 4 and enemy.hull == 2 and enemy.shields == 0 and player.shields == 13, "Scheduled fire uses ordinary shield-first damage; Shields replenish after production")
	Execution.resolve(card({}, 0, true), false, player, enemy)
	check(enemy.hull == 2, "Extra actions do not advance scheduled effects")
	Execution.end_turn(ships,clock,"player",2)
	Execution.begin_turn(enemy,player)
	check(enemy.hull == 2, "Opponent turn does not advance source's schedule")
	Execution.end_turn(ships,clock,"enemy",2)
	enemy.shields = 10
	var lethal := Execution.begin_turn(player, enemy, true)
	check(lethal.target == 2 and enemy.shields == 10 and player.shields == 13, "Solar flare uses stored Shields only after reactivation and blocks scheduled recovery")
	check(Execution.outcome(ships,clock) == "win_hull" and Execution.begin_turn(player,enemy).income.is_empty(), "Lethal schedule ends combat before any later turn")
	var double_hit := pair()
	double_hit.player.hull = 2
	double_hit.enemy.hull = 2
	double_hit.enemy.shields = 0
	Execution.resolve(card({"damage":2,"self_damage":2}),false,double_hit.player,double_hit.enemy)
	check(Execution.outcome(double_hit,clock) == "draw_hull", "Same-action mutual destruction preserves draw precedence")


func test_copies_weather_ai_and_saves() -> void:
	var ships := pair()
	var player: Dictionary = ships.player
	var enemy: Dictionary = ships.enemy
	var modifier := Modifier.new()
	modifier.kind = 2
	modifier.active = true
	modifier.ion_factor = 2.0
	var prep := grant("scheduled_damage", 3, {"uses":3})
	var storm := Forecast.predict(prep, player, enemy, modifier.forecast_context())
	check(Persistent.get_effect(storm.outcomes[0].actor, "scheduled_damage").uses == 3
		and Persistent.get_effect(storm.outcomes[0].actor, "scheduled_damage").amount == 3, "Storm does not amplify persistent fields")
	var deployed := preload("res://cards/142_automated_turret.tres")
	modifier.play(deployed, player, enemy, 0)
	check(Persistent.get_effect(player, "scheduled_damage").source == deployed.identity_key(),
		"Environmental play preserves the authored source identity")
	Persistent.remove_effect(player, "scheduled_damage")
	modifier.kind = 4
	modifier.miss_rate = 100
	var debuff := grant("repair_block", 1)
	modifier.play(debuff, player, enemy, 0)
	check(not enemy.has(Persistent.ACTIVE), "Nebula miss cannot plant a hostile effect")
	modifier.free()
	var ship := Ship.new()
	ship.apply_snapshot(storm.outcomes[0].actor)
	var copy = ship.copy()
	copy.active_effects.scheduled_damage.uses = 1
	check(ship.active_effects.scheduled_damage.uses == 3, "Typed ship copy detaches nested effect state")
	var ai := AI.new()
	ai.rng.seed = 44
	ai.tactical_variation = 0
	var lock := grant("attack_bonus", 6)
	var heavy := card({"damage":8}, 25)
	var filler := card({"energy":1}, 0)
	var choices := [lock, filler, heavy]
	check(ai.choose(choices,player,enemy).slot == 1, "AI avoids attack preparation with no plausible affordable follow-up")
	heavy.cost = 17
	check(ai.choose(choices,player,enemy).slot == 0, "AI values next-turn damage with a plausible follow-up")
	Execution.resolve(lock,false,player,enemy)
	check(ai.choose(choices,player,enemy).slot == 1, "AI avoids refreshing a sufficient effect")
	check(player.active_effects.attack_bonus.uses == 1, "AI cannot consume a live charge")
	var protected_ship: Dictionary = Ship.new().snapshot()
	var defense := grant("production_guard", 3)
	check(ai.choose([defense, filler], protected_ship, enemy).slot == 0, "AI values an inexpensive guard if it does not forego a stronger action")
	defense.cost = 4
	check(ai.choose([defense, filler], protected_ship, enemy).slot == 1, "AI avoids paying for production protection when healthy")
	protected_ship.reactor = 0
	check(ai.choose([defense, filler], protected_ship, enemy).slot == 0, "AI prioritizes protection near Systems Failure")
	ai.free()
	for index in range(6):
		var state := State.new()
		state.start(index, Rules, 11443)
		var fresh: Array = state.player_pool()
		var payload := Save.encode(state)
		var loaded = Save.new().decode(payload, Rules)
		check(loaded != null and loaded.player_pool() == fresh, "Phase 2A starting identities round trip")
		payload.erase("trap_starting_decks")
		payload.erase("tactical_starting_decks")
		payload.erase("persistent_starting_decks")
		# The pre-persistent-era checkpoint also predates the new Titania.
		# Compare against the actual legacy authored pool, not the new Siege list.
		if index == Ships.TITANIA_INDEX:
			payload.erase("titania_siege_revision")
			payload.erase("titania_hull_revision")
		var historical = Save.new().decode(payload, Rules)
		var source: Array = Ships.TITANIA_LEGACY.starting_cards if index == Ships.TITANIA_INDEX else fresh
		var old := source.map(func(entry): return Cards.TACTICAL_STARTER_LEGACY.get(entry.identity_key(), entry))
		var prior := old.map(func(entry): return Cards.TRAP_STARTER_LEGACY.get(entry.identity_key(), entry))
		var expected := prior.map(func(entry): return Cards.PERSISTENT_STARTER_LEGACY.get(entry.identity_key(), entry))
		check(historical != null and historical.player_pool() == expected, "Phase 1 pool order is preserved for old saves: " + state.ship().ship_name)
		if index == Ships.TITANIA_INDEX:
			check(historical != null and historical.ship() == Ships.TITANIA_LEGACY and not Save.encode(historical).has("titania_siege_revision"),
				"Historical Titania stays on its old profile and revision marker stays absent")
		check(not state.available_reward_cards().any(func(entry): return entry in Cards.PERSISTENT_STARTER_CARDS), "New starter cards stay outside reward RNG")
	var upgraded: Resource = prep.with_upgrade(0)
	check(upgraded.identity_key() == prep.identity_key() and Data.describe_effects(prep.effects).contains("after income"), "Descriptions expose the timing and preserve identity")


func _initialize() -> void:
	test_charges()
	test_discounts()
	test_defense()
	test_schedule()
	test_copies_weather_ai_and_saves()
	print("Persistent effects: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
