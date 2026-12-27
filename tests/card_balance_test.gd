extends SceneTree
const Effects = preload("res://scripts/cards/card_effects.gd")
const Library = preload("res://scripts/cards/card_library.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Deck = preload("res://scripts/expedition/expedition_deck.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Lanes = preload("res://scripts/prototypes/planetary_lanes.gd")
const GroundCards = preload("res://scripts/prototypes/planetary_cards.gd")
const Command = preload("res://cards/75_adaptive_command.tres")
const Orders = preload("res://cards/134_emergency_orders.tres")
const Laser = preload("res://cards/12_laser_burst.tres")
var failures: int = 0
func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
func state() -> Dictionary:
	return {"hull":30,"shields":20,"materials":50,"energy":50,"crew":50,"synthesizer":2,"reactor":2,"quarters":2}
func _initialize() -> void:
	call_deferred("run")
# Data-only Endeavour pressure pass: check real combat resolution and ground
# targeting, not only printed damage. Existing play-again and price rules apply.
func endeavour_pressure() -> void:
	var deck := Deck.new()
	for i in Ships.PLAYERS.size():
		var profile: Resource = Ships.PLAYERS[i]
		for card in [Command, Orders]:
			check(profile.starting_cards.has(card) == (i == 0), "Pressure cards are Endeavour starting exclusives")
			check(not deck.available_reward_cards(profile).has(card), "Pressure cards do not enter other ships' rewards")
	for level in range(3):
		var command: Resource = Command if level == 0 else Command.with_upgrade(level)
		var orders: Resource = Orders if level == 0 else Orders.with_upgrade(level)
		var command_damage: int = [2, 2, 3][level]
		var orders_damage: int = [1, 1, 2][level]
		check(command.cost == 5 and not command.play_again and command.allocation_category == "systems"
			and command.identity_key() == Command.identity_key(), "Signature cost, role, identity and turn unchanged")
		check(orders.cost == 4 and orders.play_again and orders.allocation_category == "systems"
			and orders.identity_key() == Orders.identity_key(), "Orders cost, role, identity and extra action unchanged")
		for shields in [0, 10]:
			var a := state()
			var b := state()
			b.shields = shields
			var result = Execution.resolve(command, false, a, b)
			check(result != null and not result.extra_action and result.paid == 5,
				"Command pays only original cost and does not grant another action")
			check(a.crew == 45 and a.shields == 24 + 2 * level and a.materials == 53 + level
				and a.energy == 50 + int([0, 2, 3][level]), "Command retains original shield and resource effects")
			check(b.shields == maxi(0, shields - command_damage)
				and b.hull == 30 - maxi(0, command_damage - shields), "Command deals small shield-first damage")
			a = state()
			b = state()
			b.shields = shields
			result = Execution.resolve(orders, false, a, b)
			check(result != null and result.extra_action and result.paid == 4 and a.crew == 46,
				"Orders pays original cost and grants one extra action")
			check(b.shields == maxi(0, shields - orders_damage)
				and b.hull == 30 - maxi(0, orders_damage - shields), "Orders deals small shield-first damage")
			check(Persistent.get_effect(a, "discount").get("amount", 0) == 3 + level
				and Persistent.cost(Laser, a) == maxi(0, Laser.cost - 3 - level),
				"Chip damage keeps the next-Offense discount")
			check(Persistent.cost(orders, a) == 4, "Offense discount cannot fuel Orders chains")
			check(Execution.resolve(Laser, false, a, b) != null
				and Persistent.get_effect(a, "discount").is_empty(), "Discount is consumed by the next Offense card")
		var model := Lanes.new()
		root.add_child(model)
		model.configure(Ships.PLAYERS[0], Ships.ENEMIES[0], [], 42)
		model.shared.player.crew = 50
		var other_before := [model.local_values("enemy", 0).duplicate(true), model.local_values("enemy", 1).duplicate(true)]
		var target := model.local_values("enemy", 2)
		target.shields = target.armor_capacity
		var armor_before: int = target.shields
		var hull_before: int = target.hull
		var materials_before: int = model.shared.player.materials
		model.hands.player.cards[0] = command
		model.hands.player.cards[1] = orders
		var orders_result := model.play("player", 1, 2, false)
		var command_result := model.play("player", 0, 2, false)
		check(not command_result.is_empty() and not command_result.extra
			and not command_result.global and command_result.lane == 2, "Ground Command targets selected lane")
		check(not orders_result.is_empty() and orders_result.extra
			and not orders_result.global and orders_result.lane == 2, "Ground Orders targets selected lane, keeps extra action")
		check(model.local_values("enemy", 2).hull == hull_before - maxi(0, command_damage + orders_damage - armor_before)
			and model.local_values("enemy", 2).shields == maxi(0, armor_before - command_damage - orders_damage),
			"Ground armor absorbs exactly both small hits")
		for i in 2:
			check(model.local_values("enemy", i) == other_before[i], "Other ground lanes untouched")
		check(model.shared.player.crew == 41 and model.shared.player.materials == materials_before + 3 + level,
			"Ground orders retain shared resource transactions")
		var ground_command: Resource = GroundCards.display(command)
		check(ground_command.identity_key() == command.identity_key() and "Armor" in ground_command.description,
			"Ground Command keeps identity and uses Armor wording")
		model.free()

func run() -> void:
	endeavour_pressure()
	for index in [20,31]:
		var lance = Library.CARDS[index]
		var amount: int = lance.effects.damage
		for shields in [0,3,6,30]:
			var a = state()
			var b = state()
			b.shields = shields
			Effects.play(lance,a,b)
			var blocked: int = mini(shields, amount/2)
			check(b.hull == 30-amount+blocked and b.shields == shields-blocked, "Piercing plus regular spillover is exact")
	var a = state()
	var b = state()
	a.energy = 0
	Effects.play(Library.CARDS[13],a,b)
	check(a.energy == 3 and Library.CARDS[13].play_again, "Energy surge free three and extra action")
	a = state()
	b = state()
	Effects.play(Library.CARDS[24],a,b)
	check(a.energy == 42 and b.materials == 43 and b.energy == 43 and b.crew == 43, "EMP eight cost seven each")
	for pair in [[29,18],[30,20],[31,20],[32,16],[33,22],[34,23],[37,26],[42,13]]:
		check(Library.CARDS[pair[0]].cost == pair[1], "Tier two costs increased and rounded up")
	var sabotage: Resource = Library.CARDS[33]
	for level in range(3):
		var variant: Resource = sabotage if level == 0 else sabotage.with_upgrade(level)
		a = state()
		b = state()
		b.shields = 0
		Effects.play(variant,a,b)
		check(variant.cost == 22 and variant.effects.sabotage == 1 and a.crew == 28, "Sabotage Commandos premium cost and bounded all-production sabotage")
		check(b.hull == 30 - (12 + level * 2) and b.synthesizer == 1 and b.reactor == 1 and b.quarters == 1, "Sabotage Commandos applies reduced damage and exactly one production loss at every tier")
		check(b.energy == 50 - (3 + level * 3), "Sabotage Commandos upgrades retain modest energy drain")
	var rng = RandomNumberGenerator.new()
	rng.seed = 765
	var hits: int = 0
	for trial in range(2000):
		a = state()
		b = state()
		a.shields = 6
		b.shields = 10
		Effects.play(Library.CARDS[40],a,b,rng)
		check(b.shields == 0, "Collapse always removes shields")
		if a.hull == 26:
			hits += 1
			check(a.shields == 0, "Backlash consumes six shields then four hull")
		else: check(a.hull == 30 and a.shields == 6, "Missed backlash leaves actor alone")
	check(hits > 900 and hits < 1100, "Backlash has half probability")
	a = state()
	b = state()
	b.shields = 9
	Effects.play(Library.CARDS[40],a,b,rng)
	check(a.shields == 20 and a.hull == 30, "Low shields remain risk free")
	a = state()
	b = state()
	a.shields = 3
	Effects.play(Library.CARDS[43],a,b,rng)
	check(a.crew == 41 and a.shields == 0 and a.hull == 25 and a.materials+a.energy == 120, "Conversion costs nine crew and eight regular damage")
	print("Card balance checks: %d failures" % failures)
	quit(1 if failures else 0)
