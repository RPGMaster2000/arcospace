extends RefCounted
## Mission status and contact information drawn from the current encounter ledgers.
const EnvironmentData = preload("res://scripts/expedition/battle_environment.gd")
const Warfare = preload("res://scripts/expedition/defense_warfare.gd")


static func active_enemies(state: Resource) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for unit in state.defense.units:
		if not state.defense.available(unit) or state.encounters[unit.encounter].completed:
			continue
		var profile: Resource = state.enemy_profile(state.encounters[unit.encounter])
		result.append({"name": profile.ship_name, "unit": unit})
	return result


static func _arrival(state: Resource, unit: Dictionary) -> String:
	var speed: float = state.defense._speed(unit)
	var kind: String = state.defense.target_kind(unit)
	if state.defense.invasion != null:
		var invasion = state.defense.invasion
		if invasion.attacks.has(str(unit.encounter)): return "Attacking Homeworld · Next strike in %.1fs" % invasion.attacks[str(unit.encounter)]
		if kind == "player": return "Pursuing your ship"
		if state.defense._base_speed(unit) <= 0.0: return "Holding position"
		var eta: float = state.defense.route_seconds(unit)
		return "Tactical Decoy in %.1fs" % eta if kind == "decoy" else "Homeworld in %.1fs" % eta
	if kind == "holding": return "Holding near Homeworld · Mandatory threat"
	if speed <= 0.0: return "Holding position"
	if kind == "convoy":
		var eta: float = state.defense.convoy.pursuit_time(unit.position, speed)
		return "Evacuation convoy in %.1fs" % eta if is_finite(eta) else "Pursuing evacuation convoy"
	var eta: float = unit.position.distance_to(state.defense.target_for(unit)) / speed
	if kind == "decoy": return "Tactical Decoy in %.1fs" % eta
	var damage := "expedition lost on arrival" if unit.mothership else "%d damage on arrival" % state.defense.arrival_damage(unit)
	return "Homeworld in %.1fs · %s" % [eta, damage]


## Arrival text without generic role descriptions or an integrity percentage.
static func contact_arrival(state: Resource, unit: Dictionary) -> String:
	if unit.is_empty() or not state.defense.available(unit): return ""
	return _arrival(state, unit)


static func contact_details(state: Resource, unit: Dictionary) -> String:
	if unit.is_empty() or not state.defense.available(unit): return ""
	var deployment: Dictionary = state.defense.deployment(unit)
	if deployment.is_empty():
		var arrival := _arrival(state, unit)
		if state.command_collapse(int(unit.encounter)): return "Command Collapse · " + arrival + "\nSlower travel, lower starting Shields and production, and less Salvage."
		return arrival
	var role: Array = Warfare.ROLES[deployment.role]
	return "%s · %s\n%s" % [role[0], _arrival(state, unit), role[4]]


static func evacuation_details(state: Resource) -> PackedStringArray:
	var convoy: RefCounted = state.defense.convoy
	if convoy == null: return []
	if convoy.traveling():
		return ["Integrity %d / %d · Extraction in %.1fs · %d pursuers" % [
				convoy.integrity, convoy.maximum_integrity, convoy.remaining_seconds(), convoy.pursuers.size()],
			"Evacuation +%d Salvage" % convoy.reward,
			"If destroyed, +%.0f Pressure and a mandatory elite attacker" % convoy.pressure_penalty]
	if convoy.activity == "extracted":
		return ["Safely extracted · +%d Salvage" % convoy.reward]
	var elite: Dictionary = state.defense.unit_for(convoy.punitive_index)
	var status := "Punitive elite neutralized"
	match elite.status:
		"reserve":
			status = "Punitive elite due in %.1fs" % convoy.punitive_remaining if convoy.punitive_remaining > 0.0 else "Punitive elite waiting to deploy"
		"active":
			status = "Punitive elite holding near Homeworld" if elite.get("holding", false) else "Punitive elite attacking Homeworld"
	return ["Convoy destroyed · +%.0f Pressure" % convoy.pressure_penalty, status]


static func defense_objective(state: Resource) -> String:
	if state.can_jump():
		if state.defense.invasion != null and state.defense.invasion.planets.keys().any(func(key): return state.defense.invasion.can_assault(int(key), true)):
			return "System secured. Liberate remaining occupied planets or select FTL Jump to depart."
		return "System secured. Select FTL Jump to depart."
	if state.defense.complete:
		if not state.arsenal.random_offers.is_empty(): return "System secured. Finish Random Arsenal at the Trading Outpost to unlock FTL."
		return "System secured. Finish pending decisions to unlock FTL."
	if state.defense.mothership_destroyed():
		return "Command Collapse · Clear remaining threats to unlock FTL." if state.opening_relief_active() else "Clear the remaining threats to unlock FTL."
	if state.defense.invasion != null: return "Protect the Homeworld. Neutralize the mothership to stop all launches.\nPlanetary Assault is optional. Each victory shuts down one launch site."
	if state.defense.revealed: return "Neutralize the mothership and protect the Homeworld."
	return "Protect the Homeworld. Intercept attackers and watch for the mothership."


static func launch_status(state: Resource, post: Dictionary) -> String:
	if post.liberated: return "Liberated"
	if state.defense.mothership_destroyed(): return "Launches stopped"
	# A fighter check can only deploy if a slot is free at that instant.
	return "Missile in %.1fs · Possible fighter in %.1fs" % [post.missile, post.fighter]


static func text(state: Resource) -> String:
	var rows := PackedStringArray([
		"[b]%s · SYSTEM STATUS[/b]" % (state.system_name.to_upper() if state.defense.invasion != null else "STARFRONT %d" % state.system_number),
		defense_objective(state),
		"Homeworld %d / %d" % [state.defense.integrity, state.defense.tuning.base_integrity]
	])
	if state.defense.invasion != null:
		var invasion = state.defense.invasion
		rows.append_array(["", "[b]Planetary launch sites[/b]"])
		for post in invasion.planets.values():
			rows.append("%s · %s" % [post.name, launch_status(state, post)])
		if invasion.all_liberated() and not state.defense.mothership_destroyed():
			rows.append("Orbital Superiority · +%d%% attack card damage against the mothership" % roundi(invasion.rules.superiority_damage * 100.0))
	else: rows.append("Pressure %.0f%%" % (100 * state.defense.pressure / maxf(1, state.defense.tuning.pressure_maximum)))
	var enemies := active_enemies(state)
	var missiles: int = state.defense.missiles.active.size()
	if state.system_number == 1 and not state.defense.revealed:
		rows.append("Travel and timed actions advance the map. Planning pauses it.")
	if not enemies.is_empty() or missiles > 0:
		rows.append_array(["", "[b]Incoming threats[/b]"])
		if missiles > 0:
			var detail := "Missiles in flight: %d" % missiles
			if state.defense.invasion != null:
				var flight = state.defense.missiles
				var distance := INF
				for missile in flight.active.values(): distance = minf(distance, missile.remaining)
				detail += " · Next impact in %.1fs" % (distance / flight.speed(state.defense.tuning, state.defense.invasion))
			rows.append(detail)
		for enemy in enemies:
			rows.append("%s · %s" % [enemy.name, _arrival(state, enemy.unit)])
	var secondary := evacuation_details(state)
	if not secondary.is_empty():
		rows.append_array(["", "[b]Civilian evacuation[/b]"])
		rows.append_array(secondary)
	_append_expedition_effects(rows, state)
	return "\n".join(rows)


static func tactical_text(state: Resource) -> String:
	var rows := PackedStringArray(["[b]Threats and conditions[/b]"])
	if not state.defense.military.is_empty():
		var formation: String = state.defense.military.formation
		rows.append(Warfare.describe(formation))
		rows.append(Warfare.brief(formation))
	var storms: int = state.environmental_instances.filter(func(item): return item.type == EnvironmentData.SPACE_STORM).size()
	var rifts: int = EnvironmentData.Rifts.active_all(state.environmental_instances).size()
	if storms > 0 or rifts > 0:
		rows.append("Active storm fronts %d · Temporal rifts %d" % [storms, rifts])
	for enemy in active_enemies(state):
		rows.append("")
		var index: int = enemy.unit.encounter
		var environment: Dictionary = state.battle_environment(index)
		rows.append("[b]%s[/b] · %s" % [enemy.name, _arrival(state, enemy.unit)])
		if EnvironmentData.modifier_id(environment) != 0:
			rows.append("Current battlefield · " + EnvironmentData.name_for(environment))
		var support: Dictionary = environment.get("friendly_support", {})
		if not support.is_empty():
			rows.append("Kinetic Turret · %d damage every %d rounds" % [support.damage, support.interval])
	if rows.size() == 1:
		rows.append("No active contacts or hazards.")
	return "\n".join(rows)


static func warzone_text(state: Resource) -> String:
	var operation = state.warzone
	var rows := PackedStringArray(["[b]%s[/b]" % state.system_name, "Warzone · System %d" % state.system_number])
	if state.can_jump():
		rows.append("Sector secured. Use FTL to continue.")
	elif not operation.is_lattice():
		rows.append("Capture and hold two objectives.")
	elif operation.final_command < 0:
		rows.append("Support allied fleets. Capture supplied territory to build War Effort.")
	elif operation._command_ready():
		rows.append("Hold %s · %d / %ds" % [operation.objective_name(operation.final_command),
			operation.consolidation, operation.tuning.consolidation_seconds])
	else:
		rows.append("Capture %s and secure its supply route." % operation.objective_name(operation.final_command))
	if operation.is_lattice():
		rows.append("War Effort %d / %d" % [operation.effort, operation.tuning.effort_goal])
		var held := 0
		var supplied := 0
		for index in operation.objectives.size():
			if operation.objectives[index].owner == "allied":
				held += 1
				if operation.is_supplied(index): supplied += 1
		rows.append("Territory · %d held · %d supplied" % [held, supplied])
	rows.append("Fleets · %d allied / %d hostile · %d engagements" % [
		operation.fleet_count("allied"), operation.fleet_count("hostile"), operation.engagement_count()])
	if not operation.complete and not operation.events.is_empty():
		rows.append(str(operation.events.back()))
	_append_expedition_effects(rows, state)
	return "\n".join(rows)


static func _append_expedition_effects(rows: PackedStringArray, state: Resource) -> void:
	var temporary := PackedStringArray()
	var next_battle: String = state.describe_modifiers(state.pending_bonuses)
	var penalties: String = state.describe_modifiers(state.pending_penalties)
	if not penalties.is_empty():
		next_battle = penalties if next_battle.is_empty() else next_battle + " · " + penalties
	if not next_battle.is_empty():
		temporary.append("Next battle: " + next_battle)
	if state.is_defense():
		var effects: String = state.poi_effects.summary(state.opening_relief_active())
		for category in state.PRODUCTION:
			effects = effects.replace(category + " production", state.LABELS[category] + " production")
		if not effects.is_empty(): temporary.append(effects)
	if not temporary.is_empty():
		rows.append_array(["", "[b]Temporary effects[/b]"])
		rows.append_array(temporary)
	var upgrades := PackedStringArray()
	for category in state.PRODUCTION:
		var amount: int = state.production_upgrades.get(category, 0)
		if amount > 0: upgrades.append("%s +%d" % [state.LABELS[category], amount])
	for card in state.player_pool():
		var level: int = state.upgraded_cards.get(card.identity_key(), 0)
		if level > 0: upgrades.append("%s · Upgrade %d" % [card.card_name, level])
	if not upgrades.is_empty():
		rows.append_array(["", "[b]Expedition upgrades[/b]", " · ".join(upgrades)])
