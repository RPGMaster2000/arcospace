extends SceneTree
const Face = preload("res://scripts/ui/card_face_text.gd")
const Data = preload("res://scripts/cards/card_data.gd")
const Library = preload("res://scripts/cards/card_library.gd")
const Effects = preload("res://scripts/cards/card_effects.gd")
var checks := 0
var failures := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _initialize() -> void:
	# These are display semantics, not a replacement resolver or new gameplay fixtures.
	var card := Data.new()
	card.family = "materials"
	card.effects = {"damage": 4, "pierce": 1.0, "steal": {"crew": 4}}
	check(
		Face.card_text(card) == "Deal 4 to Hull.\nSteal up to 4 Crew.",
		"Full pierce is Hull damage; theft is bounded by enemy reserve"
	)
	card.effects = {
		"energy": 3,
		"conditional":
		{
			"attribute": "energy",
			"comparison": "at_most",
			"threshold": 5,
			"then": {"damage": 8},
			"else": {"damage": 2}
		}
	}
	check(
		(
			Face.card_text(card)
			== "Gain 3 Energy.\nThen if your Energy is at most 5\nDeal 8 damage.\nOtherwise, deal 2 damage."
		),
		"Base gain precedes threshold; branches never factored"
	)
	card.effects = {
		"conditional":
		{
			"target": "enemy",
			"attribute": "reactor",
			"comparison": "above",
			"compare_target": "self",
			"compare_attribute": "reactor",
			"then": {"shields": 4, "reactor": 1},
			"else": {"materials": 11}
		}
	}
	check(
		(
			Face.card_text(card, true)
			== "If enemy Reactor>yours\nGain 4 Shields.\nEnergy prod. +1.\nElse: +11 Materials."
		),
		"Compact else retains positive gain, production, relative target and full resource name"
	)
	card.effects = {
		"conditional":
		{
			"target": "enemy",
			"attribute": "hull",
			"comparison": "below",
			"threshold": 0.5,
			"fraction_of": "hull_capacity",
			"then": {"damage": 19, "pierce": 1.0},
			"else": {"damage": 11, "pierce": 1.0}
		}
	}
	check(
		(
			Face.card_text(card, true)
			== "If enemy Hull<50% max\nDeal 19 to Hull.\nElse: 11 to Hull."
		),
		"Compact damage else retains Hull bypass and both exact values"
	)
	card.effects = {"self_damage": 2, "self_damage_regular": 4}
	check(
		Face.card_text(card) == "Take 2 Hull damage.\nTake 4 damage\n(Shields first).",
		"Direct and shield-absorbed self damage remain distinct"
	)
	card.effects = {"random_gain_range_other": {"min": 2, "max": 6}}
	check(
		Face.card_text(card) == "Gain 2–6 random\nEnergy or Crew.",
		"Random resource excludes cost family and retains amount bounds"
	)
	card.effects = {"shield_collapse": {"threshold": 10, "chance": 0.5, "self_damage": 10}}
	var text := Face.card_text(card)
	check(
		(
			text.contains("If they had 10 or more")
			and text.contains("50% risk: take 10 damage")
			and text.contains("Shields first")
		),
		"Collapse retains original shield threshold, probability and backlash absorption"
	)
	check(
		(
			Face.condition(
				{
					"attribute": "hull",
					"threshold": 0.5,
					"fraction_of": "hull_capacity",
					"comparison": "below"
				}
			)
			== "Hull<50% max"
		),
		"Capacity-relative threshold remains explicit"
	)
	check(
		(
			Face.condition(
				{
					"attribute": "reactor",
					"target": "enemy",
					"compare_attribute": "reactor",
					"compare_target": "self",
					"comparison": "above"
				}
			)
			== "enemy Reactor>yours"
		),
		"Relative production retains both targets"
	)
	# Explicitly cover the compact sabotage branch and special-effect extra action.
	var infiltration: Resource = preload("res://cards/133_targeted_infiltration.tres").with_upgrade(2)
	check(
		Face.card_text(infiltration, true) == "If enemy Reactor>yours\nFoe Reactor-1; hit 4\nElse: 7 damage.\nSteal ≤6 Energy.",
		"Both sabotage branches retain every effect in four compact rows"
	)
	var relay: Resource = preload("res://cards/128_shield_relay.tres")
	check(Face.card_text(relay).ends_with("Play again."), "Shield sacrifice does not hide extra action")
	# Emergency Orders' new hit must coexist with its timed discount and extra move.
	var orders: Resource = preload("res://cards/134_emergency_orders.tres")
	for level in range(3):
		var order: Resource = orders.with_upgrade(level)
		check(Face.card_text(order, true) == (
			"Deal %d damage.\nNext Offense −%d cost\nThrough next turn.\nPlay again."
			% [1 if level < 2 else 2, 3 + level]),
			"Compact Orders retains damage, next eligible card, discount expiry and extra move")
		check(Face.card_text(order).contains("until the end of your next turn"),
			"Full Orders copy retains explicit own-turn expiry")
	var random_before: int = Effects.combat_rng.state
	for base in Library.CARDS + Library.TITANIA_HULL_TEST_CARDS:
		for level in range(base.max_upgrades + 1):
			var definition: Resource = base.with_upgrade(level)
			var before := JSON.stringify(
				[
					definition.effects,
					definition.cost,
					definition.family,
					definition.upgrade_effects,
					definition.description
				]
			)
			text = Face.card_text(definition)
			check(
				not text.is_empty() and text == Face.card_text(definition),
				"Deterministic nonempty copy: " + definition.card_name
			)
			check(
				(
					JSON.stringify(
						[
							definition.effects,
							definition.cost,
							definition.family,
							definition.upgrade_effects,
							definition.description
						]
					)
					== before
				),
				"Display never mutates card definition: " + definition.card_name
			)
	check(
		Effects.combat_rng.state == random_before, "Full-library display never consumes combat RNG"
	)
	print("Card face text: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
