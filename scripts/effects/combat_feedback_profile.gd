extends Resource
## Cosmetic timing and asset slots. These cues do not hold the combat action lock.
@export_range(0.0, 0.18, 0.005) var weapon_charge_seconds := 0.085
@export_range(1, 24) var maximum_cues := 16
@export_range(0.25, 2.0) var scale_multiplier := 1.0
@export var muzzle_anchor: NodePath = ^"WeaponMuzzle"
@export var impact_anchor: NodePath = ^"ImpactAnchor"
@export var artwork: Dictionary[StringName, PackedScene] = {}
@export var colors: Dictionary[StringName, Color] = {}
@export var durations: Dictionary[StringName, float] = {}
@export var audio_events: Dictionary[StringName, StringName] = {}

const Weapon = preload("res://scripts/effects/weapon_presentation.gd")
const Weapons = preload("res://resources/presentation/combat_weapons.tres")
# CardData.identity_key preserves the resource identity across upgrades.
const WEAPON_CARDS := {
	Weapon.HEAVY: ["32_antimatter_lance", "38_cataclysm_protocol", "85_siege_lance", "95_execution_beam"],
	Weapon.PLASMA: ["13_plasma_strike", "37_pulse_repeater", "57_emergency_discharge", "121_capacitor_breach"],
	Weapon.MISSILE: ["16_missile_team", "20_torpedo_salvo", "27_missile_barrage", "42_overloaded_warhead",
		"76_relentless_barrage", "124_fortress_salvo", "149_retaliation_salvo"],
	Weapon.KINETIC: ["30_siege_driver", "70_fabrication_strike", "iron_counterbattery", "140_revenge_shot", "150_pursuit_fire"],
	Weapon.ELECTRIC: ["21_phase_lance", "29_polaron_burst", "53_capacitor_overload", "88_reactor_gambit",
		"98_reactor_cascade", "99_ion_interdictor", "111_overload_sequence", "145_reactor_blackout"],
	Weapon.BOARDING: ["15_boarding_party", "17_shield_breachers", "23_cargo_raid", "28_breach_charge",
		"34_sabotage_commandos", "47_siege_charges", "50_demolition_crew", "63_boarding_specialists",
		"67_sabotage_operation", "74_command_infiltration", "80_boarding_operations", "83_boarding_raid",
		"101_precision_boarding", "105_shield_boarding", "113_total_infiltration", "131_infiltration_strike",
		"133_targeted_infiltration", "138_incendiary_breach"],
}


static func weapon_family(card: Resource) -> StringName:
	var id: String = card.identity_key().get_file().get_basename()
	for family: StringName in WEAPON_CARDS:
		if id in WEAPON_CARDS[family]: return family
	return Weapon.BEAM


const CUES := {
	&"charge": [Color("81c9ff"), 0.12, 0.75, &"weapon_charge"],
	&"discharge": [Color("e5f7ff"), 0.16, 0.60, &"weapon_discharge"],
	&"plasma": [Color("ffb862"), 0.27, 0.58, &"weapon_discharge"],
	&"shield_hit": [Color("51d8ff"), 0.25, 0.94, &"shield_hit"],
	&"hull_hit": [Color("ff9a51"), 0.32, 0.92, &"hull_hit"],
	&"shield_break": [Color("9cefff"), 0.44, 1.25, &"shield_break"],
	&"shield_restore": [Color("5af4e0"), 0.38, 1.12, &"shield_restore"],
	&"repair": [Color("6af6ae"), 0.43, 0.88, &"hull_repair"],
	&"materials": [Color("ffb070"), 0.28, 0.61, &"materials_gain"],
	&"energy": [Color("70b9ff"), 0.27, 0.64, &"energy_gain"],
	&"crew": [Color("88f3a5"), 0.30, 0.59, &"crew_gain"],
	&"production": [Color("70efc8"), 0.30, 0.62, &"production_gain"],
	&"disruption": [Color("ff648e"), 0.27, 0.73, &"production_loss"],
	&"transfer": [Color("d4a3ff"), 0.34, 0.57, &"resource_drain"],
	&"trap": [Color("de88ff"), 0.33, 1.05, &"trap_trigger"],
	&"command": [Color("78e6ff"), 0.23, 0.71, &"ui_confirm"],
	&"failure": [Color("ff685f"), 0.45, 1.12, &"systems_failure_warning"],
	&"overdrive": [Color("ffd389"), 0.58, 1.25, &"emp_ready"],
	&"emp": [Color("c393ff"), 0.63, 1.48, &"emp_fire"],
	&"destroyed": [Color("ff7b55"), 0.78, 1.54, &"ship_destroyed"],
}


func envelope(kind: StringName, magnitude: int, reduced: bool) -> float:
	var size: float = CUES[kind][2]
	var gain := clampf(0.70 + sqrt(float(maxi(magnitude, 0))) * 0.10, 0.70, 1.48)
	return size * gain * scale_multiplier * (0.65 if reduced else 1.0)
