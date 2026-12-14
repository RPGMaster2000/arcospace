extends RefCounted
## One private value record per ship. Removing the record claims the reaction
## before any effect is applied. Only card resolution calls these hooks.
const KEY = "armed_trap"
const FAMILIES = ["materials", "energy", "crew"]
const DISRUPTION := {"salvage": "synthesizer", "agent": "quarters", "counter": "reactor"}
const PREVIOUS_AMOUNTS := {
	"screen": 6, "reserve": 8, "salvo": 7, "pursuit": 8, "plating": 8, "emergency": 9,
	"salvage": 10, "reclaim": 10, "absorb": 8, "reflect": 7, "agent": 5, "counter": 3
}
const COMPOUND_COPY := {
	"screen": "Before enemy hit: gain {amount} Shields.\nReturn {strike} damage.",
	"reserve": "Enemy discard or Supply:\nDeal {strike} damage.\nGain {amount} of lowest resource.",
	"salvo": "Enemy hits you:\nDeal {strike} damage.\nHalf bypasses Shields.",
	"pursuit": "Enemy plays Defense:\nRemove {amount} Shields.\nDeal {strike} damage.",
	"plating": "Before Hull hit: block up to {amount} Hull damage.\nReturn {strike} damage.",
	"emergency": "Enemy breaks Shields:\nDeal {strike} damage.\nRestore {amount} Shields.",
	"salvage": "Enemy discard or Supply:\nDeal {strike} damage.\nSynthesizer −1.\nGain {amount} Materials.",
	"reclaim": "Enemy hits your Hull:\nDeal {strike} damage.\nGain {amount} Materials.",
	"absorb": "Shields absorb a hit:\nDeal {strike} damage.\nGain {amount} Energy.",
	"reflect": "Shields absorb a hit:\nReturn double the blocked damage ({strike}–{amount}).",
	"agent": "Block enemy theft.\nDeal {strike} damage.\nEnemy Quarters −1.",
	"counter": "Block up to {amount} enemy drain or sabotage.\nDeal {strike} damage.\nEnemy Reactor −1."
}
const COPY = {
	"screen": "Before enemy damage: +%d Shields.",
	"reserve": "Enemy discards: gain %d of your lowest resource.",
	"salvo": "After enemy hits you: deal %d damage.",
	"pursuit": "After enemy Defense: deal %d damage.",
	"plating": "Before Hull hit: prevent up to %d damage.",
	"emergency": "Enemy breaks Shields: +%d Crew.",
	"salvage": "Enemy discards: +%d Materials.",
	"reclaim": "Enemy hits Hull: +%d Materials.",
	"absorb": "Gain Energy per damage absorbed by Shields (max %d).",
	"reflect": "Return damage absorbed by Shields (max %d).",
	"agent": "Block enemy theft. Steal up to %d Crew.",
	"counter": "Block up to %d total enemy drain or production loss.",
}


static func describe(spec: Dictionary) -> String:
	if spec.has("strike"):
		return str(COMPOUND_COPY[spec.kind]).replace("{amount}", str(int(spec.amount))).replace("{strike}", str(int(spec.strike)))
	return COPY[spec.kind] % int(spec.amount)


static func reaction_text(spec: Dictionary, report: Dictionary) -> String:
	var amount: int = report.trap_value
	if spec.has("strike"):
		var details := PackedStringArray()
		if report.trap_hull > 0: details.append("%d Hull damage" % report.trap_hull)
		var stripped: int = report.get("trap_strip", 0)
		if stripped > 0: details.append("Stripped %d Shields" % stripped)
		if report.trap_shields > stripped: details.append("%d Shield damage" % (report.trap_shields - stripped))
		if report.has("trap_production"): details.append(report.trap_production.capitalize() + " −1")
		if report.has("trap_benefit"): details.append(report.trap_benefit)
		return spec.name + "\n" + " · ".join(details)
	var outcome: String = {
		"screen": "Restored %d Shields",
		"plating": "Prevented %d Hull damage",
		"agent": "Blocked theft and stole %d Crew",
		"counter": "Protected %d resources or production",
		"reflect": "Reflected %d damage",
		"salvo": "Returned %d damage",
		"pursuit": "Returned %d damage",
		"reserve": "Gained %d of the lowest resource",
		"salvage": "Gained %d Materials",
		"reclaim": "Gained %d Materials",
		"absorb": "Gained %d Energy",
		"emergency": "Gained %d Crew"
	}[spec.kind]
	return "%s · %s" % [spec.name, outcome % amount]


static func occupied(ship: Dictionary) -> int:
	return int(ship.get(KEY, {}).get("slot", -1))


static func public_ship(ship: Dictionary) -> Dictionary:
	if not ship.has(KEY): return ship
	var public := ship.duplicate()
	public.erase(KEY)
	public.unknown_trap = true
	return public


static func arm(card: Resource, ship: Dictionary, slot: int, round_number: int) -> void:
	var record: Dictionary = card.effects.trap.duplicate()
	record.merge({"slot": slot, "card": card.identity_key(), "level": card.upgrade_level,
		"name": card.card_name, "round": round_number})
	ship[KEY] = record


static func kind(ship: Dictionary) -> String:
	return ship.get(KEY, {}).get("kind", "")


static func consume(ship: Dictionary, report: Dictionary, presentation: RefCounted = null) -> int:
	var record: Dictionary = ship[KEY]
	ship.erase(KEY)
	report.trap = record
	report.trap_value = int(record.amount)
	if presentation != null: presentation.reveal_trap(record)
	return record.amount


static func after_discard(holder: Dictionary, report: Dictionary, presentation: RefCounted = null) -> void:
	match kind(holder):
		"reserve":
			var lowest := "materials"
			for family in FAMILIES:
				if holder[family] < holder[lowest]: lowest = family
			_gain(holder, lowest, consume(holder, report, presentation), report, presentation)
		"salvage":
			_gain(holder, "materials", consume(holder, report, presentation), report, presentation)


static func _gain(holder: Dictionary, key: String, amount: int, report: Dictionary, presentation: RefCounted) -> void:
	holder[key] += amount
	if presentation != null:
		presentation.trap_effect(report.trap, "resource", "target", key, holder[key] - amount, holder[key], amount)


## Post-action retaliation is part of the same exchange even on a lethal hit.
## The card resolver applies the returned hit with its normal shield/guard rules.
static func after_card(holder: Dictionary, report: Dictionary, context: Dictionary) -> int:
	var blocked: int = context.get("absorbed", 0)
	var compound: bool = holder.get(KEY, {}).has("strike")
	var presentation: RefCounted = context.get("presentation")
	match kind(holder):
		"reserve", "salvage":
			if compound and context.landed and is_supply(context.card):
				after_discard(holder, report, presentation)
		"salvo":
			if report.get("direct_damage", 0) > 0: return consume(holder, report, presentation)
		"pursuit":
			if context.landed and context.card.allocation_category == "defense":
				return consume(holder, report, presentation)
		"emergency":
			if context.get("broke_shields", false):
				var gain := consume(holder, report, presentation)
				if not compound: _gain(holder, "crew", gain, report, presentation)
		"reclaim":
			if report.target > 0:
				_gain(holder, "materials", consume(holder, report, presentation), report, presentation)
		"absorb":
			if blocked > 0:
				var gain := consume(holder, report, presentation)
				var gained := gain if compound else mini(blocked, gain)
				_gain(holder, "energy", gained, report, presentation)
				report.trap_value = gained
		"reflect":
			if blocked > 0: return mini(blocked, consume(holder, report, presentation))
	return 0


static func is_supply(card: Resource) -> bool:
	if card.allocation_category != "systems" or card.effects.has("hand_tactic"): return false
	for key in FAMILIES + ["reactor", "quarters", "synthesizer"]:
		if int(card.effects.get(key, 0)) > 0: return true
	return card.effects.has("production_other")


## Heuristic expected return. Inputs are own readiness and public enemy reserves.
static func value(spec: Dictionary, actor: Dictionary, opponent: Dictionary, offline: bool) -> float:
	var amount: float = spec.amount
	if spec.has("strike"):
		var reliability: float = {
			"screen": 0.72, "reserve": 0.47, "salvo": 0.78, "pursuit": 0.54, "plating": 0.48,
			"emergency": 0.49, "salvage": 0.47, "reclaim": 0.55, "absorb": 0.66,
			"reflect": 0.68, "agent": 0.3, "counter": 0.37
		}[spec.kind]
		if spec.kind in ["screen", "reflect", "absorb", "emergency"] and offline: return 0.0
		if spec.kind in ["reflect", "absorb", "emergency"] and actor.shields == 0: reliability *= 0.38
		if spec.kind in ["plating", "reclaim"] and (actor.shields < 5 or offline): reliability += 0.2
		if spec.kind in ["reserve", "salvage"] and opponent.get("combat_history", {}).get("last_discard", false):
			reliability += 0.12
		var strike: int = spec.strike
		var pressure := 1.65 if strike >= opponent.hull + opponent.shields else 0.0
		var secondary := amount * 0.28 if spec.kind != "salvo" else 0.0
		var disruption := 1.6 if opponent.get(DISRUPTION.get(spec.kind, ""), 0) > 0 else 0.0
		return reliability * (strike + secondary + pressure + disruption)
	match spec.kind:
		"screen": return 0.0 if offline else amount * (1.25 if actor.hull < 16 else 0.75)
		"plating": return amount * (1.2 if actor.shields < 6 or offline else 0.46)
		"absorb", "reflect", "emergency":
			if offline or actor.shields == 0: return 0.0
			return minf(amount, actor.shields) * (1.1 if spec.kind == "reflect" else 0.8)
		"reserve", "salvage":
			var scarce: bool = mini(opponent.materials, mini(opponent.energy, opponent.crew)) <= 4
			return amount * (0.82 if scarce or opponent.get("combat_history", {}).get("last_discard", false) else 0.26)
		"agent": return amount * (1.1 if opponent.crew >= amount and actor.crew > 5 else 0.45)
		"counter": return 4.5 if mini(actor.synthesizer, mini(actor.reactor, actor.quarters)) <= 1 else 2.4
		"reclaim": return amount * (0.75 if actor.shields <= 6 else 0.35)
		"pursuit": return amount * (0.95 if opponent.hull < 20 else 0.62)
	return amount * 0.98
