extends RefCounted
## One private value record per ship. Removing the record claims the reaction
## before any effect is applied. Only card resolution calls these hooks.
const KEY = "armed_trap"
const FAMILIES = ["materials", "energy", "crew"]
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
	return COPY[spec.kind] % int(spec.amount)


static func reaction_text(spec: Dictionary, amount: int) -> String:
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


static func consume(ship: Dictionary, report: Dictionary) -> int:
	var record: Dictionary = ship[KEY]
	ship.erase(KEY)
	report.trap = record
	report.trap_value = int(record.amount)
	return record.amount


static func after_discard(holder: Dictionary, report: Dictionary) -> void:
	match kind(holder):
		"reserve":
			var lowest := "materials"
			for family in FAMILIES:
				if holder[family] < holder[lowest]: lowest = family
			holder[lowest] += consume(holder, report)
		"salvage":
			holder.materials += consume(holder, report)


## Post-action retaliation is part of the same exchange even on a lethal hit.
## The card resolver applies the returned hit with its normal shield/guard rules.
static func after_card(holder: Dictionary, report: Dictionary, context: Dictionary) -> int:
	var blocked: int = context.get("absorbed", 0)
	match kind(holder):
		"salvo":
			if report.get("direct_damage", 0) > 0: return consume(holder, report)
		"pursuit":
			if context.landed and context.card.allocation_category == "defense":
				return consume(holder, report)
		"emergency":
			if context.get("broke_shields", false): holder.crew += consume(holder, report)
		"reclaim":
			if report.target > 0: holder.materials += consume(holder, report)
		"absorb":
			if blocked > 0:
				var gained := mini(blocked, consume(holder, report))
				holder.energy += gained
				report.trap_value = gained
		"reflect":
			if blocked > 0: return mini(blocked, consume(holder, report))
	return 0


## Heuristic expected return. Inputs are own readiness and public enemy reserves.
static func value(spec: Dictionary, actor: Dictionary, opponent: Dictionary, offline: bool) -> float:
	var amount: float = spec.amount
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
