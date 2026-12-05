extends RefCounted
## A detached battle-start snapshot before encounter-specific modifiers and turn income.
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Graph = preload("res://scripts/expedition/skill_graph.gd")
const PAIRS := {"synthesizer":"materials", "reactor":"energy", "quarters":"crew"}
var state: Resource
var setup: Setup


func refresh(expedition: Resource) -> void:
	state = expedition
	setup = Setup.new()
	state.configure_player_start(setup)


## Keep the actual battle-entry value and only the attributed, nonzero adjustments.
func stat(key: String) -> Dictionary:
	var base: int = state.ship().get(key)
	var value: int = setup.player_state.get(key)
	var adjustments: Array[Dictionary] = []
	for group in setup.start_adjustments:
		var amount: int = setup.start_adjustments[group].get(key, 0)
		if amount == 0: continue
		if group == "Skill disciplines":
			for id in state.skills.purchased:
				var node: Dictionary = Graph.nodes()[id]
				if node.get("stat", state.skills.choices.get(id, "")) == key:
					adjustments.append({"label": node.name, "amount": int(node.amount), "scope": "Permanent", "temporary": false})
		else:
			var title: String = {"Purchased preparation":"Shield Preparation",
				"Battle-start adjustments":"Net adjustment"}.get(group, group)
			var duration := "Permanent" if group == "Production upgrades" else "Next battle"
			if group == "Outpost support":
				var battles: int = state.poi_effects.production.get(key, {}).get("battles", 1)
				if battles > 1: duration = "%d battles" % battles
			adjustments.append({"label": title, "amount": amount, "scope": duration,
				"temporary": group != "Production upgrades"})
	return {"value": value, "base": base, "adjustments": adjustments}


func emp_turns() -> int:
	# Base requirement before the enemy and encounter apply their adjustments.
	return state.ship().ftl_turns


func detail(key: String) -> String:
	var lines := PackedStringArray()
	if key == "emp":
		lines.append("%d turns to charge · %d%% resistance" % [emp_turns(), roundi(state.ship().ftl_resistance * 100)])
		var adjustment: int = state.modifier_value("emp_pulse_charge")
		if adjustment != 0: lines.append("Next battle charge    %+d turns" % adjustment)
		var offline: int = state.modifier_value("emp_pulse_offline")
		if offline > 0: lines.append("Starts offline for %d turns" % offline)
		lines.append("Enemy and encounter effects can change charge.")
	elif key == "development":
		lines.append("Level %d    ·    %d nodes purchased" % [1 + state.skills.earned, state.skills.purchased.size()])
		lines.append("%d disciplines unlocked" % state.skills.disciplines.size())
		if state.skills.unspent > 0: lines.append("%d SP available" % state.skills.unspent)
		if state.skills.pending_disciplines > 0: lines.append("Discipline unlock available")
		for id in state.skills.purchased:
			var node: Dictionary = Graph.nodes()[id]
			if node.effect == "passive": lines.append("\n%s\n%s" % [node.name, node.description])
	elif key == "boons":
		for id in state.boons.owned:
			var boon: Dictionary = state.MajorBoons.DEFINITIONS[id]
			var family: String = state.boons.owned[id]
			lines.append(boon.name)
			lines.append("Awaiting resource assignment" if family.is_empty() else "Linked to " + family.capitalize())
			lines.append("%d damage or %d Shields · costs %d" % [boon.damage, boon.shields, boon.cost])
			lines.append("Charge %dt · Cooldown %dt" % [boon.charge, boon.cooldown])
		if lines.is_empty(): lines.append("No Major Boons acquired.")
	elif key == "preparations":
		for group in [state.pending_bonuses, state.pending_penalties]:
			if not group.is_empty(): lines.append(state.describe_modifiers(group))
		if state.arsenal.shields: lines.append("Shield Preparation    +%d Shields" % state.arsenal.shields)
		if state.is_warzone() and not state.warzone.player_preparation.is_empty():
			lines.append("Next eligible fleet engagement\n" + state.CombatPreparation.summary(state.warzone.player_preparation))
		if lines.is_empty(): lines.append("No preparations pending.")
		else: lines.insert(0, "Next eligible battle")
	else:
		lines.append(state.system_name + " · " + ("Starfront Defense" if state.is_defense() else ("Warzone" if state.is_warzone() else "Exploration")))
		lines.append("Battles won    %d" % state.battles_won)
		lines.append("System objective complete" if state.system_objective_complete() else "System objective in progress")
		if state.is_defense(): lines.append("Homeworld integrity    %d / %d" % [state.defense.integrity, state.defense.tuning.base_integrity])
		elif state.is_warzone(): lines.append("Controlled objectives    %d" % state.warzone.controlled())
		elif state.mandatory_boss_pending(): lines.append("Mandatory enemy contact remains.")
	return "\n".join(lines)
