extends SceneTree
const Exec = preload("res://scripts/combat/combat_execution.gd")
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const Pool = preload("res://scripts/cards/card_library.gd").TRAP_CARDS
const AI = preload("res://scripts/enemy_ai.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const Data = preload("res://scripts/cards/card_data.gd")
const Failure = preload("res://scripts/combat/systems_failure.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func action(values: Dictionary, category := "offense") -> Resource:
	var card := Data.new()
	card.effects = values
	card.allocation_category = category
	return card


func arm(index: int, owner: Dictionary, foe: Dictionary, level := 0) -> Resource:
	var card: Resource = Pool[index].with_upgrade(level)
	var before: int = owner[card.family]
	var result := Exec.resolve(card, false, owner, foe, null, null, "", false, 2, 1)
	check(result != null and result.armed and not result.extra_action and result.paid == card.cost, "Arming ends turn and pays")
	check(owner[card.family] == before - card.cost and owner.armed_trap.slot == 2, "Original slot reserved")
	return card


func triggered_cards() -> void:
	for index in Pool.size():
		for level in [0, 1, 2]:
			var a := Ship.new().snapshot()
			var b := Ship.new().snapshot()
			var card := arm(index, b, a, level)
			var n: int = card.effects.trap.amount
			var before := b.duplicate(true)
			var play := action({"damage": 12})
			var discard := false
			match index:
				1, 6: discard = true
				3: play = action({"shields": 2}, "defense")
				10: play = action({"steal":{"crew":8,"materials":4}})
				11: play = action({"sabotage": 2})
			var result := Exec.resolve(play, discard, a, b)
			check(not b.has("armed_trap") and result.hull_damage.get("trap", {}).get("level") == level, "Exact reveal " + card.card_name)
			match index:
				0: check(b.shields == 10 + n - 12 and b.hull == before.hull, "Screen before hit")
				1: check(b.energy == before.energy + n, "Lowest resource after enemy discard")
				2: check(a.shields == maxi(0, 10 - n) and a.hull == 30 - maxi(0, n - 10), "Actual hit retaliation")
				3: check(a.shields == maxi(0, 12 - n) and a.hull == 30 - maxi(0, n - 12), "Pursuit after Shield restoration")
				4: check(b.hull == before.hull and b.shields == 0, "Guard after Shield absorption")
				5: check(b.crew == before.crew + n, "Broken field pays Crew")
				6, 7: check(b.materials == before.materials + n, "Industrial recovery")
				8: check(b.energy == before.energy + mini(10, n), "Actual absorbed energy")
				9: check(a.shields == 10 - mini(10, n), "Actual reflected hit")
				10: check(b.crew == before.crew + n and b.materials == before.materials and a.crew == 16 - n, "Theft blocked and reversed once")
				11: check(b.synthesizer + b.reactor + b.quarters == mini(6, n), "Per-card production prevention budget")
			var again := Exec.resolve(play, discard, a, b)
			check(not again.hull_damage.has("trap"), "Reaction consumed exactly once")


func run_edges() -> void:
	var a := Ship.new().snapshot()
	var b := Ship.new().snapshot()
	var armed := arm(2, b, a)
	check(Exec.resolve(Pool[0], false, b, a, null, null, "", false, 0) == null, "Second trap rejected")
	check(Exec.resolve(armed, false, b, a, null, null, "", false, 2) == null, "Armed slot cannot play")
	var frozen := b.duplicate(true)
	var ship := Ship.new()
	ship.apply_snapshot(b)
	var copy = ship.copy()
	copy.armed_trap.amount += 1
	check(ship.snapshot() == frozen and b == frozen, "Copied state independently owns trap")
	var price: int = b.materials
	var disarm := Exec.resolve(armed, true, b, a, null, null, "", false, 2)
	check(disarm.disarmed and not disarm.extra_action and b.materials == price and not b.has("armed_trap"), "Disarm ends turn without refund")
	check(Exec.resolve(armed, true, b, a) != null and b.materials == price + floori(armed.cost / 3.0), "Unarmed discard refund")
	arm(4, b, a)
	b.shields = 0
	b.hull = 2
	var hit := action({"damage":9})
	hit.play_again = true
	var saved := Exec.resolve(hit, false, a, b)
	check(b.hull == 1 and saved.hull_damage.lethal_prevented and saved.extra_action, "Prevention saves lethal target and preserves original Play Again")
	b.materials = 12
	arm(2, a, b)
	arm(2, b, a)
	a.hull = 3
	a.shields = 0
	Exec.resolve(hit, false, a, b)
	check(a.has("armed_trap") and Exec.outcome({"player":a,"enemy":b}, Failure.new()) == "draw_hull", "Simultaneous lethal exchange, no recursive retaliation")
	a = Ship.new().snapshot()
	b = Ship.new().snapshot()
	arm(7, b, a)
	Exec.resolve(action({"damage":1}), false, a, b)
	Exec.resolve(action({"self_damage":3}), false, a, b)
	check(b.has("armed_trap"), "Shield absorption and self-damage do not trigger Hull trap")
	Exec.Persistent.apply({"kind":"scheduled_damage","amount":18,"uses":1},"source","Source",a,b)
	Exec.begin_turn(a,b)
	check(b.has("armed_trap"), "Scheduled fire is outside card triggers")
	var other := b.duplicate(true)
	other.armed_trap = frozen.armed_trap.duplicate(true)
	var forecast := Forecast.predict(hit,a,b)
	check(forecast == Forecast.predict(hit,a,other) and forecast.uncertain and not forecast.guaranteed_win, "Forecast independent of secret")
	check(not forecast.outcomes[0].target.has("armed_trap") and b.has("armed_trap"), "Forecast hides record and preserves live state")
	var guard_owner := Ship.new().snapshot()
	arm(11, guard_owner, a)
	Exec.resolve(action({"drain":{"materials":2,"energy":4}}),false,a,guard_owner)
	check(guard_owner.materials == 12 and guard_owner.energy == 13, "Counterintelligence shares one budget across drained reserves")
	var ai := AI.new()
	ai.rng.seed = 123
	var choice := ai.choose([hit, Pool[0]],a,b)
	ai.rng.seed = 123
	check(ai.choose([hit,Pool[0]],a,other) == choice, "AI decision independent of secret identity")
	check(not ai.choose([Pool[0]], a, b).discard, "AI arms viable trap")
	ai.free()


func weather_and_costs() -> void:
	var a := Ship.new().snapshot()
	var b := Ship.new().snapshot()
	var weather := Exec.Modifier.new()
	weather.configure(3, 42)
	weather.active = true
	arm(0, b, a)
	Exec.resolve(action({"damage":4}), false, a, b, weather)
	check(b.hull == 26 and b.shields == 10 and b.has("armed_trap"), "Solar blocks restoration but preserves stored shield and trap")
	weather.configure(4,42)
	weather.miss_rate = 100
	Exec.resolve(action({"damage":20}), false, a, b, weather)
	check(b.hull == 26 and b.shields == 10 and b.has("armed_trap"), "Miss cannot spend an attack reaction")
	b.erase("armed_trap")
	Exec.Persistent.apply({"kind":"discount","amount":3,"category":"defense"}, "test","Orders",b,a)
	var paid := Exec.resolve(Pool[4],false,b,a,weather,null,"",false,4,8)
	check(paid.paid == 2 and b.armed_trap.round == 8 and Exec.Persistent.get_effect(b,"discount").is_empty(), "Discount spent only on the arming action")
	weather.configure(6,42)
	weather.active = true
	check(not weather.affects_card(Pool[4]) and weather.preview(Pool[4]) == Pool[4], "No family storm multiplier on reactions")
	weather.free()
	var protected: Dictionary = Ship.new().snapshot()
	var raider: Dictionary = Ship.new().snapshot()
	var waiting := arm(6, protected, raider)
	var other := arm(7, raider, protected)
	Exec.resolve(other,true,raider,protected,null,null,"",false,2)
	check(protected.armed_trap.card == waiting.identity_key(), "Disarming does not count as an enemy discard")
	check(Exec.resolve(Pool[1],false,protected,raider,null,null,"",false,1) == null, "Duplicate arming is never a replacement")


func _initialize() -> void:
	weather_and_costs()
	triggered_cards()
	run_edges()
	print("Reactive combat: %d failures" % failures)
	quit(1 if failures else 0)
