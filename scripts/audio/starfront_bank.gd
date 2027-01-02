extends "res://scripts/audio/space_bank.gd"
## Strategic one-shots only. Scope and commitment are selected by existing
## Starfront presentation owners; no added engines, per-frame cues or music.
const STARFRONT_ROOTS = ["res://private/starfront_sfx/", "user://starfront_sfx/"]
const STARFRONT_CUES = {
	"departure": ["16-112 19-057", -10, 0.91, 1, "travel", 0.4],
	"arrival": ["19-061 19-060", -11, 0.96, 1, "arrival", 0.4],
	"optical_transfer": ["19-039", -15, 1.05, 1, "optical_transfer", 0.18],
	"poi_open": ["18-019 19-039", -13, 1.0, 0, "scan", 0.45],
	"station_dock": ["19-036 19-060", -10, 0.96, 1, "dock", 0.5],
	"contact": ["18-017 19-034", -9, 0.95, 1, "contact", 0.5],
	"interception": ["18-016 19-042", -8, 0.92, 2, "warning", 0.5],
	"reward": ["18-023 19-056", -7, 0.95, 2, "reward", 0.45],
	"liberation_reward": ["19-049", -19, 0.95, 2, "reward", 0.45],
	"result_negative": ["19-050 18-035", -9, 0.95, 1, "reward", 0.45],
	"purchase": ["19-049 18-025", -9, 0.95, 1, "purchase", 0.35],
	"repair": ["19-012 19-052", -8, 1.0, 1, "repair", 0.35],
	"turret_deploy": ["18-003 17-025", -9, 0.93, 1, "deploy", 0.35],
	"decoy_deploy": ["19-052 18-040", -10, 0.96, 1, "deploy", 0.35],
	"ion_pulse": ["17-073 19-069", -5, 0.9, 2, "pulse", 0.45],
	"disruption_pulse": ["19-057 16-046", -7, 0.85, 2, "pulse", 0.45],
	"missile_neutralized": ["17-059 17-056", -6, 0.9, 2, "missile", 0.5],
	"homeworld_hit": ["18-011 17-056", -6, 0.85, 2, "homeworld", 0.6],
	"mothership_warning": ["18-016 19-042", -8, 0.9, 2, "warning", 0.8],
	"liberation_briefing": ["16-068 19-039", -12, 0.98, 1, "scan", 0.45],
	"turret_fire": ["15-053 15-056", -11, 0.93, 1, "shot", 0.35],
	"ftl_departure": ["19-069 16-112", -8, 0.82, 2, "travel", 0.6],
	"reinforcement_warning": ["18-016 19-034", -12, 0.9, 1, "warning", 1.5],
}

func _init() -> void:
	roots = STARFRONT_ROOTS

func resolve(id: StringName) -> Resource:
	if not STARFRONT_CUES.has(id): return null
	return resolve_spec(StringName("starfront_preview_" + str(id)), STARFRONT_CUES[id], "starfront_preview_")

static func liberation_reward_gain() -> float:
	return 0.45

static func optical_transfer_gain() -> float:
	return 0.62
