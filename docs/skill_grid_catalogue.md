# Expedition Skill Grid catalogue

This catalogue is generated from the game with `tools/skill_grid_catalogue.gd`. Each connection is bidirectional. Starts are free. Every other row costs 1 SP and grants one card upgrade entitlement in addition to its listed effect.

## Thunderbolt · Weapons Engineering

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `thunderbolt/start` | Weapons Engineering | Free starting position | `energy` |
| `thunderbolt/energy` | +2 Starting Energy | +2 Starting Energy | `start`, `tactical_assessment`, `crew`, `shields` |
| `thunderbolt/tactical_assessment` | Tactical Assessment | Own Tier 1 card · `res://cards/61_tactical_assessment.tres` | `energy`, `coordinated_assault` |
| `thunderbolt/crew` | +2 Starting Crew | +2 Starting Crew | `energy`, `reactive_payload` |
| `thunderbolt/shields` | +3 Starting Shields | +3 Starting Shields | `energy`, `hull_capacity` |
| `thunderbolt/coordinated_assault` | Coordinated Assault | Own Tier 1 card · `res://cards/68_coordinated_assault.tres` | `tactical_assessment`, `execution_beam` |
| `thunderbolt/reactive_payload` | Reactive Payload | Your damaging trap retaliations deal +2 damage. | `crew`, `rapid_deployment`, `hull_capacity` |
| `thunderbolt/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `shields`, `materials`, `reactive_payload` |
| `thunderbolt/execution_beam` | Execution Beam | Own Tier 2 card · `res://cards/95_execution_beam.tres` | `coordinated_assault`, `ion_interdictor` |
| `thunderbolt/rapid_deployment` | Rapid Deployment | Your first armed trap costs one fewer resource. | `reactive_payload`, `shield_boarding` |
| `thunderbolt/materials` | +2 Starting Materials | +2 Starting Materials | `hull_capacity`, `reactor`, `ion_interdictor` |
| `thunderbolt/ion_interdictor` | Ion Interdictor | Own Tier 2 card · `res://cards/99_ion_interdictor.tres` | `execution_beam`, `opening_volley`, `materials` |
| `thunderbolt/shield_boarding` | Shield Boarding | Own Tier 2 card · `res://cards/105_shield_boarding.tres` | `rapid_deployment`, `sabotage_commandos`, `reactor` |
| `thunderbolt/reactor` | +1 Starting Reactor | +1 Starting Reactor | `materials`, `shield_breach`, `shield_boarding` |
| `thunderbolt/opening_volley` | Opening Volley | Your first qualifying damaging card deals +2 damage. | `ion_interdictor`, `overload_sequence` |
| `thunderbolt/sabotage_commandos` | Sabotage Commandos | Own Tier 2 card · `res://cards/34_sabotage_commandos.tres` | `shield_boarding`, `siege_lance` |
| `thunderbolt/shield_breach` | Shield Breach | Your first enemy Shield break grants +3 Energy. | `reactor`, `combat_screens`, `overload_sequence` |
| `thunderbolt/overload_sequence` | Overload Sequence | Own Tier 3 card · `res://cards/111_overload_sequence.tres` | `opening_volley`, `shield_breach` |
| `thunderbolt/siege_lance` | Siege Lance | Own Tier 3 card · `res://cards/85_siege_lance.tres` | `sabotage_commandos` |
| `thunderbolt/combat_screens` | Combat Screens | +6 Starting Shields | `shield_breach` |

## Titania · Structural Engineering

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `titania/start` | Structural Engineering | Free starting position | `hull_capacity` |
| `titania/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `start`, `shields`, `reactive_foundry`, `materials` |
| `titania/shields` | +2 Starting Shields | +2 Starting Shields | `hull_capacity`, `impact_dampening` |
| `titania/reactive_foundry` | Reactive Foundry | Own Tier 2 card · `res://cards/90_reactive_foundry.tres` | `hull_capacity`, `crew` |
| `titania/materials` | +2 Starting Materials | +2 Starting Materials | `hull_capacity`, `energy`, `impact_dampening` |
| `titania/impact_dampening` | Impact Dampening | Prevent up to 2 Hull damage from the first incoming Hull hit. | `shields`, `recovery_specialists`, `materials` |
| `titania/crew` | +2 Starting Crew | +2 Starting Crew | `reactive_foundry`, `repair_efficiency` |
| `titania/energy` | +2 Starting Energy | +2 Starting Energy | `materials`, `hull_capacity_2`, `recovery_specialists` |
| `titania/recovery_specialists` | Recovery Specialists | Own Tier 2 card · `res://cards/103_recovery_specialists.tres` | `impact_dampening`, `heavy_armor`, `energy` |
| `titania/repair_efficiency` | Repair Efficiency | Your first successful combat Hull repair restores up to 3 extra Hull. | `crew`, `emergency_fabrication`, `hull_capacity_2` |
| `titania/hull_capacity_2` | +3 Maximum Hull | +3 Maximum Hull | `energy`, `reactive_recovery`, `repair_efficiency` |
| `titania/heavy_armor` | Heavy Armor | +6 Maximum Hull | `recovery_specialists`, `last_stand` |
| `titania/emergency_fabrication` | Emergency Fabrication | Own Tier 2 card · `res://cards/91_emergency_fabrication.tres` | `repair_efficiency`, `bastion_foundry` |
| `titania/reactive_recovery` | Reactive Recovery | Your first triggered trap repairs up to 3 Hull. | `hull_capacity_2`, `shields_2` |
| `titania/last_stand` | Last Stand | The first drop below half Hull grants +5 Shields. | `heavy_armor`, `fortress_protocol` |
| `titania/bastion_foundry` | Bastion Foundry | Own Tier 3 card · `res://cards/108_bastion_foundry.tres` | `emergency_fabrication`, `last_stand_command`, `shields_2` |
| `titania/shields_2` | +2 Starting Shields | +2 Starting Shields | `reactive_recovery`, `engineering_bay`, `bastion_foundry` |
| `titania/fortress_protocol` | Fortress Protocol | Own Tier 3 card · `res://cards/87_fortress_protocol.tres` | `last_stand` |
| `titania/last_stand_command` | Last Stand Command | Own Tier 3 card · `res://cards/115_last_stand_command.tres` | `bastion_foundry` |
| `titania/engineering_bay` | Engineering Bay | +1 Starting Synthesizer | `shields_2` |

## Ganymede · Industrial Engineering

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `ganymede/start` | Industrial Engineering | Free starting position | `materials` |
| `ganymede/materials` | +2 Starting Materials | +2 Starting Materials | `start`, `reinforced_foundations`, `crew`, `hull_capacity` |
| `ganymede/reinforced_foundations` | Reinforced Foundations | Own Tier 2 card · `res://cards/51_reinforced_foundations.tres` | `materials`, `energy` |
| `ganymede/crew` | +2 Starting Crew | +2 Starting Crew | `materials`, `industrial_sabotage` |
| `ganymede/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `materials`, `industrial_reserve`, `energy` |
| `ganymede/energy` | +2 Starting Energy | +2 Starting Energy | `reinforced_foundations`, `automated_assembly_line`, `hull_capacity` |
| `ganymede/industrial_sabotage` | Industrial Sabotage | Own Tier 2 card · `res://cards/48_industrial_sabotage.tres` | `crew`, `production_dividend`, `industrial_reserve` |
| `ganymede/industrial_reserve` | Industrial Reserve | Your first Systems card played grants +3 Materials. | `hull_capacity`, `shields`, `industrial_sabotage` |
| `ganymede/automated_assembly_line` | Automated Assembly Line | Own Tier 2 card · `res://cards/93_automated_assembly_line.tres` | `energy`, `kinetic_reclamation` |
| `ganymede/production_dividend` | Production Dividend | Your first successful production increase grants +3 Materials. | `industrial_sabotage`, `materials_2` |
| `ganymede/shields` | +2 Starting Shields | +2 Starting Shields | `industrial_reserve`, `advanced_fabricator` |
| `ganymede/kinetic_reclamation` | Kinetic Reclamation | Own Tier 2 card · `res://cards/92_kinetic_reclamation.tres` | `automated_assembly_line`, `battlefield_recovery` |
| `ganymede/materials_2` | +2 Starting Materials | +2 Starting Materials | `production_dividend`, `salvage_specialist` |
| `ganymede/advanced_fabricator` | Advanced Fabricator | +1 Starting Synthesizer | `shields`, `expanded_workforce`, `battlefield_recovery` |
| `ganymede/battlefield_recovery` | Battlefield Recovery | Your first triggered trap grants +3 Materials. | `kinetic_reclamation`, `industrial_supremacy`, `advanced_fabricator` |
| `ganymede/salvage_specialist` | Salvage Specialist | Earn +3 Salvage after a conventional victory. | `materials_2`, `siege_assembly`, `expanded_workforce` |
| `ganymede/expanded_workforce` | Expanded Workforce | +1 Starting Quarters | `advanced_fabricator`, `salvage_blitz`, `salvage_specialist` |
| `ganymede/industrial_supremacy` | Industrial Supremacy | Own Tier 3 card · `res://cards/107_industrial_supremacy.tres` | `battlefield_recovery` |
| `ganymede/siege_assembly` | Siege Assembly | Own Tier 3 card · `res://cards/109_siege_assembly.tres` | `salvage_specialist` |
| `ganymede/salvage_blitz` | Salvage Blitz | Own Tier 3 card · `res://cards/86_salvage_blitz.tres` | `expanded_workforce` |

## Callisto · Energy Systems

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `callisto/start` | Energy Systems | Free starting position | `shields` |
| `callisto/shields` | +3 Starting Shields | +3 Starting Shields | `start`, `energy`, `shield_dividend`, `crew` |
| `callisto/energy` | +2 Starting Energy | +2 Starting Energy | `shields`, `energy_equalizer` |
| `callisto/shield_dividend` | Shield Dividend | Own Tier 2 card · `res://cards/96_shield_dividend.tres` | `shields`, `shield_amplification` |
| `callisto/crew` | +2 Starting Crew | +2 Starting Crew | `shields`, `materials` |
| `callisto/energy_equalizer` | Energy Equalizer | Own Tier 2 card · `res://cards/58_energy_equalizer.tres` | `energy`, `capacitor_transfer` |
| `callisto/shield_amplification` | Shield Amplification | Your first successful Shield restoration gains +3 Shields. | `shield_dividend`, `hull_capacity`, `materials` |
| `callisto/materials` | +2 Starting Materials | +2 Starting Materials | `crew`, `capacitor_absorption`, `shield_amplification`, `capacitor_transfer` |
| `callisto/capacitor_transfer` | Capacitor Transfer | Own Tier 2 card · `res://cards/97_capacitor_transfer.tres` | `energy_equalizer`, `auxiliary_power_link`, `materials` |
| `callisto/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `shield_amplification`, `reactor_cascade` |
| `callisto/capacitor_absorption` | Capacitor Absorption | The first enemy attack absorbed in part by Shields grants +3 Energy. | `materials`, `high_output_reactor`, `auxiliary_power_link` |
| `callisto/auxiliary_power_link` | Auxiliary Power Link | Own Tier 2 card · `res://cards/60_auxiliary_power_link.tres` | `capacitor_transfer`, `discharge_recovery`, `capacitor_absorption` |
| `callisto/reactor_cascade` | Reactor Cascade | Own Tier 2 card · `res://cards/98_reactor_cascade.tres` | `hull_capacity`, `shields_2`, `high_output_reactor` |
| `callisto/high_output_reactor` | High-output Reactor | +1 Starting Reactor | `capacitor_absorption`, `reactive_capacitors`, `reactor_cascade` |
| `callisto/discharge_recovery` | Discharge Recovery | Your first actual Shield sacrifice grants +2 Crew. | `auxiliary_power_link`, `aegis_protocol` |
| `callisto/shields_2` | +3 Starting Shields | +3 Starting Shields | `reactor_cascade`, `shield_generator` |
| `callisto/reactive_capacitors` | Reactive Capacitors | Your first triggered trap grants +3 Shields. | `high_output_reactor`, `reactor_gambit` |
| `callisto/aegis_protocol` | Aegis Protocol | Own Tier 3 card · `res://cards/110_aegis_protocol.tres` | `discharge_recovery` |
| `callisto/shield_generator` | Shield Generator | +6 Starting Shields | `shields_2` |
| `callisto/reactor_gambit` | Reactor Gambit | Own Tier 3 card · `res://cards/88_reactor_gambit.tres` | `reactive_capacitors` |

## Orion · Electronic Warfare

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `orion/start` | Electronic Warfare | Free starting position | `crew` |
| `orion/crew` | +2 Starting Crew | +2 Starting Crew | `start`, `boarding_specialists`, `energy`, `materials` |
| `orion/boarding_specialists` | Boarding Specialists | Own Tier 2 card · `res://cards/63_boarding_specialists.tres` | `crew`, `precision_boarding` |
| `orion/energy` | +2 Starting Energy | +2 Starting Energy | `crew`, `boarding_supplies` |
| `orion/materials` | +2 Starting Materials | +2 Starting Materials | `crew`, `hull_capacity`, `precision_boarding` |
| `orion/precision_boarding` | Precision Boarding | Own Tier 2 card · `res://cards/101_precision_boarding.tres` | `boarding_specialists`, `personnel_exchange`, `materials` |
| `orion/boarding_supplies` | Boarding Supplies | Your first successful enemy resource theft grants +2 Crew. | `energy`, `deep_cover`, `hull_capacity` |
| `orion/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `materials`, `signal_analysis`, `boarding_supplies` |
| `orion/personnel_exchange` | Personnel Exchange | Own Tier 2 card · `res://cards/64_personnel_exchange.tres` | `precision_boarding`, `phase_inverter` |
| `orion/deep_cover` | Deep Cover | Own Tier 2 card · `res://cards/102_deep_cover.tres` | `boarding_supplies`, `system_shock` |
| `orion/signal_analysis` | Signal Analysis | Your first successful Scan grants +2 Energy. | `hull_capacity`, `infiltration_teams`, `phase_inverter` |
| `orion/phase_inverter` | Phase Inverter | Own Tier 2 card · `res://cards/56_phase_inverter.tres` | `personnel_exchange`, `sabotage_operation`, `signal_analysis` |
| `orion/system_shock` | System Shock | Your first actual enemy production reduction deals 3 additional damage. | `deep_cover`, `counterintelligence_cell` |
| `orion/infiltration_teams` | Infiltration Teams | +1 Starting Quarters | `signal_analysis`, `shields` |
| `orion/sabotage_operation` | Sabotage Operation | Own Tier 2 card · `res://cards/67_sabotage_operation.tres` | `phase_inverter`, `total_infiltration` |
| `orion/counterintelligence_cell` | Counterintelligence Cell | Own Tier 2 card · `res://cards/106_counterintelligence_cell.tres` | `system_shock`, `interference_protocol` |
| `orion/shields` | +3 Starting Shields | +3 Starting Shields | `infiltration_teams`, `auxiliary_reactor`, `total_infiltration` |
| `orion/total_infiltration` | Total Infiltration | Own Tier 3 card · `res://cards/113_total_infiltration.tres` | `sabotage_operation`, `shields` |
| `orion/interference_protocol` | Interference Protocol | Your first successful Jam grants +3 Crew. | `counterintelligence_cell` |
| `orion/auxiliary_reactor` | Auxiliary Reactor | +1 Starting Reactor | `shields` |

## Endeavour · Fleet Command

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `endeavour/start` | Fleet Command | Free starting position | `materials` |
| `endeavour/materials` | +2 Starting Materials | +2 Starting Materials | `start`, `supply_chain_relay`, `energy`, `crew` |
| `endeavour/supply_chain_relay` | Supply Chain Relay | Own Tier 2 card · `res://cards/94_supply_chain_relay.tres` | `materials`, `reserve_equalizer` |
| `endeavour/energy` | +2 Starting Energy | +2 Starting Energy | `materials`, `adaptive_supplies`, `crew` |
| `endeavour/crew` | +2 Starting Crew | +2 Starting Crew | `materials`, `shields`, `energy` |
| `endeavour/reserve_equalizer` | Reserve Equalizer | Own Tier 2 card · `res://cards/100_reserve_equalizer.tres` | `supply_chain_relay`, `reactor_synchronization` |
| `endeavour/adaptive_supplies` | Adaptive Supplies | Your first successful additional hand replacement grants +2 Materials. | `energy`, `logistics_officers` |
| `endeavour/shields` | +3 Starting Shields | +3 Starting Shields | `crew`, `coordinated_action`, `reactor_synchronization` |
| `endeavour/reactor_synchronization` | Reactor Synchronization | Own Tier 2 card · `res://cards/55_reactor_synchronization.tres` | `reserve_equalizer`, `scientific_breakthrough`, `shields` |
| `endeavour/logistics_officers` | Logistics Officers | Own Tier 2 card · `res://cards/104_logistics_officers.tres` | `adaptive_supplies`, `reserve_recovery`, `coordinated_action` |
| `endeavour/coordinated_action` | Coordinated Action | Your first qualifying Play Again card grants +2 Crew. | `shields`, `power_management`, `logistics_officers` |
| `endeavour/scientific_breakthrough` | Scientific Breakthrough | Own Tier 2 card · `res://cards/65_scientific_breakthrough.tres` | `reactor_synchronization`, `resource_seizure` |
| `endeavour/reserve_recovery` | Reserve Recovery | Your first ordinary discard grants +2 of your lowest resource. | `logistics_officers`, `tactical_intelligence` |
| `endeavour/power_management` | Power Management | +1 Starting Reactor | `coordinated_action`, `hull_capacity`, `resource_seizure` |
| `endeavour/resource_seizure` | Resource Seizure | Own Tier 2 card · `res://cards/52_resource_seizure.tres` | `scientific_breakthrough`, `tri_vector_reactor`, `power_management` |
| `endeavour/tactical_intelligence` | Tactical Intelligence | Your first successful Seek grants +2 Energy. | `reserve_recovery`, `fleet_quartermaster` |
| `endeavour/hull_capacity` | +3 Maximum Hull | +3 Maximum Hull | `power_management`, `fleet_fabricator` |
| `endeavour/tri_vector_reactor` | Tri-Vector Reactor | Own Tier 3 card · `res://cards/112_tri_vector_reactor.tres` | `resource_seizure` |
| `endeavour/fleet_quartermaster` | Fleet Quartermaster | Own Tier 3 card · `res://cards/114_fleet_quartermaster.tres` | `tactical_intelligence` |
| `endeavour/fleet_fabricator` | Fleet Fabricator | +1 Starting Synthesizer | `hull_capacity` |

## Universal · Universal Engineering

| Node ID | Name | Primary effect | Connections in this discipline |
| --- | --- | --- | --- |
| `universal/start` | Universal Engineering | Free starting position | `U01`, `U08` |
| `universal/U01` | +2 Starting Energy | +2 Starting Energy | `start`, `U02`, `U08`, `U09` |
| `universal/U02` | +2 Starting Crew | +2 Starting Crew | `U01`, `U03` |
| `universal/U03` | +2 Starting Materials | +2 Starting Materials | `U02`, `U04`, `U10` |
| `universal/U04` | +3 Maximum Hull | +3 Maximum Hull | `U03`, `U05` |
| `universal/U05` | +3 Starting Shields | +3 Starting Shields | `U04`, `U06`, `U11` |
| `universal/U06` | +2 Starting Shields | +2 Starting Shields | `U05`, `U07` |
| `universal/U07` | +3 Maximum Hull | +3 Maximum Hull | `U06`, `U08`, `U12` |
| `universal/U08` | Field Repairs | Restore 2 expedition Hull after a conventional victory. | `start`, `U07`, `U01` |
| `universal/U09` | +2 Starting Crew | +2 Starting Crew | `U01`, `U10`, `U12`, `U13` |
| `universal/U10` | Salvage Recovery | Earn +2 Salvage after a conventional victory. | `U03`, `U09`, `U11`, `U14` |
| `universal/U11` | +2 Starting Materials | +2 Starting Materials | `U05`, `U10`, `U12`, `U13` |
| `universal/U12` | +2 Starting Energy | +2 Starting Energy | `U07`, `U11`, `U09`, `U14` |
| `universal/U13` | Expanded Hull | +8 Maximum Hull | `U09`, `U11`, `U14` |
| `universal/U14` | Power Core | Choose one resource family. Start each battle with +1 production in that family. | `U10`, `U12`, `U13` |

## Trading station arsenal

| Tier | Card | Identity | Printed cost | Visible shop price |
| --- | --- | --- | --- | --- |
| 1 | Shield Array | `res://cards/02_shield_array.tres` | 4 Materials | 9 Salvage |
| 1 | Structural Reinforcement | `res://cards/05_structural_reinforcement.tres` | 6 Materials | 11 Salvage |
| 1 | Hull Nanobots | `res://cards/09_hull_nanobots.tres` | 7 Energy | 12 Salvage |
| 1 | Plasma Strike | `res://cards/13_plasma_strike.tres` | 9 Energy | 14 Salvage |
| 1 | Boarding Party | `res://cards/15_boarding_party.tres` | 4 Crew | 9 Salvage |
| 1 | Missile Team | `res://cards/16_missile_team.tres` | 6 Crew | 11 Salvage |
| 1 | Crew Capture | `res://cards/24_crew_capture.tres` | 6 Materials | 11 Salvage |
| 1 | Shield Collapse | `res://cards/41_shield_collapse.tres` | 6 Energy | 11 Salvage |
| 1 | Desperate Conversion | `res://cards/44_desperate_conversion.tres` | 9 Crew | 14 Salvage |
| 1 | Emergency Bulkheads | `res://cards/45_emergency_bulkheads.tres` | 8 Materials | 13 Salvage |
| 1 | Structural Reclamation | `res://cards/46_structural_reclamation.tres` | 10 Materials | 15 Salvage |
| 1 | Salvage Cannibalization | `res://cards/49_salvage_cannibalization.tres` | 9 Materials | 14 Salvage |
| 1 | Demolition Crew | `res://cards/50_demolition_crew.tres` | 11 Materials | 16 Salvage |
| 1 | Power Grid Reroute | `res://cards/54_power_grid_reroute.tres` | 9 Energy | 14 Salvage |
| 1 | Emergency Discharge | `res://cards/57_emergency_discharge.tres` | 10 Energy | 15 Salvage |
| 1 | Feedback Loop | `res://cards/59_feedback_loop.tres` | 12 Energy | 17 Salvage |
| 1 | Emergency Medical Team | `res://cards/62_emergency_medical_team.tres` | 10 Crew | 15 Salvage |
| 1 | Damage Control Teams | `res://cards/66_damage_control_teams.tres` | 9 Crew | 14 Salvage |
| 2 | Siege Driver | `res://cards/30_siege_driver.tres` | 18 Materials | 26 Salvage |
| 2 | Emergency Refit | `res://cards/31_emergency_refit.tres` | 20 Materials | 28 Salvage |
| 2 | Antimatter Lance | `res://cards/32_antimatter_lance.tres` | 20 Energy | 28 Salvage |
| 2 | Omega Overcharge | `res://cards/33_omega_overcharge.tres` | 16 Energy | 24 Salvage |
| 2 | Damage Control | `res://cards/35_damage_control.tres` | 23 Crew | 31 Salvage |
| 2 | Cataclysm Protocol | `res://cards/38_cataclysm_protocol.tres` | 26 Crew | 34 Salvage |
| 2 | Emergency Reserves | `res://cards/43_emergency_reserves.tres` | 13 Energy | 21 Salvage |
| 2 | Emergency Refit Mk II | `res://cards/81_emergency_refit_mkii.tres` | 12 Materials | 20 Salvage |
| 2 | Power Siphon | `res://cards/82_power_siphon.tres` | 14 Energy | 22 Salvage |
| 2 | Boarding Raid | `res://cards/83_boarding_raid.tres` | 14 Crew | 22 Salvage |
| 2 | Fortified Reactor | `res://cards/84_fortified_reactor.tres` | 16 Materials | 24 Salvage |
| 2 | Industrial Conversion | `res://cards/89_industrial_conversion.tres` | 12 Materials | 20 Salvage |
