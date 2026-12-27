extends RefCounted
## Session-only launch settings and enemy selection. Never advances campaign RNG.

const Variation = preload("res://scripts/expedition/system_variation.gd")
const Factions = preload("res://scripts/expedition/faction_catalog.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const MODES = ["warzone", "defense", "exploration"]
const MODE_LABELS = ["Warzone", "Starfront Defense", "Exploration"]
const MAX_STAGE = 10
const PROGRESSION_PRESETS := ["Unspent points", "First discipline milestone", "Starting discipline",
	"Cross-discipline build", "Late expedition build", "Fully developed grid"]
const PROGRESSION_NODE_COUNTS := [0, 5, 19, 12, 42, 128]
const DISCIPLINES = preload("res://scripts/expedition/skill_progression.gd").SHIP_DISCIPLINES
const Doctrines = preload("res://scripts/expedition/faction_doctrines.gd")
const Boons = preload("res://scripts/expedition/major_boons.gd")
const OVERDRIVE_STATES := ["Ready", "Charging Attack", "Charging Shields", "Recharging"]


static func configuration(mode: String, stage: int, rank: int, formation: String = "", faction: String = "", geography: Dictionary = {}) -> Dictionary:
	if mode not in MODES or stage < 1 or stage > MAX_STAGE or rank < -1 or rank > 2:
		return {}
	var result := {"mode": mode, "stage": stage, "rank": rank}
	if geography.get("replay_opening") == true: result.replay_opening = true
	if geography.get("titania_siege") == true: result.titania_siege = true
	if mode == "defense":
		if preload("res://scripts/expedition/defense_warfare.gd").available_formation(formation, stage):
			result.formation = formation
		if not faction.is_empty(): result.faction = faction
		if stage >= 3:
			for key in ["environment", "size_class", "home_region"]:
				var choices: Array = {"environment":Variation.ARCHETYPES, "size_class":Variation.SIZE_CLASSES,
					"home_region":Variation.HOME_REGIONS}[key]
				if geography.get(key) in choices: result[key] = geography[key]
			if geography.get("convoy_integrity") is int and geography.convoy_integrity in [20, 40]:
				result.convoy_integrity = geography.convoy_integrity
			if geography.get("convoy_force_pursuit") == true: result.convoy_force_pursuit = true
			if geography.get("binary") is int and geography.binary in [0, 1]: result.binary = geography.binary
	var seed_text := str(geography.get("seed", "")).strip_edges()
	if seed_text.is_valid_int() and int(seed_text) != 0:
		result.seed = seed_text
	var doctrine: String = geography.get("doctrine", "")
	if Doctrines.DEFINITIONS.has(doctrine):
		result.doctrine = doctrine
		for owner in Doctrines.FACTIONS:
			if doctrine in Doctrines.FACTIONS[owner]:
				result.doctrine_faction = owner
				if mode == "defense": result.faction = owner
	var link: String = geography.get("overdrive_link", "")
	if Boons.PRODUCTION.has(link):
		result.overdrive_link = link
		result.overdrive_state = clampi(int(geography.get("overdrive_state", 0)), 0, OVERDRIVE_STATES.size() - 1)
	var modifier: int = int(geography.get("battle_modifier", -1))
	if modifier in [0, 3, 5]: result.battle_modifier = modifier
	var progression: Variant = geography.get("progression", {})
	if progression is Dictionary and not progression.is_empty():
		result.progression = {}
		for key in ["skill_points", "upgrades", "salvage"]:
			var value := str(progression.get(key, "0"))
			result.progression[key] = clampi(int(value), 0, 999) if value.is_valid_int() else 0
		result.progression.preset = clampi(int(progression.get("preset", 0)), 0, PROGRESSION_PRESETS.size() - 1)
		if progression.get("discipline") in DISCIPLINES:
			result.progression.discipline = progression.discipline
	return result


static func enemy(state: Resource, original: Resource, slot: int, faction: Resource = null) -> Resource:
	var rank: int = state.developer_enemy_rank()
	var forced_faction: String = state.developer_test.get("doctrine_faction", "") if state.system_number == state.developer_test.get("stage") else ""
	if rank < 0 and forced_faction.is_empty():
		return original
	if (rank < 0 or original.enemy_rank == rank) and (forced_faction.is_empty() or Doctrines.faction_for(original, "") == forced_faction):
		return original
	if not forced_faction.is_empty():
		faction = Factions.find(state.rules, forced_faction)
	if rank < 0: rank = original.enemy_rank
	var pool: Array = []
	if faction != null:
		match rank:
			0: pool = Factions.roster(faction, state.system_number)
			1: pool = _matching(faction.elite_roster, rank)
			2: pool = _matching([faction.mothership], rank)
	if pool.is_empty():
		pool = _matching(state.rules.enemy_ships + Ships.ENEMIES + Factions.ships(state.rules)
			+ [state.rules.progression.mandatory_boss_profile()], rank)
	if pool.is_empty():
		return original
	var key := "%d:%d:%d:developer-enemy" % [state.seed_used, state.system_number, slot]
	return pool[posmod(hash(key), pool.size())]


static func _matching(ships: Array, rank: int) -> Array:
	var matching: Array = []
	for ship in ships:
		if ship is ShipData and ship.enemy_rank == rank and not matching.has(ship):
			matching.append(ship)
	return matching
