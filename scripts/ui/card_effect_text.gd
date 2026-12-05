extends RefCounted

# RESPONSIBILITY: Compare actual effect dictionaries for upgrade presentation; never apply them.
# Presentation-only effect comparison. Values always come from CardData dictionaries.
# EXTEND: Keep description/inspection coverage explicit in card_effect_contract.gd.
const Data = preload("res://scripts/cards/card_data.gd")
const GREEN = "91e6ad"


static func improved(value: Variant, before: Variant, lower_is_better: bool = false) -> bool:
	if before == null:
		return true
	if value is int or value is float:
		return float(value) < float(before) if lower_is_better else float(value) > float(before)
	return value != before


static func segment(text: String, value: Variant, before: Variant, lower: bool = false) -> String:
	return "[color=" + GREEN + "]" + text + "[/color]" if improved(value, before, lower) else text


static func comparison(card: Resource, base: Resource) -> String:
	var text: String = compare_effects(card.effects, base.effects)
	return text + ("\nPlay again" if card.play_again else "")


static func amount(value: int, before: Variant, show_previous: bool, signed_value := false) -> String:
	var format := "%+d" if signed_value else "%d"
	var current := format % value
	if show_previous and (before is int or before is float) and int(before) != value:
		return (format % int(before)) + " → " + current
	return current


static func compare_effects(values: Dictionary, previous: Dictionary, show_previous := false) -> String:
	var lines: PackedStringArray = []
	var order := values.keys()
	if order.has("conditional"):
		order.erase("conditional")
		order.append("conditional")
	for key in order:
		var value = values[key]
		var before = previous.get(key)
		match key:
			"damage":
				lines.append(
					segment(
						(
							("%s Hull damage" if values.get("pierce", 0.0) == 1.0 else "%s damage")
							% amount(int(value), before, show_previous)
						),
						value,
						before
					)
				)
			"pierce":
				if float(value) != 1.0:
					lines.append(segment(Data.describe_effects({key: value}), value, before))
			"conditional":
				var old: Dictionary = before if before is Dictionary else {}
				var predicate: Dictionary = value.duplicate(true)
				predicate["then"] = {}
				predicate.erase("else")
				var start := "If " if lines.is_empty() else "Then if "
				lines.append(start + Data.condition_phrase(predicate))
				lines.append(compare_effects(value.get("then", {}), old.get("then", {}), show_previous))
				if not value.get("else", {}).is_empty():
					lines.append("Otherwise:")
					lines.append(compare_effects(value["else"], old.get("else", {}), show_previous))
			"enemy_production":
				var old: Dictionary = before if before is Dictionary else {}
				for attribute in value:
					lines.append(
						segment(
							Data.describe_effects(
								{"enemy_production": {attribute: value[attribute]}}
							),
							value[attribute],
							old.get(attribute),
							true
						)
					)
			"production_other":
				var old: Dictionary = before if before is Dictionary else {}
				lines.append(
					segment(
						"+%d %s" % [value.production, str(value.type).capitalize()],
						value.production,
						old.get("production")
					)
				)
				var resource: String = {
					"synthesizer": "Materials", "reactor": "Energy", "quarters": "Crew"
				}[value.type]
				lines.append(
					segment(
						"+%d %s" % [value.resource, resource], value.resource, old.get("resource")
					)
				)
			"steal", "drain":
				var old: Dictionary = before if before is Dictionary else {}
				for resource in value:
					lines.append(
						segment(
							(
								("Steal up to %d %s" if key == "steal" else "Drain %d enemy %s")
								% [value[resource], str(resource).capitalize()]
							),
							value[resource],
							old.get(resource)
						)
					)
			"shield_collapse":
				var old: Dictionary = before if before is Dictionary else {}
				lines.append("Clear enemy Shields")
				lines.append(
					segment(
						"If enemy started with at least %d Shields" % value.threshold, value.threshold, old.get("threshold")
					)
				)
				lines.append(
					(
						segment(
							"%d%% risk" % roundi(float(value.chance) * 100),
							value.chance,
							old.get("chance"),
							true
						)
						+ " · "
						+ segment(
							"Take %d damage (Shields first)" % value.self_damage,
							value.self_damage,
							old.get("self_damage"),
							true
						)
					)
				)
			"random_gain_range_other":
				var old: Dictionary = before if before is Dictionary else {}
				lines.append(
					(
						"+"
						+ segment(str(value.min), value.min, old.get("min"))
						+ "–"
						+ segment(str(value.max), value.max, old.get("max"))
						+ " random other resource"
					)
				)
			"hull", "shields", "materials", "energy", "crew", "synthesizer", "reactor", "quarters":
				var summary := Data.describe_effects({key: value})
				if show_previous and before != null:
					summary = "%s %s" % [key.capitalize(), amount(int(value), before, true, true)]
				lines.append(segment(summary, value, before))
			_:
				lines.append(
					segment(
						Data.describe_effects({key: value}),
						value,
						before,
						key in ["self_damage", "self_damage_regular"]
					)
				)
	return "\n".join(lines)
