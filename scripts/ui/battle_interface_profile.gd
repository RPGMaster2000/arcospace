extends Resource
## Local presentation settings shared by battle and the Interface audition.

@export var full_battlefield := true
@export var compact := false
@export var telemetry := true
@export var spatial := true
@export var streamlined_hand := true
@export var aerospace := true
@export var round_emp := true
@export var aircraft_identity := true
@export var tactical_polish := true
@export var command_console := false
@export var compact_callouts := false
@export var exo_card_titles := false
@export_range(0.0, 1.0, 0.01) var header_contrast := 0.86
@export_range(10.0, 19.0, 1.0) var card_padding := 15.0
@export_range(0.0, 15.0, 1.0) var hand_lean := 8.0
@export var shield_identity := true
@export_range(6.0, 15.0, 0.5) var sweep_interval := 8.0
@export_range(0.0, 1.0, 0.05) var sweep_intensity := 0.56
@export_range(0.25, 0.39, 0.005) var hand_height := 0.31
@export_range(0.0, 1.0, 0.01) var card_depth := 0.78
@export_range(0.0, 1.0, 0.01) var card_edge := 0.88
@export_range(0.0, 1.0, 0.01) var callout_ink := 0.84
@export_range(0.0, 100.0, 1.0) var callout_dead_zone := 46.0
@export_range(0.85, 1.3, 0.01) var focal_scale := 1.0
@export_range(0.0, 1.0, 0.01) var backing_opacity := 0.84
@export_range(0.0, 1.0, 0.01) var accent := 0.76


static func legacy() -> Resource:
	var profile := stage09()
	profile.full_battlefield = false
	profile.telemetry = false
	profile.spatial = false
	profile.streamlined_hand = false
	return profile


static func stage09b() -> Resource:
	var profile := new()
	profile.tactical_polish = false
	profile.shield_identity = false
	return profile


static func stage09() -> Resource:
	var profile := stage09b()
	profile.aerospace = false
	profile.round_emp = false
	profile.aircraft_identity = false
	return profile
