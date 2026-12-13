extends Resource
class_name BattleCinematicSettings
## Camera-only tuning. Distances are relative to measured hull bounds (+X forward).
## Local playback rate. 0.75 is 50% faster than the previous 0.5.
@export_range(0.1, 2.0, 0.05) var playback_speed: float = 0.75
@export var introduction_seconds: Vector3 = Vector3(1.15, 1.05, 1.25)
@export var establishing_from: Vector3 = Vector3(4, 2, 4)
@export var establishing_to: Vector3 = Vector3(3, 1.4, 4)
@export var flyby_from: Vector3 = Vector3(3, -0.25, 2)
@export var flyby_to: Vector3 = Vector3(-0.4, 0.3, 3.4)
@export var confrontation_offset: Vector3 = Vector3(2.8, 0.72, 0.44)
## Opening hold within the third shot's total duration.
@export_range(0, 1, .05) var confrontation_hold: float = .30
@export_range(20, 70, 1) var cinematic_fov: float = 42
@export_range(5, 70, 1) var beam_fov: float = 26
@export_range(1.0, 1.5, .01) var weapon_pullback: float = 1.12
@export_range(1.05, 1.8, .05) var framing_margin: float = 1.2
@export_range(1, 100, 1) var heavy_beam_threshold: int = 12
@export var attack_seconds: float = 1.25
@export_range(.05, 2, .05) var beam_charge_seconds: float = .60
@export_range(.05, 1, .01) var beam_turn_seconds: float = .20
@export_range(.05, 2, .05) var beam_impact_hold: float = .50
@export var attacker_offset: Vector3 = Vector3(3, 1, 3)
@export var victim_offset: Vector3 = Vector3(-2, 1, 3)
@export var orbit_seconds: float = 0.48
@export var orbit_degrees: float = -55
@export var orbit_offset: Vector3 = Vector3(-3, 1.2, 3)
@export_range(.05, 2, .05) var engine_charge_seconds: float = .37
@export var boost_seconds: float = .16
@export var boost_distance: float = 92
@export var fade_seconds: float = .085
## Charge, discharge and drift use wall-clock seconds independent of camera playback.
@export var emp_seconds := Vector3(1.5, 0.5, 2.0)


func duration(authored_seconds: float) -> float:
	return maxf(0.001, authored_seconds / maxf(0.1, playback_speed))


# Only departure and aftermath after the result screen use this slower rate.
const POST_VICTORY_PLAYBACK_RATE := 0.5

func post_victory_duration(authored_seconds: float) -> float:
	return duration(authored_seconds) / POST_VICTORY_PLAYBACK_RATE
