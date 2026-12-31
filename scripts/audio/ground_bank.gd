extends "res://scripts/audio/space_bank.gd"
## Battle-only professional ground palette; shares the bounded Vorbis loader.
## Distinct names and replay groups keep A/B, cooldowns and variant history isolated.
const GROUND_ROOTS = ["user://ground_sfx/", "res://private/ground_sfx/"]
const GROUND_CUES = {
	"weapon_kinetic": ["15-060 15-053 15-056", -3, 0.96, 1, "volley", 0.12],
	"orbital_beam": ["16-045 17-062 18-014", -5, 0.93, 1, "launch", 0.10],
	"orbital_shell": ["16-040 16-110", -5, 0.88, 1, "launch", 0.10],
	"orbital_rail": ["16-047 17-021", -5, 0.95, 1, "launch", 0.10],
	"orbital_plasma": ["16-092 17-060", -6, 0.9, 1, "launch", 0.10],
	"orbital_arc": ["17-073 16-038", -6, 1.03, 1, "launch", 0.10],
	"orbital_heavy": ["16-046 16-040", -5, 0.84, 1, "launch", 0.10],
	"armor_hit": ["19-020 19-019 19-028", -5, 1.03, 1, "armor", 0.09],
	"armor_break": ["16-023 19-017", -5, 0.96, 2, "break", 0.20],
	"body_hit": ["16-022 16-051 17-175 17-177", -6, 1.0, 1, "impact", 0.11],
	"body_heavy": ["19-018 15-164 18-008", -5, 0.93, 1, "impact", 0.11],
	"formation_destroyed": ["17-059 17-057", -4, 0.92, 2, "kill", 0.30],
	"checkpoint_destroyed": ["17-056 17-057", -4, 0.85, 2, "kill", 0.30],
	"advance": ["17-023 17-025", -12, 0.9, 0, "advance", 0.60],
	"reinforcements": ["19-052 18-040 18-003", -8, 0.96, 1, "reinforce", 0.32],
	"lane_secured": ["18-023 19-045", -7, 0.97, 2, "lane", 0.5],
	"lane_lost": ["19-050 18-035", -8, 0.93, 2, "lane", 0.5],
	"victory": ["17-112 18-023", -6, 0.9, 2, "result", 0.6],
	"defeat": ["16-035 18-035", -7, 0.85, 2, "result", 0.6],
	"withdrawal": ["19-036", -10, 0.90, 1, "result", 0.6],
	"arrival": ["16-112", -10, 0.95, 1, "arrival", 0.6],
	"hull_hit": ["16-022 17-175", -6, 1.0, 1, "impact", 0.11],
	"ship_destroyed": ["17-059 17-057", -4, 0.92, 2, "kill", 0.30],
	"shield_hit": ["19-020 19-019 19-028", -5, 1.03, 1, "armor", 0.09],
	"shield_break": ["16-023 19-017", -5, 0.96, 2, "break", 0.20],
	"hull_repair": ["19-012 19-052", -8, 1.0, 1, "repair", 0.25],
	"shield_restore": ["18-040 16-091", -9, 1.0, 1, "restore", 0.25],
	"materials_gain": ["19-049", -14, 1.0, 0, "reserve", 0.30],
	"energy_gain": ["19-056", -14, 1.0, 0, "reserve", 0.30],
	"crew_gain": ["15-091", -13, 0.98, 0, "reserve", 0.30],
	"resource_drain": ["19-050 18-049", -11, 0.97, 0, "reserve", 0.30],
	"production_gain": ["18-023", -10, 1.0, 1, "production", 0.35],
	"production_loss": ["18-035 19-050", -9, 0.95, 1, "production", 0.35],
	"allocate": ["15-085 16-079", -11, 0.91, 0, "command", 0.15],
	"card_play": ["15-080 16-053 16-056", -10, 0.86, 0, "card", 0.065],
	"card_discard": ["16-086 15-085", -11, 0.84, 0, "card", 0.065],
	"trap_trigger": ["15-119 17-061", -8, 0.9, 1, "trap", 0.23],
	"status": ["19-032 19-036", -12, 0.9, 0, "status", 0.25],
	"extra": ["19-045", -13, 1.05, 0, "extra", 0.3],
}

func _init() -> void:
	roots = GROUND_ROOTS

func resolve(id: StringName) -> Resource:
	if not GROUND_CUES.has(id): return null
	return resolve_spec(StringName("ground_" + str(id)), GROUND_CUES[id], "ground_")

# The existing orbital attack visual is authoritative. Sound distinguishes
# the approved authored delivery profiles without touching the card rules.
static func orbital_cue(card: Resource) -> StringName:
	var style = preload("res://resources/presentation/combat_weapons.tres").for_card(card)
	if style == null: return &"orbital_beam"
	match style.delivery:
		"guided", "pod", "breach": return &"orbital_shell"
		"rail": return &"orbital_rail"
		"orb": return &"orbital_plasma"
		"phase", "arc", "field": return &"orbital_arc"
		"beam": return &"orbital_heavy"
	return &"orbital_beam"

static func committed_hit(loss: int) -> StringName:
	return &"body_heavy" if loss >= 9 else &"body_hit"

static func outcome_cue(outcome: String) -> StringName:
	return &"victory" if outcome == "VICTORY" else (&"withdrawal" if outcome.is_empty() else &"defeat")
