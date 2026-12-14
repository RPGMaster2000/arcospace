extends RefCounted

const Boons = preload("res://scripts/expedition/major_boons.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
const DATA: Dictionary = Boons.DEFINITIONS[Boons.OVERDRIVE]
enum Mode { SHIELDS, ATTACK }

var linked_resource := ""
var charging := -1
var cooldown := 0
var paid := 0


func activate(mode: int, actor: Dictionary, shields_offline: bool) -> bool:
	if not Boons.PRODUCTION.has(linked_resource) or charging >= 0 or cooldown > 0 or actor.hull <= 0:
		return false
	if mode not in [Mode.SHIELDS, Mode.ATTACK] or (mode == Mode.SHIELDS and shields_offline):
		return false
	if actor.get(linked_resource, 0) < DATA.cost:
		return false
	actor[linked_resource] -= DATA.cost
	paid = DATA.cost
	charging = mode
	return true


func release(actor: Dictionary, target: Dictionary, shields_offline: bool, presentation: RefCounted = null) -> Dictionary:
	if charging < 0 or actor.hull <= 0 or target.hull <= 0:
		return {}
	var mode := charging
	charging = -1
	paid = 0
	cooldown = DATA.cooldown
	return Execution.resolve_overdrive(mode == Mode.SHIELDS, DATA.shields if mode == Mode.SHIELDS else DATA.damage,
		actor, target, shields_offline, presentation)


func end_player_turn() -> void:
	cooldown = maxi(0, cooldown - 1)


func status() -> String:
	if charging >= 0:
		return "Charging · Releases next turn"
	if cooldown > 0:
		return "Recharging · %d %s" % [cooldown, "turn" if cooldown == 1 else "turns"]
	return "Ready"


func snapshot() -> Dictionary:
	return {"link": linked_resource, "charging": charging, "cooldown": cooldown, "paid": paid}


func restore(value: Dictionary) -> void:
	charging = int(value.charging)
	cooldown = int(value.cooldown)
	paid = int(value.paid)


static func valid(value: Variant) -> bool:
	if not value is Dictionary or not Boons.PRODUCTION.has(value.get("link")):
		return false
	var charge: Variant = value.get("charging")
	var turns: Variant = value.get("cooldown")
	var payment: Variant = value.get("paid")
	if not (charge is int or charge is float) or charge != floor(charge) or charge < -1 or charge > Mode.ATTACK:
		return false
	if not (turns is int or turns is float):
		return false
	if turns != floor(turns) or turns < 0 or turns > DATA.cooldown:
		return false
	return (turns == 0 and payment == DATA.cost) if charge >= 0 else payment == 0
