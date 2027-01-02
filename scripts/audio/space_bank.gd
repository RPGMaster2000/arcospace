extends RefCounted
## Private Vorbis takes. IDs are catalogue year and one-based data row.
## No path lookup is performed until the gated space preview is requested.
const Definition = preload("res://scripts/audio/sound_event.gd")
const ROOTS = ["res://private/space_sfx/", "user://space_sfx/"]
const LIMIT = 6 * 1024 * 1024
const MAX_TAKE = 192 * 1024
const BUNDLED_SHATTER := "stock:shield_break_01"
const BUNDLED_SHATTER_PATH := "res://assets/sound/sfx/shield_break_01.wav"
const SIGNATURES = {
	"reactor_overload":"reactor", "32_antimatter_lance":"antimatter",
	"38_cataclysm_protocol":"cataclysm", "42_overloaded_warhead":"warhead",
	"85_siege_lance":"siege", "124_fortress_salvo":"fortress",
	"37_pulse_repeater":"repeater", "iron_counterbattery":"counterbattery",
	"28_breach_charge":"demolition", "47_siege_charges":"demolition", "138_incendiary_breach":"demolition",
	"113_total_infiltration":"infiltrate", "131_infiltration_strike":"infiltrate",
	"133_targeted_infiltration":"infiltrate", "34_sabotage_commandos":"infiltrate",
	"67_sabotage_operation":"infiltrate",
}
# [variants, trim dB, pitch, priority, cooldown group, seconds, optional secondary layer].
# Travel and tails have their own onset inside their edit. No detached timers.
const CUES = {
	"weapon_charge":["16-065 16-092",-13,0.84,0,"prime",0.17],
	"weapon_discharge":["16-045 16-038",-4,0.92,1,"launch",0.08],
	"weapon_laser_pulse":["15-002 17-062 18-014",-5,0.79,1,"launch",0.08,"beam_body"],
	"weapon_heavy":["16-040 15-056",-4,0.83,1,"launch",0.08,"beam_body"],
	"weapon_plasma":["17-060 16-045",-4,0.87,1,"launch",0.08,"plasma_travel"],
	"weapon_electric":["17-073 16-038",-5,1.08,1,"launch",0.08],
	"weapon_missile":["15-053 17-021",-5,0.85,1,"launch",0.08,"flight"],
	"weapon_torpedo":["16-040 15-007",-4,0.79,1,"launch",0.08,"flight"],
	"weapon_kinetic":["15-053 17-070",-4,0.96,1,"launch",0.08],
	"weapon_railgun":["15-056 16-040",-4,1.10,1,"launch",0.08,"rail_snap"],
	"weapon_boarding":["15-013 16-006",-5,1.08,1,"launch",0.1],
	"demolition":["15-035 17-021",-6,0.75,1,"launch",0.1,"rail_snap"],
	"infiltrate":["16-044 15-003",-7,1.07,1,"launch",0.1,"field_fall"],
	"reactor":["17-073",-4,0.82,1,"launch",0.08,"beam_body"],
	"antimatter":["16-046",-4,0.81,1,"launch",0.08,"rail_snap"],
	"cataclysm":["17-063",-5,0.85,1,"launch",0.08,"plasma_travel"],
	"warhead":["17-058",-5,0.83,1,"launch",0.08,"flight"],
	"siege":["15-056",-4,0.78,1,"launch",0.08,"beam_body"],
	"fortress":["15-060",-6,0.73,1,"launch",0.1,"flight"],
	"repeater":["17-062",-5,1.1,1,"launch",0.08,"rail_snap"],
	"counterbattery":["17-070",-4,0.81,1,"launch",0.08,"rail_snap"],
	"swarm":["15-060",-6,0.9,1,"launch",0.09,"flight"],
	"phase":["16-046 16-045",-4,1.14,1,"launch",0.08],
	"arc":["17-073 17-061",-5,1.03,1,"launch",0.08,"rail_snap"],
	"flight":["16-110 15-122",-9,1.1,0,"flight",0.17],
	"rail_snap":["16-047 17-021",-11,1.13,0,"flight",0.17],
	"plasma_travel":["16-092 15-036",-10,0.87,0,"flight",0.17],
	"beam_body":["16-039",-13,0.67,0,"flight",0.2],
	"shield_hit":["19-021 18-012",-6,0.94,1,"shield",0.095,"field_fall"],
	# Keep the already-approved 18-011 take in the pinned installation;
	# only the normal shield-collapse routing changes, not the private asset pack.
	"shield_break":[BUNDLED_SHATTER,-7,1.0,2,"break",0.25],
	"field_fall":["19-032",-10,0.94,0,"residue",0.3],
	"shield_restore":["18-040 16-091",-9,1.04,1,"restore",0.23],
	"shield_spend":["18-049 15-092",-9,0.94,1,"payment",0.1],
	"hull_hit":["19-019 19-018 17-070",-6,0.94,1,"hull",0.09],
	"breach":["19-017 16-033",-5,0.92,2,"hull",0.1,"fragments"],
	"pierce":["17-070 15-035",-5,1.04,1,"hull",0.09,"fragments"],
	"ordnance_impact":["17-058 16-048 17-059",-5,1.03,1,"hull",0.1],
	"fragments":["18-013 15-034",-11,1.08,0,"residue",0.23],
	"ship_destroyed":["17-057 16-034",-4,0.88,2,"kill",0.48,"collapse_tail"],
	"collapse_tail":["16-023 16-031",-7,0.94,1,"tail",0.48],
	"destruction_burst":["17-059 16-048",-9,0.97,1,"burst",0.28],
	"hull_spend":["15-007 16-022",-7,1.05,1,"payment",0.12],
	"hull_repair":["19-012 19-052",-8,1,1,"repair",0.24],
	"blocked":["16-006 15-003",-9,1.13,1,"block",0.18],
	"miss":["16-110 15-122",-8,0.77,1,"miss",0.25],
	"trap_arm":["15-003 16-047",-9,0.88,1,"arm",0.21],
	"trap_trigger":["15-119 17-061",-5,0.88,1,"trap",0.23],
	"transfer":["18-045 19-036",-9,1,1,"reserve",0.16],
	"materials_gain":["19-049",-16,1,0,"reserve",0.3],
	"energy_gain":["19-056",-14,1,0,"reserve",0.3],
	"crew_gain":["15-091",-13,0.98,0,"reserve",0.3],
	"resource_drain":["19-050 18-049",-11,0.97,0,"reserve",0.3],
	"production_gain":["18-023",-10,1,1,"production",0.35],
	"production_loss":["18-035 19-050",-8,0.95,1,"production",0.35],
	"allocate":["15-085 16-079",-11,0.91,0,"command",0.15],
	"card_play":["15-080 16-053 16-056",-10,0.86,0,"card",0.065],
	"card_discard":["16-086 15-085",-11,0.84,0,"card",0.065],
	"turn":["16-056 15-078",-14,1.04,0,"turn",0.32],
	"extra":["16-065",-11,1.15,0,"turn",0.2],
	"systems_failure_warning":["15-079",-9,0.76,2,"alarm",0.5],
	"systems_failure_defeat":["16-035",-6,0.94,2,"result",0.6],
	"result_reveal":["17-112",-9,0.86,2,"result",0.6],
	"defeat":["16-035",-8,0.8,2,"result",0.6],
	"emp_charge":["19-022 19-057",-14,0.96,0,"emp",0.2],
	"emp_ready":["19-045",-8,0.95,2,"ready",0.6],
	"emp_fire":["17-073 19-069",-4,0.88,2,"pulse",0.55,"field_fall"],
	"core_charge":["17-075",-8,0.92,1,"prime",0.25],
	"asteroid":["16-026 16-027",-7,0.85,1,"weather",0.16],
	"support":["15-053 17-062",-8,1.2,1,"support",0.15],
	"scheduled":["16-038 15-002",-8,1.04,1,"scheduled",0.14],
	"status":["15-087 16-079",-12,0.84,0,"status",0.25],
	"tactic":["16-086 15-092",-12,1.04,0,"tactic",0.2],
	"jam":["15-010 17-094",-10,0.8,0,"status",0.25],
	"storm":["16-032 17-075",-11,0.88,0,"weather",0.45],
	"solar":["16-039",-12,0.81,0,"weather",0.45],
	"rift":["16-100",-11,0.72,0,"weather",0.45],
	"approach":["16-112",-6,0.81,1,"approach",0.65,"engine"],
	"engine":["17-008",-14,1.1,0,"bed",1.3],
	"maneuver":["16-090 15-013",-9,0.78,1,"pass",0.75],
	"ship_departure":["16-112 16-090",-7,0.97,1,"thrust",0.6],
	"brake":["16-006",-12,0.71,0,"brake",0.5],
}

var cache := {}
var bytes := 0
var roots := ROOTS

static func launch(id: String, style: Resource, fallback: StringName) -> StringName:
	if id in SIGNATURES: return SIGNATURES[id]
	if style != null:
		if style.family == &"missile" and style.count >= 3 and fallback == &"weapon_missile": return &"swarm"
		if style.delivery == "phase": return &"phase"
		if style.delivery == "arc": return &"arc"
	return fallback

static func hull(normal: StringName, loss: int, paid: bool, piercing: bool) -> StringName:
	if normal == &"ship_destroyed": return normal
	if paid: return &"hull_spend"
	if piercing: return &"pierce"
	if loss >= 9: return &"breach"
	return normal

# Non-ordered presentations may defer overflow. Carry contact provenance
# with the existing snapshots, without deriving a hit from requested damage.
static func annotate(events: Array, presentation: Dictionary) -> Array[StringName]:
	var accents: Array[StringName] = []
	for event in events:
		if event.amount < 0:
			match event.kind:
				"self_damage":
					if event.stat == "hull": presentation.self_hit = event.side
				"shield_sacrifice": presentation.shield_payment = event.side
				"hull_damage":
					if event.get("piercing", 0) > 0: presentation.pierced = event.side
		if event.kind in ["transfer", "swap"] and event.amount != 0:
			accents.append(&"transfer")
		if event.kind == "effect_applied" and event.outcome != "declined":
			accents.append(&"status")
		if event.get("prevented", 0) > 0 or suppressed(event):
			accents.append(&"blocked")
	return accents


static func suppressed(event: Dictionary) -> bool:
	return event.kind in ["repair", "shield_restore"] and event.amount == 0 and event.requested > 0


static func timed(kind: String, details: Dictionary) -> StringName:
	match kind:
		"asteroid": return &"asteroid" if details.get("hit", false) else &"miss"
		"nebula_miss": return &"miss"
		"friendly_turret","allied_fleet": return &"support"
		"scheduled_fire": return &"scheduled"
		"metal","psionic","ion": return &"storm"
		"rift","solar": return StringName(kind)
		"solar_restore", "production": return &"status"
		"jam": return &"jam"
	return &""

func resolve(id: StringName) -> Resource:
	if not CUES.has(id): return null
	return resolve_spec(id, CUES[id], "space_")

func resolve_spec(id: StringName, spec: Array, prefix: String) -> Resource:
	if cache.has(id): return cache[id]
	var event := Definition.new()
	event.event_id = id
	event.volume_db = spec[1]
	event.pitch_scale = spec[2]
	event.pitch_variation = 0.025 if spec[3] < 2 else 0.0
	event.priority = spec[3]
	event.replay_group = StringName(prefix + spec[4])
	event.replay_interval = spec[5]
	for slot in spec[0].split(" "):
		var stream := _take(slot)
		if stream != null: event.streams.append(stream)
	cache[id] = event if not event.streams.is_empty() else null
	return cache[id]

func _take(slot: String) -> AudioStream:
	if cache.has(slot): return cache[slot]
	if slot == BUNDLED_SHATTER:
		# The original bundled electronic fracture is available even without
		# private audio. It still uses the scoped bank voice/skip ownership.
		var fracture := load(BUNDLED_SHATTER_PATH) as AudioStream
		cache[slot] = fracture
		return fracture
	for root in roots:
		var path: String = root + slot + ".ogg"
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > mini(MAX_TAKE, LIMIT - bytes): continue
		var data := file.get_buffer(file.get_length())
		if data.size() < 64 or data.slice(0,4).get_string_from_ascii() != "OggS": continue
		var clip := AudioStreamOggVorbis.load_from_buffer(data)
		if clip == null or clip.get_length() > 5.2: continue
		cache[slot] = clip
		bytes += data.size()
		return clip
	cache[slot] = null
	return null
