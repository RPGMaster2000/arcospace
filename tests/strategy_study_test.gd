extends "res://tools/strategy/study.gd"
## Run with a debug engine. On assertion failure the success marker is absent.
const Ground = preload("res://scripts/prototypes/planetary_cards.gd")

func run() -> void:
	test_profiles()
	test_transactions()
	var replay := expedition(2, 78101, "B", "adaptive", "liberate", "counter")
	assert(replay == expedition(2, 78101, "B", "adaptive", "liberate", "counter"))
	assert(not replay.ground.is_empty() and replay.battles > 0)
	var baseline := expedition(0, 78101, "A", "burn", "home", "repair")
	var control := expedition(0, 78101, "B", "burn", "home", "repair")
	control.arm = "A"
	assert(control == baseline)
	assert(Ships.TITANIA_HULL.hull_capacity == 40 and Ships.PLAYERS[2].hull_capacity == 40)
	print("Strategy study tests passed")
	quit()

func test_profiles() -> void:
	for i in Ships.PLAYERS.size():
		var a := fresh(i, 78101, "A")
		var b := fresh(i, 78101, "B")
		assert(a.ship() == Ships.PLAYERS[i] and a.rng.state == b.rng.state)
		assert(a.defense.snapshot() == b.defense.snapshot())
		if i != Ships.TITANIA_INDEX:
			assert(a.ship() == b.ship() and a.player_pool() == b.player_pool())
		else:
			assert(b.hull == 36 and b.ship().synthesizer == 3)
			assert(b.ship() != Ships.TITANIA_HULL and b.ship().signature_card == Ships.TITANIA_HULL.signature_card)
			for card in Cards.TITANIA_HULL_TEST_CARDS:
				assert(card not in a.player_pool() and card in b.player_pool())
				assert(Ground.assault_equivalent(card) != card and card not in Ground.filtered(b.player_pool()))
		var setup = b.preview_battle_setup(0)
		for name in Pilot.PROFILES:
			var bot := Pilot.new(name, 19)
			var actor: Dictionary = setup.player_state.snapshot()
			var target: Dictionary = setup.enemy_state.snapshot()
			var before := actor.duplicate(true)
			var visible := Execution.Traps.public_ship(target)
			var hand: Array = b.player_pool().slice(0,6)
			var pick := bot.choose(hand, actor, visible, {"locked_slot":0})
			assert(actor == before and not pick.is_empty())
			assert((pick.discard or pick.slot != 0) and Execution.can_play(hand[pick.slot], pick.discard, actor))
			for card in Cards.TITANIA_HULL_TEST_CARDS:
				if not card.effects.has("hull_sacrifice"): continue
				actor.hull = card.effects.hull_sacrifice
				assert(bot.choose([card],actor,visible,{}).discard)
				assert(Execution.resolve(card,false,actor,target) == null)
				actor.hull += 1
				assert(Execution.resolve(card,false,actor,target) != null and actor.hull == 1)

func test_transactions() -> void:
	var observed := {}
	for budget in Economy.ORDERS:
		var s := fresh(0, 78101, "A")
		s.salvage = 300
		var ledger := {"seed":78101,"stops":0,"battles":0}
		var buyer := Economy.new(budget,Pilot.new("burn",1),ledger)
		assert(not s.purchase_pulse("ion", s.service_revision))
		s.hull -= 5
		s.field_repairs_open = true
		var revision: int = s.service_revision
		assert(s.field_repair(3,revision) and s.salvage == 298 and not s.field_repair(1,revision))
		# Dock only this transaction fixture. The expedition tests above travel normally.
		s.navigation.checkpoint_position(s.defense.wire(s.defense.anchors[s.SERVICE_INDEX]))
		s.arrive_destination(s.SERVICE_INDEX)
		buyer.dock(s)
		assert(ledger.spent.values().reduce(_sum,0) == 298 - s.salvage)
		assert(s.pending_choice.is_empty() and s.arsenal.random_offers.is_empty())
		observed.merge(ledger.buys)
		if budget == "counter":
			var balance: int = s.salvage
			buyer.deploy(s, s.defense.point(s.navigation.position))
			assert(s.salvage == balance and ledger.uses.has("turret"))
			assert(s.defense.pulses.slow > 0 and not s.fire_pulse("disruption"))
	for key in ["repair","plating","shield","supplies","research","upgrade","random","merchant","turret","disruption","ion"]:
		assert(observed.has(key), "Missing purchase " + key)
