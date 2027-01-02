extends RefCounted
## Enumerate the live authored mappings for isolated developer auditions.
## Private paths are used only by the existing validated loaders after access is granted.
const Space = preload("res://scripts/audio/space_bank.gd")
const Ground = preload("res://scripts/audio/ground_bank.gd")
const Interface = preload("res://scripts/audio/interface_bank.gd")
const Starfront = preload("res://scripts/audio/starfront_bank.gd")
const MusicBank = preload("res://scripts/audio/music_preview.gd")
const Build = preload("res://scripts/build_profile.gd")
const GROUPS := ["Space combat", "Planetary Assault", "User interface", "Starfront", "Music", "Stock fallback", "Qvantor fallback"]
const QVANTOR = "res://resources/audio/sound_catalog_qvantor.tres"
const CONTEXT := {
	"weapon_charge": "Charge-up before the weapon releases.", "weapon_discharge": "Generic attack at the firing instant.",
	"weapon_laser_pulse": "Quick laser pulse as the ship fires.", "weapon_heavy": "Heavy beam discharge.",
	"weapon_plasma": "Plasma weapon launch.", "weapon_electric": "Electrical weapon discharge.",
	"weapon_missile": "Guided missile launch.", "weapon_torpedo": "Heavy torpedo launch.",
	"weapon_kinetic": "Kinetic projectile launch.", "weapon_railgun": "Railgun launch.", "weapon_boarding": "Boarding pod launch.",
	"demolition": "Breach charges and demolition attack launch.", "infiltrate": "Sabotage and infiltration attack launch.",
	"reactor": "Reactor overload signature attack.", "antimatter": "Antimatter Lance signature attack.", "cataclysm": "Cataclysm Protocol signature attack.",
	"warhead": "Overloaded Warhead signature attack.", "siege": "Siege Lance signature attack.", "fortress": "Fortress Salvo signature attack.",
	"repeater": "Pulse Repeater signature attack.", "counterbattery": "Iron counterbattery attack.", "swarm": "Multi-missile swarm launch.",
	"phase": "Phase attack delivery.", "arc": "Electrical arc attack delivery.",
	"flight": "Secondary projectile flight layer.", "rail_snap": "Secondary rail snap layer.", "plasma_travel": "Secondary plasma travel layer.", "beam_body": "Secondary sustained beam layer.",
	"shield_hit": "Damage absorbed by shields.", "shield_break": "Shield field collapses.", "field_fall": "Secondary collapsing field tail.",
	"shield_restore": "Shield restoration applied.", "shield_spend": "Shields sacrificed to pay for a card.", "hull_hit": "Damage reaches the hull.",
	"breach": "Heavy hull damage (9 or more).", "pierce": "Piercing damage reaches the hull.", "ordnance_impact": "Ordnance hits its target.",
	"fragments": "Secondary debris impact layer.", "ship_destroyed": "Enemy or allied ship destroyed.", "collapse_tail": "Secondary ship collapse tail.",
	"destruction_burst": "Burst during ship destruction.", "hull_spend": "Hull paid as a card cost.", "hull_repair": "Hull repaired.",
	"blocked": "Attack or requested effect was blocked.", "miss": "Attack misses or fails to connect.", "trap_arm": "Trap is armed.", "trap_trigger": "A concealed trap activates.",
	"transfer": "Resources or fields transfer between opponents.", "materials_gain": "Materials gained.", "energy_gain": "Energy gained.", "crew_gain": "Crew gained.",
	"resource_drain": "Reserve resource lost or stolen.", "production_gain": "Resource production increases.", "production_loss": "Resource production decreases.",
	"allocate": "Power allocation changes.", "card_play": "Card is played.", "card_discard": "Card is discarded.", "card_select": "Card is selected.",
	"turn": "Turn changes sides.", "extra": "Extra action granted.", "systems_failure_warning": "Systems failure warning starts.", "systems_failure_defeat": "Systems failure ends combat.",
	"result_reveal": "Battle result appears.", "defeat": "Battle defeat.", "emp_charge": "EMP gains charge.", "emp_ready": "EMP ready to use.", "emp_fire": "EMP activated.",
	"core_charge": "Core weapon charging.", "asteroid": "Nearby asteroid strikes.", "support": "Allied support delivers a shot.", "scheduled": "Delayed or ongoing attack fires.",
	"status": "Persistent effect or status applied.", "tactic": "Hand tactic resolves.", "jam": "Card or weapon jam applied.", "storm": "Sector storm effect.",
	"solar": "Solar hazard effect.", "rift": "Spatial rift effect.", "approach": "Ships enter combat.", "engine": "Secondary engine bed.",
	"maneuver": "Ship maneuvers during introduction.", "ship_departure": "Ship launch and departure.", "brake": "Ship braking.",
	"ui_select": "Quiet navigation and selection.", "ui_confirm": "Positive action confirmation.", "upgrade_acquired": "Upgrade or equipment acquired.",
	"panel_open": "Interface panel opens.", "panel_close": "Interface panel closes.", "tab_change": "Interface tab changes.",
	"map_departure": "Map travel starts.", "map_engine": "Map engine loop; audition as one shot.", "map_arrival": "Map travel ends.",
	"departure": "Committed Starfront travel starts.", "arrival": "Travel arrives at its destination.", "poi_open": "Point of interest is opened.",
	"optical_transfer": "Ship-centered holographic iris closes for Engage or return; once per transfer.",
	"station_dock": "Ship docks at a station.", "contact": "Enemy contact detected.", "interception": "Incoming threat intercept warning.", "reward": "Committed positive PoI reward.",
	"result_negative": "Negative PoI outcome.", "purchase": "Confirmed station purchase.", "repair": "Confirmed station repair.",
	"turret_deploy": "Kinetic turret deployed.", "decoy_deploy": "Decoy deployed.", "ion_pulse": "Ion pulse reaches its target.", "disruption_pulse": "Disruption pulse activated.",
	"missile_neutralized": "Missile threat neutralized.", "homeworld_hit": "Homeworld sustains damage.", "mothership_warning": "Mothership advances on Homeworld.",
	"liberation_briefing": "Occupied planet briefing opens.", "liberation_reward": "Planetary liberation reward confirmed.", "turret_fire": "Strategic turret fires.", "ftl_departure": "FTL jump begins.", "reinforcement_warning": "Enemy reinforcement warning.",
}
const GROUND_CONTEXT := {
	"weapon_kinetic": "Automatic ground formations exchange volleys.", "orbital_beam": "Orbital beam card strikes the selected lane.", "orbital_shell": "Orbital missile or shell card strikes.",
	"orbital_rail": "Orbital rail attack card strikes.", "orbital_plasma": "Orbital plasma card strikes.", "orbital_arc": "Orbital arc card strikes.", "orbital_heavy": "Heavy orbital beam card strikes.",
	"armor_hit": "Formation armor absorbs damage.", "armor_break": "Formation armor reaches zero.", "body_hit": "Formation health sustains damage.", "body_heavy": "Formation sustains heavy health damage.",
	"formation_destroyed": "Ground formation destroyed.", "checkpoint_destroyed": "Defending checkpoint destroyed.", "advance": "Surviving units move to the next checkpoint.", "reinforcements": "Conquered lane redistributes units to remaining fronts.",
	"lane_secured": "A lane is secured.", "lane_lost": "A lane is lost.", "victory": "Planetary Assault victorious.", "defeat": "Planetary Assault defeated.", "withdrawal": "Player withdraws from Planetary Assault.",
	"arrival": "Planetary Assault introduction.", "hull_hit": "Ground health hit (shared event alias).", "ship_destroyed": "Ground formation destroyed (shared event alias).",
	"shield_hit": "Ground armor hit (shared event alias).", "shield_break": "Ground armor depleted (shared event alias).", "hull_repair": "Formation health restored.", "shield_restore": "Formation armor restored.",
}
const MUSIC_CONTEXT := {"title": "Title and drydock", "starsystem": "Starfront and map menus", "space": "Ordinary space combat", "ground": "Planetary Assault", "mothership": "Mothership combat"}
const MUSIC_TITLES := {
	"alkakrab_01": "Alkakrab · Sci-Fi 01", "alkakrab_02": "Alkakrab · Sci-Fi 02",
	"alkakrab_03": "Alkakrab · Sci-Fi 03", "alkakrab_08": "Alkakrab · Sci-Fi 08",
	"torone_explore_03": "Torone · Exploration 3", "torone_action_01": "Torone · Action 1",
	"torone_action_02": "Torone · Action 2", "torone_boss": "Torone · Boss",
	"zhanko_rescue": "Zhanko · Rescue Mission",
}

static func music_title(id: String) -> String:
	return MUSIC_TITLES.get(id, id.replace("_", " ").capitalize())

static func presence(group: int, roots: Array) -> Vector2i:
	# File presence is cheap; decoding/validation happens only when auditioning.
	if not Build.developer_tools(): return Vector2i.ZERO
	var ids := {}
	if group == 4:
		for pool in MusicBank.POOLS.values():
			for id in pool: ids[id] = true
	else:
		for spec in definitions(group).values():
			for id in str(spec[0]).split(" "):
				# The bundled fracture is not an installed private file.
				if id != Space.BUNDLED_SHATTER: ids[id] = true
	var present := 0
	for id in ids:
		for directory in roots:
			if FileAccess.file_exists(str(directory) + str(id) + ".ogg"):
				present += 1
				break
	return Vector2i(present, ids.size())


static func definitions(group: int) -> Dictionary:
	match group:
		0: return Space.CUES
		1: return Ground.GROUND_CUES
		2: return Interface.UI_CUES
		3: return Starfront.STARFRONT_CUES
	return {}

static func bank(group: int) -> RefCounted:
	if not Build.developer_tools(): return null
	match group:
		0: return Space.new()
		1: return Ground.new()
		2: return Interface.new()
		3: return Starfront.new()
	return null

static func context(group: int, id: String) -> String:
	if group == 0 and id == "shield_break":
		return "Original bundled electronic fracture when a shield reaches zero. No additional collapse tail."
	if group == 1 and GROUND_CONTEXT.has(id): return GROUND_CONTEXT[id]
	if group == 4: return MUSIC_CONTEXT.get(id, id.capitalize()) + " soundtrack."
	return CONTEXT.get(id, id.replace("_", " ").capitalize() + " event in " + GROUPS[group] + ".")

static func music_take(context_id: String, id: String, roots: Array = MusicBank.ROOTS) -> AudioStream:
	if not Build.developer_tools() or id not in MusicBank.POOLS.get(context_id, []): return null
	# The runtime rotation API deliberately chooses the next available track;
	# an audition must never silently pick another track when the requested take is missing.
	for directory in roots:
		var path: String = directory + id + ".ogg"
		if not FileAccess.file_exists(path): continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() > MusicBank.MAX_BYTES: continue
		var bytes := file.get_buffer(file.get_length())
		if bytes.size() < 64 or bytes.slice(0, 4).get_string_from_ascii() != "OggS": continue
		var stream := AudioStreamOggVorbis.load_from_buffer(bytes)
		if stream != null and stream.get_length() >= 1.0 and stream.get_length() <= 600.0: return stream
	return null
