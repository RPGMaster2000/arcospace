extends RefCounted
## Frozen definitions for historical engine parity only; live cards are tested separately.
const PREVIOUS := {
	"res://cards/34_sabotage_commandos.tres": preload("res://tests/fixtures/skill_card_parity/34_sabotage_commandos.tres"),
	"res://cards/48_industrial_sabotage.tres": preload("res://tests/fixtures/skill_card_parity/48_industrial_sabotage.tres"),
	"res://cards/51_reinforced_foundations.tres": preload("res://tests/fixtures/skill_card_parity/51_reinforced_foundations.tres"),
	"res://cards/52_resource_seizure.tres": preload("res://tests/fixtures/skill_card_parity/52_resource_seizure.tres"),
	"res://cards/55_reactor_synchronization.tres": preload("res://tests/fixtures/skill_card_parity/55_reactor_synchronization.tres"),
	"res://cards/56_phase_inverter.tres": preload("res://tests/fixtures/skill_card_parity/56_phase_inverter.tres"),
	"res://cards/58_energy_equalizer.tres": preload("res://tests/fixtures/skill_card_parity/58_energy_equalizer.tres"),
	"res://cards/60_auxiliary_power_link.tres": preload("res://tests/fixtures/skill_card_parity/60_auxiliary_power_link.tres"),
	"res://cards/61_tactical_assessment.tres": preload("res://tests/fixtures/skill_card_parity/61_tactical_assessment.tres"),
	"res://cards/63_boarding_specialists.tres": preload("res://tests/fixtures/skill_card_parity/63_boarding_specialists.tres"),
	"res://cards/64_personnel_exchange.tres": preload("res://tests/fixtures/skill_card_parity/64_personnel_exchange.tres"),
	"res://cards/65_scientific_breakthrough.tres": preload("res://tests/fixtures/skill_card_parity/65_scientific_breakthrough.tres"),
	"res://cards/67_sabotage_operation.tres": preload("res://tests/fixtures/skill_card_parity/67_sabotage_operation.tres"),
	"res://cards/68_coordinated_assault.tres": preload("res://tests/fixtures/skill_card_parity/68_coordinated_assault.tres"),
}
static func card(live: Resource) -> Resource:
	var id: String = live.identity_key()
	if not PREVIOUS.has(id): return live
	var result: Resource = PREVIOUS[id].duplicate(false)
	result.set_meta("card_identity", id)
	return result
