extends RefCounted

const Catalog = preload("res://scripts/expedition/faction_catalog.gd")
const CardLibrary = preload("res://scripts/cards/card_library.gd")
const FACTIONS := {
	"iron_directorate": ["siege_warfare", "armored_counterfire", "industrial_supremacy"],
	"axiom_collective": ["systems_sabotage", "precision_warfare", "predictive_intelligence"],
	"hollow_choir": ["adaptive_regeneration", "predatory_assault", "parasitic_consumption"],
	"scavenger_clans": ["resource_theft", "explosive_assault", "salvage_economy"],
}
const PASSIVES := {
	"counterfire": ["Counterfire Protocol", "First damaging trap retaliation deals %d additional damage.", 3, "trap"],
	"production_dividend": ["War Industry", "First successful production increase grants %d Materials.", 4, "production"],
	"system_shock": ["Network Interference", "First enemy production reduction deals %d additional damage.", 3, "sabotage"],
	"signal_analysis": ["Predictive Analysis", "First successful scan grants %d Energy.", 4, "energy"],
	"adaptive_tissue": ["Adaptive Tissue", "First surviving hit below half Hull repairs %d Hull.", 5, "repair"],
	"predatory_instinct": ["Predatory Instinct", "First direct Hull attack deals %d additional damage.", 3, "pierce"],
	"boarding_supplies": ["Plunder", "First successful theft grants %d Crew.", 3, "crew"],
	"opening_volley": ["Improvised Ordnance", "First damaging card deals %d additional damage.", 3, "attack"],
}
## Deck stages contain base card resource filenames, without their extension.
## Keys remain independent of displayed names and do not restrict player acquisition.
const DEFINITIONS := {
	"siege_warfare": {
		"name": "Siege Warfare", "description": "Strips Shields and builds Materials reserves for heavy ordnance.",
		"families": ["materials", "energy"], "effects": ["damage", "shield_damage", "hull_damage"],
		"tactics": {"damage": 1.18, "production": 1.08},
		"stages": {2: ["76_relentless_barrage", "47_siege_charges"], 3: ["30_siege_driver", "32_antimatter_lance"],
			4: ["149_retaliation_salvo"], 5: ["109_siege_assembly", "85_siege_lance"]},
		"passives": ["production_dividend", "opening_volley"],
	},
	"armored_counterfire": {
		"name": "Armored Counterfire", "description": "Turns Shield preparation and retaliation traps into counteroffensives.",
		"families": ["materials", "energy"], "effects": ["trap", "shields", "damage"],
		"tactics": {"damage": 1.13, "shields": 1.08},
		"stages": {2: ["151_reactive_plating", "77_reactive_armor"], 3: ["79_shield_capacitor", "105_shield_boarding"],
			4: ["149_retaliation_salvo", "156_shield_reflection"], 5: ["87_fortress_protocol", "85_siege_lance"]},
		"passives": ["counterfire", "opening_volley"],
	},
	"industrial_supremacy": {
		"name": "Industrial Supremacy", "description": "Expands fabrication and converts its output into sustained siege pressure.",
		"families": ["materials", "energy"], "effects": ["synthesizer", "materials", "damage"],
		"tactics": {"production": 1.20, "damage": 1.12},
		"stages": {2: ["90_reactive_foundry", "78_industrial_repurposing"], 3: ["93_automated_assembly_line", "89_industrial_conversion", "30_siege_driver"],
			4: ["154_reclamation_matrix"], 5: ["107_industrial_supremacy", "109_siege_assembly"]},
		"passives": ["production_dividend", "counterfire"],
	},
	"systems_sabotage": {
		"name": "Systems Sabotage", "description": "Disrupts enemy production and exploits weakened combat systems.",
		"families": ["energy", "crew"], "effects": ["enemy_reactor", "enemy_quarters", "enemy_synthesizer"],
		"tactics": {"disruption": 1.23, "damage": 1.08},
		"stages": {2: ["146_field_scrambler", "19_system_disruption"], 3: ["71_reactor_interference", "73_personnel_disruption"],
			4: ["99_ion_interdictor", "171_supply_embargo"], 5: ["113_total_infiltration", "111_overload_sequence"]},
		"passives": ["system_shock", "opening_volley"],
	},
	"precision_warfare": {
		"name": "Precision Warfare", "description": "Combines Shield stripping, penetration and attacks on exposed Hull.",
		"families": ["energy", "crew"], "effects": ["shield_damage", "hull_damage", "damage"],
		"tactics": {"damage": 1.22},
		"stages": {2: ["21_phase_lance", "17_shield_breachers"], 3: ["95_execution_beam", "29_polaron_burst"],
			4: ["150_pursuit_fire", "168_shield_frequency_scan"], 5: ["111_overload_sequence", "88_reactor_gambit"]},
		"passives": ["predatory_instinct", "opening_volley"],
	},
	"predictive_intelligence": {
		"name": "Predictive Intelligence", "description": "Scans for targets, then disrupts known cards and taxes opposing reserves.",
		"families": ["energy", "crew"], "effects": ["scan", "jam", "replace"],
		"tactics": {"disruption": 1.26, "damage": 1.09},
		"stages": {2: ["168_shield_frequency_scan", "169_signal_intercept"], 3: ["102_deep_cover", "170_communications_jam"],
			4: ["172_electronic_infiltration", "158_counterintelligence"], 5: ["113_total_infiltration", "111_overload_sequence"]},
		"passives": ["signal_analysis", "system_shock"],
	},
	"adaptive_regeneration": {
		"name": "Adaptive Regeneration", "description": "Recovers from serious damage and uses the breathing room to strike back.",
		"families": ["crew", "materials"], "effects": ["hull", "damage", "trap"],
		"tactics": {"hull": 1.08, "damage": 1.19},
		"stages": {2: ["46_structural_reclamation", "148_contingency_reserve"], 3: ["35_damage_control", "91_emergency_fabrication"],
			4: ["153_salvage_crew", "150_pursuit_fire"], 5: ["87_fortress_protocol", "109_siege_assembly"]},
		"passives": ["adaptive_tissue", "opening_volley"],
	},
	"predatory_assault": {
		"name": "Predatory Assault", "description": "Sacrifices reserves for penetrating damage and attacks weakened targets.",
		"families": ["crew", "materials"], "effects": ["hull_damage", "damage", "sacrifice_hull"],
		"tactics": {"damage": 1.24, "hull": 0.94},
		"stages": {2: ["28_breach_charge", "50_demolition_crew"], 3: ["95_execution_beam", "32_antimatter_lance"],
			4: ["150_pursuit_fire", "161_assault_preparation"], 5: ["111_overload_sequence", "85_siege_lance"]},
		"passives": ["predatory_instinct", "adaptive_tissue"],
	},
	"parasitic_consumption": {
		"name": "Parasitic Consumption", "description": "Steals reserves and cannibalizes them to sustain attacks and repair.",
		"families": ["crew", "materials"], "effects": ["steal_crew", "steal_materials", "hull"],
		"tactics": {"disruption": 1.16, "damage": 1.15},
		"stages": {2: ["49_salvage_cannibalization", "24_crew_capture"], 3: ["83_boarding_raid", "82_power_siphon"],
			4: ["157_double_agent", "153_salvage_crew"], 5: ["113_total_infiltration", "86_salvage_blitz"]},
		"passives": ["boarding_supplies", "adaptive_tissue"],
	},
	"resource_theft": {
		"name": "Resource Theft", "description": "Boards opposing ships and uses stolen resources to press the attack.",
		"families": ["crew", "materials"], "effects": ["steal_crew", "steal_materials", "steal_energy", "damage"],
		"tactics": {"disruption": 1.18, "damage": 1.15},
		"stages": {2: ["23_cargo_raid", "63_boarding_specialists"], 3: ["83_boarding_raid", "82_power_siphon"],
			4: ["157_double_agent", "169_signal_intercept"], 5: ["113_total_infiltration", "86_salvage_blitz"]},
		"passives": ["boarding_supplies", "opening_volley"],
	},
	"explosive_assault": {
		"name": "Explosive Assault", "description": "Arms aggressive traps and trades safety for heavy weapons fire.",
		"families": ["materials", "energy"], "effects": ["damage", "shield_damage", "trap"],
		"tactics": {"damage": 1.23, "hull": 0.96},
		"stages": {2: ["42_overloaded_warhead", "47_siege_charges"], 3: ["30_siege_driver", "38_cataclysm_protocol"],
			4: ["149_retaliation_salvo", "161_assault_preparation"], 5: ["85_siege_lance", "111_overload_sequence"]},
		"passives": ["opening_volley", "counterfire"],
	},
	"salvage_economy": {
		"name": "Salvage Economy", "description": "Reclaims and converts reserves to finance expensive ordnance.",
		"families": ["materials", "crew"], "effects": ["materials", "synthesizer", "damage"],
		"tactics": {"production": 1.12, "damage": 1.18},
		"stages": {2: ["36_salvage_strike", "78_industrial_repurposing"], 3: ["89_industrial_conversion", "30_siege_driver"],
			4: ["154_reclamation_matrix", "165_industrial_requisition"], 5: ["86_salvage_blitz", "109_siege_assembly"]},
		"passives": ["production_dividend", "opening_volley"],
	},
}


static func select(seed: int) -> Dictionary:
	var result := {}
	var rng := RandomNumberGenerator.new()
	for faction in FACTIONS:
		rng.seed = hash("enemy-doctrine/%d/%s" % [seed, faction])
		var choices: Array = FACTIONS[faction]
		result[faction] = choices[rng.randi_range(0, choices.size() - 1)]
	return result


static func valid_selection(selection: Variant) -> bool:
	if not selection is Dictionary or selection.size() != FACTIONS.size():
		return false
	for faction in FACTIONS:
		if not selection.get(faction) in FACTIONS[faction]:
			return false
	return true


static func faction_for(ship: Resource, fallback: String) -> String:
	for faction in Catalog.DEFAULTS:
		if ship == faction.mothership or ship in Catalog.roster(faction) + faction.elite_roster + faction.defense_elite_roster:
			return faction.id
	return fallback


static func card_catalog() -> Dictionary:
	var cards := {}
	for card in CardLibrary.CARDS + CardLibrary.SYNERGY_CARDS + [preload("res://cards/enemy/iron_counterbattery.tres")]:
		cards[card.identity_key()] = card
	return cards
