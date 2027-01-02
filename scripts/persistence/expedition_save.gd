extends RefCounted
# Explicit single-run codec and checked local file replacement. No scene/node serialization.
const State = preload("res://scripts/expedition_state.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Variation = preload("res://scripts/expedition/system_variation.gd")
const Warfare = preload("res://scripts/expedition/defense_warfare.gd")
const Factions = preload("res://scripts/expedition/faction_catalog.gd")
const EnvironmentData = preload("res://scripts/expedition/battle_environment.gd")
const VERSION: int = 3
const GuidedProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const PATH: String = "user://expedition_save.json"
const COUNTERS = ["hull", "salvage", "battles_won", "pressure",
	"system_number", "next_outpost_system", "station_production_purchases", "service_revision",
	"choice_amount", "last_poi_success", "upgrades_remaining", "navigation_origin",
	"pending_destination", "chasedown_index", "chasedowns_this_system", "travel_destination"]
const ENTRY_FIELDS = ["kind", "title", "system_number", "mandatory_boss", "modifier",
	"completed", "chasedown", "response", "resolution", "intercept_position",
	"objective_role", "objective_prerequisite", "objective_known", "pressure_tolerance", "pressure_sensitive", "warzone_rank", "warzone_detour", "defense_deployment", "punitive", "enemy_development"]
const OBJECTIVE_POIS = [preload("res://encounters/fuel_depot.tres"),
	preload("res://encounters/sensor_relay.tres"), preload("res://encounters/ancient_navigation_array.tres")]
const PROFILE_IDS = ["quiet", "industrial", "hostile", "ancient"]
var path: String = PATH
var error: String = ""
var warning: String = ""
var revision: int = 0


static func _catalog(items: Array) -> Dictionary:
	var result: Dictionary = {}
	for item in items:
		result[item.resource_path] = item
	return result


static func _integer(value: Variant, low: int, high: int = 1000000000) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and value >= low and value <= high


static func _int_map(value: Variant, keys: Array, low: int) -> bool:
	if not value is Dictionary: return false
	for key in value:
		if key not in keys or not _integer(value[key], low): return false
	return true


static func _valid_homeworld_outcome(value: Variant, cards: Dictionary, hull_capacity: int) -> bool:
	if not value is Dictionary or not value.get("secured") is bool or not value.secured:
		return false
	if not _integer(value.get("maximum_integrity"), 1, 200):
		return false
	if not _integer(value.get("integrity"), 1, int(value.maximum_integrity)):
		return false
	if not _integer(value.get("player_hull"), 1, hull_capacity + State.Repairs.STATION_PLATING_LIMIT) or not _integer(value.get("salvage"), 0):
		return false
	if not _int_map(value.get("production_upgrades"), State.PRODUCTION, 0) or not value.get("card_upgrades") is Dictionary:
		return false
	for id in value.card_upgrades:
		if not cards.has(id) or not _integer(value.card_upgrades[id], 1, mini(cards[id].max_upgrades, cards[id].upgrade_effects.size())):
			return false
	return true


static func _valid_warzone_outcome(value: Variant) -> bool:
	if not value is Dictionary or not value.get("secured") is bool or not value.secured:
		return false
	if value.get("grade") not in ["Decisive Victory", "Hard-Fought Victory", "Pyrrhic Victory"]:
		return false
	for key in ["allied_fleets", "allied_strength", "hostile_strength", "player_victories", "clock_ms", "salvage"]:
		if not _integer(value.get(key), 0): return false
	if value.has("effort"):
		if not _integer(value.effort, 1, 1000) or not _integer(value.get("objective_count"), 2, 12):
			return false
		if not value.get("infrastructure") is Array or value.infrastructure.size() > 60:
			return false
		for key in value.infrastructure:
			if not key is String or key.length() > 40: return false
		for field in ["disruptions", "command_positions"]:
			if not value.get(field) is Array or value[field].size() > 12: return false
			for id in value[field]:
				if not _integer(id, 0, 11): return false
		if value.command_positions.is_empty() or not value.get("node_owners") is Array 			or value.node_owners.size() not in range(9, 13): return false
		for owner in value.node_owners:
			if owner not in State.Warzone.OWNER: return false
	else:
		if not _integer(value.get("objective_count"), State.Warzone.REQUIRED_OBJECTIVES, State.Warzone.OBJECTIVES.size()):
			return false
	var survival: Variant = value.get("survival")
	return (survival is float or survival is int) and is_finite(survival) and survival >= 0 and survival <= 1


static func _entry(value: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in ENTRY_FIELDS:
		if value.has(key): result[key] = value[key].duplicate() if key == "intercept_position" else value[key]
	if value.kind == "battle":
		result.enemy_id = value.get("enemy_data", Ships.ENEMIES[int(value.get("enemy", 0))]).resource_path
	else:
		result.poi_id = value.poi.resource_path
	return result


static func encode(state: Resource) -> Dictionary:
	var deck: Dictionary = state.deck_snapshot()
	# v1 wire shape groups these fields under navigation; ownership is now separate in memory.
	var navigation_data: Dictionary = state.navigation.snapshot()
	navigation_data.merge(state.chasedown_roll_policy.snapshot())
	var data: Dictionary = {"metagame_version": 3, "game_mode": state.game_mode, "defense": state.defense.snapshot() if state.is_defense() else {}, "pressure": state.pressure,
		"system_profile": state.system_profile, "ftl_access": state.ftl_access,
		"environmental_instances": state.environmental_instances.duplicate(true),
		"encounter_positions": state.encounter_positions.duplicate(true),
		"navigation": navigation_data, "ship_id": Ships.PLAYERS[state.player_ship].resource_path,
		"seed": str(state.seed_used), "system_name": state.system_name,
		"pending_choice": state.pending_choice, "last_outcome": state.last_outcome,
		"production_upgrades": state.production_upgrades.duplicate(),
		"bonuses": state.pending_bonuses.duplicate(), "penalties": state.pending_penalties.duplicate(),
		"acquired": deck.acquired, "removed": deck.removed,
		"signatures_enabled": deck.signatures_enabled,
		"upgrades": {}, "upgraded_this_event": deck.upgraded_this_event,
		"offers": deck.offers,
		"pending_card": deck.pending_card,
		"encounters": [], "service": _entry(state.service) if not state.service.is_empty() else {}, "rng": {}}
	if state.player_ship == Ships.TITANIA_INDEX and not state.legacy_titania:
		if state.siege_titania: data.titania_siege_revision = true
		else: data.titania_hull_revision = true
	for key in COUNTERS: data[key] = state.get(key)
	if not state.guided.is_empty(): data.guided = state.guided.duplicate()
	if state.uses_skill_grid():
		data.progression_version = State.SkillProgress.GRID
		data.skill_progression = state.skills.snapshot()
		data.unequipped = state._deck.unequipped.keys()
		data.arsenal = state.arsenal.snapshot()
		data.major_boons = state.boons.snapshot()
		if state.enemy_development_from > 0:
			data.enemy_development_from = state.enemy_development_from
			data.faction_doctrines = state.faction_doctrines.duplicate()
	if not state.homeworld_outcome.is_empty():
		data.homeworld_outcome = state.homeworld_outcome.duplicate(true)
	if state.is_warzone() or not state.warzone_campaign_enabled:
		data.warzone_campaign_enabled = state.warzone_campaign_enabled
	if state.is_defense() or state.is_warzone(): data.faction_id = state.faction_id
	if state.is_warzone(): data.warzone = state.warzone.snapshot()
	if not state.warzone_outcome.is_empty(): data.warzone_outcome = state.warzone_outcome.duplicate(true)
	if state.playtest_milestone_acknowledged: data.playtest_milestone_acknowledged = true
	if state.starfront_playtest_complete: data.starfront_playtest_complete = true
	if state.ship() in [State.Deck.GANYMEDE, State.Deck.THUNDERBOLT] and deck.revised_starting_decks:
		data.revised_starting_decks = true
	if deck.specialized_starting_decks: data.specialized_starting_decks = true
	if deck.trap_starting_decks: data.trap_starting_decks = true
	if deck.tactical_starting_decks: data.tactical_starting_decks = true
	if deck.persistent_starting_decks: data.persistent_starting_decks = true
	if state.is_defense() and state.defense_poi_version > 0: data.defense_poi_version = state.defense_poi_version
	if deck.batch.active: data.card_batch = deck.batch
	if state.is_defense(): data.defense_poi_effects = state.poi_effects.snapshot()
	if state.is_defense() and state.decoys > 0: data.decoys = state.decoys
	if state.turret_inventory > 0: data.turret_inventory = state.turret_inventory
	if state.is_defense() and not state.pulse_inventory.is_empty(): data.pulse_inventory = state.pulse_inventory.duplicate()
	if state.is_defense(): data.temporal_rift_schedule = state.rifts.snapshot()
	if not state.system_variation.is_empty(): data.system_variation = state.system_variation.duplicate(true)
	if not state.previous_defense_environment.is_empty() and not state.is_defense():
		data.previous_defense_environment = state.previous_defense_environment
	if state.layout_expansion > 0.0: data.layout_expansion = state.layout_expansion
	if state.orbit_clearance > 0.0: data.orbit_clearance = state.orbit_clearance
	data.upgrades = deck.upgrades
	for entry in state.encounters: data.encounters.append(_entry(entry))
	for key in ["rng", "station_rng", "chasedown_rng"]:
		var generator: RandomNumberGenerator = state.get(key)
		data.rng[key] = {"seed": str(generator.seed), "state": str(generator.state)}
	return data


func _decode_entry(value: Variant, ships: Dictionary, pois: Dictionary, development_cards: Dictionary) -> Dictionary:
	if not value is Dictionary: return {}
	if value.get("kind") not in ["battle", "poi", "service"]: return {}
	if not value.get("title") is String or value.title.length() > 512: return {}
	if not value.get("completed") is bool: return {}
	for key in value:
		if key not in ENTRY_FIELDS + ["enemy_id", "poi_id", "charge_awarded"]: return {}
		if key in ["mandatory_boss", "charge_awarded", "chasedown", "objective_known", "pressure_sensitive", "punitive"] and not value[key] is bool: return {}
		if key in ["system_number", "modifier", "response", "objective_prerequisite", "pressure_tolerance"] and not _integer(value[key], -1): return {}
	if value.has("intercept_position"):
		var at: Variant = value.intercept_position
		if not value.get("chasedown", false) or not at is Array or at.size() not in [2,3]: return {}
		for coordinate in at:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)) or absf(float(coordinate)) > 10000: return {}
	if value.has("resolution") and value.resolution not in ["escaped", "defeated", "convoy_strike"]: return {}
	if value.has("objective_role") and value.objective_role not in ["", "access", "prerequisite"]: return {}
	if value.has("warzone_detour") and (value.kind != "poi" or not _integer(value.warzone_detour, 0, 2)): return {}
	var result: Dictionary = value.duplicate(true)
	result.erase("charge_awarded")
	for key in ["system_number", "modifier", "response", "objective_prerequisite", "pressure_tolerance", "warzone_rank", "warzone_detour"]:
		if result.has(key): result[key] = int(result[key])
	if (value.has("defense_deployment") or value.has("punitive") or value.has("enemy_development")) and value.kind != "battle": return {}
	if value.kind == "battle":
		if value.has("warzone_rank") and not _integer(value.warzone_rank, 1, 2): return {}
		if not ships.has(value.get("enemy_id")): return {}
		if not _integer(value.get("modifier"), 0, State.Modifiers.NAMES.size() - 1): return {}
		result.enemy_data = ships[value.enemy_id]
		if value.has("defense_deployment") and not Warfare.valid_deployment(value.defense_deployment, result.enemy_data): return {}
		if value.has("enemy_development"):
			if not State.EnemyDevelopment.valid_record(value.enemy_development, development_cards): return {}
			result.enemy_development = State.EnemyDevelopment.restored_record(value.enemy_development)
		result.enemy = maxi(0, Ships.ENEMIES.find(result.enemy_data))
		result.erase("enemy_id")
	else:
		if not pois.has(value.get("poi_id")): return {}
		result.poi = pois[value.poi_id]
		result.erase("poi_id")
	return result


# Returns null on any invalid reference/shape; never loads a path supplied by a save.
func decode(data: Variant, configuration: Resource = Rules) -> Resource:
	# Only a playable restore needs the derived collision bodies. Reconstruct
	# them once, after all checks, never for discarded validation candidates.
	var state := _decode_checkpoint(data, configuration)
	if state != null: state.refresh_defense_bodies()
	return state


func _decode_checkpoint(data: Variant, configuration: Resource = Rules) -> Resource:
	if not data is Dictionary: return null
	if not _valid_encounter_positions(data): return null
	var legacy: bool = not data.has("metagame_version")
	if legacy:
		data = _migrate_legacy(data)
		if data.is_empty(): return null
	if not _integer(data.get("metagame_version"), 1, 3): return null
	var variation: Variant = data.get("system_variation", {})
	if not Variation.valid(variation): return null
	var later: bool = variation.get("version") == 2
	var weather: Dictionary = variation.get("weather", {})
	if not EnvironmentData.valid_instances(data.get("environmental_instances", []),
		int(weather.get("storms", 2)), int(weather.get("rift_cap", 1))): return null
	if weather.is_empty() and data.get("environmental_instances", []).any(func(item): return item.generation.get("front", false)):
		return null
	if not State.SystemLayout.valid_expansion(data.get("layout_expansion", 0.0), later): return null
	if later and (not _integer(data.get("system_number"), 3, 1000000)
		or not Variation.number(float(data.layout_expansion) / float(variation.geometry_scale),
			1.0 - 0.00001, State.SystemLayout.MAX_EXPANSION + 0.00001)):
		return null
	if data.has("previous_defense_environment") and data.previous_defense_environment not in Variation.ARCHETYPES: return null
	if data.has("system_variation") and data.get("game_mode", "exploration") != "defense": return null
	var orbit_clearance: Variant = data.get("orbit_clearance", 0.0)
	if not (orbit_clearance is float or orbit_clearance is int) or not is_finite(float(orbit_clearance)) or orbit_clearance < 0.0 or orbit_clearance > 1.0: return null
	if data.metagame_version >= 2 and (not data.get("game_mode") is String or not data.get("defense") is Dictionary): return null
	var mode: String = data.game_mode if data.metagame_version >= 2 else "exploration"
	if mode != "defense" and data.metagame_version >= 2 and not data.defense.is_empty(): return null
	if mode not in ["exploration", "defense", "warzone"] or data.has("warzone") != (mode == "warzone"): return null
	if data.get("system_profile") not in PROFILE_IDS or not data.get("ftl_access") is bool: return null
	var players: Dictionary = _catalog(Ships.PLAYERS)
	var enemies: Dictionary = _catalog(Ships.ENEMIES + configuration.enemy_ships + [configuration.progression.mandatory_boss_profile()] + Factions.ships(configuration))
	for faction in Factions.eligible(configuration):
		enemies.merge(_catalog(Factions.defense_elites(faction)))
	var pois: Dictionary = _catalog(configuration.pois + [configuration.trading_outpost] + OBJECTIVE_POIS + State.WarzoneOperation.OBJECTIVE_MODELS + State.WarzoneOperation.Discoveries.POIS)
	var cards: Dictionary = _catalog(Cards.CARDS)
	if not players.has(data.get("ship_id")): return null
	if not data.get("titania_siege_revision", false) is bool: return null
	if not data.get("titania_hull_revision", false) is bool: return null
	if data.get("titania_siege_revision", false) and data.get("titania_hull_revision", false): return null
	if (data.get("titania_siege_revision", false) or data.get("titania_hull_revision", false)) and players[data.ship_id] != Ships.PLAYERS[Ships.TITANIA_INDEX]: return null
	if not data.get("revised_starting_decks", false) is bool: return null
	if not data.get("specialized_starting_decks", false) is bool: return null
	if not data.get("trap_starting_decks", false) is bool: return null
	if not data.get("tactical_starting_decks", false) is bool: return null
	if not data.get("persistent_starting_decks", false) is bool: return null
	if not data.get("seed") is String or not data.seed.is_valid_int(): return null
	for key in ["system_name", "last_outcome", "pending_choice", "pending_card"]:
		if not data.get(key) is String or data[key].length() > 65536: return null
	if data.pending_choice not in ["", "card", "card_batch", "battle_reward", "upgrade", "replace", "resource", "production"]: return null
	for key in COUNTERS:
		var minimum: int = -3 if key in ["navigation_origin", "travel_destination", "pending_destination"] else (-1 if key in ["chasedown_index", "last_poi_success"] else 0)
		if not _integer(data.get(key), minimum): return null
	if data.hull <= 0 or data.system_number < 1 or data.salvage < 0: return null
	if int(data.last_poi_success) not in [-1, 0, 1]: return null
	if not _int_map(data.get("production_upgrades"), State.PRODUCTION, 0): return null
	var modifier_keys: Array = State.RESOURCES + ["shields", "emp_pulse_charge", "emp_pulse_offline"]
	if not _int_map(data.get("bonuses"), modifier_keys, 0) or not _int_map(data.get("penalties"), modifier_keys, -1000000000): return null
	for key in ["acquired", "removed", "upgraded_this_event", "offers"]:
		if not data.get(key) is Array or data[key].size() > Cards.CARDS.size(): return null
		var seen: Dictionary = {}
		for id in data[key]:
			if not cards.has(id) or seen.has(id): return null
			seen[id] = true
	if data.pending_card != "" and not cards.has(data.pending_card): return null
	if data.pending_choice == "replace" and data.pending_card == "": return null
	if data.pending_choice in ["card", "battle_reward"] and data.offers.is_empty(): return null
	if not data.get("upgrades") is Dictionary: return null
	for id in data.upgrades:
		if not cards.has(id) or not _integer(data.upgrades[id], 1, mini(cards[id].max_upgrades, cards[id].upgrade_effects.size())): return null
	if not data.get("encounters") is Array or data.encounters.is_empty() or data.encounters.size() > 100: return null
	var entries: Array[Dictionary] = []
	# One lookup per payload, shared only by its enemy record checks.
	var development_cards := {}
	for value in data.encounters:
		if development_cards.is_empty() and value is Dictionary and value.has("enemy_development"):
			development_cards = State.Doctrines.card_catalog()
		var entry: Dictionary = _decode_entry(value, enemies, pois, development_cards)
		if entry.is_empty() or entry.kind == "service": return null
		entries.append(entry)
	if mode != "defense" and entries.any(func(item): return item.has("punitive") or item.get("resolution") == "convoy_strike"):
		return null
	if mode == "exploration" and not _valid_objectives(entries, data.ftl_access): return null
	if not data.get("service") is Dictionary: return null
	var service: Dictionary = {}
	if not data.service.is_empty():
		service = _decode_entry(data.service, enemies, pois, development_cards)
		if service.is_empty() or service.kind != "service": return null
	elif mode == "warzone":
		service = State.WarzoneOperation.protected_outpost(configuration)
	for key in ["navigation_origin", "pending_destination", "chasedown_index", "travel_destination"]:
		if data[key] >= entries.size(): return null
	if data.chasedown_index >= 0 and not entries[int(data.chasedown_index)].get("chasedown", false): return null
	if not data.get("rng") is Dictionary: return null
	for key in ["rng", "station_rng", "chasedown_rng"]:
		var generator: Variant = data.rng.get(key)
		if not generator is Dictionary: return null
		for field in ["seed", "state"]:
			if not generator.get(field) is String or not generator[field].is_valid_int(): return null
	var state = State.new()
	var progression_version: Variant = data.get("progression_version", State.SkillProgress.LEGACY)
	if not _integer(progression_version, State.SkillProgress.LEGACY, State.SkillProgress.GRID):
		return null
	state.player_ship = Ships.PLAYERS.find(players[data.ship_id])
	state.siege_titania = state.player_ship == Ships.TITANIA_INDEX and data.get("titania_siege_revision", false)
	state.legacy_titania = state.player_ship == Ships.TITANIA_INDEX and not state.siege_titania and not data.get("titania_hull_revision", false)
	if int(progression_version) == State.SkillProgress.GRID:
		state.skills.begin(state.starting_discipline(), State.SkillProgress.GRID)
		if not state.skills.restore(data.get("skill_progression"), state.starting_discipline(),
				State.SkillGraph.nodes(), int(data.system_number)):
			return null
	if not data.get("faction_id", "") is String or data.get("faction_id", "").length() > 128: return null
	state.faction_id = data.get("faction_id", "")
	if not data.get("navigation") is Dictionary or not state.navigation.restore(data.navigation): return null
	if not state.chasedown_roll_policy.restore(data.navigation): return null
	if not _valid_navigation(data, entries): return null
	# Version 2 defense saves predate reserve identities. Reuse the existing
	# attacker profile without consuming the saved gameplay RNG.
	var migrated_reserves: Array = []
	if mode == "defense" and data.metagame_version == 2 and not data.defense.get("complete", false):
		if entries.size() < 3 or entries[0].kind != "battle": return null
		for i in range(configuration.defense_tuning.maximum_reinforcements):
			migrated_reserves.append(entries.size())
			var reserve: Dictionary = entries[0].duplicate(true)
			reserve.completed = false
			reserve.erase("resolution")
			entries.append(reserve)
	state.game_mode = mode
	if not data.get("warzone_campaign_enabled", configuration.warzone_campaign_enabled) is bool:
		return null
	state.warzone_campaign_enabled = data.get("warzone_campaign_enabled", configuration.warzone_campaign_enabled)
	if mode == "warzone" and not state.warzone_campaign_enabled: return null
	if data.has("decoys"):
		if mode != "defense" or not _integer(data.decoys, 0, State.DECOY_CAPACITY): return null
		state.decoys = int(data.decoys)
	if data.has("turret_inventory"):
		if not _integer(data.turret_inventory, 0, State.TURRET_INVENTORY_CAPACITY): return null
		state.turret_inventory = int(data.turret_inventory)
	if data.has("pulse_inventory"):
		if mode != "defense" or not data.pulse_inventory is Dictionary: return null
		for kind in data.pulse_inventory:
			if kind not in State.Pulses.KINDS or not _integer(data.pulse_inventory[kind], 1, State.Pulses.CAPACITY): return null
			state.pulse_inventory[kind] = int(data.pulse_inventory[kind])
	if data.has("defense_poi_version"):
		if mode != "defense" or not _integer(data.defense_poi_version,1,1): return null
		state.defense_poi_version = int(data.defense_poi_version)
	state.system_variation = variation.duplicate(true)
	state.previous_defense_environment = data.get("previous_defense_environment", variation.get("archetype", ""))
	state.layout_expansion = float(data.get("layout_expansion", 0.0))
	state.orbit_clearance = float(orbit_clearance)
	if mode == "defense":
		if data.metagame_version >= 3:
			for key in ["reinforcement_remaining", "reinforcements_spawned", "deferred_seconds"]:
				if not data.defense.has(key): return null
			if not data.defense.get("units") is Array: return null
			for unit in data.defense.units:
				if not unit is Dictionary or not unit.has("reinforcement") or not unit.has("spawned"): return null
		state.defense = State.Defense.new()
		if later: state.defense.geometry = state.system_variation
		var elite: Resource = null
		if data.defense.has("convoy"):
			if not data.defense.convoy is Dictionary: return null
			var faction := Factions.find(configuration, state.faction_id)
			elite = enemies.get(data.defense.convoy.get("elite"))
			if faction == null or elite not in Factions.defense_elites(faction, int(data.system_number)): return null
		if not state.defense.restore(data.defense, configuration.defense_tuning, entries, state.layout_expansion, int(data.system_number), elite, configuration.starfront_rules):
			return null
		if not state.pulse_inventory.is_empty() and state.defense.invasion == null: return null
		var response_count: int = configuration.chasedown_responses.size()
		if State.InterceptionPreparations.generated_for(state.defense.unit_for(state.defense.contact)):
			response_count = State.InterceptionPreparations.CHOICE_COUNT
		if state.defense.contact_response >= response_count: return null
		if state.turret_inventory > 0 and State.Defense.Installations.purchased_count(state.defense.turrets) + state.turret_inventory > 2: return null
		if later and not _valid_defense_geometry(state): return null
		if not migrated_reserves.is_empty(): state.defense.add_reserves(migrated_reserves)
		if state.defense.failed() or state.defense.anchors.has(State.SERVICE_INDEX) != not service.is_empty(): return null
		if (state.defense.contact >= 0 or state.defense.missiles.pending >= 0) and state.navigation.leg_active: return null
	if data.has("homeworld_outcome"):
		var outcome: Variant = data.homeworld_outcome
		if mode == "exploration" or not _valid_homeworld_outcome(outcome, cards, state.hull_capacity()):
			return null
		if data.system_number == 1 and (mode != "defense" or not state.defense.complete or outcome.integrity != state.defense.integrity
				or outcome.maximum_integrity != state.defense.tuning.base_integrity):
			return null
		state.homeworld_outcome = outcome.duplicate(true)
		for key in ["integrity", "maximum_integrity", "player_hull", "salvage"]:
			state.homeworld_outcome[key] = int(outcome[key])
		for key in ["production_upgrades", "card_upgrades"]:
			for id in outcome[key]:
				state.homeworld_outcome[key][id] = int(outcome[key][id])
	if mode != "defense" and entries.any(func(entry): return entry.has("defense_deployment")): return null
	if mode != "warzone" and entries.any(func(entry): return entry.has("warzone_detour")): return null
	if mode == "warzone":
		if data.system_number != State.CampaignSupport.WARZONE_SYSTEM or data.navigation.position.size() != 3:
			return null
		if not data.warzone is Dictionary: return null
		state.warzone = State.WarzoneOperation.Sector.new() if data.warzone.has("lattice") else State.Warzone.new()
		if not state.warzone.restore(data.warzone, configuration.warzone_tuning) or state.warzone.complete != data.ftl_access:
			return null
		var reserve: bool = state.warzone.is_lattice() and state.warzone.has_reserves()
		var extra_contact: bool = reserve and state.warzone.expanded_roster
		var expected_count: int = State.Warzone.HOSTILE_GROUPS + state.warzone.objectives.size() \
			+ int(reserve) + int(extra_contact)
		var discovery_count: int = entries.size() - expected_count
		var points: Dictionary = data.get("encounter_positions", {})
		var procedural: bool = state.warzone.is_lattice() and not state.warzone.roles.is_empty()
		if discovery_count < 0 or discovery_count > State.WarzoneOperation.Discoveries.MAX_DISCOVERIES \
			or (discovery_count != 0 and not procedural) or points.size() != discovery_count:
			return null
		var discovered: Array[Resource] = []
		var positions: Array[Vector3] = []
		for index in entries.size():
			if index < expected_count and entries[index].has("warzone_detour"): return null
			if index >= expected_count:
				if (state.warzone.economy != null if procedural else false) != entries[index].has("warzone_detour"): return null
				var poi: Resource = entries[index].get("poi")
				if entries[index].kind != "poi" or poi not in State.WarzoneOperation.Discoveries.POIS \
					or poi in discovered or entries[index].has("objective_role") or not points.has(str(index)):
					return null
				var point := State.Defense.point(points[str(index)])
				var bounds := State.SystemLayout.bounds(float(data.get("layout_expansion", 0.0)))
				if absf(point.y) > 0.001 or not bounds.has_point(Vector2(point.x, point.z)): return null
				if state.warzone.objectives.any(func(node): return point.distance_to(node.position) < 4.7) \
					or positions.any(func(other): return point.distance_to(other) < 4.7): return null
				discovered.append(poi)
				positions.append(point)
			elif index < State.Warzone.HOSTILE_GROUPS or \
				(reserve and index == State.Warzone.HOSTILE_GROUPS + state.warzone.objectives.size()) or \
				(extra_contact and index == expected_count - 1):
				if (entries[index].kind != "battle" or entries[index].completed == state.warzone.active(state.warzone_fleet(index))
					or entries[index].has("warzone_rank") != state.warzone.is_lattice()):
					return null
			elif entries[index].kind != "poi" or entries[index].completed:
				return null
		if data.has("warzone_outcome") != state.warzone.complete:
			return null
	if data.has("warzone_outcome"):
		if mode == "exploration" or data.system_number < State.CampaignSupport.WARZONE_SYSTEM or not _valid_warzone_outcome(data.warzone_outcome):
			return null
		state.warzone_outcome = data.warzone_outcome.duplicate(true)
		for key in ["objective_count", "allied_fleets", "allied_strength", "hostile_strength", "player_victories", "clock_ms", "salvage"]:
			state.warzone_outcome[key] = int(data.warzone_outcome[key])
		if state.warzone_outcome.has("effort"):
			state.warzone_outcome.effort = int(state.warzone_outcome.effort)
			for field in ["disruptions", "command_positions"]:
				state.warzone_outcome[field] = state.warzone_outcome[field].map(func(id): return int(id))
	if data.has("defense_poi_effects"):
		if mode != "defense" or not state.poi_effects.restore(data.defense_poi_effects): return null
		var source: int = state.poi_effects.extraction_source
		if source >= 0:
			if state.defense.complete or state.defense_poi_version != 1 or source >= entries.size(): return null
			var mining: Dictionary = entries[source]
			if mining.kind != "poi" or not mining.completed or mining.poi.resource_path != "res://encounters/mining_operation.tres": return null
	state.bind_defense_movement()
	state.system_profile = data.system_profile
	state.ftl_access = data.ftl_access
	state.rules = configuration
	state.seed_used = int(data.seed)
	for key in COUNTERS:
		if key != "upgrades_remaining": state.set(key, int(data[key]))
	if state.uses_skill_grid():
		if data.has("enemy_development_from"):
			if not _integer(data.enemy_development_from, 1, state.system_number + 1) or not State.Doctrines.valid_selection(data.get("faction_doctrines")):
				return null
			state.enemy_development_from = int(data.enemy_development_from)
			state.faction_doctrines = data.faction_doctrines.duplicate()
		else:
			state.enemy_development_from = state.system_number + 1
			state.faction_doctrines = State.Doctrines.select(state.seed_used)
	var milestone: Variant = data.get("playtest_milestone_acknowledged", false)
	if not milestone is bool: return null
	if milestone and (state.system_number < State.CampaignSupport.WARZONE_SYSTEM or state.warzone_outcome.is_empty()):
		return null
	state.playtest_milestone_acknowledged = milestone
	state.system_name = data.system_name
	state.last_outcome = data.last_outcome
	state.production_upgrades = data.production_upgrades.duplicate()
	state.pending_bonuses = data.bonuses.duplicate()
	state.pending_penalties = data.penalties.duplicate()
	for values in [state.production_upgrades, state.pending_bonuses, state.pending_penalties]:
		for key in values: values[key] = int(values[key])
	# Older v1 checkpoints may still contain the superseded continuation command.
	if state.pending_destination >= 0 and state.chasedown_index >= 0:
		state.travel_destination = -1
	state.environmental_instances = data.get("environmental_instances", []).duplicate(true)
	if later:
		var bounds := State.SystemLayout.bounds(state.layout_expansion)
		for item in state.environmental_instances:
			if item.position.is_empty() or item.region.is_empty(): return null
			var center := Vector2(item.position[0], item.position[2])
			if not bounds.grow(0.001).has_point(center): return null
			if item.type == EnvironmentData.Solar.TYPE:
				if not center.is_zero_approx() or not is_equal_approx(float(item.configuration.star_radius), float(variation.star_radius)):
					return null
			elif item.type == EnvironmentData.Storms.TYPE:
				var axes := Vector2(item.region.axes[0], item.region.axes[2])
				var angle: float = item.region.angle
				var front: bool = item.generation.get("front", false)
				if front != not weather.is_empty(): return null
				var extent := EnvironmentData.Storms.planar_extent(axes, angle) if front else Vector2(
					absf(cos(angle)) * axes.x + absf(sin(angle)) * axes.y,
					absf(sin(angle)) * axes.x + absf(cos(angle)) * axes.y)
				if not bounds.grow(0.001).encloses(Rect2(center - extent, extent * 2.0)): return null
	var active_rifts := State.TemporalRift.active_all(state.environmental_instances)
	if state.is_defense():
		state.rifts.configure(variation)
		state.rifts.reset(state.seed_used, state.system_number, state.defense.tuning.rift_initial_delay)
		if data.has("temporal_rift_schedule"):
			if not state.rifts.restore(data.temporal_rift_schedule): return null
			if not active_rifts.all(func(item): return state.rifts.valid_active(item, state.defense)): return null
		elif not active_rifts.is_empty() or not weather.is_empty(): return null
	elif not active_rifts.is_empty() or data.has("temporal_rift_schedule"): return null
	state.encounter_positions = data.get("encounter_positions", {}).duplicate(true)
	state.encounters = entries
	if state.uses_skill_grid():
		if data.has("major_boons"):
			if not state.boons.restore(data.major_boons): return null
		else:
			var completed: int = maxi(state.skills.completed_system, state.system_number - 1)
			if state.system_number == 1 and state.system_objective_complete():
				completed = 1
			state.boons.award(completed)
	state.service = service
	state.guided = GuidedProgress.restore(data.get("guided"), state.encounters.size())
	var batch: Variant = data.get("card_batch", {"active":false,"queue":[],"protected":[]})
	if not batch is Dictionary or batch.size() != 3 or not batch.get("active") is bool or not batch.get("queue") is Array or batch.queue.size() > 2: return null
	if not batch.get("protected") is Array or batch.protected.size() > 1: return null
	if batch.active and mode != "defense": return null
	if not batch.active and (not batch.queue.is_empty() or not batch.protected.is_empty() or data.pending_choice == "card_batch"): return null
	if batch.active and data.pending_choice not in ["card_batch","replace"]: return null
	var batch_ids: Array = data.offers if data.pending_choice == "card_batch" else batch.queue.duplicate()
	if data.pending_choice == "card_batch" and (data.offers.size() != 2 or not batch.queue.is_empty() or not batch.protected.is_empty()): return null
	if batch.active and data.pending_choice == "replace": batch_ids.append(data.pending_card)
	if batch.active and data.pending_choice == "replace" and batch_ids.size() + batch.protected.size() != 2: return null
	var batch_seen := {}
	for id in batch_ids:
		if not cards.has(id) or batch_seen.has(id) or cards[id].tier != 1 or cards[id].signature_ship >= 0: return null
		batch_seen[id] = true
	for id in batch.protected:
		if not cards.has(id) or cards[id].tier != 1 or batch_seen.has(id): return null
	state.restore_deck(data, cards)
	var owned: Dictionary = {}
	for card in state.player_pool(): owned[card.identity_key()] = true
	if int(progression_version) == State.SkillProgress.GRID:
		if not data.get("unequipped") is Array or not data.removed.is_empty() or batch.active:
			return null
		if not state.arsenal.restore(data.get("arsenal"), owned):
			return null
		for id in data.unequipped:
			if not owned.has(id) or cards[id].signature_ship >= 0 or state._deck.unequipped.has(id):
				return null
			state._deck.unequipped[id] = true
		for id in state.skills.purchased:
			var node: Dictionary = State.SkillGraph.nodes()[id]
			if node.effect == "card" and not owned.has(node.card):
				return null
		if state.player_pool().size() not in range(state._deck.minimum_equipped(state.ship()), state.deck_limit() + 1):
			return null
		if not _valid_grid_choice(state, data): return null
		if state.hull > state.hull_capacity() + State.Repairs.STATION_PLATING_LIMIT:
			return null
	elif data.has("skill_progression") or data.has("unequipped") or data.has("arsenal"):
		return null
	if batch.active:
		if state.deck_limit() < 2: return null
		for id in batch.protected:
			if not owned.has(id): return null
		for id in batch_ids:
			if owned.has(id): return null
	for id in data.upgrades:
		if not owned.has(id): return null
	for id in data.upgraded_this_event:
		if not owned.has(id): return null
	for key in ["rng", "station_rng", "chasedown_rng"]:
		var generator: RandomNumberGenerator = state.get(key)
		generator.seed = int(data.rng[key].seed)
		generator.state = int(data.rng[key].state)
	var starfront_complete: Variant = data.get("starfront_playtest_complete", false)
	if not starfront_complete is bool: return null
	if starfront_complete and (state.system_number != 1 or not state.is_defense() or not state.can_jump()): return null
	state.starfront_playtest_complete = starfront_complete
	return state


# Validate after restoring ownership, equipment and paid offers. Grid runs
# never use destructive replacement or the legacy battle reward picker.
static func _valid_grid_choice(state: Resource, data: Dictionary) -> bool:
	if not data.pending_card.is_empty(): return false
	if data.pending_choice in ["", "resource", "production"]:
		return data.offers.is_empty() and data.upgrades_remaining == 0
	var post: Dictionary = state.planetary_post(state.navigation_origin)
	if not post.get("liberated", false) or post.attempts < 1 or not data.upgraded_this_event.is_empty():
		return false
	if data.pending_choice == "upgrade":
		return post.reward == State.LIBERATION_UPGRADE and data.upgrades_remaining == 1 \
			and data.offers.is_empty() and not state.upgrade_candidates().is_empty()
	if data.pending_choice != "card" or post.reward != State.LIBERATION_CARD or data.upgrades_remaining != 0:
		return false
	var eligible := {}
	for card in state.available_reward_cards():
		if card.tier < 3 and card.identity_key() not in state.arsenal.random_offers:
			eligible[card.identity_key()] = true
	return data.offers.size() == mini(5, eligible.size()) and data.offers.all(func(id): return eligible.has(id))


# Payload migration is deterministic and rewardless: retain every existing encounter,
# deck ledger, outcome and RNG stream, adding an always-viable route only when needed.
static func _migrate_legacy(original: Dictionary) -> Dictionary:
	if not _integer(original.get("ftl_charge"), 0) or not _integer(original.get("required_ftl_charge"), 1): return {}
	if not original.get("encounters") is Array: return {}
	for key in ["navigation_origin", "travel_destination", "pending_destination", "chasedown_index"]:
		if not _integer(original.get(key), -2): return {}
	var data: Dictionary = original.duplicate(true)
	data.metagame_version = 1
	data.system_profile = "industrial"
	data.pressure = 0
	data.ftl_access = int(data.ftl_charge) >= int(data.required_ftl_charge)
	data.erase("ftl_charge")
	data.erase("required_ftl_charge")
	for entry in data.encounters:
		if not entry is Dictionary: return {}
		if entry.get("completed", false) and not entry.get("chasedown", false): data.pressure += 1
		entry.erase("charge_awarded")
	if not data.ftl_access:
		data.encounters.append({"kind": "poi", "poi_id": OBJECTIVE_POIS[0].resource_path,
			"title": OBJECTIVE_POIS[0].title, "completed": false, "objective_role": "access",
			"objective_prerequisite": -1, "objective_known": false, "pressure_sensitive": false,
			"pressure_tolerance": 12})
	var traveling: bool = int(data.get("travel_destination", -1)) != -1
	var position: Array = []
	var chase: int = int(data.get("chasedown_index", -1))
	if chase >= 0 and chase < data.encounters.size():
		var entry: Dictionary = data.encounters[chase]
		if entry.get("chasedown", false) and not entry.get("completed", false):
			traveling = false
			data.travel_destination = -1
			var saved: Variant = entry.get("intercept_position", [])
			if not saved is Array: return {}
			if saved.size() == 3: position = saved.duplicate()
			elif saved.size() == 2: position = [saved[0], 0.0, saved[1]]
	data.navigation = {"position": position, "target": [], "leg_active": traveling,
		"rolled_this_leg": traveling, "cooldown_remaining": 10.0}
	# Older numeric travel has no world target; presentation restores it from the marker.
	return data


static func _valid_objectives(entries: Array[Dictionary], access: bool) -> bool:
	var routes: int = 0
	for index in range(entries.size()):
		var entry: Dictionary = entries[index]
		var role: String = entry.get("objective_role", "")
		var prerequisite: int = int(entry.get("objective_prerequisite", -1))
		if role.is_empty():
			if prerequisite != -1: return false
			continue
		if entry.kind != "poi" or entry.get("pressure_sensitive", false): return false
		if not entry.get("poi") in OBJECTIVE_POIS: return false
		if role == "prerequisite":
			if prerequisite != -1: return false
		else:
			routes += 1
			if prerequisite >= 0:
				if prerequisite >= entries.size() or prerequisite == index: return false
				var required: Dictionary = entries[prerequisite]
				if required.get("objective_role", "") != "prerequisite": return false
				if int(required.get("objective_prerequisite", -1)) != -1: return false
				if entry.completed and not required.completed: return false
			if entry.completed and not access: return false
	# A migrated already-ready run may have no objective in its historic roster.
	return routes > 0 or access


static func _valid_navigation(data: Dictionary, entries: Array[Dictionary]) -> bool:
	var nav: Dictionary = data.navigation
	var destination: int = int(data.travel_destination)
	if int(data.pending_destination) == -2: return false
	if destination == -2 and data.service.is_empty(): return false
	if destination >= 0 and entries[destination].completed: return false
	if nav.leg_active:
		if destination == -1: return false
		if destination == -3 and (nav.target.size() != 3 or nav.position.size() != 3): return false
	elif destination != -1: return false
	if not nav.leg_active and (not nav.target.is_empty() or nav.rolled_this_leg): return false
	if int(data.chasedown_index) >= 0:
		var encounter: Dictionary = entries[int(data.chasedown_index)]
		if not encounter.completed and nav.leg_active: return false
	return true


static func _json(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null


func _read(candidate: String, validated_bytes: Variant = null) -> Dictionary:
	if not FileAccess.file_exists(candidate): return {}
	var file = FileAccess.open(candidate, FileAccess.READ)
	if file == null or file.get_length() > 2000000: return {}
	var contents := file.get_as_text()
	# Only reuse validations within one write transaction, and only for
	# identical freshly read file contents. A changed/corrupt copy still
	# undergoes the complete checksum, schema and semantic validation.
	if validated_bytes != null and validated_bytes.has(contents):
		return validated_bytes[contents]
	var envelope: Variant = _json(contents)
	if not envelope is Dictionary or not _integer(envelope.get("schema"), 1, VERSION): return {}
	if not envelope.get("payload") is String or not envelope.get("sha256") is String: return {}
	if envelope.payload.sha256_text() != envelope.sha256: return {}
	var payload: Variant = _json(envelope.payload)
	if not payload is Dictionary or not _integer(payload.get("revision"), 1) or not payload.get("ended") is bool: return {}
	if not payload.ended:
		if _decode_checkpoint(payload.get("expedition")) == null: return {}
		if not payload.get("battle") is Dictionary: return {}
		if not payload.battle.is_empty():
			if not _integer(payload.battle.get("index"), 0, payload.expedition.encounters.size() - 1): return {}
			var entry: Dictionary = payload.expedition.encounters[int(payload.battle.index)]
			if payload.battle.get("planetary", false):
				var post: Dictionary = payload.expedition.get("defense", {}).get("invasion", {}).get("planets", {}).get(str(int(payload.battle.index)), {})
				if entry.kind != "poi" or post.is_empty() or post.liberated: return {}
			elif entry.kind != "battle" or entry.completed: return {}
			if not payload.battle.get("seed") is String or not payload.battle.seed.is_valid_int(): return {}
			if not _valid_environment_marker(payload.battle, payload.expedition): return {}
	if validated_bytes != null: validated_bytes[contents] = payload
	return payload


# Optional additive marker data; old markers use their saved encounter modifier.
static func _valid_environment_marker(battle: Dictionary, data: Dictionary) -> bool:
	if battle.has("combat") and not preload("res://scripts/combat/progression_checkpoint.gd").valid(battle.combat):
		return false
	var overdrive: Dictionary = battle.get("combat", {}).get("major_overdrive", {})
	if not overdrive.is_empty() and overdrive.link != data.get("major_boons", {}).get("owned", {}).get(State.MajorBoons.OVERDRIVE):
		return false
	if battle.get("planetary", false):
		# Optional cosmetic entry theme; legacy markers keep the saved world type.
		if battle.has("terrain_theme") and not _integer(battle.terrain_theme, 0, 5): return false
		var post: Dictionary = data.get("defense", {}).get("invasion", {}).get("planets", {}).get(str(int(battle.get("index", -1))), {})
		# Completed orbital defense freezes the threat clocks; the garrison
		# remains playable before FTL, including old saved retry cooldowns.
		var secured: bool = data.get("defense", {}).get("complete", false)
		return not data.get("starfront_playtest_complete", false) and not post.is_empty() and not post.liberated and not post.locked \
			and (secured or float(post.cooldown) <= 0.0) and str(battle.get("seed", "")) == post.seed \
			and int(battle.index) == int(data.navigation_origin)
	if not battle.has("environment"): return true
	var snapshot: Variant = battle.environment
	if not EnvironmentData.valid_snapshot(snapshot): return false
	if snapshot.has("preparations") and (data.get("game_mode") != "warzone" \
		or not data.get("warzone", {}).get("lattice", {}).has("economy")): return false
	var support: Dictionary = snapshot.get("friendly_support", {})
	if not support.is_empty():
		var required_mode := "warzone" if support.get("source") == "allied_fleet" else "defense"
		if data.get("game_mode") != required_mode: return false
	var index: int = int(battle.get("index", -1))
	if not snapshot.get("mothership_advantage", "").is_empty():
		if data.get("game_mode") != "defense": return false
		var mother := false
		for unit in data.defense.units:
			if unit.encounter == index and unit.mothership: mother = true
		if not mother: return false
		if str(snapshot.mothership_advantage).begins_with("orbital_superiority:"):
			var planets: Dictionary = data.defense.get("invasion", {}).get("planets", {})
			if planets.is_empty() or not planets.values().all(func(post): return post.liberated): return false
	if index < 0 or index >= data.encounters.size(): return false
	return snapshot.run_seed == data.seed and snapshot.system_number == data.system_number \
		and snapshot.encounter_index == index and snapshot.legacy_modifier == data.encounters[index].get("modifier", 0)


func load_run() -> Dictionary:
	error = ""
	warning = ""
	var best: Dictionary = {}
	var source: String = ""
	var found: bool = false
	for candidate in [path, path + ".previous", path + ".tmp"]:
		found = found or FileAccess.file_exists(candidate)
		if FileAccess.file_exists(candidate):
			var envelope: Variant = _json(FileAccess.get_file_as_string(candidate))
			if envelope is Dictionary and _integer(envelope.get("schema"), 0) and int(envelope.schema) not in [1, 2, VERSION]:
				error = "This build cannot open the saved expedition. Your save was kept."
				return {}
		var payload: Dictionary = _read(candidate)
		# Published data wins over an unpublished replacement. A complete, newer
		# terminal marker always wins, so death cannot recover a pre-death run.
		if not payload.is_empty() and (best.is_empty() or (payload.ended and payload.revision > best.revision)):
			best = payload
			source = candidate
	if best.is_empty():
		if found: error = "Could not read the saved expedition. You can start a new one."
		return {}
	revision = int(best.revision)
	if source != path:
		if source != path + ".tmp" and DirAccess.copy_absolute(source, path + ".tmp") != OK:
			error = "Could not recover the expedition save. Your files have been preserved."
			return {}
		if DirAccess.rename_absolute(path + ".tmp", path) != OK:
			error = "Could not restore the recovered expedition save. Your files have been preserved."
			return {}
		warning = "Recovered your last saved expedition."
	if best.ended:
		_remove_files()
		return {}
	if not best.expedition.has("metagame_version"):
		warning += (" " if not warning.is_empty() else "") + "Your saved expedition was updated. Find the FTL access objective on the map."
	if best.expedition.get("metagame_version", 1) == 1:
		warning += (" " if not warning.is_empty() else "") + "This expedition continues in Exploration."
	var battle: Dictionary = best.battle.duplicate(true)
	if battle.has("environment"):
		battle.environment = EnvironmentData.snapshot(battle.environment)
	return {"state": decode(best.expedition), "battle": battle, "data": best.expedition}


func save_run(state: Resource, battle: Dictionary = {}) -> bool:
	if state.developer_test.get("titania_hull", false):
		error = "The original Hull Doctrine comparator is an unsaved Developer Test."
		return false
	if state.run_ended or state.hull <= 0: return clear_run()
	return save_data(encode(state), battle)


func save_data(data: Dictionary, battle: Dictionary = {}) -> bool:
	if _decode_checkpoint(data) == null:
		error = "Could not save this expedition. Your previous save was kept."
		return false
	if not _valid_environment_marker(battle, data):
		error = "Could not save this battle. Your previous save was kept."
		return false
	return _write({"expedition": data, "battle": battle, "ended": false})


func _write(payload: Dictionary) -> bool:
	error = ""
	var validated_bytes := {}
	for candidate in [path, path + ".tmp", path + ".previous"]:
		var prior: Dictionary = _read(candidate, validated_bytes)
		if not prior.is_empty(): revision = maxi(revision, int(prior.revision))
	payload.revision = revision + 1
	var body: String = JSON.stringify(payload)
	var text: String = JSON.stringify({"schema": VERSION, "payload": body, "sha256": body.sha256_text()}, "\t")
	var file = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		error = "Could not save your progress. You can keep playing and try again."
		return false
	file.store_string(text)
	file.flush()
	var status: Error = file.get_error()
	file.close()
	if status != OK or _read(path + ".tmp", validated_bytes).is_empty():
		error = "The expedition checkpoint could not be written completely. Your current session is still active."
		return false
	if not _read(path, validated_bytes).is_empty():
		if DirAccess.copy_absolute(path, path + ".previous") != OK or _read(path + ".previous", validated_bytes).is_empty():
			error = "Unable to protect the previous checkpoint. Your current session is still active."
			return false
	if DirAccess.rename_absolute(path + ".tmp", path) != OK:
		error = "Unable to replace the expedition checkpoint. Your current session is still active."
		return false
	revision += 1
	DirAccess.remove_absolute(path + ".previous")
	return true


func clear_run() -> bool:
	# A durable tombstone prevents recovery of a pre-death checkpoint during cleanup.
	if not _write({"ended": true}): return false
	_remove_files()
	return true


func _remove_files() -> void:
	# Keep the tombstone if any recovery file cannot be removed.
	for candidate in [path + ".tmp", path + ".previous"]:
		if FileAccess.file_exists(candidate) and DirAccess.remove_absolute(candidate) != OK: return
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)


# Optional v3 addition. Old runs stay location-unknown rather than generating a map.
static func _valid_encounter_positions(data: Dictionary) -> bool:
	var positions: Variant = data.get("encounter_positions", {})
	if not positions is Dictionary or positions.size() > 100: return false
	var entries: Variant = data.get("encounters")
	if not entries is Array: return false
	for key in positions:
		if not key is String or not key.is_valid_int() or str(int(key)) != key: return false
		var index: int = int(key)
		if index < 0 or index >= entries.size(): return false
		if not entries[index] is Dictionary or (entries[index].get("kind") != "battle" \
			and not (data.get("game_mode") == "warzone" and entries[index].get("kind") == "poi")): return false
		if not preload("res://scripts/expedition/navigation_state.gd").valid_point(positions[key], false): return false
	return true

func _valid_defense_geometry(state: Resource) -> bool:
	var fleet: RefCounted = state.defense
	var profile: Dictionary = fleet.geometry
	var expansion: float = state.layout_expansion
	if absf(fleet.home.length() - 22.0 * expansion * float(profile.home_scale)) > 0.001:
		return false
	if not fleet.start.is_equal_approx(fleet.home * 0.78): return false
	for at in [state.navigation.position, state.navigation.target]:
		if not at.is_empty() and not State.SystemLayout.navigable(fleet.point(at), expansion, -0.001): return false
	var sizes := State.SystemLayout.planetary_radii(fleet.encounter_ledger, profile.planet_scales)
	if sizes.size() != profile.planet_scales.size(): return false
	var orbits: Array[Vector2] = [Vector2(fleet.home.length(), 3.05)]
	for index in fleet.anchors:
		var at: Vector3 = fleet.anchors[index]
		if not State.SystemLayout.navigable(at, expansion, 1.999): return false
		if at.length() < fleet.stellar_clearance(): return false
		if not sizes.has(index):
			if not State.SystemLayout.clear_orbit(at, sizes, fleet.anchors, 1.199 + state.orbit_clearance): return false
			continue
		var kind: String = fleet.encounter_ledger[index].poi.resource_path.get_file().get_basename()
		if profile.planet_types.get(str(index)) != State.SystemLayout.PLANETARY[kind]: return false
		var band := Vector2(at.length(), float(sizes[index]))
		if band.x - band.y < fleet.stellar_clearance() + 0.599: return false
		if orbits.any(func(existing): return absf(existing.x - band.x) < existing.y + band.y + state.orbit_clearance - 0.001):
			return false
		orbits.append(band)
	return true
