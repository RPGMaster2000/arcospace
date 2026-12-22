extends RefCounted
## Brief sensor tags, not previews of hidden rewards or choices.
const TAGS := {
	"ancient_navigation_array": "NAVIGATION RUINS",
	"derelict_starship": "SALVAGE SITE",
	"distress_signal": "RESCUE REQUEST",
	"fuel_depot": "REFUELING",
	"gas_giant": "ATMOSPHERIC SCAN",
	"mining_operation": "EXTRACTION SITE",
	"pirate_debris_field": "WRECKAGE DETECTED",
	"quarantined_colony": "QUARANTINE ACTIVE",
	"radiation_nebula": "RADIATION DETECTED",
	"raider_cache": "CACHE SIGNAL",
	"research_station": "DATA RECOVERY",
	"sensor_relay": "SENSOR ARRAY",
	"spatial_anomaly": "UNSTABLE READINGS",
	"trading_outpost": "REPAIRS · SUPPLIES",
	"unstable_wormhole": "UNSTABLE TRANSIT",
}

static func subtitle(kind: String, completed: bool) -> String:
	return "VISITED" if completed else str(TAGS.get(kind, ""))
