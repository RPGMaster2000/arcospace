extends SceneTree
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const Feedback = preload("res://scripts/prototypes/planetary_feedback.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Plating = preload("res://cards/01_shield_plating.tres")
const Upgrade = preload("res://cards/04_synthesizer_upgrade.tres")
const Laser = preload("res://cards/12_laser_burst.tres")
const Repairs = preload("res://cards/03_hull_patch.tres")
const Disruptor = preload("res://cards/06_shield_disruptor.tres")
const Lance = preload("res://cards/21_phase_lance.tres")
const Turret = preload("res://cards/142_automated_turret.tres")
const Incendiary = preload("res://cards/138_incendiary_breach.tres")
const Trap = preload("res://cards/147_threat_response.tres")
const Orders = preload("res://cards/134_emergency_orders.tres")
const GlobalOrders = preload("res://cards/144_capacitor_routing.tres")
const Tactic = preload("res://cards/159_adaptive_planning.tres")
const Scene = preload("res://scenes/prototypes/planetary_assault.tscn")
const BattleLayout = preload("res://scripts/ui/battle_layout.gd")
const BattleDesign = preload("res://resources/presentation/battle_interface.tres")
const CardPreferences = preload("res://scripts/ui/menu_preferences.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func fresh() -> Model:
	var result := Model.new()
	root.add_child(result)
	result.configure(Ships.PLAYERS[0], Ships.ENEMIES[0], [], 42)
	for side in ["player", "enemy"]:
		for family in ["materials", "energy", "crew"]: result.shared[side][family] = 50
	return result

func _checkpoint_cards() -> void:
	var model := fresh()
	var post := model.local_values("enemy", 1)
	post.shields = post.armor_capacity
	model.hands.player.cards[0] = Laser
	model.play("player", 0, 1, false)
	post = model.local_values("enemy", 1)
	check(post.hull == 8 and post.shields == 1, "Checkpoint armor absorbs a normal damage card")
	post.shields = post.armor_capacity
	model.hands.player.cards[0] = Lance
	model.play("player", 0, 1, false)
	post = model.local_values("enemy", 1)
	check(post.hull == 3 and post.shields == 2, "Hull piercing bypasses some checkpoint armor")
	model.hands.player.cards[0] = Disruptor
	model.play("player", 0, 1, false)
	check(model.local_values("enemy", 1).shields == 0, "Shield-breaking cards remove checkpoint armor")
	model.local_values("player", 1).hull = 18
	model.hands.player.cards[0] = Repairs
	model.play("player", 0, 1, false)
	check(model.local_values("player", 1).hull == 23 and model.local_values("player", 1).shields == 13,
		"Repair and armor target the selected allied formation")
	model.hands.player.cards[0] = Turret
	model.play("player", 0, 1, false)
	model.hands.player.cards[2] = Incendiary
	var order := model.play("player", 2, 1, false)
	post = model.local_values("enemy", 1)
	check(order.impact.enemy.hull == 0 and model.lanes[1].conquered == 1
		and Model.checkpoint_state(model.lanes[1], 0) == "conquered", "A direct damage card conquers exactly its target")
	check(post.designation == "Command Bunker" and post.hull == 12 and post.shields == 5
		and post.armor_capacity == 9 and post.firepower == 4.0, "Next checkpoint deploys its own statistics")
	check(order.impact.enemy[Model.Persistent.ACTIVE].has("repair_block")
		and not post.has(Model.Persistent.ACTIVE) and model.lanes[1].checkpoints[0].hull == 0,
		"Checkpoint-local debuff cannot transfer to the next objective")
	check(model.local_values("player", 1)[Model.Persistent.ACTIVE].has("scheduled_damage")
		and model.trap_lane("player") == -1,
		"Formation effects survive a checkpoint change without a ground trap")
	model.finish_turn()
	post = model.local_values("enemy", 1)
	post.hull = 4
	post.shields = 7
	model.hands.enemy.cards[0] = Repairs
	model.play("enemy", 0, 1, false)
	post = model.local_values("enemy", 1)
	check(post.hull == 9 and post.shields == 9 and model.local_values("player", 1).hull == 23,
		"Enemy repair supports only its current checkpoint and respects its armor ceiling")
	model.free()

	model = fresh()
	model.hands.player.cards[0] = Trap.with_upgrade(2)
	var before := model.lane_views()
	var wallet := model.shared.duplicate(true)
	var dice := model.rng.state
	check(not model.can_use("player", 0, 0, false) and not model.can_use("player", 0, 0, true)
		and model.play("player", 0, 0, false).is_empty()
		and model.lane_views() == before and model.shared == wallet and model.rng.state == dice,
		"Injected upgraded trap is not a legal ground action, and changes no model state")
	model.finish_turn()
	model.hands.enemy.cards.fill(null)
	model.hands.enemy.cards[0] = Trap
	check(not model.can_use("enemy", 0, 0, false) and model.enemy_move().is_empty(),
		"Ground enemy cannot arm or discard an injected illegal trap")
	model.free()

	model = fresh()
	model.hands.player.cards[0] = Turret
	model.play("player", 0, 2, false)
	post = model.local_values("enemy", 2)
	post.hull = 2
	model.begin_turn("player")
	check(model.turn_impact[2].enemy.hull == 0 and model.lanes[2].conquered == 1
		and model.local_values("enemy", 2).hull == 14, "Scheduled damage conquers once and reports the old checkpoint")
	model.hands.player.cards[1] = Laser
	var energy: int = model.shared.player.energy
	model.play("player", 1, 2, true)
	check(model.hands.player.cards[1] == null and model.shared.player.energy == energy + 2,
		"Discard refunds immediately and defers the refill")
	model.finish_turn()
	check(model.hands.player.cards[1] != null, "Discarded slot refills at the outgoing turn boundary")
	model.free()

	model = fresh()
	var hand: Node = model.hands.player
	# Simulate a draw that could not fill a slot at the previous boundary.
	hand.cards[0] = null
	hand.cards[1] = Laser
	model.play("player", 1, 0, false)
	check(hand.cards[1] == null, "Played card waits for the outgoing turn boundary")
	model.finish_turn()
	check(hand.cards[0] != null and hand.cards[1] != null and model.pending.player.is_empty(),
		"Outgoing boundary refills both played and previously empty slots")
	model.free()


func _checkpoint_rounds() -> void:
	var immediate := fresh()
	var staged := fresh()
	for model in [immediate, staged]:
		var post: Dictionary = model.local_values("enemy", 0)
		post.hull = 1
		post.shields = 0
		model.finish_turn()
	immediate.finish_turn()
	staged.finish_turn(true)
	check(staged.last_volley[0].after.enemy.hull == 0 and staged.lanes[0].conquered == 1
		and staged.local_values("enemy", 0).hull == 13 and staged.local_values("enemy", 0).shields == 3,
		"Simultaneous volley destroys the old checkpoint and leaves the new one untouched")
	check(staged.last_volley[0].hostile_fire > 0, "Lethal exchange uses both sides' pre-impact firepower")
	staged.finish_turn(true)
	check(staged.round_number == 2 and staged.local_values("enemy", 0).hull == 13,
		"A second finish call during presentation cannot resolve another exchange")
	staged.begin_turn("player")
	check(immediate.lanes == staged.lanes and immediate.shared == staged.shared and immediate.last_volley == staged.last_volley
		and immediate.rng.state == staged.rng.state, "Fixed seed gives the same round with immediate or deferred presentation")
	staged.autonomous_round()
	check(staged.last_volley[0].before.enemy.designation == "Watchtower"
		and staged.lanes[0].checkpoints[0].hull == 0, "Conquered checkpoints never fire again")
	immediate.free()
	staged.free()

	var model := fresh()
	for round_index in range(3):
		for i in [0, 1]:
			var post := model.local_values("enemy", i)
			post.hull = 1
			post.shields = 0
		model.autonomous_round()
		if round_index < 2:
			check(model.secured_count() == 0 and model.outcome.is_empty(), "Intermediate conquest does not secure a lane")
	check(model.secured_count() == 2 and model.outcome.is_empty() and model.active_lane(2)
		and model.can_claim_victory(), "Two lanes guarantee victory while leaving the third open")
	check(model.claim_victory() and model.outcome == "VICTORY" and not model.claim_victory(),
		"Optional finish claims victory once")
	var terminal := model.lanes.duplicate(true)
	var reserves := model.shared.duplicate(true)
	var rng_state := model.rng.state
	model.begin_turn("enemy")
	model.finish_turn()
	model.autonomous_round()
	check(model.lanes == terminal and model.shared == reserves and model.rng.state == rng_state
		and model.enemy_move().is_empty() and model.play("player", 0, 2, false).is_empty(),
		"Terminal state stops commands, income, AI and autonomous resolution")
	model.free()

	for third_secured in [false, true]:
		model = fresh()
		for lane in [0, 1, 2]:
			model.lanes[lane].conquered = 2
			model.local_values("player", lane).hull = 12
			model.local_values("player", lane).shields = 0
		for lane in [0, 1]:
			model.local_values("enemy", lane).hull = 0
		model._settle_lanes()
		check(model.can_claim_victory() and model.outcome.is_empty() and model.reinforcements.size() == 2
			and model.local_values("player", 2).hull == 24,
			"Second secured lane reinforces the remaining active formation")
		if third_secured:
			model.local_values("enemy", 2).hull = 0
		else:
			model.local_values("player", 2).hull = 0
		model._settle_lanes()
		check(model.outcome == "VICTORY" and model.secured_count() == (3 if third_secured else 2)
			and not model.can_claim_victory() and model.reinforcements.is_empty(),
			"Resolving the third lane preserves guaranteed victory; count distinguishes full clear")
		model.free()

	model = fresh()
	for round_index in range(3):
		var post := model.local_values("enemy", 0)
		post.hull = 1
		post.shields = 0
		if round_index == 2:
			model.local_values("player", 0).hull = 1
			model.local_values("player", 0).shields = 0
			model.local_values("player", 1).hull = 1
			model.local_values("player", 1).shields = 0
		model.autonomous_round()
	check(model.lanes[0].conquered == 3 and model.lanes[0].status == "lost",
		"Simultaneous final conquest leaves the checkpoint neutralized and the lane lost")
	check(model.outcome == "DEFEAT" and model.lost_count() == 2, "Two destroyed allied formations cause defeat")
	model.free()


func _recovery_and_targeting() -> void:
	var model := fresh()
	var hand: Node = model.hands.player
	hand.cards.fill(null)
	hand.cards[0] = Laser
	hand.cards[1] = Laser
	hand.card_pool.assign([Laser])
	model.finish_turn()
	check(hand.cards[2] == null and model.pending.player.has(2), "Real ineligible draw stays pending without bypassing the copy cap")
	model.finish_turn()
	hand.card_pool.assign(Model.GroundCards.filtered(Ships.PLAYERS[0].starting_cards))
	model.finish_turn()
	check(hand.cards.all(func(card): return card != null) and model.pending.player.is_empty(),
		"Later eligible draws recover all previously empty slots")
	model.free()

	model = fresh()
	hand = model.hands.player
	hand.cards.fill(null)
	hand.cards[0] = GlobalOrders
	hand.card_pool.assign([Laser])
	var lanes := model.lane_views()
	var round_before := model.round_number
	var crew_before: int = model.shared.player.crew
	var result := model.play("player", 0, -1, false)
	check(result.global and result.extra and model.lane_views() == lanes, "Global discount needs no selected lane and leaves physical fronts intact")
	check(hand.cards[0] == Laser and model.pending.player.is_empty()
		and model.round_number == round_before and model.current_actor == "player"
		and model.shared.player.crew == crew_before - GlobalOrders.cost,
		"Play Again immediately replaces its spent slot without a new turn or income")
	check(model.can_use("player", 0, 1, false), "Replacement can be played as the extra action in its original slot")
	var replacement: Resource = hand.cards[0]
	hand.cards[1] = Upgrade
	result = model.play("player", 1, -1, false)
	check(result.global and not result.extra and hand.cards[0] == replacement
		and hand.cards[1] == null and model.pending.player.has(1),
		"Only ordinary play waits for the outgoing replacement")
	check(Model.has_local_effects(Plating.effects) and Model.has_local_effects(Upgrade.with_upgrade(2).effects),
		"Mixed base and upgraded effects retain local targeting")
	model.finish_turn()
	check(hand.cards[0] == Laser and hand.cards[1] == Laser,
		"Outgoing turn refills only the remaining spent slot")
	model.free()

	model = fresh()
	hand = model.hands.player
	hand.cards.fill(null)
	hand.cards[0] = GlobalOrders
	hand.cards[1] = Laser
	hand.cards[2] = Laser
	hand.card_pool.assign([Laser])
	result = model.play("player", 0, -1, false)
	check(result.extra and hand.cards[0] == null and model.pending.player.has(0),
		"An ineligible Play Again draw stays pending without bypassing the copy cap")
	hand.card_pool.assign(Model.GroundCards.filtered(Ships.PLAYERS[0].starting_cards))
	model.finish_turn()
	check(hand.cards[0] != null and not model.pending.player.has(0),
		"An initially unavailable extra-action draw retries at the outgoing boundary")
	model.free()


func _reinforcement_checks() -> void:
	var model := fresh()
	model.lanes[0].conquered = 2
	model.local_values("player", 0).hull = 21
	model.local_values("player", 0).shields = 7
	for i in [1, 2]:
		model.local_values("player", i).hull = 10
		model.local_values("player", i).shields = 0
	model.local_values("enemy", 0).hull = 0
	model._settle_lanes()
	check(model.lanes[0].status == "secured" and model.reinforcements.size() == 2, "Final conquest redistributes once to both open roads")
	check(model.local_values("player", 1).hull == 15 and model.local_values("player", 2).hull == 15
		and model.local_values("player", 1).shields == 2 and model.local_values("player", 2).shields == 1, "Even distribution and deterministic odd armor remainder")
	model._settle_lanes()
	check(model.reinforcements.is_empty() and model.local_values("player", 1).hull == 15, "Closed lane cannot redistribute twice")
	model.local_values("player", 1).hull = 0
	model.local_values("enemy", 1).hull = 7
	model.local_values("enemy", 1).shields = 3
	var recipient := model.local_values("enemy", 2)
	recipient.hull = 6
	recipient.shields = 0
	model._settle_lanes()
	check(recipient.hull == 9 and recipient.shields == 1 and model.reinforcements.size() == 1,
		"Losing a lane transfers only the active surviving hostile force to the last open lane")
	model.local_values("player", 2).hull = 0
	model._settle_lanes()
	check(model.outcome == "DEFEAT" and model.reinforcements.is_empty(), "Terminal defeat stops reinforcements")
	model.free()

	model = fresh()
	model.local_values("enemy", 0).hull = 0
	model._settle_lanes()
	check(model.lanes[0].conquered == 1 and model.reinforcements.is_empty(), "Intermediate conquest transfers nothing")
	model.lanes[0].conquered = 2
	model.local_values("enemy", 0).hull = 0
	model.local_values("player", 0).hull = 0
	model._settle_lanes()
	check(model.lanes[0].status == "lost" and model.reinforcements.is_empty(), "Mutual final destruction transfers nothing")
	model.free()

	model = fresh()
	model.lanes[0].conquered = 2
	model.local_values("enemy", 0).hull = 1
	model.local_values("enemy", 0).shields = 0
	model.local_values("player", 1).hull = 35
	model.local_values("player", 1).shields = 7
	model.autonomous_round()
	check(model.last_volley[1].after.player.hull == model.last_volley[1].settled.player.hull
		and model.local_values("player", 1).hull <= 36 and model.local_values("player", 1).shields <= 8,
		"Reinforcements apply after the volley report and respect capacities")
	model.free()


func _power_allocation_checks() -> void:
	var model := fresh()
	var hand = model.hands.player
	var initial: Array = hand.cards.duplicate()
	var reserves := model.shared.duplicate(true)
	var fronts := model.lane_views()
	var hand_rng: int = hand.rng.state
	var model_rng: int = model.rng.state
	var balanced: float = hand._draw_weight(Laser)
	var protection: float = hand._draw_weight(Plating)
	check(hand.allocation_mode == "balanced" and not hand.anti_repeat_enabled, "Assault starts with original neutral draw weights")
	check(model.select_allocation("offense") and hand.allocation_mode == "offense", "Allied power allocation changes to offense")
	check(is_equal_approx(hand._draw_weight(Laser), balanced * Model.Allocation.matching_draw_weight)
		and is_equal_approx(hand._draw_weight(Plating), protection), "Only matching future draw weights change")
	check(hand.cards == initial and model.shared == reserves and model.lane_views() == fronts
		and hand.rng.state == hand_rng and model.rng.state == model_rng, "Allocation is a preference, not an action or reroll")
	check(not model.hands.enemy.select_allocation("offense"), "Hostile card distribution remains unchanged")
	check(not model.select_allocation("invalid") and model.select_allocation("defense")
		and model.select_allocation("systems") and model.select_allocation("balanced"), "All four supported modes and invalid-mode rejection")
	model.finish_turn()
	check(not model.select_allocation("offense") and hand.allocation_mode == "balanced", "Enemy turn cannot change allied allocation")
	model.free()


func _ground_card_audit() -> void:
	var library = Model.GroundCards.Library
	var summary = preload("res://scripts/ui/card_face_text.gd")
	var excluded := 0
	for base in library.CARDS:
		if not Model.GroundCards.eligible(base): excluded += 1
		check(Model.GroundCards.eligible(base) == (not base.effects.has("trap") and not bool(base.effects.get("swap_shields", false))),
			"Only ground-incompatible effects are excluded")
		for level in range(base.max_upgrades + 1):
			var original: Resource = base.with_upgrade(level)
			check(Model.GroundCards.eligible(original) == (not original.effects.has("trap") and not bool(original.effects.get("swap_shields", false))),
				"All upgraded traps and Shield Exchange variants stay in space")
			var copy: Resource = Model.GroundCards.display(original)
			check(copy != original and copy.identity_key() == original.identity_key() and copy.effects == original.effects and copy.cost == original.cost and copy.upgrade_level == original.upgrade_level, "Ground copy preserves authored card identity, level and effects")
			for compact in [false, true]:
				var words: String = summary.card_text(copy, compact).to_lower()
				check(not words.contains("shield") and not words.contains("hull") and not words.contains("shld."), "Ground card face uses health and armor language")
	check(excluded > 1, "Shield Exchange and trap cards are excluded from ground combat")
	var swap = preload("res://cards/26_shield_exchange.tres")
	var model := Model.new()
	root.add_child(model)
	model.configure(Ships.PLAYERS[0], Ships.ENEMIES[0], [swap, swap.with_upgrade(1), Trap, Trap.with_upgrade(2), Laser], 42)
	check(model.hands.player.card_pool == [Laser], "Unsupported swap variants excluded while eligible cards remain")
	model.hands.player.cards[0] = swap.with_upgrade(2)
	model.shared.player.energy = 100
	check(not model.can_use("player", 0, 0, false), "Injected upgraded armor swap cannot execute")
	model.free()
	check(not Model.GroundCards.battle_pool([swap, Trap], []).is_empty()
		and Model.GroundCards.battle_pool([swap, Trap], []).all(Model.GroundCards.eligible), "All-excluded pools have compatible fallback")
	for player in Ships.PLAYERS + [Ships.TITANIA_SIEGE, Ships.TITANIA_LEGACY, Ships.TITANIA_HULL]:
		var original_pool: Array = player.starting_cards.duplicate()
		for enemy in Ships.ENEMIES:
			model = Model.new()
			root.add_child(model)
			model.configure(player, enemy, original_pool, 42)
			for side in ["player", "enemy"]:
				var hand: Node = model.hands[side]
				check(hand.card_pool.all(Model.GroundCards.eligible) and hand.cards.all(Model.GroundCards.eligible),
					"Every authored ground opening and pool retains six eligible cards for %s / %s" % [player.ship_name, enemy.ship_name])
				for slot in hand.cards.size():
					hand.replace_card(slot)
					check(Model.GroundCards.eligible(hand.cards[slot]), "Future replacement stays ground-compatible")
			check(player.starting_cards == original_pool, "Filtering preserves authored space ownership")
			model.free()
	check(summary.card_text(Plating).contains("Shields"), "Space card face unchanged")
	check(Model.GroundCards.title("Shield Nullifier++") == "Armor Nullifier++" and Model.GroundCards.title("Boarding Party+") == "Assault Team+" and Model.GroundCards.title("Fleet Quartermaster") == "Field Quartermaster", "Ground flavor aliases retain upgrade suffixes")
	var aliased := fresh()
	aliased.hands.player.cards[0] = Plating
	aliased.play("player", 0, 0, false)
	check(aliased.last_order.contains("Armor Plating") and not aliased.last_order.contains("Shield"), "Resolved order uses ground vocabulary")
	aliased.free()

func _enemy_orders() -> void:
	var model := fresh()
	model.finish_turn()
	model.ai.tactical_variation = 0.0
	var hand: Node = model.hands.enemy
	hand.cards.fill(null)
	hand.cards[0] = Laser
	# A threatened North battery would previously distract from a game-ending kill.
	model.lanes[0].conquered = 2
	model.local_values("enemy", 0).hull = 1
	model.local_values("enemy", 0).shields = 0
	model.lanes[1].status = "lost"
	model.lanes[1].player.hull = 0
	model.lanes[2].player.hull = 5
	model.lanes[2].player.shields = 0
	var before := model.lane_views()
	var wallet := model.shared.duplicate(true)
	var dice := model.rng.state
	var move := model.enemy_move()
	check(move.lane == 2 and not move.discard, "A second lost lane wins immediately, even when another battery faces a breach")
	check(before == model.lane_views() and wallet == model.shared and dice == model.rng.state,
		"Enemy comparisons leave formations, shared production and live volley RNG untouched")
	var result := model.play("enemy", move.slot, move.lane, move.discard)
	check(not result.is_empty() and model.outcome == "DEFEAT", "Chosen finisher resolves through ordinary lane settlement")
	model.free()

	model = fresh()
	model.finish_turn()
	model.ai.tactical_variation = 0.0
	hand = model.hands.enemy
	hand.cards.fill(null)
	hand.cards[0] = preload("res://cards/10_shield_recharge.tres")
	for i in [0, 2]:
		var full := model.local_values("enemy", i)
		full.shields = full.armor_capacity
	model.local_values("enemy", 0).hull = 1
	model.local_values("enemy", 1).shields = 0
	move = model.enemy_move()
	check(move.lane == 1 and not move.discard, "A capped post cannot absorb Armor meant for an exposed lane")
	model.local_values("enemy", 1).shields = model.local_values("enemy", 1).armor_capacity
	move = model.enemy_move()
	check(move.discard and model.can_use("enemy", move.slot, move.lane, true), "Recycle pure Armor at three full posts")
	hand.cards[1] = Upgrade
	move = model.enemy_move()
	check(move.slot == 1 and not move.discard, "Invest in shared production early instead of discarding every order")
	hand.cards[1] = preload("res://cards/43_emergency_reserves.tres")
	dice = model.rng.state
	move = model.enemy_move()
	check(not move.discard and move.slot == 1 and dice == model.rng.state, "Value a random supply range without rolling it")
	model.free()

	var choices := []
	for hidden in [Laser, Repairs]:
		model = fresh()
		model.hands.player.cards.fill(hidden)
		model.finish_turn()
		hand = model.hands.enemy
		hand.cards.fill(null)
		hand.cards[0] = Laser
		hand.cards[1] = Plating
		choices.append(model.enemy_move())
		model.free()
	check(not choices[0].is_empty() and choices[0] == choices[1], "Unseen opposing hands do not affect seeded targeting")


func run() -> void:
	if "--play-again-only" in OS.get_cmdline_user_args():
		_recovery_and_targeting()
		print("Play Again: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return
	_enemy_orders()
	_ground_card_audit()
	await _assault_tutorial_checks()
	_power_allocation_checks()
	var model := fresh()
	check(model.hands.player.card_pool == Model.GroundCards.filtered(Ships.PLAYERS[0].starting_cards), "All compatible selected ship cards are retained")
	for lane in model.lanes:
		check(lane.conquered == 0 and lane.checkpoints.size() == 3, "All lanes start at their first checkpoint")
		check(Model.checkpoint_state(lane, 0) == "active" and Model.checkpoint_state(lane, 1) == "upcoming"
			and Model.checkpoint_state(lane, 2) == "upcoming", "Only the forward checkpoint is active")
	model.hands.player.cards[0] = Plating
	var before: Dictionary = model.shared.player.duplicate()
	check(not model.play("player", 0, 1, false).is_empty(), "Existing mixed-effect card resolves")
	check(model.lanes[1].player.shields == 12 and model.lanes[0].player.shields == 8 and model.lanes[2].player.shields == 8, "Armor local only")
	check(model.shared.player.materials == before.materials - 3 and model.shared.player.crew == before.crew + 2, "Mixed card updates shared wallet once")
	model.hands.player.cards[1] = Upgrade
	check(not model.play("player", 1, 0, false).is_empty(), "Existing production card resolves")
	check(model.shared.player.synthesizer == before.synthesizer + 1 and model.snapshot("player", 2).synthesizer == before.synthesizer + 1, "Production shared across all lanes")
	model.hands.player.cards[2] = Orders
	check(model.play("player", 2, 0, false).get("extra", false), "Play Again retained")
	model.hands.player.cards[3] = Laser
	var old_energy: int = model.shared.player.energy
	check(not model.play("player", 3, 2, false).is_empty(), "Discounted attack on another lane")
	check(model.shared.player.energy == old_energy - 3 and model.local_values("enemy", 2).hull == 1
		and model.local_values("enemy", 0).shields == 0, "Orders chips the selected lane and discounts the subsequent attack on another lane")
	model.hands.player.cards[4] = Trap
	check(not model.can_use("player", 4, 0, false) and model.trap_lane("player") == -1,
		"Ground traps cannot be armed even if manually injected")
	model.hands.player.cards[4] = Plating
	model.finish_turn()
	check(model.current_actor == "enemy", "Enemy owns next turn")
	model.hands.enemy.cards[0] = Laser
	var order := model.play("enemy", 0, 0, false)
	check(not order.is_empty(), "Enemy uses original card resolver against a chosen lane")
	check(order.get("card") == Laser.card_name and order.get("paid") == Laser.cost and order.get("trap", {}).is_empty(), "Presentation report contains actual played card and paid cost without a ground trap")
	check(model.trap_lane("player") == -1 and model.hands.player.cards[4] == Plating, "No unrelated hand slot is consumed")
	var prior_materials: int = model.shared.player.materials
	model.finish_turn()
	check(model.current_actor == "player" and model.round_number == 2, "One autonomous exchange per complete round")
	check(model.shared.player.materials == prior_materials + model.shared.player.synthesizer, "One income payment, not one per lane")
	check(model.lanes[1].conquered == 0, "Surviving formations hold position until conquest")
	check(model.last_volley.size() == 3 and model.last_volley[0].has("after"), "Round report records each autonomous exchange")
	check(Feedback.formation_delta({"hull": 12, "shields": 4}, {"hull": 8, "shields": 0}) == "-4 HP · -4 ARM", "Feedback displays resolved health and armor deltas")
	model.free()
	_checkpoint_cards()
	_checkpoint_rounds()
	_recovery_and_targeting()
	_reinforcement_checks()
	root.size = Vector2i(1280, 720)
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var first_hull: MeshInstance3D = scene.groups[0].player.get_child(0).get_child(0)
	var second_hull: MeshInstance3D = scene.groups[0].player.get_child(1).get_child(0)
	check(first_hull != second_hull and first_hull.mesh == second_hull.mesh and first_hull.material_override == second_hull.material_override,
		"Independent unit roots share immutable hull meshes and finishes")
	check(scene.cards.size() == 6 and scene.lane_buttons.size() == 3 and scene.groups.size() == 3, "Production card views and 3D graybox instantiate")
	var expected_scale := BattleLayout.hand_scale(Rect2(Vector2.ZERO, scene.size), BattleDesign.streamlined_hand, BattleDesign)
	check(scene.cards[0].scale.x <= expected_scale, "Assault fits cards within the regular battle scale cap")
	check(scene.lane_stack.get_global_rect().end.y < scene.tray.get_global_rect().position.y, "Lane strip occupies the upper command area, not card width")
	check(scene.left_commands.get_global_rect().end.x <= scene.tray.get_global_rect().position.x and scene.tray.get_global_rect().end.x <= scene.action_stack.get_global_rect().position.x, "Hand and controls occupy separate horizontal regions")
	check(absf(scene.tray.get_global_rect().get_center().x - scene.get_global_rect().get_center().x) < 3.0, "The hand stays centered between symmetric command rails")
	check(scene.turn_title.text == "YOUR TURN" and scene.turn_title.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Turn title is centered and distinct from phase details")
	var expected_angle: float = BattleDesign.hand_lean if CardPreferences.ui_motion() > 0 else 0.0
	for card in scene.cards:
		check(is_equal_approx(card._pose_angle, expected_angle), "Assault uses the space combat resting card pose")
		var local_hinge := Vector2(card._projection_hinge_x(), 0.0)
		check(absf((card.get_transform() * local_hinge).x - scene.tray.size.x * 0.5) < 0.1, "All cards share one parent-space hand hinge")
	check(scene.hand_console.hand_lean == expected_angle, "Shared hand mount uses the same lean")
	check(scene.cards.all(func(card):return not card.visible or (is_equal_approx(card._pose_angle, expected_angle) and (card.material != null and card.material == card._projected_material if expected_angle > 0.0 else card.material == null))),"Visible hand uses shared projection, including reduced motion")
	check(scene.settings_button.get_parent()==scene.left_commands and scene.allocation_button.get_parent()==scene.left_commands and scene.discard_button.get_parent()==scene.left_commands,"Lower left command controls share the starship key rail")
	var before_discard: Array = scene.model.hands.player.cards.duplicate()
	scene.discard_button.pressed.emit()
	check(scene.discard_mode and scene.cards[0].recovery_face and is_zero_approx(scene.cards[0]._pose_angle), "Discard command reveals flat recovery faces")
	check(scene.model.hands.player.cards == before_discard, "Entering discard mode does not spend the card")
	scene.discard_button.pressed.emit()
	check(not scene.discard_mode and not scene.cards[0].recovery_face, "Cancel returns to normal hand presentation")
	check(scene.lane_stack.get_global_rect().position.y < 48.0, "Lane strip is anchored near the top")
	check(scene.allocation_button.get_global_rect().position.y > scene.size.y * .75 and not scene.allocation_button.get_global_rect().intersects(scene.tray.get_global_rect()), "Allocation resides in the lower command rail")
	check(scene.tactical.plates[0].enemy.root.mirrored and not scene.tactical.plates[0].ally.root.mirrored, "Hostile health rail mirrors allied fill direction")
	check(scene.status.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Round status is centered")
	check(scene.restart_button.text.is_empty() and scene.pass_button.text.is_empty() and not scene.pass_button.tooltip_text.is_empty(), "Command actions use compact accessible icons")
	var initial_allocation_hand: Array = scene.model.hands.player.cards.duplicate()
	scene.allocation_button.pressed.emit()
	check(scene.allocation_popup.shade.visible, "Power allocation flyout opens from the assault HUD")
	scene.allocation_popup.choices[1].pressed.emit()
	check(not scene.allocation_popup.shade.visible and scene.model.hands.player.allocation_mode == "offense"
		and scene.model.hands.player.cards == initial_allocation_hand, "Allocation icon sets preference without replacing the hand")
	scene.busy = true
	scene._refresh(false)
	check(scene.allocation_button.disabled, "Allocation is disabled during resolution")
	scene._select_allocation("defense")
	check(scene.model.hands.player.allocation_mode == "offense", "Busy phase rejects a queued mode choice")
	scene.busy = false
	scene._refresh(false)
	scene._select_allocation("balanced")
	var tactic := preload("res://cards/159_adaptive_planning.tres")
	scene.model.hands.player.cards[0] = tactic
	scene.model.hands.player.tactical_extra_used = true
	scene._refresh(false)
	check(scene.cards[0].tooltip_text.contains("Extra action used.") and scene.cards[0].tooltip_text.contains("first eligible") and not tactic.has_meta("tactical_extra_spent"),
		"Ground hand shows spent tactical Play Again without mutating the shared definition")
	scene.model.hands.player.tactical_extra_used = false
	scene._refresh(false)
	check(scene.cards[0].tooltip_text.contains("Play again."), "New tactical turn restores the extra action preview")
	scene.model.hands.player.cards[0] = initial_allocation_hand[0]
	scene._refresh(false)
	var before_help := var_to_str(scene.model.lanes)
	scene.help_button.pressed.emit()
	check(scene.help_overlay.shade.visible and scene.help_overlay.body.text.contains("along two lanes"),
		"Assault help is available on tap and explains the win condition")
	check(var_to_str(scene.model.lanes) == before_help and not scene.busy, "Opening help does not act or advance the assault")
	scene.help_overlay.dismiss()
	var music = root.get_node_or_null("Music")
	check(music != null and music.current_track in music.BATTLE_TRACKS, "Assault starts standard battle music")
	check(music.current_context == "ground", "Actual ground scene selects its independent soundtrack context")
	for lane_index in scene.groups.size():
		var group: Dictionary = scene.groups[lane_index]
		for side in ["player", "enemy"]:
			var instrument = group[side].get_node("FormationInstrument")
			check(instrument is Node3D and instrument.get_parent() == group[side], "Physical formation instruments follow their units")
			var values: Dictionary = scene.model.local_values(side, lane_index)
			check(instrument.durability_values.hull == values.hull and instrument.durability_values.shields == values.shields,
				"Formation presentation retains authoritative starting values")
			check(instrument.get_child_count() == 1 and instrument.get_child(0) == instrument.trap_card, "Formation retains only its physical trap card, not a 3D numeric status plaque")
		check(not group.defenders[1].get_node("FormationInstrument").visible
			and not group.defenders[2].get_node("FormationInstrument").visible, "Upcoming checkpoints have no instruments")
	var trap_instrument = scene.groups[0].player.get_node("FormationInstrument")
	trap_instrument.sync({"hull": 30, "hull_capacity": 36, "shields": 4, "armed_trap": {"slot": 0}}, true, true, false)
	check(trap_instrument.trap_card.visible and trap_instrument.durability_values.hull == 30, "Armed trap is represented by a physical card above its lane")
	trap_instrument.sync(scene.model.lanes[0].player, true, true, false)
	check(not trap_instrument.trap_card.visible, "Resolved or absent trap hides its card")
	check(scene.LANE_STAGGER == 2.0, "Autonomous lane starts are separated by two seconds")
	scene._select_lane(2)
	check(scene.selected == 2 and scene.lane_buttons[2].button_pressed, "Lane selection reaches HUD")
	scene.tactical.update_view(1.0)
	check(scene.camera.size >= 24.0 and absf(scene.tactical.focus.x) > 2.0, "Camera starts with a spacious landing overview")
	var arrows: Array[Button] = scene.tactical.lane_arrows
	check(arrows.size() == 2 and arrows[0].text == "‹" and arrows[1].text == "›",
		"Lane navigation uses the ship-select chevrons")
	check(arrows.all(func(arrow): return arrow.mouse_filter == Control.MOUSE_FILTER_STOP and arrow.size.x >= 84.0 and arrow.size.y >= 72.0 and not arrow.flat), "Lane arrows have enlarged, framed accessible touch targets")
	arrows[1].pressed.emit()
	check(scene.selected == 0 and scene.tactical.engagement_lane == 0 and scene.lane_buttons[0].button_pressed, "Next wraps from south to north and focuses actual lane")
	arrows[0].pressed.emit()
	check(scene.selected == 2 and scene.tactical.engagement_lane == 2 and scene.lane_buttons[2].button_pressed, "Previous wraps from north to south")
	var lane_fixture: Array[Dictionary] = scene.model.lane_views()
	lane_fixture[1].status = "secured"
	scene.tactical.sync(lane_fixture, 2, -1, Color.WHITE, false)
	arrows[0].pressed.emit()
	check(scene.selected == 0 and scene.tactical.engagement_lane == 0, "Cycling skips secured lanes")
	scene.tactical.sync(scene.model.lane_views(), 0, -1, Color.WHITE, true)
	arrows[1].pressed.emit()
	check(arrows[0].disabled and arrows[1].disabled and scene.selected == 0, "Arrows cannot redirect the camera or targeting during a busy phase")
	var previous_key := InputEventKey.new()
	previous_key.physical_keycode = KEY_A
	previous_key.pressed = true
	var next_key := InputEventKey.new()
	next_key.physical_keycode = KEY_D
	next_key.pressed = true
	scene._refresh(false)
	scene._select_lane(0)
	Input.parse_input_event(previous_key)
	await process_frame
	check(scene.selected == 2 and scene.tactical.engagement_lane == 2, "Desktop A wraps and focuses previous active lane")
	previous_key.pressed = false
	Input.parse_input_event(previous_key)
	Input.parse_input_event(next_key)
	await process_frame
	check(scene.selected == 0 and scene.tactical.engagement_lane == 0, "Desktop D wraps and focuses next active lane")
	next_key.pressed = false
	Input.parse_input_event(next_key)
	next_key.pressed = true
	next_key.echo = true
	scene._unhandled_key_input(next_key)
	check(scene.selected == 0, "Held keyboard repeat does not cycle more lanes")
	next_key.echo = false
	scene.help_overlay.show_reference("assault")
	scene._unhandled_key_input(next_key)
	check(scene.selected == 0, "Desktop lane key does not change selection behind help")
	scene.help_overlay.dismiss()
	scene.busy = true
	scene._unhandled_key_input(next_key)
	check(scene.selected == 0, "Desktop lane key cannot interrupt combat choreography")
	scene.busy = false
	scene.tactical.show_overview()
	scene._select_lane(2)
	scene.tactical.update_view(1.0)

	check(scene.map_container.size.is_equal_approx(scene.size), "Battlefield viewport fills the screen")
	check(scene.terrain.curves.size() == 3 and scene.terrain.checkpoints.size() == 3, "Three authored roads with checkpoint geometry")
	for i in range(3):
		var curve: Curve3D = scene.terrain.curves[i]
		check(curve.get_baked_length() > 38.0 and scene.terrain.checkpoints[i].size() == 3, "Each curved road has three physical checkpoints")
		var at := curve.sample_baked(curve.get_baked_length() * 0.5)
		check(scene.terrain.lane_at(at) == i, "Ground selection follows road geometry")
		var original: Vector3 = scene.groups[i].player.position
		var distance: float = scene.terrain.engagement_distance(i, 1)
		scene._move_along_road(distance,scene.groups[i].player,i)
		check(scene.groups[i].player.position.distance_to(curve.sample_baked(distance)) < 0.01, "Formation advances by arc length, not world X")
		scene._move_along_road(scene.terrain.engagement_distance(i, 0), scene.groups[i].player, i)
		check(scene.groups[i].player.position.is_equal_approx(original), "Road sampling is reversible for presentation")
	var initial_pose: Transform3D = scene.camera.global_transform
	var initial_zoom: float = scene.camera.size
	var center: Vector2 = scene.map_container.size * 0.5
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = center
	scene.tactical.handle_input(press, scene._select_lane)
	var motion := InputEventMouseMotion.new()
	motion.position = center + Vector2(70, 18)
	motion.relative = Vector2(70, 18)
	scene.tactical.handle_input(motion, scene._select_lane)
	press.position = motion.position
	press.pressed = false
	scene.tactical.handle_input(press, scene._select_lane)
	scene.tactical.update_view(1.0)
	check(not scene.camera.global_transform.is_equal_approx(initial_pose) and scene.selected == 2, "Dragging pans without changing lane selection")
	scene.tactical.reset_view()
	scene.tactical.update_view(1.0)
	scene.tactical.zoom_by(1.2)
	scene.tactical.update_view(1.0)
	check(scene.camera.size < initial_zoom, "Zoom brings formations closer")
	scene.tactical.zoom_by(100.0)
	check(scene.tactical.zoom <= scene.tactical.MAX_ZOOM, "Zoom is bounded")
	scene.tactical.pan_view(Vector2(100000,100000))
	check(absf(scene.tactical.pan_offset.x - 6.0) <= 19.0 and absf(scene.tactical.pan_offset.y) <= 11.0, "Pan cannot drift beyond battlefield bounds")
	# Real input event sequences: a multi-touch gesture must not issue an order.
	var touch_a := InputEventScreenTouch.new()
	touch_a.index = 0
	touch_a.position = center - Vector2(90,0)
	touch_a.pressed = true
	var touch_b := InputEventScreenTouch.new()
	touch_b.index = 1
	touch_b.position = center + Vector2(90,0)
	touch_b.pressed = true
	var drag_a := InputEventScreenDrag.new()
	drag_a.index = 0
	var drag_b := InputEventScreenDrag.new()
	drag_b.index = 1
	scene.tactical.reset_view()
	scene.tactical.handle_input(touch_a, scene._select_lane)
	scene.tactical.handle_input(touch_b, scene._select_lane)
	drag_a.position = touch_a.position + Vector2(4,-25)
	scene.tactical.handle_input(drag_a, scene._select_lane)
	drag_b.position = touch_b.position + Vector2(-4,25)
	scene.tactical.handle_input(drag_b, scene._select_lane)
	check(absf(scene.tactical.yaw - scene.tactical.DEFAULT_YAW) > 10.0 and is_equal_approx(scene.tactical.zoom,1.0) and is_equal_approx(scene.tactical.pitch,scene.tactical.DEFAULT_PITCH), "Two-finger twist changes only yaw")
	touch_a.pressed = false
	touch_b.pressed = false
	scene.tactical.handle_input(touch_a, scene._select_lane)
	scene.tactical.handle_input(touch_b, scene._select_lane)
	check(scene.selected == 2, "Releasing a camera gesture does not select a lane")
	scene.tactical.reset_view()
	touch_a.pressed = true
	touch_b.pressed = true
	scene.tactical.handle_input(touch_a, scene._select_lane)
	scene.tactical.handle_input(touch_b, scene._select_lane)
	for step in range(1,7):
		drag_a.position = touch_a.position + Vector2(0,step*6)
		scene.tactical.handle_input(drag_a, scene._select_lane)
		drag_b.position = touch_b.position + Vector2(0,step*6)
		scene.tactical.handle_input(drag_b, scene._select_lane)
	check(scene.tactical.pitch > scene.tactical.DEFAULT_PITCH + 5.0 and is_equal_approx(scene.tactical.yaw,scene.tactical.DEFAULT_YAW) and is_equal_approx(scene.tactical.zoom,1.0), "Parallel two-finger movement tilts without zoom or twist")
	scene.tactical.reset_view()
	scene.tactical.handle_input(touch_a, scene._select_lane)
	scene.tactical.handle_input(touch_b, scene._select_lane)
	drag_a.position = touch_a.position - Vector2(24,0)
	scene.tactical.handle_input(drag_a, scene._select_lane)
	drag_b.position = touch_b.position + Vector2(24,0)
	scene.tactical.handle_input(drag_b, scene._select_lane)
	check(scene.tactical.zoom > 1.2 and is_equal_approx(scene.tactical.yaw,scene.tactical.DEFAULT_YAW) and is_equal_approx(scene.tactical.pitch,scene.tactical.DEFAULT_PITCH), "Pinch still changes only zoom")
	scene.tactical.rotate_view(Vector2(10000,-10000))
	check(is_equal_approx(scene.tactical.yaw,-scene.tactical.MAX_YAW) and is_equal_approx(scene.tactical.pitch,scene.tactical.MIN_PITCH), "Desktop rotation and tilt are bounded")
	scene.tactical.reset_view()
	scene.tactical.update_view(1.0)
	for i in range(3):
		var lane := scene.model.lane_view(i) as Dictionary
		var plate: Dictionary = scene.tactical.plates[i]
		var strength: Control = plate.strength
		check(plate.ally.root.hull == lane.player.hull and plate.ally.root.armor == lane.player.shields
			and plate.enemy.root.hull == lane.enemy.hull and plate.enemy.root.armor == lane.enemy.shields,
			"Lane button displays authoritative allied and defending Health and Armor with distinct glyphs")
		check(scene.lane_buttons[i].get_global_rect().encloses(strength.get_global_rect().grow(-.1)),
			"Lane telemetry fits inside its touch button")
		check(plate.ally.root.custom_minimum_size.x >= 90.0 and plate.ally.root.custom_minimum_size.y >= 24.0, "Lane telemetry reserves a readable fixed-pixel area")
		check(plate.ally.root.health_ink() == plate.ally.root.CYAN and plate.enemy.root.health_ink() == plate.enemy.root.RED,
			"Lane faction colors match the opposing formation markers")
		check(not plate.terminal.visible, "Active lane has no terminal status")
		check(plate.progress.selected == (i == scene.tactical.selected), "Only selected lane owns the selection outline")
		for side in ["ally", "enemy"]:
			var widget = plate[side].root
			check(widget.shield_icon_count() == ceili(float(widget.armor) / 2.0), "One shield icon for every two armor")
			check(widget.armor_icon_size() <= 12.0, "Compact armor pips do not dominate hull rail")
			if widget.armor > 0: check(is_equal_approx(widget.shield_fraction(widget.shield_icon_count() - 1), .5 if widget.armor % 2 == 1 else 1.0), "Odd armor uses exactly a half shield")
			check(is_equal_approx(widget.health_fraction(), float(widget.hull) / maxf(1, widget.hull_capacity)), "Health rail fraction reflects actual capacity")
	for side in ["player", "enemy"]:
		var row: Dictionary = scene.resource_rows[side]
		check(not row.has("durability") and not row.has("engagement"), "Top corner retains resource-only telemetry")

	check(scene.tactical.formation_readouts.size() == 3 and scene.tactical.formation_readouts.values().all(func(pair): return pair.size() == 2),
		"Each lane owns independent allied and defender screen-space telemetry")
	scene.tactical.show_overview()
	scene.tactical.update_view(1.0)
	var open_regions: Array[Rect2] = []
	var projected_readouts: Array[Rect2] = scene.tactical.update_formation_readouts(open_regions)
	check(projected_readouts.size() == 6, "All six living formations have telemetry at overview, independent of lane selection")
	for i in range(3):
		for side in ["player", "enemy"]:
			var widget = scene.tactical.formation_readouts[i][side]
			var values: Dictionary = scene.model.local_values(side, i)
			check(widget.visible and widget.hull == values.hull and widget.armor == values.shields,
				"Every live formation shows its own authoritative Health and Armor")
	var hidden = scene.groups[0].enemy.get_node("FormationInstrument")
	hidden.sync({"hull": 0, "hull_capacity": 12, "shields": 0}, false, false, false)
	scene.tactical.update_formation_readouts(open_regions)
	check(not scene.tactical.formation_readouts[0].enemy.visible, "Destroyed or absent formations do not retain phantom HUD")
	hidden.sync(scene.model.local_values("enemy", 0), true, true, false)
	var probe = preload("res://scripts/prototypes/planetary_durability.gd").new()
	probe.sync_values({"hull": 13, "hull_capacity": 26, "shields": 17})
	check(is_equal_approx(probe.health_fraction(), .5) and probe.shield_icon_count() == 9 and is_equal_approx(probe.shield_fraction(8), .5), "Half health and high odd armor keep all pips")
	probe.sync_values({"hull": 0, "hull_capacity": 26, "shields": 0})
	check(probe.shield_icon_count() == 0 and is_zero_approx(probe.health_fraction()), "Zero armor and health draw no false strength")
	probe.free()
	var regions: Array[Rect2] = [scene.map_container.get_global_rect()]
	check(scene.tactical.update_formation_readouts(regions).is_empty()
		and scene.tactical.formation_readouts.values().all(func(pair): return not pair.player.visible and not pair.enemy.visible),
		"HUD obstruction hides all projected readouts")

	# Drive the presentation from the real road distance, including
	# reduced motion, without changing authoritative combat state.
	var progress_preferences := CardPreferences.ui_motion()
	CardPreferences.set_ui_motion(0)
	var preview_fronts: Array[Dictionary] = scene.model.lane_views()
	var prior_distances: Array[float] = []
	for i in range(3):
		prior_distances.append(float(scene.groups[i].player.get_meta("road_distance")))
		preview_fronts[i].conquered = i + 1
		scene.groups[i].player.set_meta("road_distance", scene.terrain.engagement_distance(i, i + 1))
	preview_fronts[2].status = "secured"
	scene.tactical.sync(preview_fronts, 1, -1, Color.WHITE, false)
	check(scene.tactical.plates[2].terminal.visible and scene.tactical.plates[2].terminal.text == "SECURED" and not scene.tactical.plates[2].enemy.root.visible,
		"Secured status replaces defender rail without hiding lane identity")
	scene.tactical.sync(preview_fronts, 1, 0, Color.WHITE, false)
	check(scene.tactical.plates[1].progress.selected and not scene.tactical.plates[1].progress.acting and scene.tactical.plates[0].progress.acting and not scene.tactical.plates[0].progress.selected,
		"Selected and acting lanes have distinct emphasis")
	for i in range(3):
		var progress = scene.tactical.plates[i].progress
		check(is_equal_approx(progress.display_fraction, float(i + 1) / 3.0) and not progress.is_processing(), "Wave disabled while background reflects completed road travel")
		check(progress.mouse_filter == Control.MOUSE_FILTER_IGNORE and not scene.tactical.plates[i].has("indicators")
			and scene.tactical.plates[i].heading.text == Model.NAMES[i].to_upper(),
			"Lane uses only flat name and background progress, no textual fraction or marker row")
	CardPreferences.set_ui_motion(1)
	var lane_progress = scene.tactical.plates[0].progress
	preview_fronts[0].conquered = 2
	scene.tactical.sync(preview_fronts, 1, -1, Color.WHITE, false)
	check(is_equal_approx(lane_progress.display_fraction, 1.0 / 3.0) and lane_progress.is_processing(), "Capture count alone does not move the fill before the troops")
	var start_distance: float = scene.terrain.engagement_distance(0, 1)
	var end_distance: float = scene.terrain.engagement_distance(0, 2)
	scene.groups[0].player.set_meta("road_distance", lerpf(start_distance, end_distance, .5))
	scene.tactical.update_progress_fill(0)
	check(is_equal_approx(lane_progress.display_fraction, .5), "Halfway formation travel updates the fill to halfway through the new segment")
	CardPreferences.set_ui_motion(0)
	check(not lane_progress.is_processing() and is_equal_approx(lane_progress.display_fraction, .5), "Reduced motion removes the decorative wave without jumping ahead")
	scene.groups[0].player.set_meta("road_distance", end_distance)
	scene.tactical.update_progress_fill(0)
	check(is_equal_approx(lane_progress.display_fraction, 2.0 / 3.0), "Animation settles at exact authoritative progress")
	for i in range(3): scene.groups[i].player.set_meta("road_distance", prior_distances[i])
	CardPreferences.set_ui_motion(progress_preferences)
	scene._refresh(false)
	check(scene.tactical.plates[0].progress.display_fraction == 0.0 and scene.model.lanes[0].conquered == 0, "Restarting refresh snaps back without modifying combat state")

	var plate_rects: Array[Rect2] = scene.tactical.occupied_rects()
	scene.tactical.rotate_view(Vector2(70, 30))
	scene.tactical.update_view(1.0)
	check(scene.tactical.occupied_rects() == plate_rects, "Minimap remains stationary as camera rotates")
	scene.tactical.reset_view()
	scene.tactical.update_view(1.0)
	var original_pan: Vector2 = scene.tactical.pan_offset
	var original_zoom: float = scene.tactical.zoom
	var rng_state: int = scene.model.rng.state
	scene.tactical.begin_direction()
	scene.tactical.direct_lane(0)
	if scene.tactical.directing:
		check(scene.tactical.pan_offset != original_pan, "Automatic framing follows the active engagement")
	scene.tactical.finish_direction()
	check(scene.tactical.pan_offset == original_pan and scene.tactical.zoom == original_zoom and scene.model.rng.state == rng_state,
		"Directed camera returns to the previous view without consuming combat RNG")
	_verify_midpoint(scene)
	var map_rect: Rect2 = scene.map_container.get_global_rect()
	check(plate_rects.size() == 5 and plate_rects.all(func(rect): return map_rect.encloses(rect)), "All three lane plates and two side chevrons stay inside the battlefield")
	for a in range(plate_rects.size()):
		for b in range(a + 1,plate_rects.size()):
			check(not plate_rects[a].intersects(plate_rects[b]), "Lane controls do not overlap")
	var group: Node3D = scene.groups[0].player
	var projected: Vector2 = scene.camera.unproject_position(group.global_position) * scene.map_container.size / scene.camera.get_viewport().get_visible_rect().size
	check(scene.tactical.lane_at(projected) == 0, "Ground ray selects the correct curved lane")
	scene.feedback.float_text(1, "player", "-4 HP", Color.RED)
	scene.feedback.update_readouts(scene.camera, plate_rects, 0.1)
	check(scene.feedback.readouts.size() == 1 and scene.feedback.readouts[0].label.visible and map_rect.encloses(scene.feedback.readouts[0].label.get_global_rect()), "Combat numbers remain readable screen-space callouts")
	scene.feedback.clear()
	scene.feedback.show_order(Laser, "HOSTILE ORDER", false, false, Color.RED)
	await process_frame
	check(scene.feedback.overlay.visible and scene.feedback.face.card_data.identity_key() == Laser.identity_key() and scene.feedback.face.card_data.get_meta("planetary_copy", false), "Hostile reveal preserves card identity and uses ground copy")
	check(scene.tray.get_global_rect().grow(4.0).encloses(scene.feedback.overlay.get_global_rect()), "Card reveal stays inside the bottom command area")
	scene.feedback.order_result("-6 ARM")
	check(scene.feedback.result.text == "-6 ARM", "Visible resolved effect replaces preview text")
	scene.feedback.hide_order()
	scene._set_hand_retracted(true)
	await process_frame
	check(not scene.tray.visible and scene.lane_stack.visible and not scene.pass_button.visible and not scene.allocation_button.visible and not scene.discard_button.visible and scene.settings_button.visible, "Autonomous combat retracts hand and action keys but keeps settings and the lane strip")
	scene._set_hand_retracted(false)
	await process_frame
	check(scene.tray.visible and scene.lane_stack.visible and scene.pass_button.visible and scene.allocation_button.visible and scene.discard_button.visible, "Command phase restores the hand and actions")
	var original_name: String = scene.planet_name
	var before_settings: Array[Dictionary] = scene.model.lane_views()
	# Settle camera interpolation before taking the pause/resume snapshot.
	scene.tactical.update_view(10.0)
	var before_view: Vector3 = scene.tactical.focus
	scene.settings_button.menu.present()
	await process_frame
	check(paused, "Settings pause the prototype")
	scene.settings_button.menu.dismiss()
	await process_frame
	check(not paused and scene.model.lane_views() == before_settings and scene.tactical.focus.is_equal_approx(before_view),
		"Settings preserve battle and camera")
	scene._refresh(false)
	check(scene.planet_name == original_name and scene.resource_rows.player.values.materials.text.begins_with(str(scene.model.shared.player.materials)),
		"Resource HUD mirrors commander state and planet identity persists")
	var menu := preload("res://scripts/ui/developer_test_menu.gd").new()
	menu.ship_name = Ships.PLAYERS[0].ship_name
	root.add_child(menu)
	var launch := []
	menu.planetary_assault_requested.connect(func(profile, pool, map_index): launch.append([profile, pool, map_index]))
	menu._configure_planetary_assault()
	var editor = menu.get_child(menu.get_child_count() - 1)
	var map_count: int = editor.battlefield.item_count
	check(map_count == 13 and editor.battlefield.selected == 0 and editor.battlefield.get_item_text(7).contains("Temperate Valley"), "Developer picker starts on stock and offers six themed terrain experiments")
	editor.battlefield.select(6) # Explicit Copper Canyon, not the last picker entry.
	editor.ship.select(2)
	editor._stock()
	editor.upgrade.select(1)
	editor._add()
	editor.confirmed.emit()
	var custom := Model.new()
	root.add_child(custom)
	check(launch.size() == 1 and launch[0][0] == Ships.PLAYERS[2], "Developer launch signal carries the selected ship")
	custom.configure(launch[0][0], Ships.ENEMIES[0], launch[0][1], 42)
	check(custom.hands.player.card_pool == launch[0][1] and launch[0][1].any(func(card): return card.upgrade_level == 1),
		"Developer pool and authored upgrade reach hand model")
	custom.free()
	var canyon = Scene.instantiate()
	canyon.environment_index = int(launch[0][2])
	root.add_child(canyon)
	await process_frame
	var canyon_mesh := canyon.terrain.get_node_or_null("LiteTerrainCanyon") as MeshInstance3D
	check(canyon_mesh != null and canyon_mesh.mesh.get_aabb().size.y > 10.0, "Developer map choice mounts the LiteTerrain relief")
	if canyon_mesh != null:
		var array_mesh := canyon_mesh.mesh as ArrayMesh
		var field: PackedVector3Array = array_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var clear := true
		for point in field:
			if absf(point.x) <= 29.0 and absf(point.z) <= 22.0:
				clear = clear and point.y < 0.0
		check(clear, "Canyon terrain stays below the playable roads")
	for i in range(3):
		var route: Curve3D = canyon.terrain.curves[i]
		var distance := route.get_baked_length() * 0.46
		var point := route.sample_baked(distance)
		check(route.get_baked_points() != scene.terrain.curves[i].get_baked_points()
			and canyon.terrain.checkpoints[i].size() == 3, "Copper Canyon route %d is distinct and keeps three checkpoints" % i)
		var pick_ok := true
		for fraction in [.14, .26, .46, .62, .83]:
			var sample := route.sample_baked(route.get_baked_length() * fraction)
			pick_ok = pick_ok and canyon.terrain.lane_at_ray(sample + Vector3.UP * 30.0, Vector3.DOWN) == i
		check(pick_ok, "Copper Canyon route %d is pickable over its bends" % i)
		canyon._move_along_road(distance, canyon.groups[i].player, i)
		check(canyon.groups[i].player.position.is_equal_approx(point), "Formations stay on the authored Copper Canyon surface")
	check(canyon.terrain.curves[0].get_point_position(2).y > 2.0
		and is_equal_approx(canyon.terrain.curves[1].get_point_position(2).y,.12),
		"Relay Ridge rises while the paved Command Road remains level")
	for name_prefix in ["RidgeRelay", "CommandGantry", "RefineryWall", "RefinerySlab"]:
		var found := false
		for node: Node in canyon.terrain.get_children():
			if str(node.name).begins_with(name_prefix) and not node.find_children("*", "MeshInstance3D", true, false).is_empty():
				found = true
		check(found, "Copper Canyon instantiates textured MegaKit landmark " + name_prefix)
	canyon.tactical.update_view(1.0)
	check(canyon.camera.projection == Camera3D.PROJECTION_PERSPECTIVE
		and scene.camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		and is_equal_approx(canyon.camera.fov, 38.0)
		and (canyon.camera.position - canyon.tactical.focus).length() < 50.0,
		"Copper Canyon alone starts with a closer, wider perspective camera")
	for i in range(3):
		var route: Curve3D = canyon.terrain.curves[i]
		var point := route.sample_baked(route.get_baked_length() * .28)
		var canyon_screen_point: Vector2 = canyon.camera.unproject_position(point) * canyon.tactical.map.size / canyon.camera.get_viewport().get_visible_rect().size
		check(canyon.tactical.lane_at(canyon_screen_point) == i, "Perspective screen picking follows Copper Canyon route %d" % i)
	_verify_midpoint(canyon)
	check(canyon.tactical.explore_canyon and not scene.tactical.explore_canyon, "Only the canyon trial unlocks the exploratory camera")
	canyon.tactical.rotate_view(Vector2(-480.0, -250.0))
	canyon.tactical.zoom_by(0.1)
	check(absf(canyon.tactical.yaw) > 90.0 and canyon.tactical.pitch < 25.0 and canyon.tactical.zoom < 0.82,
		"Canyon supports a wider orbit, tilt and zoom-out")
	canyon.queue_free()
	await process_frame
	var original_speed := Engine.time_scale
	Engine.time_scale = 8.0
	# Test actual normal-motion activation even if another fixture used reduced motion.
	var prior_motion := CardPreferences.ui_motion()
	var prior_skip := CardPreferences.skip_cinematics()
	CardPreferences.set_ui_motion(1)
	CardPreferences.set_skip_cinematics(false)
	scene._refresh_hand_faces()
	check(scene.cards.all(func(card):return not card.visible or (is_equal_approx(card._pose_angle, BattleDesign.hand_lean) and card.material == card._projected_material and card.material != null)), "Normal motion restores shared hand perspective")
	# Execute an actual damaging card, then cancel its scripted presentation by restart.
	scene.model.hands.player.cards[0] = Laser
	scene.model.shared.player[Laser.family] = 50
	var card_target: Vector3 = scene.groups[scene.selected].player.global_position.lerp(scene.groups[scene.selected].enemy.global_position, 0.5)
	scene._player_order(0, false)
	var direction_deadline := Time.get_ticks_msec() + 2000
	while not scene.tactical.directing and scene.busy and Time.get_ticks_msec() < direction_deadline: await process_frame
	check(scene.tactical.directing and scene.tactical.engagement_target.is_equal_approx(card_target), "A real damage card directs the camera to its two formations before feedback")
	check(is_instance_valid(scene.card_motion.action_card) and scene.card_motion.action_card.name=="PressedCard" and not scene.feedback.overlay.visible,"A real card plays in its original slot using shared starship activation")
	# Exercise real hostile actions, not just the camera helper. Camera
	# targets must be established at declaration, before the reveal resolves.
	scene._restart()
	await process_frame
	scene.model.current_actor = "enemy"
	scene.model.hands.enemy.cards[0] = Laser
	scene.model.shared.enemy.energy = 50
	scene.tactical.focus_lane(0)
	var enemy_before: Dictionary = scene._all_values()
	var enemy_rng: int = scene.model.rng.state
	var enemy_midpoint: Vector3 = scene.groups[2].player.global_position.lerp(scene.groups[2].enemy.global_position, 0.5)
	scene._present_order("enemy", 0, 2, false)
	check(scene.tactical.directing and scene.tactical.engagement_lane == 2 and scene.tactical.engagement_target.is_equal_approx(enemy_midpoint),
		"Hostile damage order immediately frames its selected lane during the card reveal")
	check(scene._all_values() == enemy_before and scene.model.rng.state == enemy_rng and scene.model.hands.enemy.cards[0] == Laser,
		"Early camera prediction does not commit costs, durability, hand changes or RNG")
	var enemy_deadline := Time.get_ticks_msec() + 4000
	while scene.tactical.directing and Time.get_ticks_msec() < enemy_deadline: await process_frame
	check(scene.model.hands.enemy.cards[0] == null and scene.tactical.engagement_lane == 0,
		"Hostile attack resolves exactly once and restores the player's prior lane")
	scene._restart()
	await process_frame
	scene.model.current_actor = "enemy"
	scene.model.hands.enemy.cards.fill(null)
	scene.model.hands.enemy.cards[0] = GlobalOrders
	scene.model.hands.enemy.card_pool.assign([Laser])
	scene.model.shared.enemy.crew = 50
	scene.tactical.focus_lane(2)
	var original_angles := Vector2(scene.tactical.yaw, scene.tactical.pitch)
	var original_target: Vector3 = scene.tactical.engagement_target
	scene._present_order("enemy", 0, 1, false)
	check(scene.tactical.directing and not scene.tactical.engagement_focused and is_equal_approx(scene.tactical.zoom, 1.0),
		"Hostile logistics order pulls back immediately instead of picking an arbitrary lane")
	enemy_deadline = Time.get_ticks_msec() + 4000
	while scene.tactical.directing and Time.get_ticks_msec() < enemy_deadline: await process_frame
	check(scene.model.hands.enemy.cards[0] == Laser and scene.model.current_actor == "enemy"
		and scene.model.pending.enemy.is_empty() and scene.tactical.engagement_lane == 2
		and scene.tactical.engagement_target.is_equal_approx(original_target)
		and Vector2(scene.tactical.yaw, scene.tactical.pitch).is_equal_approx(original_angles),
		"Overview cue restores the original lane and both orbit angles")
	scene._restart()
	await process_frame
	CardPreferences.set_ui_motion(0)
	scene.model.current_actor = "enemy"
	scene.model.hands.enemy.cards[0] = Laser
	scene.model.shared.enemy.energy = 50
	scene.tactical.focus_lane(0)
	scene._present_order("enemy", 0, 2, false)
	check(not scene.tactical.directing and scene.tactical.engagement_lane == 0,
		"Reduced motion suppresses automatic hostile camera changes")
	# Restore the fixture's preference before its other resolution checks.
	CardPreferences.set_ui_motion(prior_motion)
	CardPreferences.set_skip_cinematics(prior_skip)
	scene._restart()
	await process_frame
	scene.model.hands.player.cards.fill(null)
	scene.model.hands.player.cards[0] = GlobalOrders
	scene.model.hands.player.card_pool.assign([Laser])
	scene.model.shared.player.crew = 50
	scene.model.shared.player.energy = 50
	scene.feedback.clear()
	scene._refresh(false)
	var extra_round: int = scene.model.round_number
	scene.cards[0].pressed.emit()
	scene.settings_button.menu.present()
	var paused_rng: int = scene.model.rng.state
	await create_timer(2.0, true).timeout
	check(scene.busy and scene.model.hands.player.cards[0] == GlobalOrders and scene.model.rng.state == paused_rng,
		"Opening settings during the reveal pauses commitment")
	scene.settings_button.menu.dismiss()
	var global_deadline := Time.get_ticks_msec() + 4000
	while scene.busy and Time.get_ticks_msec() < global_deadline: await process_frame
	Engine.time_scale = original_speed
	check(not scene.busy and scene.model.hands.player.cards[0] == Laser
		and scene.cards[0].visible and scene.cards[0].card_data.identity_key() == Laser.identity_key()
		and is_equal_approx(scene.cards[0].modulate.a, 1.0)
		and scene.model.can_use("player", 0, scene.selected, false)
		and scene.model.current_actor == "player" and scene.model.round_number == extra_round
		and scene.model.pending.player.is_empty()
		and scene.feedback.fx_root.get_child_count() == 0,
		"Global extra action visibly replaces its slot once, remains playable and emits no arbitrary ground feedback")
	scene._restart()
	# Step the actual formation tween deterministically: hold the old road
	# position for a full second, then allow its normal arc-length advance.
	var initial_distance := float(scene.groups[0].player.get_meta("road_distance"))
	var next_lane: Dictionary = scene.model.lane_view(0)
	next_lane.conquered = 1
	var held_fronts: Array[Dictionary] = scene.model.lane_views()
	held_fronts[0] = next_lane
	scene.tactical.sync(held_fronts, 0, 0, Color.WHITE, true)
	scene._sync_formation_lane(0, next_lane, true)
	var advance: Tween = scene.groups[0].movement
	advance.pause()
	advance.custom_step(.99)
	check(is_equal_approx(float(scene.groups[0].player.get_meta("road_distance")), initial_distance) and is_zero_approx(scene.tactical.plates[0].progress.display_fraction), "Destroyed checkpoint holds formation and fill for the full one-second beat")
	advance.custom_step(.26)
	var moved_distance := float(scene.groups[0].player.get_meta("road_distance"))
	var expected_progress := (moved_distance - initial_distance) / (float(scene.terrain.engagement_distance(0, 1)) - initial_distance) / 3.0
	check(moved_distance > initial_distance and is_equal_approx(scene.tactical.plates[0].progress.display_fraction, expected_progress), "Moving formation and panel progress advance together after the destruction beat")
	# Real settlement supplies surviving lanes once; the secured
	# formation remains present through movement, then leaves with its
	# screen readout, contact shadow and child model.
	scene._restart()
	scene.model.lanes[0].conquered = 2
	scene.model.local_values("player", 1).hull = 12
	scene.model.local_values("enemy", 0).hull = 0
	scene.model._settle_lanes()
	var capture_fronts: Array[Dictionary] = scene.model.lane_views()
	scene.tactical.sync(capture_fronts, 1, 0, Color.WHITE, true)
	scene._sync_formation_lane(0, capture_fronts[0], true)
	var capture_distance: Tween = scene.groups[0].movement
	capture_distance.pause()
	var before_withdrawal: Array[Dictionary] = scene.model.lanes.duplicate(true)
	scene._present_reinforcements()
	var withdrawal: Tween = scene.groups[0].withdrawal
	withdrawal.pause()
	withdrawal.custom_step(.99)
	check(scene.model.reinforcements.size() > 0 and scene.groups[0].player.visible, "Secured troops stay visible while final advance and reinforcement feedback play")
	capture_distance.custom_step(scene.CONQUEST_HOLD + scene.ADVANCE_TIME + .1)
	withdrawal.custom_step(scene.CONQUEST_HOLD + scene.ADVANCE_TIME + .1)
	check(not scene.groups[0].player.visible and scene.model.lanes == before_withdrawal, "Victory formation leaves only after presentation and never changes settled values")
	scene._refresh(false)
	check(not scene.groups[0].player.visible and scene.tactical.plates[0].terminal.text == "SECURED", "Normal HUD refresh retains secured lane but does not restore withdrawn troops")
	scene._restart()
	check(scene.groups[0].player.visible and not scene.groups[0].has("withdrawal"), "Restart restores formation visibility and cancels prior withdrawal")
	scene._restart()
	var start: Vector3 = scene.groups[0].player.position
	var current_defenders: Node3D = scene.groups[0].enemy
	var depot: Dictionary = scene.model.local_values("enemy", 0)
	depot.hull = 1
	depot.shields = 0
	scene.model.hands.enemy.cards.fill(null)
	scene._refresh(false)
	check(not trap_instrument.trap_card.visible, "Ground opening has no physical trap marker")
	scene._pass()
	await create_timer(0.1).timeout
	check(scene.busy and scene.model.current_actor == "enemy", "Interactive turn advances to opposing command")
	var prior_speed := Engine.time_scale
	Engine.time_scale = 8.0
	var deadline := Time.get_ticks_msec() + 4500
	var saw_retraction := false
	var saw_advance := false
	while scene.busy and Time.get_ticks_msec() < deadline:
		await process_frame
		saw_retraction = saw_retraction or (scene.hand_retracted and not scene.tray.visible)
		var distance := float(scene.groups[0].player.get_meta("road_distance"))
		if distance > scene.terrain.engagement_distance(0, 0) + 0.1 and distance < scene.terrain.engagement_distance(0, 1) - 0.1:
			saw_advance = true
			check(scene.tactical.lanes[1].enemy.shields == 3 and scene.model.local_values("enemy", 1).shields == 0,
				"Other fronts retain pre-impact values until their own staggered presentation")
			break
	while scene.busy and Time.get_ticks_msec() < deadline: await process_frame
	Engine.time_scale = prior_speed
	check(saw_retraction and scene.tray.visible and not scene.busy, "Animated round retracts and restores the hand")
	for slot in scene.cards.size():
		var authoritative: Resource = scene.model.hands.player.cards[slot]
		check(scene.cards[slot].visible == (authoritative != null) and (authoritative == null or scene.cards[slot].card_data.identity_key() == authoritative.identity_key()),
			"Restored visible slot matches its authoritative hand card")
	check(saw_advance and scene.groups[0].player.position.distance_to(
		scene.terrain.curves[0].sample_baked(scene.terrain.engagement_distance(0, 1))) < 0.01,
		"Conquest animates along the road and stops at the next engagement position")
	var next_instrument = scene.groups[0].enemy.get_node("FormationInstrument")
	check(next_instrument.visible and next_instrument.durability_values.hull == 13 and next_instrument.durability_values.shields == 3
		and next_instrument.designation == "Watchtower" and not current_defenders.get_node("FormationInstrument").visible,
		"Only the new checkpoint displays its live instrument after the breach")
	check(scene.terrain.checkpoints[0][0].wreck.visible and not trap_instrument.trap_card.visible
		and scene.tactical.plates[0].heading.text == "NORTH" and is_equal_approx(scene.tactical.plates[0].progress.display_fraction, 1.0/3.0), "Wreck and graphical checkpoint progress remain visible without traps")
	scene._restart()
	check(scene.model.lanes[0].conquered == 0 and scene.groups[0].player.position.is_equal_approx(start)
		and scene.groups[0].enemy == current_defenders and not scene.terrain.checkpoints[0][0].wreck.visible
		and not trap_instrument.trap_card.visible and scene.feedback.readouts.is_empty(), "Restart restores checkpoint, road, trap and feedback state")
	scene.queue_free()
	await process_frame
	music.play_track("", true)
	# Flush stopped music and scene-scoped voices through the audio mixer.
	await create_timer(0.15).timeout
	print("Planetary prototype: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _verify_midpoint(scene) -> void:
	# Uneven terrain may separate the two roots in every dimension.
	var enemy: Node3D = scene.groups[1].enemy
	var original := enemy.position
	enemy.position += Vector3(1.7, 3.2, -0.8)
	var exact: Vector3 = scene.groups[1].player.global_position.lerp(enemy.global_position, 0.5)
	scene.tactical.focus_lane(1)
	scene.tactical.update_view(2.0)
	var point: Vector2 = scene.camera.unproject_position(exact) * scene.map_container.size / scene.camera.get_viewport().get_visible_rect().size
	check(scene.tactical.engagement_target.is_equal_approx(exact) and point.distance_to(scene.tactical.safe_area.get_center()) < 2.0, "Uneven formations center at their actual 3D midpoint in the unobstructed view")
	enemy.position = original
	scene.tactical.reset_view()
	scene.tactical.update_view(1.0)

func _assault_tutorial_checks() -> void:
	var original_size := root.size
	root.size = Vector2i(804, 360)
	var profile = preload("res://scripts/tutorial/tutorial_profile.gd")
	var tutorial = preload("res://scripts/tutorial/assault_tutorial.gd")
	profile.reset_for_testing()
	check(tutorial.eligible(true) and not tutorial.eligible(false), "Only normal first assaults are eligible")
	profile.skip(true)
	check(not tutorial.eligible(true), "Existing global tutorial skip is respected")
	profile.skip(false)
	var scene = Scene.instantiate()
	scene.expedition_mode = true
	scene.offer_assault_tutorial = true
	scene.player_profile = Ships.PLAYERS[0]
	scene.enemy_profile = Ships.ENEMIES[0]
	scene.assault_seed = 42
	root.add_child(scene)
	scene.bookends.cancel()
	await process_frame
	await process_frame
	for arrow: Button in scene.tactical.lane_arrows:
		var arrow_rect := arrow.get_global_rect()
		check(arrow.size.x >= 84.0 and arrow.size.y >= 48.0 and not arrow.flat,
			"Compact landscape lanes retain big framed touch targets")
		check(scene.map_container.get_global_rect().encloses(arrow_rect) and not arrow_rect.intersects(scene.lane_stack.get_global_rect())
			and not arrow_rect.intersects(scene.tray.get_global_rect()) and not arrow_rect.intersects(scene.footer.get_global_rect()),
			"Compact lane arrows clear the lane strip, card hand and command footer")
	var guide = scene.assault_tutorial
	check(is_instance_valid(guide) and guide.focus.active and guide.step == tutorial.Step.OBJECTIVE, "First expedition assault presents the objective")
	var prior_motion := CardPreferences.ui_motion()
	CardPreferences.set_ui_motion(1)
	guide.focus._tutorial_age = 0.0
	guide.focus._process(0.5)
	var pulse_a: float = guide.focus._outlines[0].self_modulate.a
	guide.focus._process(0.8)
	var pulse_b: float = guide.focus._outlines[0].self_modulate.a
	check(absf(pulse_a - pulse_b) > 0.08 and minf(pulse_a, pulse_b) > 0.5, "Tutorial highlight pulses gently without disappearing")
	CardPreferences.set_ui_motion(0)
	guide.focus._process(1.0)
	var reduced_alpha: float = guide.focus._outlines[0].self_modulate.a
	guide.focus._process(1.0)
	check(is_equal_approx(reduced_alpha, guide.focus._outlines[0].self_modulate.a), "Reduced Motion keeps the tutorial highlight static")
	CardPreferences.set_ui_motion(prior_motion)
	guide._advance(tutorial.Step.LANE)
	await process_frame
	await process_frame
	check(guide.focus.active and guide.focus.allowed.has("lane_0"), "Lane tutorial highlights accessible lane controls")
	for id in guide.focus.allowed:
		check(not guide.focus._panel.get_global_rect().intersects(guide.focus.bounds_for(id)), "Entire lane target remains clear at compact landscape size")
	scene.lane_buttons[0].pressed.emit()
	check(scene.selected == 0 and guide.step == tutorial.Step.CARD, "Real lane button advances lesson without changing combat")
	scene.model.shared.player.energy = 50
	scene.model.hands.player.cards[0] = Laser
	scene._refresh(false)
	await process_frame
	await process_frame
	check(guide.focus.active and guide.focus.allowed.has("card_0"), "Affordable local card is highlighted")
	for id in guide.focus.allowed:
		check(not guide.focus._panel.get_global_rect().intersects(guide.focus.bounds_for(id)), "Entire card target remains clear at compact landscape size")
	var before: Dictionary = scene.model.local_values("enemy", 0).duplicate(true)
	var prior_round: int = scene.model.round_number
	scene.cards[0].pressed.emit()
	check(scene.busy and guide.step == tutorial.Step.PASS and not guide.focus.active, "Actual card action dismisses targeting lesson")
	var speed := Engine.time_scale
	Engine.time_scale = 16.0
	var deadline := Time.get_ticks_msec() + 20000
	var saw_impact := false
	while scene.busy and Time.get_ticks_msec() < deadline:
		await process_frame
		var post: Dictionary = scene.model.local_values("enemy", 0)
		saw_impact = saw_impact or post.hull < before.hull or post.shields < before.shields or scene.model.lanes[0].conquered > 0
	Engine.time_scale = speed
	await process_frame
	check(not scene.busy and saw_impact and scene.model.round_number > prior_round, "Tutorial order resolves through the ordinary model")
	check(guide.step == tutorial.Step.PASS and guide.focus.active and guide.focus.allowed.has("pass"), "Pass lesson appears after control returns to player")
	scene.pass_button.pressed.emit()
	check(guide.step == tutorial.Step.DONE and profile.seen(tutorial.LESSON) and not tutorial.eligible(true), "Pass completes the tutorial once")
	scene.queue_free()
	await process_frame
	profile.reset_for_testing()
	check(tutorial.eligible(true), "Developer tutorial reset supports replay")
	var developer = Scene.instantiate()
	developer.expedition_mode = false
	developer.offer_assault_tutorial = false
	root.add_child(developer)
	await process_frame
	check(not is_instance_valid(developer.assault_tutorial), "Standalone developer assault does not show tutorial")
	for lane in [0, 1]:
		developer.model.lanes[lane].conquered = 2
		developer.model.local_values("enemy", lane).hull = 0
	developer.model._settle_lanes()
	developer._refresh(false)
	await process_frame
	await process_frame
	var claim := developer.exit_button as Button
	check(claim.text == "CLAIM" and not claim.disabled and developer.map_container.get_global_rect().encloses(claim.get_global_rect())
		and not claim.get_global_rect().intersects(developer.tray.get_global_rect()), "Claim victory remains reachable and clear of cards on compact landscape")
	developer.queue_free()
	await process_frame
	root.size = original_size
