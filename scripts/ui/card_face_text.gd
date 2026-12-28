@tool
extends RefCounted
## Compact face copy from authoritative effects, in their actual resolution order.
## No branch factoring: conditions are evaluated AFTER base effects in combat.
## Full inspection continues to use CardData.describe_effects and upgrade data.
const Data = preload("res://scripts/cards/card_data.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const RESOURCES = ["materials", "energy", "crew"]
const PRODUCTION = Data.PRODUCTION


static func number(value: Variant) -> String:
	return str(int(value)) if float(value) == int(value) else String.num(float(value), 2)


static func condition(rule: Dictionary, natural := false) -> String:
	if natural: return Data.condition_phrase(rule)
	var subject := str(rule.get("attribute", "hull")).capitalize()
	if rule.get("target", "self") == "enemy":
		subject = "enemy " + subject
	var threshold := number(rule.get("threshold", 0))
	if rule.has("fraction_of"):
		threshold = number(float(rule.threshold) * 100) + "% max"
	elif rule.has("compare_attribute"):
		var other: String = rule.compare_attribute
		var same: bool = other == rule.get("attribute", "hull")
		if rule.get("compare_target", "self") == "enemy":
			threshold = "enemy's" if same else "enemy " + other.capitalize()
		elif rule.get("target", "self") == "self":
			threshold = other.capitalize()
		else:
			threshold = "yours" if same else "your " + other.capitalize()
	return (
		"%s%s%s"
		% [
			subject,
			{"below": "<", "at_most": "≤", "equal": "=", "at_least": "≥", "above": ">"}.get(
				rule.get("comparison", "at_most"), "?"
			),
			threshold
		]
	)


static func rows(effects: Dictionary, family: String, compact: bool = false) -> Array[String]:
	var result: Array[String] = []
	var handled: Array = []
	# Compact a single enemy production change plus ordinary damage without changing resolution.
	# Use a short explicit target and verb so both effects fit a single face line.
	if compact and effects.size() == 2 and effects.has("enemy_production") and effects.has("damage"):
		var changes: Dictionary = effects.enemy_production
		if changes.size() == 1 and changes.has("reactor"):
			result.append("Foe Reactor%+d; hit %d" % [int(changes.reactor), int(effects.damage)])
			return result
	var gains: Array = RESOURCES.filter(func(key): return int(effects.get(key, 0)) > 0) if compact else []
	var combine_gains: bool = compact and gains.size() > 1
	if effects.has("shield_sacrifice"):
		handled.append("shield_sacrifice")
		result.append("Spend %d Shields." % effects.shield_sacrifice)
	for key in ["hull", "shields"] + RESOURCES + PRODUCTION.keys():
		if not effects.has(key):
			continue
		handled.append(key)
		var value: int = effects[key]
		if PRODUCTION.has(key):
			if not compact:
				result.append("%s production %+d." % [PRODUCTION[key], value])
			elif effects.size() == 1:
				result.append("%s %+d." % [key.capitalize(), value])
			else:
				result.append("%s prod. %+d." % [PRODUCTION[key], value])
		elif key == "hull":
			result.append(("Repair %d Hull." if value >= 0 else "Lose %d Hull.") % absi(value))
		elif combine_gains and key in gains:
			if key == gains[0]:
				var amounts := gains.map(func(resource): return "%d %s" % [effects[resource], resource.left(1).to_upper()])
				result.append("Gain %s." % ", ".join(amounts))
		else:
			result.append(
				"%s %d %s." % ["Gain" if value >= 0 else "Lose", absi(value), str(key).capitalize()]
			)
	if effects.has("production_other"):
		handled.append("production_other")
		var item: Dictionary = effects.production_other
		if RESOURCES[PRODUCTION.keys().find(item.type)] != family:
			result.append(("%s prod. %+d." if compact else "%s production %+d.") % [PRODUCTION[item.type], item.production])
			result.append("Gain %d %s." % [item.resource, PRODUCTION[item.type]])
	if effects.has("enemy_production"):
		handled.append("enemy_production")
		for key in effects.enemy_production:
			var amount: int = effects.enemy_production[key]
			if compact:
				result.append("Enemy %s %+d." % [str(key).capitalize(), amount])
			else:
				result.append("%s enemy %s by %d." % ["Raise" if amount > 0 else "Reduce", str(key).capitalize(), absi(amount)])
	if effects.has("swap_resource"):
		handled.append("swap_resource")
		result.append("Swap %s reserves with enemy." % str(effects.swap_resource).capitalize())
	for key in ["random_gain", "random_gain_other", "random_gain_range_other"]:
		if not effects.has(key):
			continue
		handled.append(key)
		var amount := (
			number(effects[key])
			if key != "random_gain_range_other"
			else "%s–%s" % [number(effects[key].min), number(effects[key].max)]
		)
		if key == "random_gain":
			result.append("Gain %s random resource." % amount)
		else:
			var choices := RESOURCES.filter(func(item): return item != family)
			result.append(
				(
					"Gain %s random\n%s or %s."
					% [amount, str(choices[0]).capitalize(), str(choices[1]).capitalize()]
				)
			)
	if effects.has("swap_shields"):
		handled.append("swap_shields")
		if effects.swap_shields:
			result.append("Swap Shields with enemy.")
	if effects.has("shield_collapse"):
		handled.append("shield_collapse")
		var item: Dictionary = effects.shield_collapse
		result.append(
			(
				("Clear enemy Shields\nIf started ≥%d:\n%s%% risk: take %d damage\n(Shields first)." if compact
					else "Clear enemy Shields.\nIf they had %d or more,\n%s%% risk: take %d damage\n(Shields first).")
				% [item.threshold, number(float(item.chance) * 100), item.self_damage]
			)
		)
	if effects.has("shield_collapse_below"):
		handled.append("shield_collapse_below")
		result.append("Clear enemy Shields\nif below %d." % effects.shield_collapse_below)
	if effects.has("break_shields"):
		handled.append("break_shields")
		result.append(("Break %d Shld." if compact else "Remove %d enemy Shields.") % effects.break_shields)
	if effects.has("damage"):
		handled.append("damage")
		result.append(
			(
				(
					"Deal %d to Hull."
					if float(effects.get("pierce", 0)) >= 1.0
					else "Deal %d damage."
				)
				% effects.damage
			)
		)
	if effects.has("pierce"):
		handled.append("pierce")
		if float(effects.pierce) < 1.0:
			var template := "%s%% Shield pierce." if effects.has("persistent") else "%s%% bypasses Shields."
			result.append(template % number(float(effects.pierce) * 100))
	for key in ["energy_on_shield_break", "materials_from_shields", "hull_sacrifice"]:
		if effects.has(key):
			handled.append(key)
			if compact and key == "materials_from_shields":
				result.append("+1 Material per point\nblocked (max %d)." % effects[key])
			elif compact and key == "energy_on_shield_break":
				result.append("Break Shields on hit:\n+%d Energy." % effects[key])
			else:
				result.append(Data.describe_effects({key: effects[key]}) + ".")
	for key in ["drain", "steal"]:
		if not effects.has(key):
			continue
		handled.append(key)
		var values: Dictionary = effects[key]
		if key == "steal" and values.size() == 3 \
			and values.materials == values.energy and values.energy == values.crew:
			result.append(("Steal ≤%d each M/E/C." if compact else "Steal up to %d of each resource.") % values.materials)
		elif (
			key == "drain"
			and values.size() == 3
			and values.get("materials") == values.get("energy")
			and values.get("energy") == values.get("crew")
		):
			result.append("Drain %d of each enemy resource." % values.materials)
		else:
			var format := "Drain %d %s."
			if key == "steal":
				format = "Steal ≤%d %s." if compact else "Steal up to %d %s."
			for kind in values:
				result.append(format % [values[kind], str(kind).capitalize()])
	for key in ["sabotage", "random_sabotage"]:
		if not effects.has(key):
			continue
		handled.append(key)
		result.append(
			(
				"Enemy %s production −%d (min 0)."
				% ["all" if key == "sabotage" else "random", int(effects[key])]
			)
		)
	for key in ["self_damage", "self_damage_regular"]:
		if not effects.has(key):
			continue
		handled.append(key)
		result.append(
			(
				(
					"Take %d Hull damage."
					if key == "self_damage"
					else "Take %d damage\n(Shields first)."
				)
				% effects[key]
			)
		)
	# Keep the conditional branch after the base effects. Do not pull common
	# damage/repair outside branches: doing so can change threshold timing.
	if effects.has("conditional"):
		handled.append("conditional")
		var rule: Dictionary = effects.conditional
		# Reactor Cascade has identical production and resource gains in both branches.
		# Describe those once, explicitly preserving the pre-increase condition.
		var yes: Dictionary = rule.get("then", {})
		var no: Dictionary = rule.get("else", {})
		if compact and effects.size() == 1 and rule.get("target") == "self" \
			and rule.get("attribute") == "reactor" and rule.get("comparison") == "at_least" \
			and not rule.has("compare_attribute") and not rule.has("fraction_of") \
			and yes.size() == 3 and no.size() == 2 and yes.has("shields") \
			and no.has("reactor") and no.has("materials") \
			and yes.get("reactor") == no.reactor and yes.get("materials") == no.materials:
			return ["Reactor %+d." % int(no.reactor), "Gain %d Materials." % int(no.materials),
				"If prior Reactor≥%d" % int(rule.threshold), "Gain %d Shields." % int(yes.shields)]
		var after_base := not result.is_empty()
		if compact and after_base:
			# Keep explicit timing, without making a long condition header wrap twice.
			result[-1] += " Then:"
		var comparison := condition(rule, not compact)
		var same_ship: bool = rule.get("target", "self") == rule.get("compare_target", "self")
		var compares_distinct_stats: bool = rule.has("compare_attribute") and rule.compare_attribute != rule.get("attribute")
		var lead := "Then if " if not compact and after_base else "If "
		if not compact and rule.get("attribute") == "hull" and rule.get("comparison") == "below" and rule.has("fraction_of") \
			and is_equal_approx(float(rule.threshold), 0.5):
			var subject := "enemy " if rule.get("target", "self") == "enemy" else ""
			comparison = subject + ("still below half Hull" if after_base else "below half Hull")
			lead = "If "
		elif not compact and rule.get("attribute") == "shields" and rule.get("comparison") == "equal" \
			and not rule.has("compare_attribute") and rule.get("threshold", -1) == 0:
			comparison = "enemy has no Shields" if rule.get("target", "self") == "enemy" else "you have no Shields"
		result.append(comparison + "?" if compact and same_ship and compares_distinct_stats else lead + comparison)
		result.append_array(rows(rule.get("then", {}), family, compact))
		if not rule.get("else", {}).is_empty():
			var otherwise := rows(rule["else"], family, compact)
			if not otherwise.is_empty():
				# Positive gains and damage retain their full amount/resource/type.
				# The branch label already establishes this as an action.
				if compact and otherwise[0].begins_with("Gain "):
					otherwise[0] = "+" + otherwise[0].trim_prefix("Gain ")
				elif compact and otherwise[0].begins_with("Deal "):
					otherwise[0] = otherwise[0].trim_prefix("Deal ")
				otherwise[0] = "Else: " + otherwise[0] if compact else "Otherwise, " + otherwise[0].left(1).to_lower() + otherwise[0].substr(1)
			result.append_array(otherwise)
	if effects.has("persistent"):
		handled.append("persistent")
		var spec: Dictionary = effects.persistent
		match spec.kind:
			"attack_bonus":
				if effects.has("hand_tactic") and int(spec.get("uses", 1)) == 1 and int(spec.get("turns", 1)) == 1:
					result.append(("Next attack +%d damage.\nThrough your next turn." if compact
						else "Next attack deals %d more damage until the end of your next turn.") % spec.amount)
				else:
					result.append(Persistent.describe_card(spec, compact))
			"penetration":
				if int(spec.get("uses", 1)) == 1 and int(spec.get("turns", 1)) == 1:
					result.append(("Next eligible attack:\n+%d%% Shield pierce.\nThrough your next turn." if compact
						else "Next eligible attack bypasses %d%% more Shields until the end of your next turn.") % spec.amount)
				else:
					result.append(Persistent.describe_card(spec, compact))
			"discount":
				# A single category-qualified discount plus other effects needs two
				# compact rows; preserve the eligible action, amount and expiry.
				if compact and spec.has("category") and not spec.has("family") \
					and int(spec.get("uses", 1)) == 1 and int(spec.get("turns", 1)) == 1:
					result.append("Next %s −%d cost\nThrough next turn." % [str(spec.category).capitalize(), int(spec.amount)])
				else:
					result.append(Persistent.describe_card(spec, compact))
			"repair_block":
				result.append("Next enemy turn:\nBlock 1 Hull repair.")
			"production_guard":
				result.append("Next enemy turn:\nFirst sabotage:\nPrevent ≤%d lost\nproduction." % spec.amount)
			_:
				result.append(Persistent.describe_card(spec, compact))
	var hand_tactic: Dictionary = effects.get("hand_tactic", {})
	if hand_tactic.get("kind") == "seek":
		handled.append("hand_tactic")
		var filter := str(hand_tactic.filter).capitalize()
		if compact:
			result.append("Refill: %s." % filter)
		else:
			result.append(Data.describe_effects({"hand_tactic": hand_tactic}) + ".")
	elif hand_tactic.get("kind") == "jam" and compact:
		handled.append("hand_tactic")
		result.append("Disable 1 enemy card\nfor its next turn.")
	# Future effects must stay visible and fail the audit if too long, rather
	# than silently disappearing from the card face.
	for key in effects:
		if not handled.has(key):
			result.append(Data.describe_effects({key: effects[key]}))
	return result


static func card_text(card: Resource, compact := false) -> String:
	if card == null: return ""
	var text := rows(card.effects, card.family, compact)
	if card.play_again:
		var spent: bool = card.get_meta("tactical_extra_spent", false)
		text.append("Extra action used." if spent else "Play again.")
	var joined := "\n".join(text)
	if card.get_meta("planetary_copy", false):
		joined = preload("res://scripts/prototypes/planetary_cards.gd").words(joined)
	return joined


static func fit(card: Resource, label: Label, available_height: float) -> Dictionary:
	var expanded := card_text(card)
	if _height(expanded, label) <= available_height + 0.1:
		return {"text": expanded, "compact": false}
	var compact := card_text(card, true)
	var with_full_words := compact.replace(" prod. ", " production ").replace(" Shld.", " Shields.")
	with_full_words = with_full_words.replace(" each M/E/C.", " of each resource.").replace("Steal ≤", "Steal up to ")
	if with_full_words != compact and _height(with_full_words, label) <= available_height + 0.1:
		compact = with_full_words
	return {"text": compact, "compact": true}


static func _height(text: String, label: Label) -> float:
	var font := label.get_theme_font("font")
	var width := label.size.x
	var font_size := label.get_theme_font_size("font_size")
	var line_height := font.get_height(font_size)
	var height := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size,
		-1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
	var lines := maxi(1, roundi(height / line_height))
	return height + (lines - 1) * label.get_theme_constant("line_spacing")
