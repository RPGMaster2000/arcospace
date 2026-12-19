extends RefCounted
# RESPONSIBILITY: Presentation only: format encounter descriptions without changing expedition state.


static func compact_text(value: String) -> String:
	return (
		value
		. replace(" next battle", "")
		. replace("Next battle: ", "")
		. replace("permanent Hull", "Hull")
		. replace("starting resource of choice", "resource of choice")
		. replace("for expedition", "(expedition)")
	)


static func compact_outcome(state: Resource, outcome: Resource) -> String:
	return compact_text(state.describe_outcome(outcome))


static func highlight_outcome(value: String) -> String:
	var expression = RegEx.new()
	expression.compile(r"[+-]\d+[^·\n]*|\d+(?:\.\d+)?%")
	var result = ""
	var offset = 0
	for matched in expression.search_all(value):
		result += value.substr(offset, matched.get_start() - offset)
		var part: String = matched.get_string()
		if part.ends_with("%"):
			result += "[b]" + part + "[/b]"
		else:
			# Offline turns are a penalty despite their positive counter.
			var color = (
				"f49b97"
				if part.begins_with("-") or part.to_lower().contains("offline")
				else "9ce3b2"
			)
			result += "[b][color=" + color + "]" + part + "[/color][/b]"
		offset = matched.get_end()
	return result + value.substr(offset)


static func approach_text(state: Resource, approach: Resource, contextual: bool = false, index: int = -1) -> String:
	var parts := approach_parts(state, approach, contextual, index)
	var lines: PackedStringArray = parts.outcome
	if not parts.terms.is_empty(): lines.append(" · ".join(parts.terms))
	if not parts.lock.is_empty(): lines.append("LOCKED — " + parts.lock)
	return "\n".join(lines)


static func approach_parts(state: Resource, approach: Resource, contextual: bool, index: int, separate_price := false) -> Dictionary:
	var lines := PackedStringArray()
	var terms := PackedStringArray()
	var reason: String = state.locked_reason(approach)
	var has_requirement: bool = not approach.requirement.is_empty()
	if has_requirement and reason.is_empty():
		terms.append("Requires %s %d" % [state.LABELS[approach.requirement], approach.minimum_production])
	if not separate_price and approach.salvage_cost > 0 and not reason.begins_with("Requires %d Salvage" % approach.salvage_cost):
		terms.append("Cost %d Salvage" % approach.salvage_cost)
		if contextual: terms.append("Available: %d" % state.salvage)
	if approach.has_meta("strategic_reward"):
		var reward: String = approach.get_meta("strategic_description")
		if approach.salvage_cost > 0:
			reward = reward.trim_prefix("Spend %d Salvage · " % approach.salvage_cost)
		lines.append(reward)
		terms.append("%d strategic seconds" % int(approach.get_meta("strategic_seconds")))
	else:
		var success_salvage: int = state.warzone_discovery_payout(index, approach, true)
		var failure_salvage: int = state.warzone_discovery_payout(index, approach, false)
		var reward: String = state.describe_outcome(approach.success, success_salvage)
		if approach.success_chance < 1:
			var loss: String = state.describe_outcome(approach.failure, failure_salvage)
			lines.append("%s%% success · %s" % [String.num(approach.success_chance * 100, 2).trim_suffix(".0"),
				reward if not reward.is_empty() else "No reward"])
			lines.append("%s%% failure · %s" % [String.num((1.0 - approach.success_chance) * 100, 2).trim_suffix(".0"),
				loss if not loss.is_empty() else "No additional effect"])
		else:
			lines.append(reward if not reward.is_empty() else "No reward")
		var time := activity_time(state)
		if not time.is_empty(): terms.append(time)
	return {"outcome": lines, "terms": terms, "lock": reason}


static func encounter_requirement(requirement: RefCounted, labels: Dictionary) -> String:
	var contract = preload("res://scripts/expedition/approach_requirement.gd")
	if requirement.kind == contract.Kind.SALVAGE:
		return salvage_shortfall(requirement.required, requirement.current)
	return requirement_text(requirement, labels)


static func salvage_shortfall(required: int, current: int) -> String:
	return "Requires %d more Salvage" % maxi(0, required - current)


static func activity_time(state: Resource) -> String:
	if (state.is_defense() and not state.defense.complete) or (state.is_warzone() and not state.warzone.complete):
		var duration: float = state.rules.defense_tuning.poi_seconds
		if duration > 0.0:
			return "%s strategic seconds" % String.num(duration, 2).trim_suffix(".0")
	return ""


# Reuse the existing HUD symbols; keep every signed amount and mechanical qualifier.
static func effect_indicators(value: String) -> String:
	var presentation = preload("res://scripts/ui/encounter_presentation.gd")
	for pair in [["Materials","materials"],["Energy","energy"],["Crew","crew"],["Shields","shields"],["Hull","hull"]]:
		value = value.replace(pair[0],presentation.icon(pair[1],presentation.UI_FONT))
	return value.replace("EMP Pulse charge","EMP charge").replace("EMP Pulse offline","EMP offline").replace("No starting modifiers","No modifiers").replace("minimum 1","min 1")


static func requirement_text(requirement: RefCounted, labels: Dictionary) -> String:
	var contract = preload("res://scripts/expedition/approach_requirement.gd")
	match requirement.kind:
		contract.Kind.PRODUCTION:
			return "%s %d required (%d)" % [labels[requirement.attribute], requirement.required, requirement.current]
		contract.Kind.SALVAGE:
			return "Salvage %d required (%d)" % [requirement.required, requirement.current]
		contract.Kind.FULL_HULL:
			return "Hull already full"
		contract.Kind.UNAVAILABLE:
			return requirement.attribute
	return ""
