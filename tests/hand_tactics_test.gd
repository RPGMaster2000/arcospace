extends SceneTree

const Exec = preload("res://scripts/combat/combat_execution.gd")
const Hand = preload("res://scripts/cards/card_hand.gd")
const Forecast = preload("res://scripts/combat/combat_forecast.gd")
const State = preload("res://scripts/combat/ship_combat_state.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const AI = preload("res://scripts/enemy_ai.gd")
const Library = Cards.TACTICAL_CARDS
const Shot = preload("res://cards/12_laser_burst.tres")
const Repair = preload("res://cards/03_hull_patch.tres")

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	var hand := Hand.new()
	var opposing := Hand.new()
	var actor := State.new().snapshot()
	var target := State.new().snapshot()
	hand.rng.seed = 194
	opposing.rng.seed = 32
	hand.occupied_trap_slot = func(): return Exec.Traps.occupied(actor)
	opposing.occupied_trap_slot = func(): return Exec.Traps.occupied(target)
	hand.card_pool.assign([Shot, Repair])
	opposing.card_pool.assign([Shot, Repair])
	hand.cards.assign([Library[0], Shot, Cards.TRAP_CARDS[4], null, null, null])
	opposing.cards.assign([Cards.TRAP_CARDS[1], Shot, null, null, null, null])
	Exec.Traps.arm(Cards.TRAP_CARDS[4], actor, 2, 1)
	Exec.Traps.arm(Cards.TRAP_CARDS[1], target, 0, 1)
	var action := {"hand": hand, "opposing": opposing, "selected": 2}
	var rng_before := hand.rng.state
	var before := actor.duplicate(true)
	check(Exec.resolve(Library[0], false, actor, target, null, null, "", false, 0, 1, action) == null, "Cannot choose an armed trap")
	check(before == actor and hand.rng.state == rng_before, "Rejecting selection leaves payment, hand and RNG untouched")
	action.selected = 0
	check(Exec.resolve(Library[0], false, actor, target, null, null, "", false, 0, 1, action) == null, "Acting slot is ineligible")
	action.selected = 1
	var first := Exec.resolve(Library[0], false, actor, target, null, null, "", false, 0, 1, action)
	check(first != null and first.extra_action and hand.cards[1] == Repair, "Successful selection replaces the other slot and grants Play Again")
	check(actor.crew == before.crew - Library[0].cost and target.has("armed_trap"), "Replacement pays once and never triggers discard reactions")
	var second := Exec.resolve(Library[0], false, actor, target, null, null, "", false, 0, 1, action)
	check(second != null and not second.extra_action, "A second tactical command cannot extend the turn again")
	check(hand.cards.size() == 6 and Exec.Traps.occupied(actor) == 2, "Six slots and occupied trap preserved")
	hand.end_tactical_turn()
	hand.card_pool.assign([Shot])
	rng_before = hand.rng.state
	hand.cards[1] = Shot
	check(not hand.force_replace(1, "repair") and hand.rng.state == rng_before and hand.cards[1] == Shot, "Empty constrained pool keeps the original card without rolling")
	check(not hand.force_replace(1, ""), "Forced replacement cannot return the original identity")
	hand.next_draw_filter = "repair"
	hand.replace_card(1)
	check(hand.cards[1] == Shot and not hand.last_seek_matched, "Empty seek falls back to an ordinary refill")
	var rare := Shot.duplicate()
	rare.tier = 3
	hand.card_pool.assign([rare, Repair])
	check(not hand.can_draw_filtered(1, "offense"), "Filters cannot unlock Tier III early")
	hand.current_round = 10
	hand.cards[3] = rare
	check(not hand.can_draw_filtered(1, "offense"), "Filters honor occupied rarity slots")
	hand.max_copies = 1
	hand.cards[4] = Repair
	check(not hand.can_draw_filtered(1, "repair"), "Filters honor duplicate limits")
	hand.cards[0] = Library[10]
	var scan := Exec.resolve(Library[10], false, actor, target, null, null, "", false, 0, 1, action)
	check(scan != null and scan.tactic.kind == "scan" and opposing.revealed_card() == Shot, "Scan can reveal an ordinary slot beside a protected trap")
	check(opposing.revealed_slot == 1 and opposing.reveal_turns == 2, "Reveal is bounded to one public card")
	var ai := AI.new()
	hand.cards[0] = Library[11]
	var weather := Exec.Tactics.ai_options(hand, opposing, actor, target, {})
	check(weather.hand_options[0].value > 0.0, "AI values an existing scan for a follow-up")
	var public := Exec.Traps.public_ship(target)
	check(not public.has("armed_trap") and public.unknown_trap, "Forecast only sees the unknown trap flag")
	var forecast := Forecast.predict(Library[11], actor, target)
	check(forecast.uncertain and not forecast.guaranteed_win and opposing.revealed_card() == Shot, "Forecast cannot apply hand effects")
	var jam := Exec.resolve(Library[11], false, actor, target, null, null, "", false, 0, 1, action)
	check(jam != null and opposing.locked_slot == 1, "Jam affects the scanned slot")
	var reverse := {"hand": opposing, "opposing": hand}
	check(Exec.resolve(Shot, false, target, actor, null, null, "", false, 1, 1, reverse) == null, "Jammed card cannot play")
	var chosen: Dictionary = ai.choose(opposing.cards, target, actor, Exec.Tactics.ai_options(opposing, hand, target, actor, {}))
	check(chosen.discard, "AI does not attempt to play a jammed card")
	ai.free()
	opposing.end_tactical_turn()
	check(opposing.locked_slot == -1 and opposing.revealed_card() == Shot, "Lock expires after one turn while scan remains")
	opposing.end_tactical_turn()
	check(opposing.revealed_card() == null, "Scan expires after two target turns")
	opposing.revealed_slot = 1
	opposing.reveal_turns = 2
	opposing.locked_slot = 1
	check(Exec.resolve(Shot, true, target, actor, null, null, "", false, 1, 1, reverse) != null, "Jammed card can still discard normally")
	check(opposing.revealed_card() == null and opposing.locked_slot == -1, "Discard invalidates scan before refill")

	hand.cards[0] = Library[13]
	opposing.cards[1] = Shot
	var scramble := Exec.resolve(Library[13], false, actor, target, null, null, "", false, 0, 1, action)
	check(scramble != null and scramble.tactic.kind == "scramble" and not scramble.tactic.targeted, "Blind disruption replaces an eligible card")
	check(opposing.cards[1] == Repair and opposing.revealed_card() == null and opposing.cards[0] == Cards.TRAP_CARDS[1], "Blind replacement hides the result and protects the trap")
	check(target.energy == before.energy + int(floor(Shot.cost / 3.0)), "Forced replacement produces no extra refund")

	var tax := Library[12]
	hand.cards[0] = tax
	var mod = Exec.Modifier.new()
	mod.configure(4, 883)
	mod.miss_rate = 100
	check(Exec.resolve(tax, false, actor, target, mod, null, "", false, 0, 1, action) != null and Exec.Persistent.get_effect(target, "tax").is_empty(), "Nebula miss cannot tax the opponent")
	mod.configure(0, 885)
	check(Exec.resolve(tax, false, actor, target, mod, null, "", false, 0, 1, action) != null, "Clear-weather tax resolves")
	target.energy = 0
	check(not Exec.can_play(Shot, false, target), "Tax changes affordability")
	target.energy = 40
	Exec.Persistent.apply({"kind": "discount", "amount": 2}, "fixture", "Fixture", target, actor)
	check(Exec.Persistent.cost(Shot, target) == Shot.cost, "Tax and discount can cancel")
	var taxed := Exec.resolve(Shot, false, target, actor, mod, null, "", false, 1, 1, reverse)
	check(taxed.paid == Shot.cost and taxed.tax_paid == 2 and target.energy == 40 - Shot.cost, "Payment consumes both charges even at printed price")
	check(Exec.Persistent.get_effect(target, "discount").is_empty() and Exec.Persistent.get_effect(target, "tax").is_empty(), "Cost modifiers cannot charge twice")
	Exec.Persistent.apply({"kind": "tax", "amount": 2}, "fixture", "Fixture", actor, target)
	Exec.Persistent.apply({"kind": "discount", "amount": 10}, "fixture", "Fixture", target, actor)
	check(Exec.Persistent.cost(Library[0], target) == 1, "Tax and discount preserve the positive Play Again minimum")
	Exec.Persistent.turn_end(actor, target)
	check(not Exec.Persistent.get_effect(target, "tax").is_empty(), "Tax survives the source turn ending")
	Exec.Persistent.turn_end(target, actor)
	check(Exec.Persistent.get_effect(target, "tax").is_empty(), "Unused tax expires when the victim turn ends")
	mod.configure(2, 42)
	mod.active = true
	mod.ion_factor = 2.0
	hand.cards[0] = Library[1]
	var seek := Exec.resolve(Library[1], false, actor, target, mod, null, "", false, 0, 1, action)
	check(seek != null and hand.next_draw_filter == "crew", "Ion weather preserves the draw qualifier")
	mod.configure(3, 42)
	mod.active = true
	hand.cards[0] = Library[8]
	check(Exec.resolve(Library[8], false, actor, target, mod, null, "", false, 0, 1, action) == null, "Shield-paid search is disabled during Solar Flares")
	mod.free()
	hand.free()
	opposing.free()
	print("Hand tactics: %d failures" % failures)
	quit(1 if failures else 0)
