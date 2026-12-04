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


func sources(key: String) -> PackedStringArray:
	var lines := PackedStringArray(["Base ship    %d" % state.ship().get(key)])
	for group in setup.start_adjustments:
		if not setup.start_adjustments[group].has(key): continue
		if group == "Skill disciplines":
			for id in state.skills.purchased:
				var node: Dictionary = Graph.nodes()[id]
				if node.get("stat", state.skills.choices.get(id, "")) == key:
					lines.append("%s    %+d" % [node.name, node.amount])
		else:
			var title: String = {"Purchased preparation":"Next battle · Shield Preparation",
				"Battle-start adjustments":"Next battle · net adjustment"}.get(group, group)
			lines.append("%s    %+d" % [title, setup.start_adjustments[group][key]])
	return lines


func detail(key: String) -> String:
	var player := setup.player_state
	var lines := PackedStringArray()
	if PAIRS.has(key):
		var family: String = PAIRS[key]
		lines.append("Starting production    %d" % player.get(key))
		lines.append_array(sources(key))
		lines.append("\nStarting %s reserve    %d" % [family, player.get(family)])
		lines.append_array(sources(family))
		lines.append("\nReserves reset at battle entry, before turn income. Encounter-specific effects apply separately.")
	elif key == "hull":
		lines.append("Expedition Hull    %d / %d" % [state.hull, state.hull_capacity()])
		lines.append_array(sources("hull_capacity"))
		lines.append("\nStarting Shields    %d" % player.shields)
		lines.append_array(sources("shields"))
		for id in state.skills.purchased:
			var node: Dictionary = Graph.nodes()[id]
			if node.effect == "passive" and node.icon in ["hull", "hull_capacity", "shields", "repair"]:
				lines.append("\n%s\n%s" % [node.name, node.description])
	elif key == "emp":
		lines.append("Base charge requirement    %d turns" % state.ship().ftl_turns)
		lines.append("Ship resistance    %d%%" % roundi(state.ship().ftl_resistance * 100))
		lines.append("Pending charge adjustment    %+d" % state.modifier_value("emp_pulse_charge"))
		lines.append("Offline at start    %d turns" % maxi(0, state.modifier_value("emp_pulse_offline")))
		lines.append("\nEncounter modifiers may change the charge requirement.")
	elif key == "development":
		lines.append("Level %d    ·    %d nodes purchased" % [1 + state.skills.earned, state.skills.purchased.size()])
		lines.append("Disciplines    " + ", ".join(state.skills.disciplines).capitalize())
		for id in state.skills.purchased:
			var node: Dictionary = Graph.nodes()[id]
			if node.effect == "passive": lines.append("\n%s\n%s" % [node.name, node.description])
	elif key == "boons":
		for id in state.boons.owned:
			var boon: Dictionary = state.MajorBoons.DEFINITIONS[id]
			var family: String = state.boons.owned[id]
			lines.append(boon.name)
			lines.append("Awaiting resource assignment" if family.is_empty() else "Linked to " + family.capitalize())
			lines.append("Charge for %d turn before discharge." % boon.charge)
			lines.append("Spend %d for %d damage or %d Shields. Cooldown %d turns." % [boon.cost, boon.damage, boon.shields, boon.cooldown])
		if lines.is_empty(): lines.append("No Major Boons acquired.")
	elif key == "preparations":
		for group in [state.pending_bonuses, state.pending_penalties]:
			if not group.is_empty(): lines.append(state.describe_modifiers(group))
		if state.arsenal.shields: lines.append("Shield Preparation    +%d Shields" % state.arsenal.shields)
		if state.is_warzone() and not state.warzone.player_preparation.is_empty():
			lines.append("Next eligible fleet engagement\n" + state.CombatPreparation.summary(state.warzone.player_preparation))
		if lines.is_empty(): lines.append("No preparations or penalties pending.")
	else:
		lines.append("System %d    ·    %s" % [state.system_number, state.system_name])
		lines.append("Starfront Defense" if state.is_defense() else ("Warzone" if state.is_warzone() else "Exploration"))
		lines.append("Battles won    %d" % state.battles_won)
		lines.append("System objective complete" if state.system_objective_complete() else "System objective in progress")
		if state.is_defense(): lines.append("Homeworld integrity    %d / %d" % [state.defense.integrity, state.defense.tuning.base_integrity])
		elif state.is_warzone(): lines.append("Controlled objectives    %d" % state.warzone.controlled())
		elif state.mandatory_boss_pending(): lines.append("Mandatory enemy contact remains.")
	return "\n".join(lines)
