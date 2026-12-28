@tool
extends Resource
class_name CardData

const PRODUCTION = {"synthesizer": "Materials", "reactor": "Energy", "quarters": "Crew"}
const Persistent = preload("res://scripts/combat/persistent_effects.gd")

# RESPONSIBILITY: Store Inspector-editable card data.
# EXTEND: Validate authoring with card_effect_contract.gd; see docs/card_effect_contract.md.
# DOES NOT: Change game state or manage turns.
## TUNE: Original rarity controls draw eligibility and border presentation, independently of upgrades.
@export_enum("Tier 1:1", "Tier 2:2", "Tier 3:3") var tier: int = 1
## TUNE: One primary Power Allocation purpose. Upgrades retain this identity category.
@export_enum("offense", "defense", "systems") var allocation_category: String = "systems"
## TUNE: Complete replacement effects for Upgrade I and II. Base effects/cost stay unchanged.
@export var upgrade_effects: Array[Dictionary] = []
## Secondary classifications, independent of Power Allocation.
@export var mechanical_tags: PackedStringArray = []
## -1 is a regular card; 0..5 designate the sole owning starting ship.
@export_range(-1, 5, 1) var signature_ship: int = -1
@export_range(0, 2, 1) var max_upgrades: int = 2
@export_range(0, 2, 1) var upgrade_level: int = 0

## TUNE: Card title shown in the UI; edit each cards/*.tres resource in the Inspector.
@export var card_name: String = "":
	set(value):
		card_name = value
		emit_changed()
## TUNE: Resource type spent to play this card.
@export_enum("materials", "energy", "crew") var family: String = "materials":
	set(value):
		family = value
		emit_changed()
## TUNE: Resource amount needed to play the card.
@export var cost: int = 0:
	set(value):
		cost = value
		emit_changed()
## TUNE: Displayed explanation only; update effects separately to change gameplay.
@export_multiline var description: String = "":
	set(value):
		description = value
		emit_changed()
## TUNE: Gameplay amounts. conditional = {target, attribute, comparison, threshold, then, else}.
## Compare live stats with compare_target/compare_attribute, or use fraction_of: hull_capacity.
## swap_resource exchanges a non-cost reserve; enemy_production applies signed changes, minimum 0.
@export var effects: Dictionary = {}:
	set(value):
		effects = value
		emit_changed()
## TUNE: Set true to grant another action, without extra income or EMP charge.
@export var play_again: bool = false:
	set(value):
		play_again = value
		emit_changed()


# Return a separate player definition with a stable identity; upgrade entries replace, rather than add to, base effects.
func with_upgrade(level: int) -> Resource:
	var result: Resource = duplicate(false)
	result.set_meta("card_identity", identity_key())
	result.set_meta("inspection_base", get_meta("inspection_base", self))
	result.upgrade_level = clampi(level, 0, mini(2, mini(max_upgrades, upgrade_effects.size())))
	if result.upgrade_level > 0:
		result.effects = upgrade_effects[result.upgrade_level - 1].duplicate(true)
		result.card_name = (
			card_name.trim_suffix("++").trim_suffix("+") + "+".repeat(result.upgrade_level)
		)
		result.description = describe_effects(result.effects)
		if play_again:
			result.description += "; play again"
	return result


## Descriptions derive from the same effect data used by combat, including nested effects.
static func describe_effects(values: Dictionary) -> String:
	var parts: PackedStringArray = []
	var order := values.keys()
	# Describe the conditional after the base effects, as the resolver evaluates it.
	for last in ["conditional", "hand_tactic"]:
		if order.has(last):
			order.erase(last)
			order.append(last)
	if order.has("shield_sacrifice"):
		order.erase("shield_sacrifice")
		order.push_front("shield_sacrifice")
	for key in order:
		var value = values[key]
		match key:
			"hand_tactic": parts.append(preload("res://scripts/combat/hand_tactics.gd").describe(value))
			"trap": parts.append("Trap · " + preload("res://scripts/combat/traps.gd").describe(value))
			"persistent": parts.append(Persistent.describe_card(value))
			"retaliation": parts.append("+1 damage per Hull lost to enemy fire last turn (max %d)" % int(value))
			"shield_sacrifice": parts.append("Spend %d Shields" % int(value))
			"hull_sacrifice": parts.append("Spend %d Hull (must survive)" % int(value))
			"energy_on_shield_break": parts.append("If this hit breaks enemy Shields, gain %d Energy" % int(value))
			"materials_from_shields": parts.append("Gain 1 Material per damage absorbed by enemy Shields (max %d)" % int(value))
			"conditional":
				var text := "%s %s: %s" % ["Then if" if not parts.is_empty() else "If",
					condition_phrase(value), describe_effects(value.get("then", {}))]
				if not value.get("else", {}).is_empty():
					text += "; Otherwise, " + describe_effects(value["else"])
				parts.append(text)
			"swap_resource":
				parts.append("Swap %s reserves with the enemy" % str(value).capitalize())
			"enemy_production":
				for attribute in value:
					parts.append(
						(
							"%s enemy %s by %d (minimum 0)"
							% ["Raise" if value[attribute] > 0 else "Reduce", str(attribute).capitalize(), absi(value[attribute])]
						)
					)
			"damage":
				parts.append(
					("%d Hull damage" if values.get("pierce", 0.0) == 1.0 else "%d damage") % value
				)
			"pierce":
				if float(value) != 1.0:
					parts.append("%d%% bypasses Shields" % roundi(float(value) * 100))
			"break_shields":
				parts.append("Remove %d enemy Shields" % value)
			"swap_shields":
				parts.append("Swap Shields with enemy")
			"random_sabotage":
				parts.append("Reduce one random enemy production system by %d" % int(value))
			"sabotage":
				parts.append("Reduce all enemy production by %d (minimum 0)" % int(value))
			"steal", "drain":
				if (
					key == "drain"
					and value.size() == 3
					and value.get("materials") == value.get("energy")
					and value.get("energy") == value.get("crew")
				):
					parts.append("Drain %d of each enemy resource" % value.materials)
					continue
				for resource in value:
					parts.append(
						(
							("Steal up to %d %s" if key == "steal" else "Drain %d enemy %s")
							% [value[resource], resource.capitalize()]
						)
					)
			"synthesizer", "reactor", "quarters":
				parts.append("%s production %+d" % [PRODUCTION[key], int(value)])
			"production_other":
				var resource: String = PRODUCTION[value.type]
				parts.append(
					(
						"%s production %+d, +%d %s"
						% [resource, value.production, value.resource, resource]
					)
				)
			"random_gain":
				parts.append("Gain %d of one random resource" % value)
			"random_gain_other":
				parts.append("Gain %d of a random resource other than the one spent" % value)
			"random_gain_range_other":
				parts.append("Gain %d–%d of a random resource other than the one spent" % [value.min, value.max])
			"shield_collapse":
				parts.append(
					(
						"Clear enemy Shields. If they had at least %d Shields, %d%% chance you take %d damage (Shields first)"
						% [value.threshold, roundi(float(value.chance) * 100), value.self_damage]
					)
				)
			"shield_collapse_below":
				parts.append("Remove enemy Shields if below %d" % value)
			"self_damage":
				parts.append("Take %d direct Hull damage" % value)
			"self_damage_regular":
				parts.append("Take %d damage (Shields first)" % value)
			_:
				parts.append("%+d %s" % [int(value), str(key).capitalize()])
	return "; ".join(parts)


static func condition_phrase(rule: Dictionary) -> String:
	var subject := ("enemy " if rule.get("target", "self") == "enemy" else "your ") + str(rule.get("attribute", "hull")).capitalize()
	var threshold := str(rule.get("threshold", 0))
	if rule.has("fraction_of"):
		threshold = "half capacity" if is_equal_approx(float(rule.threshold), 0.5) else (
			"%s%% of capacity" % String.num(float(rule.threshold) * 100.0, 2))
	elif rule.has("compare_attribute"):
		threshold = ("enemy " if rule.get("compare_target", "self") == "enemy" else "your ") + str(rule.compare_attribute).capitalize()
	var comparison: String = {
		"below": "below", "at_most": "at most", "equal": "equal to", "at_least": "at least", "above": "above"
	}[rule.get("comparison", "at_most")]
	var verb := "are" if rule.get("attribute") in ["shields", "materials", "quarters"] else "is"
	return "%s %s %s %s" % [subject, verb, comparison, threshold]


func payable_cost() -> int:
	return int(get_meta("payable_cost", cost))


func identity_key() -> String:
	return str(
		get_meta("card_identity", resource_path if not resource_path.is_empty() else card_name)
	)
