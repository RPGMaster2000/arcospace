extends Resource
## Local presentation settings shared by battle and the Interface audition.

@export var full_battlefield := true
@export var compact := false
@export var telemetry := true
@export var spatial := true
@export var streamlined_hand := true
@export_range(0.0, 1.0, 0.01) var backing_opacity := 0.84
@export_range(0.0, 1.0, 0.01) var accent := 0.76


static func legacy() -> Resource:
	var profile := new()
	profile.full_battlefield = false
	profile.telemetry = false
	profile.spatial = false
	profile.streamlined_hand = false
	return profile
