extends RefCounted

# RESPONSIBILITY: List the Inspector-editable card resources.
# DOES NOT: Apply effects or manage a hand.
# EXTEND: Run tools/validate_cards.gd after registering definitions; no runtime validation needed.
const BASE_CARDS = [
	preload("res://cards/01_shield_plating.tres"),
	preload("res://cards/02_shield_array.tres"),
	preload("res://cards/03_hull_patch.tres"),
	preload("res://cards/04_synthesizer_upgrade.tres"),
	preload("res://cards/05_structural_reinforcement.tres"),
	preload("res://cards/06_shield_disruptor.tres"),
	preload("res://cards/07_hull_overhaul.tres"),
	preload("res://cards/08_energy_cell.tres"),
	preload("res://cards/09_hull_nanobots.tres"),
	preload("res://cards/10_shield_recharge.tres"),
	preload("res://cards/11_reactor_upgrade.tres"),
	preload("res://cards/12_laser_burst.tres"),
	preload("res://cards/13_plasma_strike.tres"),
	preload("res://cards/14_energy_surge.tres"),
	preload("res://cards/15_boarding_party.tres"),
	preload("res://cards/16_missile_team.tres"),
	preload("res://cards/17_shield_breachers.tres"),
	preload("res://cards/18_quarters_upgrade.tres"),
	preload("res://cards/19_system_disruption.tres"),
	preload("res://cards/20_torpedo_salvo.tres"),
	preload("res://cards/21_phase_lance.tres"),
	preload("res://cards/22_energy_siphon.tres"),
	preload("res://cards/23_cargo_raid.tres"),
	preload("res://cards/24_crew_capture.tres"),
	preload("res://cards/25_emp_pulse.tres"),
	preload("res://cards/26_shield_exchange.tres"),
	preload("res://cards/27_missile_barrage.tres"),
	preload("res://cards/28_breach_charge.tres"),
	preload("res://cards/29_polaron_burst.tres"),
	preload("res://cards/30_siege_driver.tres"),
	preload("res://cards/31_emergency_refit.tres"),
	preload("res://cards/32_antimatter_lance.tres"),
	preload("res://cards/33_omega_overcharge.tres"),
	preload("res://cards/34_sabotage_commandos.tres"),
	preload("res://cards/35_damage_control.tres"),
	preload("res://cards/36_salvage_strike.tres"),
	preload("res://cards/37_pulse_repeater.tres"),
	preload("res://cards/38_cataclysm_protocol.tres"),
	preload("res://cards/39_reactor_salvage.tres"),
	preload("res://cards/40_supply_diversion.tres"),
	preload("res://cards/41_shield_collapse.tres"),
	preload("res://cards/42_overloaded_warhead.tres"),
	preload("res://cards/43_emergency_reserves.tres"),
	preload("res://cards/44_desperate_conversion.tres"),
	preload("res://cards/45_emergency_bulkheads.tres"),
	preload("res://cards/46_structural_reclamation.tres"),
	preload("res://cards/47_siege_charges.tres"),
	preload("res://cards/48_industrial_sabotage.tres"),
	preload("res://cards/49_salvage_cannibalization.tres"),
	preload("res://cards/50_demolition_crew.tres"),
	preload("res://cards/51_reinforced_foundations.tres"),
	preload("res://cards/52_resource_seizure.tres"),
	preload("res://cards/53_capacitor_overload.tres"),
	preload("res://cards/54_power_grid_reroute.tres"),
	preload("res://cards/55_reactor_synchronization.tres"),
	preload("res://cards/56_phase_inverter.tres"),
	preload("res://cards/57_emergency_discharge.tres"),
	preload("res://cards/58_energy_equalizer.tres"),
	preload("res://cards/59_feedback_loop.tres"),
	preload("res://cards/60_auxiliary_power_link.tres"),
	preload("res://cards/61_tactical_assessment.tres"),
	preload("res://cards/62_emergency_medical_team.tres"),
	preload("res://cards/63_boarding_specialists.tres"),
	preload("res://cards/64_personnel_exchange.tres"),
	preload("res://cards/65_scientific_breakthrough.tres"),
	preload("res://cards/66_damage_control_teams.tres"),
	preload("res://cards/67_sabotage_operation.tres"),
	preload("res://cards/68_coordinated_assault.tres"),
	preload("res://cards/69_industrial_interference.tres"),
	preload("res://cards/70_fabrication_strike.tres"),
	preload("res://cards/71_reactor_interference.tres"),
	preload("res://cards/72_core_destabilization.tres"),
	preload("res://cards/73_personnel_disruption.tres"),
	preload("res://cards/74_command_infiltration.tres"),
	preload("res://cards/75_adaptive_command.tres"),
	preload("res://cards/76_relentless_barrage.tres"),
	preload("res://cards/77_reactive_armor.tres"),
	preload("res://cards/78_industrial_repurposing.tres"),
	preload("res://cards/79_shield_capacitor.tres"),
	preload("res://cards/80_boarding_operations.tres"),
]

# Prototype cards are awarded through victory and the outpost.
const PROTOTYPES = [
	preload("res://cards/81_emergency_refit_mkii.tres"),
	preload("res://cards/82_power_siphon.tres"),
	preload("res://cards/83_boarding_raid.tres"),
	preload("res://cards/84_fortified_reactor.tres"),
	preload("res://cards/85_siege_lance.tres"),
	preload("res://cards/86_salvage_blitz.tres"),
	preload("res://cards/87_fortress_protocol.tres"),
	preload("res://cards/88_reactor_gambit.tres"),
]

const SYNERGY_CARDS = [
	preload("res://cards/89_industrial_conversion.tres"),
	preload("res://cards/90_reactive_foundry.tres"),
	preload("res://cards/91_emergency_fabrication.tres"),
	preload("res://cards/92_kinetic_reclamation.tres"),
	preload("res://cards/93_automated_assembly_line.tres"),
	preload("res://cards/94_supply_chain_relay.tres"),
	preload("res://cards/95_execution_beam.tres"),
	preload("res://cards/96_shield_dividend.tres"),
	preload("res://cards/97_capacitor_transfer.tres"),
	preload("res://cards/98_reactor_cascade.tres"),
	preload("res://cards/99_ion_interdictor.tres"),
	preload("res://cards/100_reserve_equalizer.tres"),
	preload("res://cards/101_precision_boarding.tres"),
	preload("res://cards/102_deep_cover.tres"),
	preload("res://cards/103_recovery_specialists.tres"),
	preload("res://cards/104_logistics_officers.tres"),
	preload("res://cards/105_shield_boarding.tres"),
	preload("res://cards/106_counterintelligence_cell.tres"),
	preload("res://cards/107_industrial_supremacy.tres"),
	preload("res://cards/108_bastion_foundry.tres"),
	preload("res://cards/109_siege_assembly.tres"),
	preload("res://cards/110_aegis_protocol.tres"),
	preload("res://cards/111_overload_sequence.tres"),
	preload("res://cards/112_tri_vector_reactor.tres"),
	preload("res://cards/113_total_infiltration.tres"),
	preload("res://cards/114_fleet_quartermaster.tres"),
	preload("res://cards/115_last_stand_command.tres"),
]

# New Tier I starter specializations; keep legacy base/enemy pools unchanged.
const STARTER_CARDS = [
	preload("res://cards/116_adaptive_maneuver.tres"),
	preload("res://cards/117_tactical_resupply.tres"),
	preload("res://cards/118_crossfeed.tres"),
	preload("res://cards/119_flanking_strike.tres"),
	preload("res://cards/120_assault_orders.tres"),
	preload("res://cards/121_capacitor_breach.tres"),
	preload("res://cards/122_damage_control_drill.tres"),
	preload("res://cards/123_armor_conversion.tres"),
	preload("res://cards/124_fortress_salvo.tres"),
	preload("res://cards/125_fabrication_orders.tres"),
	preload("res://cards/126_kinetic_salvage.tres"),
	preload("res://cards/127_production_dividend.tres"),
	preload("res://cards/128_shield_relay.tres"),
	preload("res://cards/129_shield_discharge.tres"),
	preload("res://cards/130_shield_dividend_array.tres"),
	preload("res://cards/131_infiltration_strike.tres"),
	preload("res://cards/132_supply_intercept.tres"),
	preload("res://cards/133_targeted_infiltration.tres"),
]

# Historical expeditions keep the exact pre-specialization pool and slot order.
const STARTER_LEGACY = {
	"res://cards/116_adaptive_maneuver.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/117_tactical_resupply.tres": preload("res://cards/40_supply_diversion.tres"),
	"res://cards/118_crossfeed.tres": preload("res://cards/36_salvage_strike.tres"),
	"res://cards/119_flanking_strike.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/120_assault_orders.tres": preload("res://cards/40_supply_diversion.tres"),
	"res://cards/121_capacitor_breach.tres": preload("res://cards/41_shield_collapse.tres"),
	"res://cards/122_damage_control_drill.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/123_armor_conversion.tres": preload("res://cards/36_salvage_strike.tres"),
	"res://cards/124_fortress_salvo.tres": preload("res://cards/42_overloaded_warhead.tres"),
	"res://cards/125_fabrication_orders.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/126_kinetic_salvage.tres": preload("res://cards/36_salvage_strike.tres"),
	"res://cards/127_production_dividend.tres": preload("res://cards/24_crew_capture.tres"),
	"res://cards/128_shield_relay.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/129_shield_discharge.tres": preload("res://cards/41_shield_collapse.tres"),
	"res://cards/130_shield_dividend_array.tres": preload("res://cards/36_salvage_strike.tres"),
	"res://cards/131_infiltration_strike.tres": preload("res://cards/15_boarding_party.tres"),
	"res://cards/132_supply_intercept.tres": preload("res://cards/40_supply_diversion.tres"),
	"res://cards/133_targeted_infiltration.tres": preload("res://cards/19_system_disruption.tres"),
}

# Phase 2A cards are registered for upgrades and saved identities. Existing reward
# and enemy draw pools remain unchanged. Preserve exact prior slot identities.
const PERSISTENT_STARTER_LEGACY = {
	"res://cards/134_emergency_orders.tres": preload("res://cards/16_missile_team.tres"),
	"res://cards/135_contingency_screen.tres": preload("res://cards/05_structural_reinforcement.tres"),
	"res://cards/136_target_lock.tres": preload("res://cards/16_missile_team.tres"),
	"res://cards/137_flanking_orders.tres": preload("res://cards/26_shield_exchange.tres"),
	"res://cards/138_incendiary_breach.tres": preload("res://cards/23_cargo_raid.tres"),
	"res://cards/139_armored_systems.tres": preload("res://cards/44_desperate_conversion.tres"),
	"res://cards/140_revenge_shot.tres": preload("res://cards/12_laser_burst.tres"),
	"res://cards/141_mass_production.tres": preload("res://cards/40_supply_diversion.tres"),
	"res://cards/142_automated_turret.tres": preload("res://cards/42_overloaded_warhead.tres"),
	"res://cards/143_field_recalibration.tres": preload("res://cards/05_structural_reinforcement.tres"),
	"res://cards/144_capacitor_routing.tres": preload("res://cards/40_supply_diversion.tres"),
	"res://cards/145_reactor_blackout.tres": preload("res://cards/23_cargo_raid.tres"),
	"res://cards/146_field_scrambler.tres": preload("res://cards/17_shield_breachers.tres"),
}

const PERSISTENT_STARTER_CARDS = [
	preload("res://cards/134_emergency_orders.tres"),
	preload("res://cards/135_contingency_screen.tres"),
	preload("res://cards/136_target_lock.tres"),
	preload("res://cards/137_flanking_orders.tres"),
	preload("res://cards/138_incendiary_breach.tres"),
	preload("res://cards/139_armored_systems.tres"),
	preload("res://cards/140_revenge_shot.tres"),
	preload("res://cards/141_mass_production.tres"),
	preload("res://cards/142_automated_turret.tres"),
	preload("res://cards/143_field_recalibration.tres"),
	preload("res://cards/144_capacitor_routing.tres"),
	preload("res://cards/145_reactor_blackout.tres"),
	preload("res://cards/146_field_scrambler.tres"),
]

const TRAP_CARDS = [
	preload("res://cards/147_threat_response.tres"),
	preload("res://cards/148_contingency_reserve.tres"),
	preload("res://cards/149_retaliation_salvo.tres"),
	preload("res://cards/150_pursuit_fire.tres"),
	preload("res://cards/151_reactive_plating.tres"),
	preload("res://cards/152_emergency_reserve.tres"),
	preload("res://cards/153_salvage_crew.tres"),
	preload("res://cards/154_reclamation_matrix.tres"),
	preload("res://cards/155_energy_absorption.tres"),
	preload("res://cards/156_shield_reflection.tres"),
	preload("res://cards/157_double_agent.tres"),
	preload("res://cards/158_counterintelligence.tres"),
]
const TRAP_STARTER_LEGACY = {
	"res://cards/147_threat_response.tres": preload("res://cards/02_shield_array.tres"),
	"res://cards/148_contingency_reserve.tres": preload("res://cards/09_hull_nanobots.tres"),
	"res://cards/149_retaliation_salvo.tres": preload("res://cards/01_shield_plating.tres"),
	"res://cards/150_pursuit_fire.tres": preload("res://cards/09_hull_nanobots.tres"),
	"res://cards/151_reactive_plating.tres": preload("res://cards/02_shield_array.tres"),
	"res://cards/152_emergency_reserve.tres": preload("res://cards/16_missile_team.tres"),
	"res://cards/153_salvage_crew.tres": preload("res://cards/16_missile_team.tres"),
	"res://cards/154_reclamation_matrix.tres": preload("res://cards/02_shield_array.tres"),
	"res://cards/155_energy_absorption.tres": preload("res://cards/02_shield_array.tres"),
	"res://cards/156_shield_reflection.tres": preload("res://cards/09_hull_nanobots.tres"),
	"res://cards/157_double_agent.tres": preload("res://cards/16_missile_team.tres"),
	"res://cards/158_counterintelligence.tres": preload("res://cards/02_shield_array.tres"),
}

const TACTICAL_CARDS = [
	preload("res://cards/159_adaptive_planning.tres"),
	preload("res://cards/160_tactical_requisition.tres"),
	preload("res://cards/161_assault_preparation.tres"),
	preload("res://cards/162_weapons_requisition.tres"),
	preload("res://cards/163_damage_control_orders.tres"),
	preload("res://cards/164_defensive_mobilization.tres"),
	preload("res://cards/165_industrial_requisition.tres"),
	preload("res://cards/166_logistics_network.tres"),
	preload("res://cards/167_capacitor_routing.tres"),
	preload("res://cards/168_shield_frequency_scan.tres"),
	preload("res://cards/169_signal_intercept.tres"),
	preload("res://cards/170_communications_jam.tres"),
	preload("res://cards/171_supply_embargo.tres"),
	preload("res://cards/172_electronic_infiltration.tres"),
]
const TACTICAL_STARTER_LEGACY = {
	"res://cards/159_adaptive_planning.tres": preload("res://cards/23_cargo_raid.tres"),
	"res://cards/160_tactical_requisition.tres": preload("res://cards/13_plasma_strike.tres"),
	"res://cards/161_assault_preparation.tres": preload("res://cards/06_shield_disruptor.tres"),
	"res://cards/162_weapons_requisition.tres": preload("res://cards/13_plasma_strike.tres"),
	"res://cards/163_damage_control_orders.tres": preload("res://cards/05_structural_reinforcement.tres"),
	"res://cards/164_defensive_mobilization.tres": preload("res://cards/24_crew_capture.tres"),
	"res://cards/165_industrial_requisition.tres": preload("res://cards/05_structural_reinforcement.tres"),
	"res://cards/166_logistics_network.tres": preload("res://cards/23_cargo_raid.tres"),
	"res://cards/167_capacitor_routing.tres": preload("res://cards/13_plasma_strike.tres"),
	"res://cards/168_shield_frequency_scan.tres": preload("res://cards/23_cargo_raid.tres"),
	"res://cards/169_signal_intercept.tres": preload("res://cards/13_plasma_strike.tres"),
	"res://cards/170_communications_jam.tres": preload("res://cards/22_energy_siphon.tres"),
	"res://cards/171_supply_embargo.tres": preload("res://cards/01_shield_plating.tres"),
	"res://cards/172_electronic_infiltration.tres": preload("res://cards/44_desperate_conversion.tres"),
}

const REWARD_CARDS = BASE_CARDS + PROTOTYPES + SYNERGY_CARDS + STARTER_CARDS
# Registered for ownership, upgrade and battle checkpoints; starter-only, not rewards.
const REACTIVE_BASTION = preload("res://cards/experimental/reactive_bastion.tres")
const SHIP_EXCLUSIVE_CARDS = [
	REACTIVE_BASTION,
	preload("res://cards/experimental/last_stand.tres"),
	preload("res://cards/experimental/reactor_overload.tres"),
	preload("res://cards/experimental/hull_reclamation_revised.tres"),
	preload("res://cards/experimental/bulkhead_reconstruction.tres"),
]
const CARDS = REWARD_CARDS + PERSISTENT_STARTER_CARDS + TRAP_CARDS + TACTICAL_CARDS + SHIP_EXCLUSIVE_CARDS
# Original 40-Hull comparator; its 3-Hull Reclamation remains outside CARDS.
const TITANIA_HULL_TEST_CARDS = [
	preload("res://cards/experimental/reactor_overload.tres"),
	preload("res://cards/experimental/hull_reclamation.tres"),
	preload("res://cards/experimental/bulkhead_reconstruction.tres"),
]
# Orbiting Hull is not commandable formation Health. Substitute the corresponding
# normal Titania cards for ground support at the existing pool boundary.
const TITANIA_HULL_GROUND_EQUIVALENTS = {
	"res://cards/experimental/reactor_overload.tres": REACTIVE_BASTION,
	"res://cards/experimental/hull_reclamation.tres": preload("res://cards/135_contingency_screen.tres"),
	"res://cards/experimental/hull_reclamation_revised.tres": preload("res://cards/135_contingency_screen.tres"),
	"res://cards/experimental/bulkhead_reconstruction.tres": preload("res://cards/164_defensive_mobilization.tres"),
}


## Add a reaction matching the strongest public family preference. Work on
## a detached pool to preserve frozen enemy profiles and custom resources.
static func enemy_trap_pool(pool: Array, profile: Resource) -> Array[Resource]:
	var result: Array[Resource] = []
	result.assign(pool)
	var favored := "materials"
	for family in ["energy", "crew"]:
		if profile.card_family_weights.get(family, 1.0) > profile.card_family_weights.get(favored, 1.0):
			favored = family
	var trap: Resource = {"materials": TRAP_CARDS[4], "energy": TRAP_CARDS[3], "crew": TRAP_CARDS[10]}[favored]
	if trap not in result:
		for i in result.size():
			var held: Resource = result[i]
			if held in BASE_CARDS and held.tier == 1 and held.family == trap.family and held != profile.signature_card:
				result[i] = trap
				return result
		result.append(trap)
	return result
