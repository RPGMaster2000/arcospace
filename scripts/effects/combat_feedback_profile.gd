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
