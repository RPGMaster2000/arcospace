extends RefCounted
## Formats public combat state into effect rows. No timers or combat state live here.
const Ledger = preload("res://scripts/combat/persistent_effects.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const SkillGraph = preload("res://scripts/expedition/skill_graph.gd")
const Skills = preload("res://scripts/combat/skill_passives.gd")
const SkillIcons = preload("res://scripts/ui/skill_icons.gd")
const PURPLE := Color("cb88ff")
const ICONS := {
	"attack_bonus": "attack", "penetration": "pierce", "shield_bonus": "shield",
	"hull_guard": "shield", "production_guard": "production", "repair_block": "repair",
	"shield_suppression": "shield", "production_boost": "production", "production_jam": "sabotage",
	"scheduled_damage": "attack", "scheduled_gain": "resource_store", "scheduled_shields": "shield",
	"tax": "resource_store", "discount": "resource_store",
}


static func row(title: String, summary: String, status: String, icon: String, ink: Color, details := "", category := "context") -> Dictionary:
	return {"title": title, "summary": summary, "status": status, "icon": icon, "ink": ink, "details": details, "category": category}


## Summarize public presentation rows, never inspect hidden trap identities.
## Applied entry changes and exhausted passives are history, not live conditions.
static func status_counts(effects: Array) -> Vector3i:
	var counts := Vector3i.ZERO
	for effect in effects:
		if effect.status in ["Applied", "Used"]: continue
		match effect.get("category", "context"):
			"buff": counts.y += 1
			"debuff": counts.z += 1
			"trap", "boon": pass
			_: counts.x += 1
	return counts


static func cards(data: Dictionary, side: String) -> Array:
	var ship: Dictionary = data[side]
	var result: Array = []
	for effect in ship.get(Ledger.ACTIVE, {}).values():
		result.append(_played(effect, side, data.current_actor))
	if ship.get("unknown_trap", false):
		result.append(row("Unknown trap", "Revealed when triggered", "Armed", "risk", PURPLE, "", "trap"))
	var trap: Dictionary = ship.get("armed_trap", {})
	if side == "player" and not trap.is_empty():
		result.append(row(trap.name, Traps.describe(trap), "Armed", "risk", PURPLE, "", "trap"))
	var intel: String = data.get("enemy_intel", "") if side == "enemy" else ""
	if not intel.is_empty():
		result.append(row("Scanned card", intel, data.get("scan_duration", ""), "attack", Holo.DEFAULT.edge))
	if side == "player" and not str(data.get("player_scanned", "")).is_empty():
		result.append(row("Scanned by enemy", data.player_scanned, data.player_scan_duration, "attack", Holo.DEFAULT.hostile, "", "debuff"))
	if data.get(side + "_jammed", false):
		result.append(row("Jammed card", "Can be discarded. Cannot be played.", _turn_end(side, data.current_actor),
			"sabotage", Holo.DEFAULT.hostile, "", "debuff"))
	return result


static func skills(ship: Dictionary) -> Array:
	var result: Array = []
	var passives: Dictionary = ship.get(Skills.EFFECTS, {})
	if passives.is_empty():
		return result
	for node in SkillGraph.nodes().values():
		var id: String = node.get("passive", "")
		if not passives.has(id):
			continue
		var status := "Active" if id == "reactive_payload" else ("Ready" if Skills.available(ship, id) > 0 else "Used")
		result.append(row(node.name, node.description, status, SkillIcons.key_for(node.icon), Holo.DEFAULT.friendly, "", "buff"))
	return result


static func doctrines(ship: Dictionary) -> Array:
	var result := []
	var definitions = preload("res://scripts/expedition/faction_doctrines.gd").PASSIVES
	var passives: Dictionary = ship.get(Skills.EFFECTS, {})
	for id in passives:
		if definitions.has(id):
			result.append(row(definitions[id][0], definitions[id][1] % int(passives[id]),
				"Ready" if Skills.available(ship, id) > 0 else "Used", definitions[id][3], Holo.DEFAULT.hostile, "", "buff"))
	return result


static func _played(effect: Dictionary, side: String, current_actor: String) -> Dictionary:
	var amount: int = effect.amount
	var uses: int = effect.uses
	var kind: String = effect.kind
	var qualifier := str(effect.get("family", effect.get("category", ""))).capitalize()
	var summary: String = {
		"attack_bonus": "Eligible attacks deal +%d damage" % amount,
		"penetration": "+%d%% Shield penetration" % amount,
		"shield_bonus": "+%d Shields per restoration" % amount,
		"hull_guard": "Prevent up to %d Hull damage on first hit" % amount,
		"production_guard": "Prevent up to %d lost production on first sabotage" % amount,
		"repair_block": "First Hull repair blocked",
		"shield_suppression": "First restoration gains up to %d fewer Shields" % amount,
		"tax": "Next card costs +%d" % amount,
		"discount": "%s cost %d less" % ["Cards" if qualifier.is_empty() else qualifier + " cards", amount],
		"production_boost": "%s income +%d" % [str(effect.get("stat", "")).capitalize(), amount],
		"production_jam": "%s income −%d" % [str(effect.get("stat", "")).capitalize(), amount],
		"scheduled_damage": "%d damage after income" % amount,
		"scheduled_gain": "+%d %s after income" % [amount, str(effect.get("stat", "")).capitalize()],
		"scheduled_shields": "+%d Shields after income" % amount,
	}[kind]
	var status := "%d %s" % [uses, "use" if uses == 1 else "uses"]
	var details := ""
	if kind in Ledger.CYCLES:
		status = "%d %s" % [uses, "turn" if uses == 1 else "turns"]
	else:
		var ticking_side := side
		if kind in Ledger.OPPONENT_TURN:
			ticking_side = "enemy" if side == "player" else "player"
		var future_turns: int = effect.turn_ends - int(ticking_side == current_actor)
		if future_turns > 0:
			var owner := "your" if ticking_side == "player" else "enemy’s"
			details = "Through %s next turn" % owner if future_turns == 1 else "Through %s next %d turns" % [owner, future_turns]
		else:
			details = _turn_end(ticking_side, current_actor)
		if kind not in Ledger.NEXT_ACTION:
			status = _turn_end(ticking_side, current_actor)
			details = "" if future_turns <= 1 else details
	var negative := kind in ["repair_block", "shield_suppression", "tax", "production_jam", "scheduled_damage"]
	return row(effect.name, summary, status, ICONS[kind],
		Holo.DEFAULT.friendly if effect.source_is_holder else Holo.DEFAULT.hostile, details, "debuff" if negative else "buff")


static func _turn_end(side: String, current_actor: String) -> String:
	if side == current_actor: return "This turn"
	return "Your next turn" if side == "player" else "Next enemy turn"
