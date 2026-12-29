extends RefCounted
## Defense-only approach catalogue. No state, RNG, scene references or shared resource mutation.
## The resolver owns eligibility, transaction timing and applying these declarative rewards.
const Approach = preload("res://scripts/expedition/encounter_approach.gd")
const Outcome = preload("res://scripts/expedition/encounter_outcome.gd")
const Effects = preload("res://scripts/expedition/defense_poi_effects.gd")
const Invasion = preload("res://scripts/expedition/starfront_invasion.gd")

static func apply_opening_salvage(approach: Resource) -> void:
	var reward: Dictionary = approach.get_meta("strategic_reward")
	var text: String = approach.get_meta("strategic_description")
	if reward.has("salvage"):
		var original: int = reward.salvage
		reward.salvage = Invasion.boosted_salvage(original)
		text = text.replace("+%d Salvage" % original, "+%d Salvage" % reward.salvage)
	if reward.has("salvage_range"):
		var bounds: Array = reward.salvage_range
		reward.opening_raw_range = bounds.duplicate()
		reward.salvage_range = [Invasion.boosted_salvage(bounds[0]), Invasion.boosted_salvage(bounds[1])]
		text = text.replace("+%d–%d Salvage" % [bounds[0], bounds[1]], "+%d–%d Salvage" % reward.salvage_range)
	if reward.has("extraction"):
		text = "Extraction online · +3–4 Salvage every %d strategic seconds · Maximum %d" % [Effects.EXTRACTION_INTERVAL, Invasion.boosted_salvage(Effects.EXTRACTION_CAP)]
	approach.set_meta("strategic_reward", reward)
	approach.set_meta("strategic_description", text)
	approach.success.blurb = text


static func description(id: String, invasion := false) -> String:
	if invasion:
		match id:
			"research_station": return "Recover research data or prepare extra Shields for your next space battle."
			"spatial_anomaly": return "Harvest exotic fuel for faster travel or store EMP charge for your next battle."
			"distress_signal": return "Rescue the crew, recover Salvage or recover medical personnel for Hull repairs."
			"derelict_starship": return "Search the wreck for Salvage, Shields, Hull plating or a Tactical Decoy."
			"fuel_depot": return "Salvage the fuel reserves or charge your capacitors for the next battle."
			"pirate_debris_field": return "Recover Salvage, Materials or research data from pirate wreckage."
			"raider_cache": return "Recover Salvage, weapons research or EMP charge."
			"sensor_relay", "ancient_navigation_array": return "Recover Salvage or decode the tactical archives."
	return {
		"mining_operation":"An abandoned industrial complex holds materials, machinery and defensive equipment.",
		"research_station":"Military archives offer card schematics, experimental weapons and mothership research.",
		"spatial_anomaly":"A spacetime disturbance can alter Pressure, propulsion or reactor performance.",
		"gas_giant":"Harvest atmospheric energy for reserves or temporary production.",
		"distress_signal":"Recover supplies, rescue specialists or retrieve equipment.",
		"derelict_starship":"Recover salvage, armaments or industrial machinery from a silent wreck.",
		"radiation_nebula":"Collect useful isotopes or channel radiation into reactor reserves.",
		"pirate_debris_field":"Choose cargo, munitions or recovered card technology from pirate wreckage.",
		"raider_cache":"Recover secured supplies, weapons or EMP cells.",
		"quarantined_colony":"Help the colony and recover supplies, specialists or medical support.",
		"fuel_depot":"Recover stored fuel or recharge combat reserves.",
		"sensor_relay":"Recover navigation archives or decode tactical schematics.",
		"ancient_navigation_array":"Recover navigation archives or decode tactical schematics.",
		"unstable_wormhole":"Recover displaced cargo or channel exotic energy."
	}.get(id, "Choose a guaranteed benefit; the invasion advances during the operation.")

static func definitions(id: String) -> Array:
	match id:
		"mining_operation": return [
			row("Strip the Facility", "+12 Salvage", 2, {"salvage":12}),
			row("Recover Industrial Equipment", "+2 Materials production · 3 battles", 4, production("synthesizer",2,3)),
			row("Restore Defense Platform", "Free Kinetic Turret at this location", 5, {"turret":true}),
			row("Automated Extraction", "+18 Salvage", 6, {"salvage":18}, "synthesizer"),
			row("Reactivate Extraction", "Extraction online · +%d Salvage every %d strategic seconds · Maximum %d"
				% [Effects.EXTRACTION_PAYOUT, Effects.EXTRACTION_INTERVAL, Effects.EXTRACTION_CAP], 4, {"extraction":true})]
		"research_station": return [
			row("Recover Card Schematics", "Two random Tier 1 cards · keep both", 4, {"cards":2}),
			row("Experimental Weapons", "+2 Energy production · 3 battles", 4, production("reactor",2,3)),
			row("Analyze Mothership Defenses", "Player card damage bypasses mothership Shields · this system", 6, {"mothership":"penetration"}),
			row("Extract Targeting Algorithms", "+50% player card damage against mothership · this system", 6, {"mothership":"damage"}, "reactor"),
			row("Deploy Signal Mask", "Spend 15 Salvage · Pause Pressure for 25 strategic seconds", 5,
				{"pause":Effects.MAX_PRESSURE_PAUSE}, "", 15)]
		"spatial_anomaly": return [
			row("Stabilize Temporal Field", "Pause Pressure accumulation · 12 strategic seconds", 3, {"pause":12.0}),
			row("Dilate Local Time", "Half Pressure accumulation · 18 strategic seconds", 3, {"reduction":18.0}),
			row("Harvest Exotic Fuel", "+50% map travel speed · 30 distance units", 3, {"fuel":30.0}),
			row("Reactor Synchronization", "+3 Energy production · 2 battles", 5, production("reactor",3,2), "reactor")]
		"gas_giant": return [
			row("Atmospheric Sampling", "+9 Energy next battle", 2, {"next_battle":{"energy":9}}),
			row("Gas Harvesting", "+2 Energy production · 2 battles", 4, production("reactor",2,2)),
			row("Precision Skimming", "+12 Energy next battle · +4 Salvage", 4, {"next_battle":{"energy":12},"salvage":4}, "reactor")]
		"distress_signal": return [
			row("Recover Supplies", "+8 Salvage", 2, {"salvage":8}),
			row("Rescue Crew", "+2 Crew production · 2 battles", 4, production("quarters",2,2)),
			row("Salvage Equipment", "Two random Tier 1 cards · keep both", 4, {"cards":2}, "quarters"),
			row("Silence the Distress Beacon", "−8 Pressure · −3 Energy next battle", 3,
				{"pressure_relief":8.0, "next_battle":{"energy":-3}})]
		"derelict_starship": return [
			row("External Salvage", "+10 Salvage", 2, {"salvage":10}),
			row("Recover Armaments", "Two random Tier 1 cards · keep both", 4, {"cards":2}),
			row("Engineering Recovery", "+2 Materials production · 2 battles", 4, production("synthesizer",2,2), "synthesizer"),
			row("Recover Tactical Decoy", "+1 Tactical Decoy Beacon", 3, {"decoy":true})]
		"radiation_nebula": return [
			row("Collect Isotopes", "+6–10 Salvage", 3, {"salvage_range":[6,10]}),
			row("Charge Capacitors", "+12 Energy next battle", 3, {"next_battle":{"energy":12}}),
			row("Shielded Sampling", "+2 Energy production · 2 battles", 4, production("reactor",2,2), "reactor"),
			row("Ground the Tracking Field", "Sacrifice 5 Hull · −18 Pressure", 4,
				{"pressure_relief":18.0, "hull":-5})]
		"pirate_debris_field": return [
			row("Recover Cargo", "+8–12 Salvage", 3, {"salvage_range":[8,12]}),
			row("Recover Munitions", "+12 Materials next battle", 3, {"next_battle":{"materials":12}}),
			row("Sort Wreckage", "Two random Tier 1 cards · keep both", 4, {"cards":2}, "synthesizer")]
		"raider_cache": return [
			row("Open Supply Crates", "+8–12 Salvage", 3, {"salvage_range":[8,12]}),
			row("Recover Weapons", "Two random Tier 1 cards · keep both", 4, {"cards":2}),
			row("Restore EMP Cells", "+2 EMP Pulse charge next battle", 4, {"next_battle":{"emp_pulse_charge":2}}, "reactor")]
		"quarantined_colony": return [
			row("Recover Emergency Stores", "+8 Salvage", 3, {"salvage":8}),
			row("Recruit Specialists", "+2 Crew production · 2 battles", 4, production("quarters",2,2)),
			row("Medical Assistance", "Repair 8 Hull", 4, {"hull":8}, "quarters")]
		"fuel_depot": return [
			row("Recover Fuel Reserves", "+6–10 Salvage", 2, {"salvage_range":[6,10]}),
			row("Refill Capacitors", "+12 Energy next battle", 3, {"next_battle":{"energy":12}})]
		"sensor_relay", "ancient_navigation_array": return [
			row("Recover Navigation Archives", "+8 Salvage", 2, {"salvage":8}),
			row("Decode Tactical Archives", "Two random Tier 1 cards · keep both", 4, {"cards":2}, "quarters"),
			row("Jam the Pursuit Channel", "−6 Pressure", 3, {"pressure_relief":6.0})]
		"unstable_wormhole": return [
			row("Recover Displaced Cargo", "+8–12 Salvage", 3, {"salvage_range":[8,12]}),
			row("Tap Exotic Energy", "+12 Energy next battle", 3, {"next_battle":{"energy":12}})]
	return []

# Modern invasion rewards use existing transaction types; historical catalogues stay intact.
static func invasion_definitions(id: String) -> Array:
	var rows := definitions(id)
	match id:
		"mining_operation":
			rows[3] = row("Industrial Fabrication", "+12 Materials next battle", 4, {"next_battle":{"materials":12}}, "synthesizer")
		"research_station":
			rows[1] = row("Shield Research", "+8 Shields next space battle", 3, {"next_battle":{"shields":8}})
		"spatial_anomaly":
			rows[3] = row("Exotic Resonance", "+3 EMP Pulse charge next battle", 3, {"next_battle":{"emp_pulse_charge":3}})
		"distress_signal":
			rows[2] = row("Rescue Medical Personnel", "Repair 6 Hull", 3, {"hull":6})
		"derelict_starship":
			rows[1] = row("Recover Shield Generator", "+10 Shields next space battle", 4, {"next_battle":{"shields":10}})
			rows[2] = row("Recover Hull Plating", "Repair 8 Hull", 4, {"hull":8})
		"radiation_nebula":
			rows[1] = row("Absorb Radiation", "Sacrifice 4 Hull · +18 Energy next battle", 3, {"hull":-4,"next_battle":{"energy":18}})
			rows[2] = row("Shielded Harvest", "+12 Energy next battle", 4, {"next_battle":{"energy":12}}, "reactor")
		"quarantined_colony":
			rows[2] = row("Medical Assistance", "Repair 8 Hull", 4, {"hull":8})
			rows.append(row("Emergency Reinforcements", "+12 Crew next battle", 3, {"next_battle":{"crew":12}}))
		"unstable_wormhole":
			rows[1] = row("Fold Space", "+50% map travel speed · 45 distance units", 3, {"fuel":45.0})
	match id:
		"research_station", "sensor_relay", "ancient_navigation_array":
			rows.append(row("Recover Disruption Emitter", "+1 Disruption Pulse · Slow hostile ships by 40% for 12 strategic seconds", 4, {"pulse":"disruption"}))
		"derelict_starship", "pirate_debris_field", "raider_cache":
			rows.append(row("Recover Ion Emitter", "+1 Ion Pulse · Immobilize a selected hostile ship for 10 strategic seconds", 4, {"pulse":"ion"}))
	return rows

static func production(category: String, amount: int, battles: int) -> Dictionary:
	return {"production":{"category":category,"amount":amount,"battles":battles}}

static func row(title: String, description: String, seconds: int, reward: Dictionary, requirement: String = "", salvage_cost: int = 0) -> Dictionary:
	var approach := Approach.new()
	approach.title = title
	approach.requirement = requirement
	approach.salvage_cost = salvage_cost
	approach.minimum_production = 3
	approach.success_chance = 1.0
	approach.success = Outcome.new()
	approach.success.blurb = description
	approach.success.hull = int(reward.get("hull",0))
	# A neutral failure resource preserves existing Resource consumers while the
	# Defense transaction never rolls a success/failure outcome.
	approach.failure = Outcome.new()
	approach.set_meta("strategic_reward",reward.duplicate(true))
	approach.set_meta("strategic_seconds",seconds)
	approach.set_meta("strategic_description",description)
	return {"approach":approach,"description":description,"seconds":seconds,"reward":reward}
