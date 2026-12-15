extends RefCounted
## Production assignments and preview scene choices. Profiles themselves are scene-independent.
const Profile = preload("res://scripts/presentation/environments/environment_profile.gd")
const SCENES := [
	"res://scenes/battlefield_3d.tscn",
	"res://scenes/battlefield_planetary_orbit.tscn",
	"res://scenes/battlefield_nebula.tscn",
	"res://scenes/battlefield_asteroid_belt.tscn",
]
const PROFILES := [
	"res://resources/presentation/environments/tarantula_reach.tres",
	"res://resources/presentation/environments/aureline_orbit.tres",
	"res://resources/presentation/environments/iris_veil.tres",
	"res://resources/presentation/environments/umber_belt.tres",
]


## Lighting-only looks retain the authored modifier scenery and backdrop.
const MODIFIER_LIGHTS := {
	"res://scenes/battlefield_ion_storm.tscn": preload("res://resources/presentation/lighting/ion_cinematic.tres"),
	"res://scenes/battlefield_metal_storm.tscn": preload("res://resources/presentation/lighting/metal_cinematic.tres"),
	"res://scenes/battlefield_psionic_storm.tscn": preload("res://resources/presentation/lighting/psionic_cinematic.tres"),
	"res://scenes/battlefield_temporal_rift.tscn": preload("res://resources/presentation/lighting/rift_cinematic.tres"),
}

static func modifier_lighting(scene_path: String) -> Resource:
	return MODIFIER_LIGHTS.get(scene_path)


static func for_scene(scene_path: String) -> Profile:
	var index := SCENES.find(scene_path)
	return load(PROFILES[index]) as Profile if index >= 0 else null
