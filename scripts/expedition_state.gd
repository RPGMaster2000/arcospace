extends Resource

# RESPONSIBILITY: Own expedition state, generation, rewards and battle handoff.
# DOES NOT: Create UI nodes, animate travel or resolve individual combat actions.
# EXTEND: Deck owns card transactions; this facade coordinates encounters and persistence.
class_name ExpeditionState
const BuildProfile = preload("res://scripts/build_profile.gd")
signal deck_changed
signal progress_committed
signal defense_advanced(events: Dictionary)
signal defense_activity_updated(events: Dictionary)
signal warzone_advanced(target_lost: bool)
const Defense = preload("res://scripts/expedition/defense_state.gd")
const InterceptionPreparations = preload("res://scripts/expedition/interception_preparations.gd")
const CampaignSupport = preload("res://scripts/expedition/campaign_support.gd")
const Warzone = preload("res://scripts/expedition/warzone_state.gd")
const CombatPreparation = preload("res://scripts/combat/combat_preparation.gd")
const StrategicActivity = preload("res://scripts/expedition/strategic_activity.gd")
const WarzoneOperation = preload("res://scripts/expedition/warzone_operation.gd")
const SystemEnvironments = preload("res://scripts/expedition/system_variety_environments.gd")
const TemporalRift = preload("res://scripts/expedition/temporal_rift.gd")
const SystemLayout = preload("res://scripts/expedition/system_layout.gd")
const RouteEnvironments = preload("res://scripts/expedition/route_environments.gd")
const EnemyDevelopment = preload("res://scripts/expedition/enemy_development.gd")
const Doctrines = EnemyDevelopment.Doctrines
const MajorBoons = preload("res://scripts/expedition/major_boons.gd")
var boons = MajorBoons.new()
var faction_doctrines: Dictionary = {}
var enemy_development_from: int = 0
var layout_expansion: float = 0.0
var orbit_clearance: float = 0.0
## Sole owner of the optional new-system profile; absent in historical systems.
var system_variation: Dictionary = {}
var previous_defense_environment := ""
const SystemVariation = preload("res://scripts/expedition/system_variation.gd")
var game_mode: String = "exploration"
const DeveloperLaunch = preload("res://scripts/expedition/developer_launch.gd")
var developer_test: Dictionary = {}
var warzone_campaign_enabled := true
var defense: RefCounted
var homeworld_outcome: Dictionary = {}
var warzone_outcome: Dictionary = {}
var warzone: RefCounted
var rifts := TemporalRift.new()
const PoiEffects = preload("res://scripts/expedition/defense_poi_effects.gd")
var poi_effects := PoiEffects.new()
var defense_poi_version: int = 0
const DefensePoiResolver = preload("res://scripts/expedition/defense_poi_resolver.gd")
const DefensePois = preload("res://scripts/expedition/defense_poi_approaches.gd")
const DECOY_CAPACITY := 2
const TURRET_INVENTORY_CAPACITY := 2
const DECOY_MAP_SETTINGS = preload("res://resources/presentation/star_system_settings.tres")
var decoys := 0
var turret_inventory := 0
const Pulses = Defense.Pulses
var pulse_inventory: Dictionary = {}

func is_defense() -> bool:
	return game_mode == "defense"

func planetary_post(index: int) -> Dictionary:
	return defense.invasion.planet(index) if is_defense() and defense != null and defense.invasion != null else {}

func planet_occupied(index: int) -> bool:
	var post := planetary_post(index)
	return not post.is_empty() and not post.get("liberated", false)


# Keep the original data/model kind for all saves and reward tables.
func poi_display_name(index: int) -> String:
	var encounter := encounter_at(index)
	if is_defense() and defense != null and defense.invasion != null and encounter.get("kind") == "poi":
		var poi: Resource = encounter.get("poi")
		if is_instance_valid(poi) and poi.resource_path.get_file().get_basename() == "gas_giant":
			return "Atmospheric Harvester"
	return str(encounter.get("title", ""))


func can_assault(index: int) -> bool:
	return not planetary_post(index).is_empty() and not starfront_playtest_complete and not defense.failed() \
		and can_visit(index) and navigation_origin == index and defense.invasion.can_assault(index, defense.complete)

func planetary_start_values() -> Dictionary:
	var setup := BattleSetup.new()
	configure_player_start(setup)
	# Ground troops use their own Health and Armor. Consume only shared
	# supply preparation; orbital Shield bonuses and penalties remain banked.
	for key in RESOURCES + PRODUCTION:
		pending_bonuses.erase(key)
		pending_penalties.erase(key)
	return setup.player_state.snapshot()

func assault_hull_loss() -> int:
	return maxi(0, mini(hull - 1, roundi(hull_capacity() * defense.invasion.rules.defeat_hull_fraction)))

# Also persisted in the planet ledger. Only these two bonuses open a choice.
const LIBERATION_UPGRADE := "Free card upgrade"
const LIBERATION_CARD := "Free card selection"

const FULL_CLEAR_REWARD_SCALE := 1.30


func record_planetary_result(index: int, won: bool, secured_lanes := 2, receipt: Dictionary = {}) -> bool:
	if active_battle != index or run_ended or starfront_playtest_complete or planetary_post(index).is_empty(): return false
	if won and secured_lanes not in [2, 3]: return false
	var post := planetary_post(index)
	if not defense.invasion.can_assault(index, defense.complete) or defense.failed(): return false
	var config: Resource = defense.invasion.rules
	# Optional, ephemeral presentation payload. Capture gains at the reward
	# transaction, before strategic time can affect other ledger values.
	var previous_salvage := salvage
	var previous_hull := hull
	var previous_points := skills.unspent
	var previous_upgrades := skills.upgrades if uses_skill_grid() else upgrades_remaining
	active_battle = -1
	post.attempts += 1
	var title: String = post.name
	last_poi_success = -1
	if won:
		var full_clear: bool = secured_lanes == 3
		var scale := FULL_CLEAR_REWARD_SCALE if full_clear else 1.0
		post.liberated = true
		post.cooldown = 0.0
		var ordinary: int = Ships.ENEMIES[int(post.deck)].destruction_salvage_reward + maxi(0, defense.tuning.victory_salvage_bonus.x)
		var reward: int = roundi(opening_salvage(ordinary * config.liberation_salvage_multiplier, command_collapse(index)) * scale)
		salvage += reward
		var points := grant_skill_points(roundi(config.liberation_skill_points * scale))
		post.reward = _planetary_bonus(config, ordinary, scale)
		var earned := "+%d Salvage" % reward
		if points > 0:
			var benefit := "Card Upgrade" if skills.exhausted(SkillGraph.nodes()) else "Skill Point"
			earned += " · +%d %s%s" % [points, benefit, "" if points == 1 else "s"]
		last_outcome = "%s\n%s\n%s" % [title, earned, post.reward]
		if full_clear:
			last_outcome += "\nFull liberation · +30% rewards"
			_award_full_clear_upgrade()
		defense.invasion.consider_advancement(defense)
	else:
		var damage := assault_hull_loss()
		hull = maxi(1, hull - damage)
		last_outcome = "%s remains occupied · -%d ship Hull" % [title, damage]
	receipt.assign({
		"won": won, "secured": secured_lanes,
		"launches_already_stopped": defense.mothership_destroyed(),
		"full_clear": won and secured_lanes == 3,
		"salvage": salvage - previous_salvage,
		"hull": hull - previous_hull,
		"skill_points": skills.unspent - previous_points,
		"card_upgrades": (skills.upgrades if uses_skill_grid() else upgrades_remaining) - previous_upgrades,
		"card_selection": won and post.reward == LIBERATION_CARD,
		# Modern grids can receive the separately weighted immediate upgrade
		# in addition to banked progression upgrades.
		"immediate_upgrade": won and uses_skill_grid() and post.reward == LIBERATION_UPGRADE,
	})
	poi_effects.completed_battle()
	_commit_activity_time(config.assault_seconds)
	if not won:
		post.cooldown = 0.0 if defense.complete else maxf(0.0, config.retry_seconds)
		post.locked = not config.retries_enabled
	progress_committed.emit()
	return true

func _planetary_bonus(config: Resource, ordinary: int, scale := 1.0) -> String:
	var bonus: Vector4 = config.bonus_weights.max(Vector4.ZERO)
	if hull >= hull_capacity(): bonus.x = 0.0
	if upgrade_candidates().is_empty(): bonus.y = 0.0
	if player_pool().size() > deck_limit() or available_reward_cards().is_empty(): bonus.w = 0.0
	var total := bonus.x + bonus.y + bonus.z + bonus.w
	var roll: float = defense.invasion.rng.randf() * total
	if roll < bonus.x:
		var before := hull
		hull = mini(hull_capacity(), hull + roundi(hull_capacity() * config.restoration_fraction * scale))
		return "+%d Hull restored" % (hull - before)
	if roll < bonus.x + bonus.y:
		start_upgrade_event(1)
		return LIBERATION_UPGRADE
	if roll >= bonus.x + bonus.y + bonus.z and bonus.w > 0.0:
		# Do not invalidate an already paid, unclaimed Random Arsenal offer.
		card_offers = _deck.random_card_offers(ship(), rules, defense.invasion.rng, 1, false, arsenal.random_offers)
		if not card_offers.is_empty():
			pending_choice = "card"
			return LIBERATION_CARD
	var extra: int = roundi(opening_salvage(ordinary * config.additional_salvage_multiplier, defense.invasion.collapsed(defense)) * scale)
	salvage += extra
	return "+%d bonus Salvage" % extra

# Grid expeditions can bank the extra entitlement independently of the
# weighted reward's immediate choice. Legacy progression has no bank.
func _award_full_clear_upgrade() -> void:
	if uses_skill_grid():
		skills.upgrades += 1
		last_outcome += "\n+1 Card Upgrade Available"
	elif pending_choice == "card":
		# Legacy card selection/replacement must finish first. The existing
		# counter is persisted by the deck codec; do not overwrite its offer.
		upgrades_remaining = 1
		last_outcome += "\n+1 Card Upgrade after card selection"
	else:
		var count := upgrades_remaining + 1
		_start_legacy_full_clear_upgrades(count)


func _start_legacy_full_clear_upgrades(count: int) -> void:
	start_upgrade_event(count)
	if upgrades_remaining < count:
		var substitute: int = (count - upgrades_remaining) * rules.unavailable_upgrade_salvage
		salvage += substitute
		last_outcome += "\nNo further eligible upgrades: +%d Salvage instead." % substitute
	if upgrades_remaining > 0:
		last_outcome += "\n%d Card Upgrade%s Available" % [upgrades_remaining, "" if upgrades_remaining == 1 else "s"]


# Only the legacy full-clear card path stores an upgrade count with a
# liberated origin's card offer. Release once after acquisition/replacement.
func _resume_legacy_full_clear_upgrades() -> void:
	if uses_skill_grid() or not pending_choice.is_empty() or upgrades_remaining <= 0 or _deck.batch_active: return
	if planetary_post(navigation_origin).get("reward") != LIBERATION_CARD: return
	_start_legacy_full_clear_upgrades(upgrades_remaining)


func is_warzone() -> bool:
	return game_mode == "warzone"

func consume_defense_reveal() -> bool:
	if not is_defense() or not defense.reveal_pending: return false
	defense.reveal_pending = false
	progress_committed.emit()
	return true

func bind_defense_movement() -> void:
	if defense != null: defense.poi_effects = poi_effects
	if not navigation.movement_advanced.is_connected(_advance_defense):
		navigation.movement_advanced.connect(_advance_defense)

func _advance_defense(distance: float) -> void:
	if not can_navigate(): return
	if is_warzone():
		# The map's linear travel uses this same speed. Only covered distance
		# represents elapsed travel, including the last partial frame on arrival.
		advance_warzone_map(distance / rules.defense_tuning.player_speed,
			Defense.point(navigation.movement_origin), Defense.point(navigation.position))
		return
	if not is_defense() or defense == null: return
	_advance_strategy(distance * rules.defense_tuning.seconds_per_distance,
		Defense.point(navigation.movement_origin), Defense.point(navigation.position), false)

# Activity commits and movement share event ordering and collision handling.
func _advance_strategy(seconds: float, from: Vector3, to: Vector3, carry: bool, notify: bool = true) -> Dictionary:
	if not is_defense() or defense == null or defense.complete or run_ended: return {}
	var integrity_before: int = defense.integrity
	var previous_rifts: Array = TemporalRift.active_all(environmental_instances).map(func(item): return item.id)
	var events: Dictionary = defense.advance_time(seconds, from, to, carry,
		rifts.advance_span.bind(defense, environmental_instances))
	events.convoy_reward = _claim_evacuation()
	if events.convoy_reward > 0 and not events.evacuation.any(func(item): return item.type == "extracted"):
		events.evacuation.append({"type":"extracted"})
	_secure_defense()
	var extraction_before: int = poi_effects.extraction_paid
	var extraction_salvage: int = poi_effects.advance_extraction(events.elapsed)
	if opening_relief_active():
		# Cumulative rounding is independent of how the frame clock is sliced.
		extraction_salvage = opening_salvage(poi_effects.extraction_paid) - opening_salvage(extraction_before)
	salvage += extraction_salvage
	events.extraction_salvage = extraction_salvage
	var rift_changed: bool = previous_rifts != TemporalRift.active_all(environmental_instances).map(func(item): return item.id)
	for unit in defense.units:
		if unit.status == "arrived": encounters[unit.encounter].completed = true
	var target: Dictionary = defense.unit_for(travel_destination) if not carry else {}
	var target_lost: bool = not target.is_empty() and not defense.available(target)
	events.target_lost = target_lost
	# Capture the player's intent before the contact closes the navigation leg.
	if events.contact >= 0:
		events.requested_contact = travel_destination == events.contact
		defense.contact_voluntary = (events.requested_contact or defense.contact_voluntary) and not defense.unit_for(events.contact).get("punitive", false)
	if events.contact >= 0 or events.missile_contact >= 0 or defense.failed() or target_lost:
		navigation.checkpoint_position(Defense.wire(events.position))
		navigation.stop()
		travel_destination = -1
		pending_destination = -1
		navigation_origin = FREE_DESTINATION
	if defense.failed():
		run_ended = true
		poi_effects.stop_extraction()
	if not carry: poi_effects.consume_distance(from.distance_to(events.position))
	events.integrity_before = integrity_before
	events.integrity_after = defense.integrity
	events.homeworld_damage = maxi(0,integrity_before-defense.integrity)
	if notify: defense_advanced.emit(events)
	if not carry and (events.contact >= 0 or events.arrivals > 0 or events.escalated or events.revealed
			or events.missile_event or events.decoy_changed or events.get("pulse_changed", false) or defense.failed() or target_lost
			or not events.spawned.is_empty() or not events.evacuation.is_empty() or rift_changed or extraction_salvage > 0):
		progress_committed.emit()
	return events

func _commit_activity_time(seconds: float) -> void:
	if is_warzone() and not run_ended:
		var at: Vector3 = Defense.point(navigation.position)
		warzone.advance(roundi(seconds * Warzone.STEP_MS), at, at)
		_sync_warzone()
		return
	if not is_defense() or defense == null or defense.complete or run_ended: return
	if navigation.position.size() != 3: return
	var total: float = seconds + defense.deferred_seconds
	defense.deferred_seconds = 0.0
	var position: Vector3 = Defense.point(navigation.position)
	_advance_strategy(total, position, position, true)


# Noncombat operations validate and commit their initial mutations before spending
# the span. The continuation owns rewards/notifications that belong after time.
func _spend_activity_time(seconds: float, settle: Callable, present: Callable) -> void:
	var available: bool = not run_ended and ((is_warzone() and not warzone.complete)
		or (is_defense() and defense != null and not defense.complete and navigation.position.size() == 3))
	if not available or seconds <= 0.0:
		settle.call()
		return
	var position := Defense.point(navigation.position)
	if is_defense():
		seconds += defense.deferred_seconds
		defense.deferred_seconds = 0.0
	else:
		seconds = roundi(seconds * Warzone.STEP_MS) / float(Warzone.STEP_MS)
	var aggregate := {}
	var activity := StrategicActivity.new(seconds, _advance_activity_slice.bind(position, aggregate, present.is_valid()))
	var finish := func():
		# Keep the operation notification ahead of rewards and the final commit.
		if not aggregate.is_empty(): defense_advanced.emit(aggregate)
		settle.call()
	if present.is_valid():
		present.call(activity, finish)
	else:
		activity.advance_to(activity.duration)
		finish.call()


func _advance_activity_slice(seconds: float, position: Vector3, aggregate: Dictionary, live: bool) -> void:
	if is_warzone():
		_advance_warzone_clock(seconds, position, position)
		return
	var events := _advance_strategy(seconds, position, position, true, false)
	if events.is_empty(): return
	if aggregate.is_empty():
		aggregate.merge(events.duplicate(true))
	else:
		for key in ["elapsed", "arrivals", "extraction_salvage", "homeworld_damage"]:
			aggregate[key] += events[key]
		for key in ["missile_shots", "spawned"]:
			aggregate[key].append_array(events[key])
		for key in ["missile_event", "revealed", "escalated", "decoy_changed", "target_lost"]:
			aggregate[key] = aggregate[key] or events[key]
		if events.get("pulse_changed", false): aggregate.pulse_changed = true
		for key in ["position", "integrity_after"]:
			aggregate[key] = events[key]
		for key in ["contact", "missile_contact"]:
			if events[key] >= 0: aggregate[key] = events[key]
	if live: defense_activity_updated.emit(events)


var run_ended: bool = false
const BattleSetup = preload("res://scripts/combat/battle_setup.gd")
const BattleResult = preload("res://scripts/combat/battle_result.gd")
const ShipState = preload("res://scripts/combat/ship_combat_state.gd")
var _recorded_results: Dictionary = {}

const Modifiers = preload("res://scripts/combat_modifier.gd")
const EnvironmentData = preload("res://scripts/expedition/battle_environment.gd")
const StarfrontSkyArt = preload("res://resources/presentation/starfront_art_profile.tres")
const VisualSkySeed = preload("res://scripts/presentation/star_system/visual_system.gd")
const AstronomicalSkyNames = preload("res://scripts/presentation/star_system/astronomical_names.gd")
# Sole mutable owner. The map and battles receive detached views, never this array.
var environmental_instances: Array = []
# Static exploration battle anchors only; DefenseState remains the moving authority.
var encounter_positions: Dictionary = {}


const Ships = preload("res://scripts/ships/ship_library.gd")
const Requirement = preload("res://scripts/expedition/approach_requirement.gd")
const Repairs = preload("res://scripts/repair_rules.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const PRODUCTION = preload("res://scripts/combat/ship_combat_state.gd").PRODUCTION
const RESOURCES = preload("res://scripts/combat/ship_combat_state.gd").RESOURCES
const LABELS = {
	"synthesizer": "Synthesizer",
	"reactor": "Reactor",
	"quarters": "Quarters",
	"materials": "Materials",
	"energy": "Energy",
	"crew": "Crew",
	"shields": "Shields",
	"hull_capacity": "Maximum Hull",
	"emp_pulse_charge": "EMP Pulse charge",
	"emp_pulse_offline": "EMP Pulse offline turns"
}
var rules: Resource
var player_ship: int = 0
var legacy_titania := false
var siege_titania := false
var hull: int = 0
var salvage: int = 0
var battles_won: int = 0
var playtest_milestone_acknowledged := false
var starfront_playtest_complete := false
const SystemGenerator = preload("res://scripts/expedition/system_generator.gd")
const Profiles = preload("res://scripts/expedition/system_profile.gd")
const Pressure = preload("res://scripts/expedition/system_pressure.gd")
const Navigation = preload("res://scripts/expedition/navigation_state.gd")
const ChasedownRollPolicy = preload("res://scripts/expedition/chasedown_roll_policy.gd")
const FREE_DESTINATION = -3
var pressure: int = 0
var faction_id: String = ""
var system_profile: String = "industrial"
var ftl_access: bool = false
var navigation := Navigation.new()
var chasedown_roll_policy := ChasedownRollPolicy.new()
var system_number: int = 0
var system_name: String = ""
var encounters: Array[Dictionary] = []
# Independent service visit, deliberately outside the regular progression encounters.
const SERVICE_INDEX = -2
var service: Dictionary = {}
var next_outpost_system: int = 0
var station_production_purchases: int = 0
# Each confirmation carries this revision; an old confirmation can never spend twice.
var service_revision: int = 0
var station_rng := RandomNumberGenerator.new()

const Deck = preload("res://scripts/expedition/expedition_deck.gd")
const SkillProgress = preload("res://scripts/expedition/skill_progression.gd")
const SkillGraph = preload("res://scripts/expedition/skill_graph.gd")
const Arsenal = preload("res://scripts/expedition/arsenal.gd")
var _deck := Deck.new()
var skills := SkillProgress.new()
var arsenal := Arsenal.new()
# Compatibility/codec facade, never parallel state. Collection containers are copies;
# CardData definitions remain shared read-only values as in the existing battle contract.
# Normal callers mutate through choose/replace/upgrade; setters support restored fixtures.
var acquired_cards: Array[Resource]:
	get: return _deck.acquired_cards.duplicate()
	set(value): _deck.acquired_cards = value.duplicate()
var upgraded_cards: Dictionary:
	get: return _deck.upgraded_cards.duplicate()
	set(value): _deck.upgraded_cards = value.duplicate()
var removed_starting_cards: Dictionary:
	get: return _deck.removed_starting_cards.duplicate()
	set(value): _deck.removed_starting_cards = value.duplicate()
var pending_card: Resource:
	get: return _deck.pending_card
	set(value): _deck.pending_card = value
var upgrades_remaining: int:
	get: return _deck.upgrades_remaining
	set(value): _deck.upgrades_remaining = value
var upgraded_this_event: Dictionary:
	get: return _deck.upgraded_this_event.duplicate()
	set(value): _deck.upgraded_this_event = value.duplicate()
var card_offers: Array[Resource]:
	get: return _deck.card_offers.duplicate()
	set(value): _deck.card_offers = value.duplicate()
var pending_choice: String:
	get: return _deck.pending_choice
	set(value): _deck.pending_choice = value

var production_upgrades: Dictionary = {}
var pending_bonuses: Dictionary = {}
var pending_penalties: Dictionary = {}
var choice_amount: int = 0
var last_outcome: String = ""
# -1 = no rolled PoI result (station/survey/battle); 0 = worse branch; 1 = success branch.
var last_poi_success: int = -1
# Travel interruption counters; the codec persists unresolved encounters and cancellation state.
var navigation_origin: int = -1
var travel_destination: int = -1
var pending_destination: int = -1
var chasedown_index: int = -1
var chasedowns_this_system: int = 0
var chasedown_rng := RandomNumberGenerator.new()
var field_repairs_open: bool = false  # Set only by the exploration controller while the system view is open.
var active_battle: int = -1
var rng := RandomNumberGenerator.new()
var seed_used: int = 0
var guided: Dictionary = {}

#region Run setup



func environment_view() -> Array:
	return EnvironmentData.frozen(environmental_instances)

func defense_map_view() -> Dictionary:
	var view: Dictionary = defense.snapshot()
	view.temporal_rifts = TemporalRift.active_all(environmental_instances).duplicate(true)
	if defense.convoy != null:
		view.convoy.position = Defense.wire(defense.convoy.position())
		view.convoy.eta = defense.convoy.remaining_seconds()
		if defense.convoy.punitive_index >= 0:
			view.punitive_profile = defense.convoy.punitive_entry.enemy_data
		for unit in view.units:
			var live: Dictionary = defense.unit_for(unit.encounter)
			unit.target_kind = defense.target_kind(live)
			unit.target = Defense.wire(defense.target_for(live))
			if unit.target_kind == "convoy":
				unit.convoy_eta = defense.convoy.pursuit_time(live.position, defense._speed(live))
	return view

func can_place_decoy() -> bool:
	return is_defense() and defense != null and decoys > 0 and defense.decoy.is_empty() \
		and not defense.complete and can_navigate() and not navigation.leg_active

func decoy_placement(at: Vector3) -> String:
	if not can_place_decoy(): return "Decoy unavailable"
	return _deployment_clearance(at, defense.tuning.decoy_deploy_range)

func _deployment_clearance(at: Vector3, maximum_range: float) -> String:
	if not at.is_finite() or absf(at.y) > 0.001 or not SystemLayout.bounds(layout_expansion).has_point(Vector2(at.x, at.z)):
		return "Outside navigation bounds"
	if navigation.position.size() != 3: return "Ship position unavailable"
	var distance := at.distance_to(Defense.point(navigation.position))
	if maximum_range > 0.0 and distance > maximum_range: return "Outside deployment range"
	if distance < 1.0: return "Too close to your ship"
	var sun: Dictionary = {}
	for item in environmental_instances:
		if item.type == EnvironmentData.SOLAR_INTERFERENCE and EnvironmentData.Solar.valid(item):
			sun = item
			break
	var center := Vector3.ZERO if sun.is_empty() else Defense.point(sun.position)
	var radius: float = SystemVariation.star_radius(system_variation, EnvironmentData.Solar.CORE_RADIUS_PER_SCALE * DECOY_MAP_SETTINGS.sun_core_scale) if sun.is_empty() else sun.configuration.star_radius
	if at.distance_to(center) <= radius + 0.35: return "Stellar surface"
	if at.distance_to(defense.home) <= 1.8 * 1.5 * 1.035 + 0.35: return "Homeworld"
	for body in defense.decorative_bodies:
		if at.distance_to(body.position) <= float(body.radius) * 1.5 * 1.035 + 0.35: return "Planetary surface"
	var planetary := SystemLayout.planetary_radii(encounters)
	for index in defense.anchors:
		var interaction_radius := maxf(DECOY_MAP_SETTINGS.orbit_radius, float(planetary.get(index, 1.2)) + 1.0)
		if at.distance_to(defense.anchors[index]) <= interaction_radius + 0.35: return "Too close to a destination"
	for turret in defense.turrets.values():
		if at.distance_to(Defense.point(turret.position)) <= 1.35: return "Turret installation"
	for unit in defense.units:
		if unit.status == "active" and at.distance_to(unit.position) < 0.75: return "Hostile ship"
	return ""

func deploy_decoy(at: Vector3) -> bool:
	if not decoy_placement(at).is_empty(): return false
	defense.place_decoy(at)
	decoys -= 1
	progress_committed.emit()
	return true

func has_missile(index: int) -> bool:
	return is_defense() and defense != null and defense.missiles.active.has(index)

func interception_seconds(approach: String) -> float:
	if defense.invasion != null and defense.mothership_destroyed() and defense.active_attackers() == 0 and defense.missiles.active.size() == 1:
		return 0.0 # The last interception secures the system before time advances.
	var seconds: float
	match approach:
		"direct": seconds = defense.tuning.missile_intercept_seconds
		"precision": seconds = defense.tuning.missile_precision_seconds
		"emp": seconds = defense.tuning.missile_emp_seconds
		_: return 0.0
	if defense.invasion != null:
		seconds *= defense.invasion.rules.interception_seconds / maxf(0.01, defense.tuning.missile_intercept_seconds)
	return seconds

func resolve_missile(index: int, approach: String, present: Callable = Callable()) -> bool:
	if not has_missile(index) or defense.missiles.pending != index or run_ended: return false
	if approach not in ["direct", "precision", "emp"]: return false
	if approach == "precision" and int(production_upgrades.get("reactor", 0)) <= 0: return false
	if approach == "emp":
		if modifier_value("emp_pulse_charge") <= 0: return false
		pending_bonuses.emp_pulse_charge = int(pending_bonuses.get("emp_pulse_charge", 0)) - 1
	var seconds := interception_seconds(approach)
	defense.missiles.active.erase(index)
	defense.missiles.pending = -1
	defense.update_clear()
	var evacuation := _claim_evacuation()
	if evacuation > 0:
		defense_advanced.emit({"contact": -1, "evacuation": [{"type":"extracted"}], "convoy_reward": evacuation})
	_spend_activity_time(seconds, func():
		_secure_defense()
		progress_committed.emit(), present)
	return true

func refresh_defense_bodies() -> void:
	if not is_defense() or layout_expansion <= 0.0: return
	var visual := preload("res://scripts/presentation/star_system/visual_system.gd").generate(
		seed_used, system_number, [], preload("res://resources/presentation/star_system_settings.tres"),
		system_profile, layout_expansion, orbit_clearance,
		preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environmental_instances))
	preload("res://scripts/presentation/star_system/defense_presentation.gd").layout(
		visual, defense.snapshot(), SystemLayout.planetary_indices(encounters), layout_expansion, orbit_clearance,
		SystemLayout.planetary_radii(encounters, system_variation.get("planet_scales", {})),
		preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environmental_instances), system_variation, environmental_instances, SystemLayout.planetary_types(encounters))
	defense.decorative_bodies = visual.planets.slice(1).filter(func(body): return body.encounter == -1)
	defense._pursuit_obstacles.clear()
	defense._unit_routes.clear()


func battle_location(index: int) -> Array:
	if index < 0 or index >= encounters.size() or encounters[index].kind != "battle": return []
	if is_warzone():
		var hostile := warzone_fleet(index)
		return Defense.wire(hostile.position) if warzone.active(hostile) else []
	if is_defense():
		var unit: Dictionary = defense.unit_for(index)
		# Battle is located at the visible hostile, including at swept contact.
		# Player/hostile centers can differ by interception radius.
		if not unit.is_empty() and unit.status == "active": return Defense.wire(unit.position)
		return []
	if encounters[index].get("chasedown", false):
		var at: Array = encounters[index].get("intercept_position", [])
		return at.duplicate() if at.size() == 3 else []
	return encounter_positions.get(str(index), []).duplicate()


func turret_support(index: int) -> Dictionary:
	if not is_defense() or defense == null: return {}
	return Defense.Installations.support_at(defense.turrets, battle_location(index))


func battle_support(index: int) -> Dictionary:
	if not is_warzone(): return turret_support(index)
	var hostile := warzone_fleet(index)
	if hostile.is_empty(): return {}
	var settings: Resource = rules.warzone_tuning
	var ally: Dictionary = warzone.allied_support(hostile.id)
	if ally.is_empty() or ally.strength < settings.support_minimum_strength: return {}
	return {"type": Defense.Installations.KINETIC, "source": "allied_fleet", "strength": ally.strength,
		"damage": clampi(ally.strength, settings.support_minimum_damage, settings.support_maximum_damage),
		"interval": settings.support_round_interval}

# Portable turrets are a docked Trading Outpost purchase, not a map action.
func turret_purchase_locked_reason() -> String:
	if not is_defense() or defense == null or not can_visit(SERVICE_INDEX) or not can_navigate() or navigation.leg_active or navigation_origin != SERVICE_INDEX or defense.complete:
		return "Dock at Trading Outpost"
	if turret_inventory >= TURRET_INVENTORY_CAPACITY or Defense.Installations.purchased_count(defense.turrets) + turret_inventory >= mini(2, defense.tuning.turret_capacity):
		return "Turret capacity reached"
	if salvage < defense.tuning.turret_salvage_cost:
		return "Requires %d more Salvage" % (defense.tuning.turret_salvage_cost - salvage)
	return ""

func can_purchase_turret() -> bool:
	return turret_purchase_locked_reason().is_empty()

func purchase_turret(revision: int) -> bool:
	if revision != service_revision or not can_purchase_turret(): return false
	salvage -= defense.tuning.turret_salvage_cost
	turret_inventory += 1
	service_revision += 1
	progress_committed.emit()
	return true

func pulse_count(kind: String) -> int:
	return int(pulse_inventory.get(kind, 0))

func pulse_purchase_locked_reason(kind: String) -> String:
	if kind not in Pulses.KINDS or not is_defense() or defense == null or defense.invasion == null or not can_visit(SERVICE_INDEX) or not can_navigate() or navigation.leg_active or navigation_origin != SERVICE_INDEX or defense.complete:
		return "Dock at Trading Outpost"
	if pulse_count(kind) >= Pulses.CAPACITY: return "Inventory full"
	if salvage < Pulses.PRICE[kind]: return "Requires %d more Salvage" % (Pulses.PRICE[kind] - salvage)
	return ""

func grant_pulse(kind: String) -> bool:
	if kind not in Pulses.KINDS or not is_defense() or defense == null or defense.invasion == null or pulse_count(kind) >= Pulses.CAPACITY: return false
	pulse_inventory[kind] = pulse_count(kind) + 1
	return true

func purchase_pulse(kind: String, revision: int) -> bool:
	if revision != service_revision or not pulse_purchase_locked_reason(kind).is_empty(): return false
	if not grant_pulse(kind): return false
	salvage -= Pulses.PRICE[kind]
	service_revision += 1
	progress_committed.emit()
	return true

func pulse_available(kind: String) -> bool:
	return kind in Pulses.KINDS and pulse_count(kind) > 0 and is_defense() and defense != null and defense.invasion != null and not defense.complete and can_navigate() and not navigation.leg_active and navigation.position.size() == 3

func pulse_locked_reason(kind: String, index: int = -1) -> String:
	if not pulse_available(kind): return "Pulse unavailable"
	if kind == Pulses.DISRUPTION:
		if defense.pulses.slow > 0.0: return "Disruption already active"
		for unit in defense.units:
			if defense.available(unit) and defense._base_speed(unit) > 0.0: return ""
		return "No moving hostile ships"
	var unit: Dictionary = defense.unit_for(index)
	if unit.is_empty() or not defense.available(unit) or defense._base_speed(unit) <= 0.0: return "Select a moving hostile ship"
	if defense.pulses.ion.has(str(index)): return "Target already immobilized"
	if Defense.point(navigation.position).distance_to(unit.position) > Pulses.ION_RANGE: return "Target outside Ion Pulse range"
	return ""

func fire_pulse(kind: String, index: int = -1) -> bool:
	if not pulse_locked_reason(kind, index).is_empty(): return false
	if kind == Pulses.DISRUPTION:
		defense.pulses.slow = Pulses.SLOW_SECONDS
	else:
		defense.pulses.ion[str(index)] = Pulses.ION_SECONDS
	var remaining := pulse_count(kind) - 1
	if remaining <= 0: pulse_inventory.erase(kind)
	else: pulse_inventory[kind] = remaining
	progress_committed.emit()
	return true

func can_place_turret() -> bool:
	return is_defense() and defense != null and turret_inventory > 0 and not defense.complete \
		and can_navigate() and not navigation.leg_active \
		and Defense.Installations.purchased_count(defense.turrets) < mini(2, defense.tuning.turret_capacity)

func turret_placement(at: Vector3) -> String:
	if not can_place_turret(): return "Turret unavailable"
	var reason := _deployment_clearance(at, 0.0)
	if not reason.is_empty(): return reason
	if not defense.decoy.is_empty() and at.distance_to(Defense.point(defense.decoy.position)) <= 1.35:
		return "Active decoy"
	return ""

func place_turret(at: Vector3) -> bool:
	if not turret_placement(at).is_empty(): return false
	var tuning: Resource = defense.tuning
	var id := "portable_0" if not defense.turrets.has("portable_0") else "portable_1"
	if defense.turrets.has(id): return false
	defense.turrets[id] = {"type": Defense.Installations.KINETIC, "owner": "player",
		"position": Defense.wire(at), "radius": tuning.turret_radius,
		"damage": tuning.turret_damage, "interval": tuning.turret_round_interval}
	turret_inventory -= 1
	progress_committed.emit()
	return true

# Legacy explicit-site API retained for old fixtures and saved installations.
func can_deploy_turret(site: String) -> bool:
	return is_defense() and defense != null and can_navigate() and not navigation.leg_active \
		and not defense.complete and defense.construction_sites.has(site) and not defense.turrets.has(site) \
		and Defense.Installations.purchased_count(defense.turrets) + turret_inventory < mini(2, defense.tuning.turret_capacity) and salvage >= defense.tuning.turret_salvage_cost

func deploy_turret(site: String) -> bool:
	if not can_deploy_turret(site): return false
	var tuning: Resource = defense.tuning
	defense.turrets[site] = {"type": Defense.Installations.KINETIC, "owner": "player",
		"position": defense.construction_sites[site].position.duplicate(), "radius": tuning.turret_radius,
		"damage": tuning.turret_damage, "interval": tuning.turret_round_interval}
	salvage -= tuning.turret_salvage_cost
	progress_committed.emit()
	return true

# Called by the authoritative PoI transaction; never moves an anchor or spends Salvage.
func can_deploy_poi_turret(index: int) -> bool:
	if not is_defense() or defense == null or not can_visit(index): return false
	return Defense.Installations.free_count(defense.turrets) == 0 and Defense.Installations.purchased_count(defense.turrets) <= 2 and not defense.complete \
		and Defense.Installations.free_sites(defense.anchors, encounters).has(Defense.Installations.FREE_PREFIX + str(index))

func deploy_poi_turret(index: int) -> bool:
	if not can_deploy_poi_turret(index): return false
	_install_poi_turret(index)
	return true

func _install_poi_turret(index: int) -> void:
	var id: String = Defense.Installations.FREE_PREFIX + str(index)
	var tuning: Resource = defense.tuning
	defense.turrets[id] = {"type":Defense.Installations.KINETIC,"owner":"player",
		"position":Defense.wire(defense.anchors[index]),"radius":tuning.turret_radius,
		"damage":tuning.turret_damage,"interval":tuning.turret_round_interval}

func battle_environment(index: int) -> Dictionary:
	var snapshot: Dictionary = EnvironmentData.evaluate(self, battle_location(index), environmental_instances,
		index, int(encounters[index].get("modifier", 0)) if index >= 0 and index < encounters.size() else 0,
		system_variation.has("weather"))
	var support := battle_support(index)
	var advantage: String = poi_effects.mothership if is_defense() and defense.unit_for(index).get("mothership",false) else ""
	if is_defense() and defense.invasion != null:
		advantage = ""
	if is_defense() and defense.invasion != null and defense.invasion.all_liberated() and defense.unit_for(index).get("mothership", false):
		advantage = "orbital_superiority:%s:%s" % [defense.invasion.rules.superiority_damage, advantage]
	var preparations := warzone_battle_preparations(index)
	var cloud_id := -1
	if is_defense() and defense != null and defense.invasion != null:
		var cosmetic_seed := VisualSkySeed.random_for(seed_used, system_number, "background").seed
		cloud_id = StarfrontSkyArt.resolve_painted_bank(cosmetic_seed, AstronomicalSkyNames.system_name(seed_used, system_number))
	if support.is_empty() and advantage.is_empty() and preparations.is_empty() and cloud_id < 0: return snapshot
	var combined := snapshot.duplicate(true)
	if cloud_id >= 0: combined.starfront_cloud = cloud_id
	if not support.is_empty(): combined.friendly_support = support
	if not advantage.is_empty(): combined.mothership_advantage = advantage
	if not preparations.is_empty(): combined.preparations = preparations
	return EnvironmentData.snapshot(combined)


func warzone_battle_preparations(index: int) -> Dictionary:
	if not is_warzone() or not warzone.is_lattice() or warzone.economy == null: return {}
	var contact := warzone_fleet(index)
	if contact.is_empty(): return {}
	var enemy: Dictionary = warzone.fleet_preparations.get(str(contact.id), {})
	if enemy.is_empty() and warzone.player_preparation.is_empty(): return {}
	return {"player": warzone.player_preparation.duplicate(), "enemy": enemy.duplicate()}


# Preview is a pure query; only Persistence captures the authoritative entry snapshot.
func preview_modifier(index: int) -> int:
	if index < 0 or index >= encounters.size(): return 0
	return EnvironmentData.preview_id(battle_location(index), environmental_instances,
		int(encounters[index].get("modifier", 0)), system_variation.has("weather"))


func encounter_at(index: int) -> Dictionary:
	return service if index == SERVICE_INDEX else encounters[index]


func start(ship_index: int, configuration: Resource, seed_override: int = 0,
	test_launch: Dictionary = {}, progression_version := SkillProgress.LEGACY) -> void:
	faction_id = ""
	system_variation = {}
	previous_defense_environment = ""
	run_ended = false
	homeworld_outcome.clear()
	warzone_outcome.clear()
	warzone = null
	poi_effects = PoiEffects.new()
	defense_poi_version = 0
	decoys = 0
	turret_inventory = 0
	pulse_inventory.clear()
	rules = configuration
	developer_test = DeveloperLaunch.configuration(test_launch.get("mode", ""),
		test_launch.get("stage", 0), test_launch.get("rank", -1), test_launch.get("formation", ""), test_launch.get("faction", ""), test_launch) if BuildProfile.developer_tools() else {}
	game_mode = developer_test.get("mode", rules.game_mode)
	warzone_campaign_enabled = rules.warzone_campaign_enabled
	player_ship = clampi(ship_index, 0, Ships.PLAYERS.size() - 1)
	legacy_titania = false
	siege_titania = false
	if player_ship != Ships.TITANIA_INDEX: developer_test.erase("titania_hull")
	skills = SkillProgress.new()
	boons = MajorBoons.new()
	arsenal = Arsenal.new()
	skills.begin(starting_discipline(), progression_version)
	hull = hull_capacity()
	salvage = 0
	battles_won = 0
	playtest_milestone_acknowledged = false
	starfront_playtest_complete = false
	system_number = 0
	pressure = 0
	ftl_access = false
	navigation = Navigation.new()
	bind_defense_movement()
	chasedown_roll_policy = ChasedownRollPolicy.new()
	next_outpost_system = 0
	station_production_purchases = 0
	service_revision += 1
	production_upgrades.clear()
	pending_bonuses.clear()
	pending_penalties.clear()
	_deck.reset()
	_recorded_results.clear()
	last_poi_success = -1
	active_battle = -1
	field_repairs_open = false
	var chosen_seed: int = seed_override if seed_override != 0 else rules.debug_seed
	if seed_override == 0 and developer_test.has("seed"): chosen_seed = int(developer_test.seed)
	if chosen_seed == 0:
		rng.randomize()
	else:
		rng.seed = chosen_seed
	seed_used = rng.seed
	faction_doctrines = Doctrines.select(seed_used) if uses_skill_grid() else {}
	enemy_development_from = 1 if uses_skill_grid() else 0
	if uses_skill_grid() and developer_test.has("doctrine"):
		faction_doctrines[developer_test.doctrine_faction] = developer_test.doctrine
	if uses_skill_grid() and developer_test.has("overdrive_link"):
		boons.award(1)
		boons.assign_resource(MajorBoons.OVERDRIVE, developer_test.overdrive_link)
	# Separate stream: station probability draws cannot change encounter generation or loot rolls.
	station_rng.seed = seed_used ^ 0x53544154494F4E
	chasedown_rng.seed = seed_used ^ 0x4348415345
	# Retain this legacy station-stream draw: removing it changes seeded profile outposts.
	# The saved counter is compatibility data; profile probabilities now choose actual stations.
	next_outpost_system = _station_interval()
	if not developer_test.is_empty():
		# A modest head start for skipped systems. The selected ship keeps its real starter deck.
		system_number = int(developer_test.stage) - 1
		salvage = 4 * system_number
		battles_won = 2 * system_number
		if uses_skill_grid():
			_apply_developer_progression(developer_test.get("progression", {}))
		else:
			for point in range(floori(system_number / 2.0)):
				var key: String = PRODUCTION[point % PRODUCTION.size()]
				production_upgrades[key] = production_upgrades.get(key, 0) + 1
		_generate_system(true)
	else:
		generate_system()


func _apply_developer_progression(settings: Dictionary) -> void:
	if not BuildProfile.developer_tools():
		return
	var preset: int = settings.get("preset", 0)
	var nodes := SkillGraph.nodes()
	var count: int = DeveloperLaunch.PROGRESSION_NODE_COUNTS[preset]
	var secondary: String = settings.get("discipline", "")
	if secondary.is_empty() or secondary == starting_discipline():
		for id in SkillProgress.SHIP_DISCIPLINES:
			if id != starting_discipline():
				secondary = id
				break
	var next_region := starting_discipline()
	var available: Array[String] = [secondary]
	for id in SkillProgress.SHIP_DISCIPLINES:
		if id not in [secondary, starting_discipline()]:
			available.append(id)
	grant_skill_points(count + int(settings.get("skill_points", 0)))
	for i in count:
		if preset >= 3 and skills.pending_disciplines > 0 and not available.is_empty():
			var discipline: String = available.pop_front()
			unlock_discipline(discipline)
			next_region = discipline
		var accessible: Array = nodes.values().filter(func(node): return skills.accessible(node, nodes))
		if accessible.is_empty():
			break
		var preferred: Array = accessible.filter(func(node): return node.region == next_region)
		var node: Dictionary = accessible[0] if preferred.is_empty() else preferred[0]
		purchase_skill(node.id, "reactor" if node.effect == "production_choice" else "")
	skills.upgrades += int(settings.get("upgrades", 0))
	salvage += int(settings.get("salvage", 0))


func ship() -> Resource:
	if player_ship == Ships.TITANIA_INDEX and developer_test.get("titania_hull", false):
		return Ships.TITANIA_HULL
	if player_ship == Ships.TITANIA_INDEX:
		if legacy_titania: return Ships.TITANIA_LEGACY
		if siege_titania: return Ships.TITANIA_SIEGE
	return Ships.PLAYERS[player_ship]


func uses_skill_grid() -> bool:
	return skills.version == SkillProgress.GRID


func starting_discipline() -> String:
	return Ships.PLAYERS[player_ship].resource_path.get_file().get_basename()


func skill_bonuses() -> Dictionary:
	return SkillGraph.stat_bonuses(skills.purchased, skills.choices) if uses_skill_grid() else {}


func hull_capacity() -> int:
	return int(ship().hull_capacity) + int(skill_bonuses().get("hull_capacity", 0))


func can_manage_progression() -> bool:
	return uses_skill_grid() and active_battle < 0 and not run_ended and hull > 0 and pending_choice.is_empty()


func grant_skill_points(amount: int) -> int:
	if not uses_skill_grid():
		return 0
	return skills.award(amount, skills.exhausted(SkillGraph.nodes()))


func purchase_skill(id: String, choice := "") -> bool:
	if not can_manage_progression():
		return false
	var nodes := SkillGraph.nodes()
	var node: Dictionary = nodes.get(id, {})
	if not skills.purchase(node, nodes, choice):
		return false
	if node.effect == "card":
		_deck.grant(SkillGraph.cards()[node.card], ship(), rules)
		deck_changed.emit()
	if node.get("stat") == "hull_capacity":
		# Preserve missing Hull when expanding capacity, including any plating.
		hull += int(node.amount)
	progress_committed.emit()
	return true


func unlock_discipline(id: String) -> bool:
	if not can_manage_progression() or not skills.unlock(id, SkillGraph.nodes()):
		return false
	progress_committed.emit()
	return true


func owned_cards() -> Array[Resource]:
	return _deck.owned_pool(ship())


func card_equipped(id: String) -> bool:
	return player_pool().any(func(card): return card.identity_key() == id)


# A full-deck swap only offers equipped, non-signature cards.
func equipment_swap_candidates() -> Array[Resource]:
	return player_pool().filter(func(card): return card.signature_ship < 0)


func set_card_equipped(id: String, equipped: bool, replace := "") -> bool:
	if not can_manage_progression() or not _deck.set_equipped(id, equipped, ship(), rules, replace):
		return false
	deck_changed.emit()
	progress_committed.emit()
	return true


func spend_card_upgrade(id: String) -> bool:
	if not can_manage_progression() or skills.upgrades <= 0 or not _deck.apply_entitlement(id, ship()):
		return false
	skills.upgrades -= 1
	deck_changed.emit()
	progress_committed.emit()
	return true


func production(key: String) -> int:
	return int(ship().get(key)) + int(production_upgrades.get(key, 0)) + int(skill_bonuses().get(key, 0))


#endregion

#region Systems and navigation


# Pure travel plan. Strategic seconds per distance remain unchanged.
func travel_speed_profile(distance: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var boosted: float = minf(maxf(0.0,distance),poi_effects.fuel) if is_defense() else 0.0
	if boosted > 0: result.append(Vector2(boosted,1.5))
	if distance > boosted: result.append(Vector2(distance-boosted,1.0))
	return result

func can_jump() -> bool:
	return (
		hull > 0
		and not run_ended
		and active_battle < 0
		and not chasedown_unresolved()
		and pending_choice.is_empty()
		and arsenal.random_offers.is_empty()
		and system_objective_complete()
	)


# Persistent system objective boundary, independent of transient UI/battle readiness.
# Future objective modes change this condition, while every Jump caller keeps can_jump().
func system_objective_complete() -> bool:
	if is_warzone(): return warzone.complete
	return defense != null and defense.complete if is_defense() else ftl_access and not mandatory_boss_pending()


func next_campaign_operation() -> String:
	return CampaignSupport.operation_for(game_mode, system_number + 1) if warzone_campaign_enabled else game_mode


func warzone_support_package() -> Dictionary:
	return CampaignSupport.homeworld_package(homeworld_outcome, rules.warzone_tuning)


func mandatory_boss_pending() -> bool:
	if is_defense() or is_warzone(): return false
	var found: bool = false
	for encounter in encounters:
		if encounter.get("mandatory_boss", false):
			found = true
			if not encounter.completed:
				return true
	# Fail closed if a malformed/custom milestone loses its mandatory encounter.
	return not found and rules.progression.is_boss_system(system_number)


func difficulty_level() -> int:
	return rules.progression.difficulty_level(system_number)


func _enemy_index(items: Array) -> int:
	if difficulty_level() == 1:
		return _weighted_index(items)
	var elites: Array = []
	var others: Array = []
	for profile in items:
		if profile.enemy_rank == 1:
			elites.append(profile)
		else:
			others.append(profile)
	if elites.is_empty() or others.is_empty():
		return _weighted_index(items)
	var bucket: Array = (
		elites
		if rng.randf() < rules.progression.elite_probability(items, system_number)
		else others
	)
	return items.find(bucket[_weighted_index(bucket)])


func _weighted_index(items: Array) -> int:
	var total: float = 0.0
	for item in items:
		total += maxf(0.01, item.encounter_weight)
	var roll: float = rng.randf() * total
	for index in range(items.size()):
		roll -= maxf(0.01, items[index].encounter_weight)
		if roll <= 0:
			return index
	return items.size() - 1


func _station_interval() -> int:
	var low: int = clampi(rules.minimum_station_interval, 2, 3)
	var high: int = clampi(rules.maximum_station_interval, low, 3)
	return station_rng.randi_range(low, high)


# Generate encounters from one rules registry; both map and grid read this same array.
# Transition eligibility stays here; the generator replaces mandatory Boss slots independently of presentation.
func generate_system() -> bool:
	return _generate_system(false)


func _generate_system(initial_test_launch: bool) -> bool:
	if not pending_choice.is_empty() or active_battle >= 0 or hull <= 0:
		return false
	if not initial_test_launch and system_number > 0 and not can_jump():
		return false
	# Developer continuation leaves the saved public slice boundary behind.
	starfront_playtest_complete = false
	var post_warzone := false
	if not initial_test_launch:
		_award_system_completion()
		# Snapshot outgoing Homeworld before the generator replaces DefenseState.
		_remember_homeworld()
		post_warzone = is_warzone()
		game_mode = next_campaign_operation()
	_recorded_results.clear()
	environmental_instances.clear()
	layout_expansion = rules.system_expansion
	orbit_clearance = rules.planet_orbit_clearance if rules.defense_v2 and layout_expansion > 0.0 else 0.0
	poi_effects.leave_system()
	if is_warzone():
		pulse_inventory.clear()
		var support := warzone_support_package()
		WarzoneOperation.generate(self, support)
		_grant_campaign_support(support)
	else:
		warzone = null
		SystemGenerator.generate(self)
		if post_warzone:
			_grant_campaign_support(CampaignSupport.victory_package(warzone_outcome, rules.warzone_tuning))
	bind_defense_movement()
	var solar = preload("res://scripts/expedition/solar_regions.gd")
	var star_settings = preload("res://resources/presentation/star_system_settings.tres")
	var extreme: bool = system_variation.has("weather")
	var active_corona: bool = extreme and system_variation.archetype == "chaotic"
	var influence := {} if is_warzone() and warzone.is_lattice() else solar.generate(seed_used, system_number, [0.0, 0.0, 0.0],
		SystemVariation.star_radius(system_variation, solar.CORE_RADIUS_PER_SCALE * star_settings.sun_core_scale), SystemEnvironments.solar_range(self),
		0.8 if layout_expansion > 0.0 else 1.0)
	if active_corona:
		var rng := SystemVariation.rng_for(seed_used, system_number, "chaotic-corona")
		var clearance := preload("res://scripts/expedition/environment_clearance.gd")
		var radius := SystemLayout.bounds(layout_expansion).size.x * rng.randf_range(0.29, 0.37)
		influence.region.radius = minf(radius, defense.home.length() - clearance.home_radius(rules.defense_tuning.environment_visual_margin) - 0.2)
		influence.intensity = rng.randf_range(0.93, 1.14)
		influence.visual.activity = 0.98
		influence.visual.pulse_rate = 1.05
	if not influence.is_empty():
		influence.generation.celestial_clearance = not active_corona
		influence.generation.visual_margin = rules.defense_tuning.environment_visual_margin
		influence = JSON.parse_string(JSON.stringify(influence))
	if is_defense() and not active_corona:
		# Navigable gas PoIs already have authoritative orbit anchors. Preserve them
		# and omit optional stellar influence if no safe volume fits that layout.
		for index in SystemLayout.planetary_indices(encounters):
			if encounters[index].poi.resource_path.get_file().get_basename() != "gas_giant": continue
			if defense.anchors[index].length()-SystemLayout.planetary_radius("gas_giant") * float(system_variation.get("planet_scales", {}).get(str(index), 1.0)) < influence.region.radius+influence.generation.visual_margin:
				influence = {}
				break
	if not influence.is_empty() and (active_corona or not is_defense() or not defense.v2 or RouteEnvironments.relevant(influence,defense)):
		environmental_instances.append(influence)
	# A pure preview proves the full gas orbit layout is feasible before committing
	# encounter coordinates. No gameplay RNG is consumed by either preview.
	var preview: Dictionary = {}
	if not environmental_instances.is_empty():
		var visual := preload("res://scripts/presentation/star_system/visual_system.gd")
		preview = visual.generate(seed_used,system_number,[] if is_defense() and layout_expansion > 0 else preload("res://scripts/presentation/star_system/visual_system.gd").entries_for(self),star_settings,system_profile,layout_expansion,orbit_clearance,
			preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environmental_instances))
		if is_defense():
			var solar_preview: Dictionary = defense.snapshot()
			# Retain the established optional solar-region eligibility decision.
			# New decorative worlds are placed after the environment is committed.
			solar_preview.erase("planet_layout_version")
			preload("res://scripts/presentation/star_system/defense_presentation.gd").layout(preview,solar_preview,SystemLayout.planetary_indices(encounters),layout_expansion,orbit_clearance,SystemLayout.planetary_radii(encounters, system_variation.get("planet_scales", {})),
				preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environmental_instances), system_variation)
		if not preview.get("solar_clear",true):
			environmental_instances.clear()
			preview.clear()
	if is_defense():
		var rift_delay: float = defense.tuning.rift_initial_delay
		rifts.configure(system_variation)
		if not extreme and system_variation.get("version") == 2 and system_variation.archetype in ["unstable", "chaotic"]:
			rift_delay *= 0.78 if system_variation.archetype == "unstable" else 0.90
		rifts.reset(seed_used, system_number, rift_delay)
	encounter_positions = {} if is_defense() or is_warzone() else preload("res://scripts/presentation/star_system/visual_system.gd").battle_positions(self,preview)
	var routed: bool = is_defense() and defense.v2
	var route_points: Array = RouteEnvironments.points(defense) if routed else encounter_positions.values()
	if is_warzone():
		encounter_positions.clear()
		route_points = warzone.fleets.map(func(fleet): return Defense.wire(fleet.position))
		if warzone.is_lattice():
			for node in warzone.objectives:
				route_points.append(Defense.wire(node.position))
	var solar_records := environmental_instances.duplicate(true)
	environmental_instances = RouteEnvironments.asteroid(seed_used, system_number, defense, route_points) if routed \
		else EnvironmentData.Asteroids.generate(seed_used, system_number, route_points, layout_expansion)
	environmental_instances.append_array(solar_records)
	var hostile_positions: Array = []
	for index in encounters.size():
		var location := battle_location(index)
		if not location.is_empty(): hostile_positions.append(location)
	environmental_instances.append_array(SystemEnvironments.storms(self,
		route_points if routed else hostile_positions, environmental_instances))
	if is_warzone() and warzone.is_lattice():
		WarzoneOperation.Discoveries.populate(self)
		WarzoneOperation.assign_modifiers(self)
	if is_defense():
		var clearance := preload("res://scripts/expedition/environment_clearance.gd")
		if extreme:
			var fronts := environmental_instances.filter(func(item): return item.generation.get("front", false))
			var ordinary := environmental_instances.filter(func(item): return not item.generation.get("front", false))
			environmental_instances = clearance.protect_home(self, ordinary, route_points) + fronts
		else:
			environmental_instances = clearance.protect_home(self, environmental_instances, route_points)
			if system_variation.get("version") == 2:
				environmental_instances = SystemEnvironments.preserve_approaches(self, environmental_instances)
		if defense.planet_layout_version > 0:
			environmental_instances = clearance.protect_starfront_planets(self, environmental_instances, route_points,
				not extreme and system_variation.get("version") == 2)
	if is_defense() and defense.planet_layout_version == 0 and not preview.is_empty() and preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environmental_instances) == preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(solar_records):
		defense.decorative_bodies = preview.planets.slice(1).filter(func(body): return body.encounter == -1)
		defense._pursuit_obstacles.clear()
		defense._unit_routes.clear()
	else:
		refresh_defense_bodies()

	navigation.reset_system()
	if is_defense():
		if defense.invasion == null: preload("res://scripts/expedition/convoy_generation.gd").generate(self)
		navigation.checkpoint_position(Defense.wire(defense.start))
	if is_warzone(): navigation.checkpoint_position(Defense.wire(warzone.start_position(layout_expansion)))
	# A new system ends the leg but preserves the exploration risk cooldown.
	chasedown_roll_policy.reset_leg()
	if uses_skill_grid():
		arsenal.generate(seed_used, system_number, owned_cards())
	for index in encounters.size():
		commit_enemy_development(encounters[index], index)
	progress_committed.emit()
	return true


func _award_system_completion() -> void:
	if not uses_skill_grid() or run_ended or system_number < 1 or skills.completed_system >= system_number:
		return
	if system_objective_complete():
		skills.completed_system = system_number
		boons.award(system_number)
		grant_skill_points(rules.system_completion_sp)


func assign_boon_resource(id: String, family: String) -> bool:
	if not uses_skill_grid() or not boons.assign_resource(id, family):
		return false
	progress_committed.emit()
	return true


func _grant_campaign_support(package: Dictionary) -> void:
	salvage += package.salvage
	add_modifiers({"shields": package.shields})


func warzone_fleet(index: int) -> Dictionary:
	if not is_warzone() or index < 0: return {}
	if index < Warzone.HOSTILE_GROUPS:
		return warzone.fleet_at(index + Warzone.ALLIED_GROUPS)
	if warzone.is_lattice() and index == Warzone.HOSTILE_GROUPS + warzone.objectives.size():
		return warzone.fleet_at(WarzoneOperation.Sector.HOSTILE_RESERVE)
	if warzone.is_lattice() and warzone.expanded_roster \
			and index == Warzone.HOSTILE_GROUPS + warzone.objectives.size() + 1:
		return warzone.fleet_at(WarzoneOperation.Sector.EXTRA_HOSTILE)
	return {}


func warzone_objective(index: int) -> Dictionary:
	var objective := index - Warzone.HOSTILE_GROUPS
	if not is_warzone() or objective < 0 or objective >= warzone.objectives.size():
		return {}
	return warzone.objectives[objective]


func warzone_discovery(index: int) -> Array:
	if not is_warzone() or not warzone.is_lattice(): return []
	var first: int = Warzone.HOSTILE_GROUPS + warzone.objectives.size() + int(warzone.has_reserves()) \
		+ int(warzone.expanded_roster)
	return encounter_positions.get(str(index), []) if index >= first else []


func warzone_discovery_payout(index: int, approach: Resource, success: bool) -> int:
	if warzone_discovery(index).is_empty(): return -1
	var entry: Dictionary = encounters[index]
	var tier: int = entry.get("warzone_detour", -1)
	return -1 if tier < 0 else WarzoneOperation.Discoveries.payout(tier, entry.poi.hazardous, approach, success)


func _at_warzone_discovery(index: int) -> bool:
	var point := warzone_discovery(index)
	return not point.is_empty() and not navigation.leg_active and navigation.position.size() == 3 \
		and Defense.point(navigation.position).distance_to(Defense.point(point)) <= warzone.tuning.objective_radius


func warzone_station_services(index: int) -> Array[Dictionary]:
	if not is_warzone() or not warzone.is_lattice() or warzone_objective(index).is_empty(): return []
	return warzone.Stations.quotes(warzone, index - Warzone.HOSTILE_GROUPS, "allied", salvage,
		warzone.player_preparation, maxi(0, hull_capacity() - hull))


func warzone_operate(index: int, id: String, present: Callable = Callable()) -> bool:
	if (not is_warzone() or not warzone.is_lattice() or not can_visit(index)
		or navigation.leg_active or navigation.position.size() != 3):
		return false
	var site := warzone_objective(index)
	if site.is_empty() or Defense.point(navigation.position).distance_to(site.position) > warzone.tuning.objective_radius:
		return false
	var offset := index - Warzone.HOSTILE_GROUPS
	for action in warzone_station_services(index):
		if action.id != id or not action.enabled: continue
		warzone.Stations.apply(warzone, offset, action, warzone.player_preparation)
		salvage -= action.cost
		if action.attribute == warzone.Stations.REPAIR: hull += action.amount
		warzone._notice(action.title + " · " + warzone.objective_name(offset))
		_spend_activity_time(action.seconds, progress_committed.emit, present)
		return true
	for action in warzone.operations(offset, salvage):
		if action.id != id or not action.enabled: continue
		warzone.note_player_position(Defense.point(navigation.position))
		warzone.operate(offset, action)
		salvage -= action.cost
		_spend_activity_time(action.seconds, progress_committed.emit, present)
		return true
	return false


func wait_in_warzone(present: Callable = Callable()) -> bool:
	if not is_warzone() or warzone.complete or navigation.leg_active or not can_navigate():
		return false
	_spend_activity_time(rules.warzone_tuning.wait_seconds, progress_committed.emit, present)
	return true


# Travel submits elapsed motion only. Explicit activities share the same clock.
func advance_warzone_map(seconds: float, from: Vector3, to: Vector3) -> void:
	if not is_warzone() or warzone.complete or not can_navigate():
		return
	_advance_warzone_clock(seconds, from, to)


func _advance_warzone_clock(seconds: float, from: Vector3, to: Vector3) -> void:
	var previous_tick: int = warzone.clock_ms / Warzone.STEP_MS
	var previous_event: int = warzone.event_revision
	warzone.advance(seconds * Warzone.STEP_MS, from, to)
	if warzone.clock_ms / Warzone.STEP_MS != previous_tick or warzone.event_revision != previous_event or warzone.complete:
		_sync_warzone()


func _sync_warzone() -> void:
	for fleet in warzone.fleets:
		var index: int = warzone.encounter_for_fleet(fleet)
		if index >= 0: encounters[index].completed = not warzone.active(fleet)
	var lost: bool = travel_destination >= 0 and travel_destination < encounters.size() and encounters[travel_destination].completed
	if warzone.is_lattice() and warzone.complete and navigation.leg_active:
		lost = true
	if warzone.complete and not ftl_access:
		warzone_outcome = warzone.outcome()
		salvage += warzone_outcome.salvage
		ftl_access = true
		_award_system_completion()
		progress_committed.emit()
	if lost:
		cancel_travel()
	warzone_advanced.emit(lost)


# Preserve the historical draw exactly: deleting it shifts enemies, objectives,
# pressure and loot. New encounters are neutral until physical phenomena exist.
# The override remains useful for historical-distribution regression comparisons.
func _roll_battle_modifier() -> int:
	Modifiers.roll_encounter(rng)
	return 0


func developer_enemy_rank() -> int:
	if system_number == int(developer_test.get("stage", 0)):
		return int(developer_test.get("rank", -1))
	return -1


func opening_relief_active() -> bool:
	return is_defense() and defense != null and defense.invasion != null and defense.invasion.opening_relief

func command_collapse(index: int) -> bool:
	return opening_relief_active() and defense.invasion.collapsed(defense) and not defense.unit_for(index).get("mothership", false)

func opening_salvage(amount: int, disarray := false) -> int:
	return defense.invasion.reward(amount, disarray) if opening_relief_active() else amount

# Apply only to detached encounter profiles; never alter saved development stats,
# authored faction resources or a second call on the same prepared profile.
func opening_enemy_profile(profile: Resource, disarray := false) -> Resource:
	if not opening_relief_active() or profile == null or profile.has_meta("opening_relief_adjusted"): return profile
	var adjusted := profile.duplicate(false)
	for key in ["hull_capacity", "materials", "energy", "crew"]:
		adjusted.set(key, Defense.Invasion.reduced_start(int(profile.get(key))))
	if disarray:
		adjusted.shields = roundi(profile.shields * Defense.Invasion.COLLAPSE_SHIELDS)
		for key in PRODUCTION:
			adjusted.set(key, Defense.Invasion.collapse_production(int(profile.get(key))))
	adjusted.set_meta("opening_relief_adjusted", true)
	return adjusted

func enemy_profile(encounter: Dictionary) -> Resource:
	var base: Resource = encounter.get("enemy_data", Ships.ENEMIES[int(encounter.get("enemy", 0))])
	var stage: int = encounter.get("system_number", system_number)
	var development: Dictionary = encounter.get("enemy_development", {})
	if not development.is_empty():
		if is_defense() and encounter.has("defense_deployment"):
			base = Defense.Warfare.battle_profile(base, encounter.defense_deployment)
		base = EnemyDevelopment.battle_profile(base, development)
		return Pressure.scaled_enemy(base, pressure) if not is_defense() and not is_warzone() else opening_enemy_profile(base, command_collapse(encounters.find(encounter)))
	if is_defense() and encounter.has("defense_deployment"):
		base = Defense.Warfare.battle_profile(base, encounter.defense_deployment)
	else:
		if is_warzone() and encounter.has("warzone_rank") and base.enemy_rank != int(encounter.warzone_rank):
			base = base.duplicate(false)
			base.enemy_rank = int(encounter.warzone_rank)
		base = rules.progression.scaled_enemy(base, stage, is_defense())
		if not is_defense() and not is_warzone():
			base = Pressure.scaled_enemy(base, pressure)
	var developed: Resource = rules.progression.developed_enemy(base, stage) if uses_skill_grid() else base
	return opening_enemy_profile(developed, command_collapse(encounters.find(encounter)))


func develops_enemies() -> bool:
	return enemy_development_from > 0 and system_number >= enemy_development_from


func commit_enemy_development(encounter: Dictionary, slot: int) -> void:
	if not develops_enemies() or encounter.get("kind") != "battle" or encounter.has("enemy_development"):
		return
	var source: Resource = encounter.get("enemy_data", Ships.ENEMIES[int(encounter.get("enemy", 0))])
	var faction := Doctrines.faction_for(source, faction_id)
	var base: Resource = source
	if is_defense() and encounter.has("defense_deployment"):
		base = Defense.Warfare.battle_profile(source, encounter.defense_deployment)
	var rank: int = encounter.get("warzone_rank", base.enemy_rank)
	if encounter.get("mandatory_boss", false):
		rank = 2
	var development_seed := hash("enemy-development/%d/%d/%d/%s" % [seed_used, system_number, slot, source.resource_path])
	encounter.enemy_development = EnemyDevelopment.develop(base, system_number, rank, faction,
		faction_doctrines.get(faction, ""), development_seed, _deck.trap_starting_decks)
	# Cap the opening flagship after development so its deck, upgrades, doctrine
	# and RNG draws remain identical. The adjusted stats are already save-owned.
	if system_number == 1 and developer_test.is_empty() and is_defense() and defense.invasion != null \
			and defense.unit_for(slot).get("mothership", false):
		var stats: Dictionary = encounter.enemy_development.stats
		var limits: Dictionary = defense.invasion.rules.opening_mothership_limits
		for key in limits:
			if stats.has(key): stats[key] = mini(int(stats[key]), maxi(1 if key == "hull_capacity" else 0, int(limits[key])))
	if system_number == developer_test.get("stage") and developer_test.has("battle_modifier"):
		encounter.modifier = developer_test.battle_modifier


func profile_name() -> String:
	return Profiles.for_id(system_profile).display_name


func system_profile_data() -> Resource:
	return Profiles.for_id(system_profile)


func profile_chasedown_multiplier() -> float:
	return system_profile_data().chasedown_multiplier


func objective_locked(index: int) -> bool:
	if index < 0 or index >= encounters.size(): return false
	var prerequisite: int = int(encounters[index].get("objective_prerequisite", -1))
	return prerequisite >= 0 and (prerequisite >= encounters.size() or not encounters[prerequisite].completed)


func identify_objective(index: int) -> void:
	if index >= 0 and index < encounters.size() and encounters[index].has("objective_role") and not encounters[index].get("objective_known", false):
		encounters[index].objective_known = true
		progress_committed.emit()


func objective_marker(index: int) -> String:
	if index < 0 or index >= encounters.size() or not encounters[index].has("objective_role"): return ""
	if encounters[index].completed: return "✓"
	if not encounters[index].get("objective_known", false): return "?"
	return "🔒" if objective_locked(index) else "!"


func ftl_status() -> String:
	if is_warzone():
		if warzone.complete: return warzone_outcome.grade.to_upper() + " · FTL READY"
		return "SECURE A CONNECTED COMMAND POST" if warzone.is_lattice() else "CAPTURE AND HOLD TWO OBJECTIVES"
	if is_defense():
		if defense.complete:
			if not arsenal.random_offers.is_empty(): return "FINISH RANDOM ARSENAL AT THE TRADING OUTPOST"
			return "FTL READY · SYSTEM SECURED" if can_jump() else "SYSTEM SECURED"
		if defense.mothership_destroyed():
			return "COMMAND COLLAPSE · CLEAR REMAINING THREATS" if opening_relief_active() else "MOTHERSHIP NEUTRALIZED · CLEAR REMAINING THREATS"
		if defense.invasion != null:
			if defense.invasion.attacks.has(str(defense.mothership_index())): return "MOTHERSHIP ATTACKING HOMEWORLD"
			if defense.mothership_advancing: return "MOTHERSHIP ADVANCING · ETA %.1fs" % defense.snapshot().mothership_eta
			return "MOTHERSHIP HOLDING POSITION"
		if defense.mothership_advancing:
			return "MOTHERSHIP ADVANCING · ETA %.1fs" % (defense.unit_for(defense.mothership_index()).position.distance_to(defense.home) / defense.tuning.mothership_speed)
		if defense.v2:
			return "MOTHERSHIP ACTIVE" if defense.revealed else "MOTHERSHIP REVEAL AT %d PRESSURE" % defense.reveal_threshold()
		return "MOTHERSHIP ACTIVE" if defense.revealed else "INTERCEPT TO LOCATE MOTHERSHIP"
	if mandatory_boss_pending(): return "BOSS LOCK"
	if ftl_access: return "FTL READY"
	for index in range(encounters.size()):
		if encounters[index].get("objective_role", "") == "access" and encounters[index].get("objective_known", false) and not objective_locked(index):
			return "FTL OBJECTIVE AVAILABLE"
	return "FTL LOCKED"


func encounter_pressure_risk(index: int) -> bool:
	if is_defense(): return false
	if index < 0 or index >= encounters.size(): return false
	var entry: Dictionary = encounters[index]
	return entry.get("pressure_sensitive", false) and not entry.has("objective_role") and pressure > int(entry.get("pressure_tolerance", 99999))


func pressure_risk_description(index: int) -> String:
	return "Pressure risk: −2 Energy next battle" if encounter_pressure_risk(index) else ""


# Completion is the only ledger: services and Chasedowns never add system pressure.
func _complete_encounter(index: int) -> bool:
	if index < 0 or index >= encounters.size() or encounters[index].completed or objective_locked(index): return false
	var risk: bool = encounter_pressure_risk(index)
	encounters[index].completed = true
	if not is_defense() and not is_warzone() and not encounters[index].get("chasedown", false): pressure += 1
	if encounters[index].get("objective_role", "") == "access": ftl_access = true
	for entry in encounters:
		if int(entry.get("objective_prerequisite", -1)) == index: entry.objective_known = true
	if risk: add_modifiers({"energy": -2})
	return true


func can_survey(index: int) -> bool:
	if planet_occupied(index): return false
	if is_warzone() and not _at_warzone_discovery(index): return false
	if is_defense() and defense_poi_version == 1: return false
	if not can_visit(index) or index == SERVICE_INDEX or objective_locked(index) or encounters[index].kind != "poi":
		return false
	for approach in encounters[index].poi.approaches:
		if not locked_reason(approach).is_empty():
			continue
		var worst: int = approach.success.hull
		if approach.success_chance < 1:
			worst = mini(worst, approach.failure.hull)
		if hull + worst > 0:
			return false
	return true


func survey(index: int, present: Callable = Callable()) -> bool:
	if not can_survey(index):
		return false
	last_poi_success = -1
	_complete_encounter(index)
	add_modifiers(rules.survey_penalty)
	_spend_activity_time(rules.defense_tuning.poi_seconds, func():
		last_outcome = "Navigation survey completed. No Salvage or other rewards. Next battle: " \
			+ describe_modifiers(rules.survey_penalty)
		progress_committed.emit(), present)
	return true


func can_visit(index: int) -> bool:
	if is_defense() and defense != null:
		var unit: Dictionary = defense.unit_for(index)
		if not unit.is_empty() and not defense.available(unit): return false
		if defense.contact >= 0 and index != defense.contact: return false
		if defense.missiles.pending >= 0 and index != defense.missiles.pending: return false
	if run_ended or hull <= 0 or active_battle >= 0 or not pending_choice.is_empty():
		return false
	if chasedown_unresolved() and index != chasedown_index:
		return false
	if index == chasedown_index and chasedown_unresolved() and encounters[index].response < 0:
		return false
	if index == SERVICE_INDEX:
		return not service.is_empty()
	if has_missile(index): return true
	return index >= 0 and index < encounters.size() and not encounters[index].completed


func cancel_travel() -> void:
	navigation.stop()
	chasedown_roll_policy.reset_leg()
	travel_destination = -1
	pending_destination = -1
	navigation_origin = FREE_DESTINATION
	progress_committed.emit()


func navigation_destination(index: int, player: Vector3, fallback: Vector3) -> Vector3:
	if is_warzone():
		if index == SERVICE_INDEX: return warzone.outpost_position(layout_expansion)
		var objective := warzone_objective(index)
		if not objective.is_empty(): return objective.position
		var discovery := warzone_discovery(index)
		if not discovery.is_empty(): return Defense.point(discovery)
		var fleet := warzone_fleet(index)
		return fleet.get("position", fallback)
	if not is_defense(): return fallback
	var unit: Dictionary = defense.unit_for(index)
	return defense.intercept_point(index, player) if has_missile(index) or (not unit.is_empty() and defense.available(unit)) else fallback


func can_engage(index: int) -> bool:
	if not can_visit(index) or has_missile(index): return false
	if is_warzone():
		var fleet := warzone_fleet(index)
		return not warzone.complete and warzone.active(fleet) and navigation.position.size() == 3 \
			and Defense.point(navigation.position).distance_to(fleet.position) <= Warzone.INTERCEPT_RADIUS
	if not is_defense(): return true
	var unit: Dictionary = defense.unit_for(index)
	return unit.is_empty() or defense.contact == index


func can_withdraw_contact(index: int) -> bool:
	return is_defense() and defense.contact == index and defense.contact_voluntary \
		and defense.contact_response < 0 and active_battle < 0 and not run_ended \
		and defense.deferred_seconds <= 0.0 and pending_choice.is_empty()


func withdraw_contact(index: int) -> bool:
	if not can_withdraw_contact(index): return false
	defense.withdrawn_contact = index
	defense.contact = -1
	defense.contact_voluntary = false
	defense.contact_bearing = null
	defense.contact_pursuit_bearing = null
	progress_committed.emit()
	return true


func contact_countermeasures(index: int) -> Array[Dictionary]:
	if is_defense() and defense.contact == index and not defense.contact_voluntary:
		# Preserve the explicitly authored opening exercise; its starting values
		# and guaranteed hand are part of the tutorial contract.
		if system_number == 1 and battles_won == 0 and guided.get("encounter", -1) == index: return []
		var unit: Dictionary = defense.unit_for(index)
		if InterceptionPreparations.generated_for(unit):
			return InterceptionPreparations.hand(seed_used, system_number, index, int(unit.pursuit_launches))
		return rules.chasedown_responses
	return []


# Roll once at actual movement initiation; arrival, menus and battle returns never call this.
# Independent RNG leaves authored encounter generation and PoI outcome rolls unchanged.
func can_navigate() -> bool:
	return (not is_defense() or defense == null or (defense.contact < 0 and defense.missiles.pending < 0)) and not run_ended and hull > 0 and active_battle < 0 and pending_choice.is_empty() and not chasedown_unresolved()


# Resolve only an authorized, explicitly selected threat at the actual
# navigation checkpoint, e.g. an ion-stunned ship already at the ship's berth.
# Ordinary contacts remain the responsibility of the swept strategic clock.
func claim_exact_arrival_contact(index: int) -> bool:
	if not is_defense() or not navigation.leg_active or navigation.position.size() != 3 \
			or not can_navigate() or not can_visit(index): return false
	if travel_destination != (FREE_DESTINATION if has_missile(index) else index): return false
	if not defense.claim_exact_arrival_contact(index, Defense.point(navigation.position)): return false
	navigation.stop()
	chasedown_roll_policy.reset_leg()
	travel_destination = -1
	pending_destination = -1
	navigation_origin = FREE_DESTINATION
	progress_committed.emit()
	return true


func begin_travel(destination: int, forced_roll: float = -1.0) -> bool:
	if not can_navigate() or not can_visit(destination): return false
	if is_defense() and defense.withdrawn_contact == destination: defense.withdrawn_contact = -1
	return _begin_navigation(destination, [], forced_roll)


func begin_free_travel(point: Array, forced_roll: float = -1.0) -> bool:
	if not can_navigate() or not Navigation.valid_point(point, false): return false
	return _begin_navigation(FREE_DESTINATION, point, forced_roll)


func _begin_navigation(destination: int, point: Array, forced_roll: float) -> bool:
	var new_leg: bool = navigation.begin(point)
	if new_leg: chasedown_roll_policy.reset_leg()
	pending_destination = -1
	travel_destination = destination
	var intercepted: bool = try_chasedown(destination, forced_roll) if new_leg else false
	if intercepted:
		travel_destination = -1
		navigation.stop()
		chasedown_roll_policy.reset_leg()
	progress_committed.emit()
	return intercepted


func advance_chasedown_cooldown(seconds: float) -> void:
	chasedown_roll_policy.advance(seconds)


func update_navigation_position(point: Array) -> void:
	navigation.checkpoint_position(point)


func effective_chasedown_chance() -> float:
	return clampf((rules.chasedown_chance + pressure * rules.pressure_chasedown_increment) * profile_chasedown_multiplier(), 0.0, rules.maximum_chasedown_chance)


func arrive_free_destination() -> void:
	if travel_destination != FREE_DESTINATION: return
	navigation.stop()
	chasedown_roll_policy.reset_leg()
	travel_destination = -1
	navigation_origin = FREE_DESTINATION
	pending_destination = -1
	progress_committed.emit()


func try_chasedown(destination: int, forced_roll: float = -1.0) -> bool:
	if is_defense() or is_warzone(): return false
	if not can_navigate(): return false
	if destination != FREE_DESTINATION and (not can_visit(destination) or destination < 0 or encounters[destination].kind != "poi"): return false
	if navigation_origin == destination and destination != FREE_DESTINATION: return false
	if navigation_origin != FREE_DESTINATION and (navigation_origin < 0 or navigation_origin >= encounters.size() or encounters[navigation_origin].kind != "poi"): return false
	if chasedowns_this_system >= maxi(0, rules.chasedown_limit): return false
	var pool: Array = []
	for profile in rules.enemy_ships:
		if profile.enemy_rank == 0:
			pool.append(profile)
	if pool.is_empty():
		for profile in Ships.ENEMIES:
			if profile.enemy_rank == 0:
				pool.append(profile)
	if pool.is_empty():
		return false
	var chance: float = effective_chasedown_chance()
	if chance <= 0:
		return false
	if not chasedown_roll_policy.claim_roll(navigation.leg_active): return false
	var roll: float = chasedown_rng.randf() if forced_roll < 0 else forced_roll
	if roll >= chance:
		return false
	var total: float = 0.0
	for profile in pool:
		total += maxf(0.01, profile.encounter_weight)
	var selection: float = chasedown_rng.randf() * total
	var enemy: Resource = pool.back()
	for profile in pool:
		selection -= maxf(0.01, profile.encounter_weight)
		if selection <= 0:
			enemy = profile
			break
	pending_destination = destination
	chasedowns_this_system += 1
	chasedown_index = encounters.size()
	enemy = DeveloperLaunch.enemy(self, enemy, chasedown_index)
	# Existing encounter/result pipeline; pursuit grants no FTL access or pressure.
	encounters.append(
		{
			"kind": "battle",
			"enemy": maxi(0, Ships.ENEMIES.find(enemy)),
			"enemy_data": enemy,
			"system_number": system_number,
			"modifier": 0,
			"mandatory_boss": false,
			"chasedown": true,
			"response": -1,
			"title": "Sublight Chasedown",
			"completed": false
		}
	)
	commit_enemy_development(encounters.back(), chasedown_index)
	return true


func chasedown_unresolved() -> bool:
	return (
		chasedown_index >= 0
		and chasedown_index < encounters.size()
		and not encounters[chasedown_index].completed
	)


# The cancelled destination is historical context only while the interception is unresolved.
# Optional coordinates on that existing encounter retain the actual stop across v1 saves.
func stop_intercepted_travel(position: Array = []) -> void:
	if chasedown_index < 0: return
	travel_destination = -1
	if position.size() in [2,3] and not encounters[chasedown_index].has("intercept_position"):
		encounters[chasedown_index].intercept_position = position.duplicate()
	var stored: Array = encounters[chasedown_index].get("intercept_position", [])
	if stored.size() == 2: stored = [stored[0], 0.0, stored[1]]
	navigation.checkpoint_position(stored)
	navigation.stop()
	chasedown_roll_policy.reset_leg()
	progress_committed.emit()

func intercepted_position() -> Array:
	if chasedown_index < 0: return []
	return encounters[chasedown_index].get("intercept_position", []).duplicate()


func choose_chasedown_response(choice: int) -> bool:
	if (
		hull <= 0
		or not chasedown_unresolved()
		or active_battle >= 0
		or not pending_choice.is_empty()
	):
		return false
	var encounter: Dictionary = encounters[chasedown_index]
	if encounter.response >= 0 or choice < 0 or choice >= rules.chasedown_responses.size():
		return false
	var response: Dictionary = rules.chasedown_responses[choice]
	encounter.response = choice
	add_modifiers(response.get("modifiers", {}))
	hull = maxi(1, hull + int(response.get("hull", 0)))
	progress_committed.emit()
	return true


func arrive_destination(index: int) -> void:
	navigation.stop()
	chasedown_roll_policy.reset_leg()
	if chasedown_index >= 0:
		encounters[chasedown_index].erase("intercept_position")
	navigation_origin = index
	if index == travel_destination: travel_destination = -1
	if index == pending_destination and not chasedown_unresolved():
		pending_destination = -1
		progress_committed.emit()
	elif is_warzone():
		progress_committed.emit()


#endregion

#region Approaches and modifiers


func poi_description(index: int) -> String:
	var poi: Resource = encounter_at(index).poi
	if is_defense() and defense_poi_version == 1 and index != SERVICE_INDEX:
		return DefensePois.description(poi.resource_path.get_file().get_basename(), defense.invasion != null)
	return poi.description

func poi_approaches(index: int) -> Array:
	var poi: Resource = encounter_at(index).poi
	if not is_defense() or defense_poi_version != 1 or index == SERVICE_INDEX:
		return poi.approaches
	var result: Array = []
	var id: String = poi.resource_path.get_file().get_basename()
	for row in (DefensePois.invasion_definitions(id) if defense.invasion != null else DefensePois.definitions(id)):
		if defense.invasion != null and (row.reward.has("pause") or row.reward.has("reduction") or row.reward.has("pressure_relief") or row.reward.has("mothership")): continue
		row.approach.set_meta("source_encounter",index)
		if opening_relief_active():
			DefensePois.apply_opening_salvage(row.approach)
		var reward: Dictionary = row.approach.get_meta("strategic_reward")
		var quote: String = row.approach.get_meta("strategic_description")
		if uses_skill_grid() and reward.has("cards"):
			var benefit := "Card Upgrade" if skills.exhausted(SkillGraph.nodes()) else "Skill Point"
			var points: int = rules.ordinary_discovery_sp
			quote = "+%d %s%s" % [points, benefit, "" if points == 1 else "s"]
		elif reward.get("hull", 0) > 0 and hull < hull_capacity():
			quote = "Repair %d Hull" % mini(reward.hull, hull_capacity() - hull)
		elif reward.has("production") and poi_effects.production.has(reward.production.category):
			var boost: Dictionary = reward.production
			var total := poi_effects.preview_production(boost.category, boost.amount, boost.battles)
			quote = "After refresh · " + PoiEffects.production_text(boost.category, total)
		row.approach.set_meta("strategic_description", quote)
		row.approach.success.blurb = quote
		result.append(row.approach)
	return result

# Compatibility adapter: the resolver owns the deterministic reward seed policy.
func _defense_poi_reward_rng(index: int) -> RandomNumberGenerator:
	return DefensePoiResolver.reward_rng(self, index)

func _resolve_defense_poi(index: int, slot: int, present: Callable = Callable()) -> bool:
	return DefensePoiResolver.resolve(self, index, slot, present)


# Preserve gate order: production, price, then a full Hull repair target.
func approach_requirement(approach: Resource) -> RefCounted:
	if approach.has_meta("strategic_reward"):
		var requirement = DefensePoiResolver.reward_requirement(self, approach)
		if requirement != null: return requirement
	if not approach.requirement.is_empty():
		var available: int = production(approach.requirement)
		if available < approach.minimum_production:
			return Requirement.new(Requirement.Kind.PRODUCTION, approach.requirement, approach.minimum_production, available)
	if salvage < approach.salvage_cost:
		return Requirement.new(Requirement.Kind.SALVAGE, "salvage", approach.salvage_cost, salvage)
	if approach.success.hull > 0 and hull >= hull_capacity():
		return Requirement.new(Requirement.Kind.FULL_HULL, "hull", hull_capacity(), hull)
	return Requirement.new()


# Compatibility wording for existing callers. Eligibility is evaluated only above.
func locked_reason(approach: Resource) -> String:
	var requirement = approach_requirement(approach)
	match requirement.kind:
		Requirement.Kind.PRODUCTION:
			return "Requires %s ≥%d (you have %d)" % [LABELS[requirement.attribute], requirement.required, requirement.current]
		Requirement.Kind.SALVAGE:
			return "Requires %d Salvage (you have %d)" % [requirement.required, requirement.current]
		Requirement.Kind.FULL_HULL:
			return "Hull already full"
		Requirement.Kind.UNAVAILABLE:
			return requirement.attribute
	return ""


# Validate/pay the approach, roll its outcome and complete the PoI before applying rewards.
# forced_roll is a deterministic test hook; normal play uses this expedition's RNG.
func resolve_approach(index: int, approach_index: int, forced_roll: float = -1.0, present: Callable = Callable()) -> bool:
	if planet_occupied(index): return false
	if index == SERVICE_INDEX or not can_visit(index) or objective_locked(index) or encounter_at(index).kind != "poi":
		return false
	if is_warzone() and not _at_warzone_discovery(index): return false
	if is_defense() and defense_poi_version == 1:
		return _resolve_defense_poi(index, approach_index, present)
	var poi: Resource = encounter_at(index).poi
	if approach_index < 0 or approach_index >= poi.approaches.size():
		return false
	var approach: Resource = poi.approaches[approach_index]
	if not locked_reason(approach).is_empty():
		return false
	salvage -= approach.salvage_cost
	var roll: float = rng.randf() if forced_roll < 0 else forced_roll
	var success: bool = roll < approach.success_chance
	var outcome: Resource = approach.success if success else approach.failure
	if not _complete_encounter(index):
		return false
	last_poi_success = 1 if success else 0
	# The roll and seed are printed for reproducing balance reports.
	if rules.log_rolls and BuildProfile.developer_tools():
		print(
			(
				"Expedition seed=%d system=%d encounter=%d approach=%d roll=%.4f success=%s"
				% [seed_used, system_number, index, approach_index, roll, success]
			)
		)
	var payout := warzone_discovery_payout(index, approach, success)
	last_outcome = outcome.blurb + "\n" + describe_outcome(outcome, payout)
	if approach.salvage_cost > 0:
		last_outcome += "\nSpent %d Salvage." % approach.salvage_cost
	_apply_outcome(outcome, payout, index, approach_index)
	_award_system_completion()
	_spend_activity_time(rules.defense_tuning.poi_seconds, progress_committed.emit, present)
	return true


# Apply immediate Hull/Salvage and queue next-battle modifiers plus at most one choice type.
# EXTEND: New reward fields also need EncounterOutcome, describe_outcome and expedition UI/test coverage.
func _apply_outcome(outcome: Resource, discovery_salvage: int = -1, index: int = -1, approach: int = -1) -> void:
	salvage += outcome.salvage if discovery_salvage < 0 else discovery_salvage + mini(0, outcome.salvage)
	# Combined Hull model: neutral outcomes preserve purchased plating. Positive PoI repairs
	# cannot add plating; damaging PoIs reduce the combined total (agreed single-value rule).
	if outcome.hull < 0:
		hull = maxi(0, hull + outcome.hull)
	elif outcome.hull > 0 and hull < hull_capacity():
		hull = mini(hull_capacity(), hull + outcome.hull)
	add_modifiers(outcome.next_battle)
	if outcome.card_reward:
		if uses_skill_grid():
			if last_poi_success == 1:
				grant_skill_points(discovery_skill_points(outcome))
			return
		var reward_rng := RandomNumberGenerator.new()
		reward_rng.seed = hash([seed_used, system_number, index, approach, last_poi_success, "poi_cards"])
		var rare: bool = last_poi_success == 1 and outcome.rare_card_reward
		last_outcome += _deck.start_card_reward(ship(), rules, reward_rng, outcome.minimum_card_tier, rare)
	elif outcome.upgrade_card:
		if uses_skill_grid():
			skills.upgrades += 1
		elif upgrade_candidates().is_empty():
			salvage += rules.unavailable_upgrade_salvage
			last_outcome += (
				"\nAll cards fully upgraded: +%d Salvage instead."
				% rules.unavailable_upgrade_salvage
			)
		else:
			start_upgrade_event(1)
	elif outcome.resource_choice > 0:
		pending_choice = "resource"
		choice_amount = outcome.resource_choice
	elif outcome.production_choice > 0:
		pending_choice = "production"
		choice_amount = outcome.production_choice


func add_modifiers(values: Dictionary) -> void:
	for key in values:
		var amount: int = int(values[key])
		# Temporary production modifiers are unsupported; outpost upgrades use their own ledger.
		if key in PRODUCTION:
			continue
		if key == "emp_pulse_offline":
			pending_bonuses[key] = maxi(int(pending_bonuses.get(key, 0)), amount)
		elif amount > 0:
			pending_bonuses[key] = int(pending_bonuses.get(key, 0)) + amount
		elif amount < 0:
			pending_penalties[key] = int(pending_penalties.get(key, 0)) + amount


func modifier_value(key: String) -> int:
	return int(pending_bonuses.get(key, 0)) + int(pending_penalties.get(key, 0))


## Populate the detached player state before opponent-specific encounter effects.
## Preview callers do not open encounters or consume pending preparations.
func configure_player_start(setup: BattleSetup, extra: Dictionary = {}) -> void:
	setup.player_state = ShipState.new()
	setup.player_state.configure_profile(ship())
	if uses_skill_grid():
		setup.player_state.skill_passives = preload("res://scripts/combat/skill_passives.gd").configured(skills.purchased, SkillGraph.nodes())
	setup.player_state.hull_capacity = hull_capacity()
	setup.player_state.hull = hull
	var permanent := skill_bonuses()
	if not permanent.is_empty():
		setup.start_adjustments["Skill disciplines"] = permanent
	for key in PRODUCTION:
		var outpost: int = poi_effects.bonus(key) if is_defense() else 0
		setup.player_state.set(key, maxi(0, production(key) + outpost))
		if outpost != 0:
			if not setup.start_adjustments.has("Outpost support"): setup.start_adjustments["Outpost support"] = {}
			setup.start_adjustments["Outpost support"][key] = outpost
		if production_upgrades.get(key, 0) != 0:
			if not setup.start_adjustments.has("Production upgrades"): setup.start_adjustments["Production upgrades"] = {}
			setup.start_adjustments["Production upgrades"][key] = production_upgrades[key]
	for key in RESOURCES + ["shields"]:
		var starting := starting_value(ship(), key, int(extra.get(key, 0)))
		setup.player_state.set(key, starting + int(permanent.get(key, 0)))
		var adjustment: int = starting_value(ship(), key) - int(ship().get(key))
		if adjustment != 0:
			if not setup.start_adjustments.has("Battle-start adjustments"): setup.start_adjustments["Battle-start adjustments"] = {}
			setup.start_adjustments["Battle-start adjustments"][key] = adjustment
	var test_link: String = developer_test.get("overdrive_link", "")
	if not test_link.is_empty():
		setup.player_state.set(test_link, maxi(90, int(setup.player_state.get(test_link))))
	if arsenal.shields > 0:
		setup.player_state.shields += arsenal.shields
		setup.start_adjustments["Purchased preparation"] = {"shields": arsenal.shields}


## Resource penalties cap against unmodified ship starts, before normal turn income.
func starting_value(profile: Resource, key: String, extra: int = 0) -> int:
	var base: int = int(profile.get(key))
	var penalty: int = absi(int(pending_penalties.get(key, 0))) + maxi(0, -extra)
	if key in RESOURCES:
		penalty = mini(penalty, floori(base * 0.5))
	return maxi(0, base + int(pending_bonuses.get(key, 0)) + maxi(0, extra) - penalty)


func describe_modifiers(values: Dictionary) -> String:
	var parts: Array[String] = []
	for key in values:
		parts.append("%+d %s" % [values[key], LABELS.get(key, key)])
	return " · ".join(parts)


func describe_outcome(outcome: Resource, discovery_salvage: int = -1) -> String:
	var parts: Array[String] = []
	var payout: int = outcome.salvage if discovery_salvage < 0 else discovery_salvage + mini(0, outcome.salvage)
	if payout != 0:
		parts.append("%+d Salvage" % payout)
	if outcome.hull != 0:
		parts.append("%+d permanent Hull" % outcome.hull)
	for key in outcome.next_battle:
		parts.append("%+d %s next %sbattle" % [outcome.next_battle[key], LABELS.get(key, key), "space " if key == "shields" else ""])
	if outcome.card_reward and uses_skill_grid():
		parts.append("+%d Skill Points on success" % discovery_skill_points(outcome))
	elif outcome.card_reward:
		var label := "Choose 1 of up to 5 cards"
		if outcome.rare_card_reward or outcome.minimum_card_tier == 3:
			label += " · Tier 3 option if unowned"
		elif outcome.minimum_card_tier == 2:
			label += " · Tier 2"
		parts.append(label)
	if outcome.upgrade_card:
		parts.append("+1 Card Upgrade Available" if uses_skill_grid() else "Upgrade one player card")
	if outcome.resource_choice > 0:
		parts.append("+%d starting resource of choice next battle" % outcome.resource_choice)
	if outcome.production_choice > 0:
		parts.append("+%d production of choice for expedition" % outcome.production_choice)
	return " · ".join(parts)


func discovery_skill_points(outcome: Resource) -> int:
	var exceptional: bool = outcome.rare_card_reward or outcome.minimum_card_tier == 3
	return rules.exceptional_discovery_sp if exceptional else rules.ordinary_discovery_sp


func pending_description() -> String:
	var parts: Array[String] = []
	var keys: Array = pending_bonuses.keys()
	for key in pending_penalties:
		if not keys.has(key):
			keys.append(key)
	for key in keys:
		var positive: int = int(pending_bonuses.get(key, 0))
		var negative: int = int(pending_penalties.get(key, 0))
		if positive > 0:
			parts.append("+%d %s" % [positive, LABELS.get(key, key)])
		if negative < 0:
			parts.append("%d %s" % [negative, LABELS.get(key, key)])
	return "None" if parts.is_empty() else " · ".join(parts)


#endregion

#region Repairs and services


func field_repair_limit() -> int:
	if not field_repairs_open or active_battle >= 0 or not pending_choice.is_empty() or hull <= 0:
		return 0
	return Repairs.max_quantity(hull, hull_capacity(), salvage * Repairs.FIELD_HULL_PER_SALVAGE, 1)


# A confirmation is consumed once. A second purchase requires a fresh revision/selection.
func field_repair(amount: int, revision: int) -> bool:
	if revision != service_revision or amount <= 0 or amount > field_repair_limit():
		return false
	salvage -= Repairs.quantity_cost(amount, 1, Repairs.FIELD_HULL_PER_SALVAGE)
	hull += amount
	service_revision += 1
	progress_committed.emit()
	return true


func station_plating_mode() -> bool:
	return hull >= hull_capacity()


func station_hull_ceiling() -> int:
	return hull_capacity() + (Repairs.STATION_PLATING_LIMIT if station_plating_mode() else 0)


func station_hull_unit_cost() -> int:
	return Repairs.PLATING_SALVAGE_PER_POINT if station_plating_mode() else 1


func station_hull_title() -> String:
	if not station_plating_mode():
		return "Repair Hull"
	return "Ablative Plating Full" if hull >= station_hull_ceiling() else "Install Ablative Plating"


## Shared quantity bounds; damaged Hull uses 1:1 repairs, full Hull uses 2:1 plating.
func station_repair_limit() -> int:
	return Repairs.max_quantity(hull, station_hull_ceiling(), salvage, station_hull_unit_cost())


func service_is_repair(slot: int) -> bool:
	return (
		not service.is_empty()
		and slot >= 0
		and slot < service.poi.approaches.size()
		and service.poi.approaches[slot].success.hull > 0
	)


func service_cost(slot: int, repair_amount: int = 1) -> int:
	if service.is_empty() or slot < 0 or slot >= service.poi.approaches.size():
		return 0
	var approach: Resource = service.poi.approaches[slot]
	if approach.success.hull > 0:
		return Repairs.quantity_cost(repair_amount, station_hull_unit_cost())
	if approach.success.production_choice > 0:
		var bought: int = station_production_purchases
		return (
			approach.salvage_cost
			+ rules.production_price_increment * bought
			+ rules.production_price_acceleration * bought * (bought - 1) / 2
		)
	return approach.salvage_cost


const RARE_CARD_PRICE := 25


func service_card_cost(slot: int, card: Resource) -> int:
	return RARE_CARD_PRICE if card != null and card.tier == 3 else service_cost(slot)


func service_card_offers(slot: int) -> Array[Resource]:
	var candidates: Array[Resource] = []
	if service.is_empty() or slot < 0 or slot >= service.poi.approaches.size():
		return candidates
	var reward: Resource = service.poi.approaches[slot].success
	if not reward.card_reward: return candidates
	candidates = available_reward_cards(reward.minimum_card_tier)
	if system_number < 3:
		candidates = candidates.filter(func(card): return card.tier < 3)
	var shop_rng := RandomNumberGenerator.new()
	shop_rng.seed = hash([seed_used, system_number, service_revision, slot, "outpost_cards"])
	var offers: Array[Resource] = []
	for tier in [2, 3]:
		var bucket := candidates.filter(func(card): return card.tier == tier)
		if bucket.is_empty(): continue
		var card: Resource = bucket[shop_rng.randi_range(0, bucket.size() - 1)]
		offers.append(card)
		candidates.erase(card)
		if tier == 3:
			candidates = candidates.filter(func(candidate): return candidate.tier < 3)
	while not candidates.is_empty() and offers.size() < 6:
		offers.append(candidates.pop_at(shop_rng.randi_range(0, candidates.size() - 1)))
	return offers


func service_locked_reason(slot: int) -> String:
	if not can_visit(SERVICE_INDEX):
		return "Station unavailable or resolve pending choice first"
	if slot < 0 or slot >= service.poi.approaches.size():
		return "Unknown service"
	var approach: Resource = service.poi.approaches[slot]
	if uses_skill_grid() and (approach.success.card_reward or approach.success.production_choice > 0):
		return "Service unavailable"
	var cost: int = service_cost(slot)
	if approach.success.card_reward:
		var offers := service_card_offers(slot)
		if offers.is_empty():
			return "No unowned cards meet this reward's minimum tier"
		if player_pool().size() >= deck_limit():
			return "Deck full"
		var prices := offers.map(func(card): return service_card_cost(slot, card))
		cost = int(prices.min())
	if approach.success.hull > 0 and hull >= station_hull_ceiling():
		return "Ablative Plating Full"
	if salvage < cost:
		return "Requires %d Salvage (you have %d)" % [cost, salvage]
	return ""


# Use a confirmation revision to reject stale purchases; services never complete a progression PoI.
func purchase_service(slot: int, revision: int, repair_amount: int = 0, card_index: int = -1, present: Callable = Callable()) -> bool:
	if revision != service_revision or not service_locked_reason(slot).is_empty():
		return false
	var outcome: Resource = service.poi.approaches[slot].success
	if outcome.hull > 0 and (repair_amount <= 0 or repair_amount > station_repair_limit()):
		return false
	var chosen: Resource
	if outcome.card_reward:
		var offers := service_card_offers(slot)
		if card_index < 0 or card_index >= offers.size(): return false
		chosen = offers[card_index]
	var cost: int = service_card_cost(slot, chosen) if chosen != null else service_cost(slot, repair_amount)
	if cost < 0 or cost > salvage:
		return false
	# Validate everything before spending; consume confirmation before applying any reward.
	last_poi_success = -1
	salvage -= cost
	service_revision += 1
	last_outcome = "Spent %d Salvage. " % cost
	if chosen != null:
		last_outcome += _deck._acquire_card(chosen, rules)
		deck_changed.emit()
	elif outcome.hull > 0:
		var plating: bool = station_plating_mode()
		hull += repair_amount
		last_outcome += (
			("Installed %d Ablative Plating." if plating else "Repaired %d permanent Hull.")
			% repair_amount
		)
	else:
		if outcome.production_choice > 0:
			station_production_purchases += 1
		last_outcome += describe_outcome(outcome)
		_apply_outcome(outcome)
	_spend_activity_time(0.0 if is_defense() and defense.invasion != null else rules.defense_tuning.poi_seconds, progress_committed.emit, present)
	return true


func merchant_price(id: String) -> int:
	if id not in SkillGraph.Catalog.MERCHANT:
		return -1
	var card: Resource = SkillGraph.cards()[id]
	return maxi(0, rules.merchant_base_price + card.cost + (rules.merchant_tier_two_premium if card.tier == 2 else 0))


func owns_card(id: String) -> bool:
	return owned_cards().any(func(card): return card.identity_key() == id)


func station_progression_price(service_id: String) -> int:
	match service_id:
		"research":
			return -1 if arsenal.research_bought or skills.exhausted(SkillGraph.nodes()) else maxi(0, rules.research_price)
		"upgrade":
			return maxi(0, rules.card_upgrade_base_price + rules.card_upgrade_price_increment * arsenal.upgrades_bought)
		"shield":
			var step: int = arsenal.shields / Arsenal.SHIELD_STEP
			return -1 if step >= Arsenal.SHIELD_LIMIT / Arsenal.SHIELD_STEP or step >= rules.shield_prices.size() else maxi(0, rules.shield_prices[step])
		"random":
			return -1 if arsenal.random_bought or Arsenal.eligible(owned_cards()).size() < Arsenal.RANDOM_SIZE else maxi(0, rules.random_arsenal_price)
	return -1


func purchase_progression_service(service_id: String, revision: int) -> bool:
	if not uses_skill_grid() or revision != service_revision or not can_visit(SERVICE_INDEX):
		return false
	var cost := station_progression_price(service_id)
	if cost < 0 or salvage < cost:
		return false
	match service_id:
		"research":
			arsenal.research_bought = true
			grant_skill_points(1)
			last_outcome = "+1 Skill Point"
		"upgrade":
			arsenal.upgrades_bought += 1
			skills.upgrades += 1
			last_outcome = "+1 Card Upgrade Available"
		"shield":
			arsenal.shields += Arsenal.SHIELD_STEP
			last_outcome = "+%d purchased Shields for your next space battle" % arsenal.shields
		"random":
			arsenal.random_bought = true
			arsenal.random_offers = Arsenal.sample(seed_used, system_number, "random-arsenal", owned_cards(), Arsenal.RANDOM_SIZE)
			last_outcome = "Random Arsenal offer committed"
	salvage -= cost
	service_revision += 1
	progress_committed.emit()
	return true


func purchase_merchant_card(id: String, revision: int) -> bool:
	if not uses_skill_grid() or revision != service_revision or not can_visit(SERVICE_INDEX):
		return false
	var cost := merchant_price(id)
	if cost < 0 or cost > salvage or id not in arsenal.inventory or not arsenal.random_offers.is_empty():
		return false
	if not _deck.grant(SkillGraph.cards()[id], ship(), rules):
		return false
	arsenal.sold.append(id)
	salvage -= cost
	_commit_arsenal_card(id)
	return true


func choose_arsenal_card(id: String, revision: int) -> bool:
	if not uses_skill_grid() or revision != service_revision or not can_visit(SERVICE_INDEX) or id not in arsenal.random_offers:
		return false
	if not _deck.grant(SkillGraph.cards()[id], ship(), rules):
		return false
	arsenal.random_offers.clear()
	_commit_arsenal_card(id)
	return true


func _commit_arsenal_card(id: String) -> void:
	service_revision += 1
	last_outcome = "Acquired %s." % SkillGraph.cards()[id].card_name
	deck_changed.emit()
	progress_committed.emit()


#endregion

#region Owned cards and rewards


## Compatibility name: always the unmodified enemy library, never expedition acquisitions.
func shared_pool() -> Array[Resource]:
	var pool: Array[Resource] = []
	pool.assign(Cards.BASE_CARDS)
	return pool


# Build owned identities with player-only upgrade copies; shared_pool remains the enemy base library.
func player_pool() -> Array[Resource]:
	return _deck.player_pool(ship())


func acquired_draw_weights() -> Dictionary:
	return _deck.acquired_draw_weights(rules)


func available_reward_cards(minimum_tier: int = 1) -> Array[Resource]:
	return _deck.available_reward_cards(ship(), minimum_tier)


func random_card_offers(minimum_tier: int = 1) -> Array[Resource]:
	return _deck.random_card_offers(ship(), rules, rng, minimum_tier)


func start_card_batch(generator: RandomNumberGenerator = null) -> bool:
	return is_defense() and deck_limit() >= 2 and _deck.start_card_batch(ship(),rng if generator == null else generator)

func confirm_card_batch() -> bool:
	return _commit_deck_choice(_deck.confirm_card_batch(ship(),rules))

func replacement_pool() -> Array[Resource]:
	var result: Array[Resource] = []
	for card in player_pool():
		if card.identity_key() not in _deck.batch_protected: result.append(card)
	return result

func card_batch_active() -> bool:
	return _deck.batch_active

func choose_card(index: int) -> bool:
	if uses_skill_grid() and pending_choice == "card" and planetary_post(navigation_origin).get("reward") == LIBERATION_CARD:
		if index < 0 or index >= card_offers.size(): return false
		var chosen: Resource = card_offers[index]
		if chosen.identity_key() in arsenal.random_offers or not _deck.grant(chosen, ship(), rules): return false
		card_offers = []
		pending_choice = ""
		return _commit_deck_choice({"message": "\nAcquired %s." % chosen.card_name, "deck_changed": true})
	return _commit_deck_choice(_deck.choose_card(index, ship(), rules))


func decline_over_limit_reward() -> bool:
	if pending_choice not in ["card", "card_batch", "replace"] or player_pool().size() <= deck_limit():
		return false
	_deck.batch_active = false
	_deck.batch_queue.clear()
	_deck.batch_protected.clear()
	_deck.pending_card = null
	card_offers = []
	pending_choice = ""
	_resume_legacy_full_clear_upgrades()
	progress_committed.emit()
	return true


func trim_deck(key: String) -> bool:
	return _commit_deck_choice(_deck.trim_deck(key, ship(), rules))


func choose_battle_reward(acquire: bool) -> bool:
	if pending_choice != "battle_reward": return false
	if acquire:
		if card_offers.is_empty() or player_pool().size() > deck_limit(): return false
		upgrades_remaining = 0
		pending_choice = "card"
	else:
		card_offers = []
		start_upgrade_event(upgrades_remaining)
	progress_committed.emit()
	return true


func _offer_battle_reward(count: int, rare: bool = false) -> void:
	if player_pool().size() > deck_limit():
		start_upgrade_event(count)
		return
	var reward_rng := RandomNumberGenerator.new()
	reward_rng.seed = hash([seed_used, system_number, active_battle, "victory_cards"])
	var offers := _deck.random_card_offers(ship(), rules, reward_rng, 1, rare)
	if offers.is_empty():
		start_upgrade_event(count)
		return
	card_offers = offers
	upgrades_remaining = count
	pending_choice = "battle_reward"


func deck_limit() -> int:
	return _deck.deck_limit(ship(), rules)


# A successful card transaction notifies live hands before the existing autosave boundary.
func _commit_deck_choice(result: Dictionary) -> bool:
	if result.is_empty():
		return false
	if _deck.batch_active and pending_choice.is_empty():
		var continuation: Dictionary = _deck.advance_card_batch(ship(),rules)
		result.message += continuation.message
		result.deck_changed = result.deck_changed or continuation.deck_changed
	last_outcome += result.message
	_resume_legacy_full_clear_upgrades()
	if result.deck_changed:
		deck_changed.emit()
	progress_committed.emit()
	return true


func deck_snapshot() -> Dictionary:
	return _deck.snapshot()


# Save codec has already validated registry references and the version-1 payload.
func restore_deck(data: Dictionary, cards: Dictionary) -> void:
	_deck.restore(data, cards)


func replace_card(key: String) -> bool:
	return _commit_deck_choice(_deck.replace_card(key, ship(), rules))


func decline_card() -> bool:
	return _commit_deck_choice(_deck.decline_card())


func choose_attribute(key: String) -> bool:
	if pending_choice == "resource" and key in RESOURCES:
		add_modifiers({key: choice_amount})
		last_outcome += "\nNext battle: +%d %s." % [choice_amount, LABELS[key]]
	elif pending_choice == "production" and key in PRODUCTION:
		production_upgrades[key] = int(production_upgrades.get(key, 0)) + choice_amount
		last_outcome += "\nExpedition: +%d %s." % [choice_amount, LABELS[key]]
	else:
		return false
	pending_choice = ""
	progress_committed.emit()
	return true


#endregion

#region Upgrade events


func upgrade_candidates() -> Array[Resource]:
	return _deck.upgrade_candidates(ship())


func choose_upgrade(key: String) -> bool:
	return _commit_deck_choice(_deck.choose_upgrade(key, ship()))


func battle_upgrade_count(result: BattleResult) -> int:
	if result.winner != "player" or result.escaped_by_ftl:
		return 0
	if active_battle < 0 or active_battle >= encounters.size():
		return 0
	var encounter: Dictionary = encounters[active_battle]
	if encounter.get("chasedown", false):
		return maxi(0, rules.chasedown_upgrades)
	var rank: int = enemy_profile(encounter).enemy_rank
	var count: int = maxi(
		0, [rules.standard_upgrades, rules.elite_upgrades, rules.boss_upgrades][clampi(rank, 0, 2)]
	)
	return maxi(1, count / 2) if count > 0 and is_warzone() and result.allied_support else count


# One event upgrades each identity at most once; a later event may upgrade it again.
func start_upgrade_event(count: int) -> void:
	last_outcome += _deck.start_upgrade_event(count, ship())


func finish_upgrades() -> void:
	if _deck.finish_upgrades(ship()):
		progress_committed.emit()


#endregion

#region Battle handoff


# Produce one encounter's data, consuming temporary bonuses once at entry.
func prepare_battle(index: int = -1, enemy_data: Resource = null, environment: Dictionary = {}) -> BattleSetup:
	if index >= Defense.Missiles.FIRST_ID: return null
	if is_warzone() and not can_engage(index): return null
	if is_defense() and not defense.unit_for(index).is_empty() and not can_engage(index):
		return null
	var choice: int = defense.contact_response if is_defense() and defense.contact == index else -1
	var setup := preview_battle_setup(index, enemy_data, environment, choice)
	last_poi_success = -1
	active_battle = index
	field_repairs_open = false
	arsenal.shields = 0
	if not setup.environment.get("preparations", {}).is_empty() and is_warzone() and warzone.is_lattice() and warzone.economy != null:
		warzone.player_preparation.clear()
		warzone.fleet_preparations.erase(str(warzone_fleet(index).id))
	pending_bonuses.clear()
	pending_penalties.clear()
	return setup


# The same detached setup supplies assessment intelligence and authoritative entry.
func preview_battle_setup(index: int, enemy_data: Resource = null, environment: Dictionary = {}, response: int = -1) -> BattleSetup:
	var setup = BattleSetup.new()
	setup.encounter_index = index
	setup.system_number = system_number
	setup.player_ship = player_ship
	setup.player_profile = ship()
	setup.enemy_profile = enemy_data
	if index >= 0 and index < encounters.size():
		var encounter: Dictionary = encounters[index]
		if encounter.kind == "battle":
			setup.enemy_ship = int(encounter.get("enemy", 0))
			if enemy_data == null:
				setup.enemy_profile = enemy_profile(encounter)
		if enemy_data != null and encounter.kind == "battle":
			setup.enemy_profile = opening_enemy_profile(enemy_data, command_collapse(index))
		if is_defense() and defense.unit_for(index).get("mothership", false):
			setup.emp_requirement_bonus = rules.defense_tuning.mothership_emp_bonus
		setup.chasedown_charge_cap = encounter.get("chasedown", false) and encounter.get("response", -1) == 1
	setup.environment = battle_environment(index) if environment.is_empty() else EnvironmentData.snapshot(environment)
	setup.modifier = EnvironmentData.modifier_id(setup.environment)
	var options := contact_countermeasures(index)
	var countermeasure: Dictionary = options[response] if response >= 0 and response < options.size() else {}
	var extra: Dictionary = countermeasure.get("modifiers", {})
	configure_player_start(setup, extra)
	if not countermeasure.is_empty():
		setup.player_state.hull = maxi(1, setup.player_state.hull + int(countermeasure.get("hull", 0)))
		setup.chasedown_charge_cap = InterceptionPreparations.caps_emp(countermeasure, response)
		var applied := extra.duplicate()
		for key in RESOURCES + ["shields"]:
			if extra.has(key): applied[key] = starting_value(ship(), key, int(extra[key])) - starting_value(ship(), key)
		if countermeasure.get("hull", 0) != 0: applied.hull = setup.player_state.hull - hull
		setup.start_adjustments[countermeasure.title] = applied
	if setup.enemy_profile != null:
		setup.enemy_state = ShipState.new()
		setup.enemy_state.configure_profile(setup.enemy_profile)
	var preparations: Dictionary = setup.environment.get("preparations", {})
	if not preparations.is_empty() and is_warzone() and warzone.is_lattice() and warzone.economy != null \
		and setup.enemy_state != null:
		CombatPreparation.apply(setup.player_state, preparations.player, preparations.enemy)
		CombatPreparation.apply(setup.enemy_state, preparations.enemy, preparations.player)
	setup.salvage = salvage
	setup.battles_won = battles_won
	if is_defense(): setup.emp_victory_message = "Enemy systems disabled. Allied recovery forces have secured the vessel."
	setup.emp_charge = modifier_value("emp_pulse_charge") + int(extra.get("emp_pulse_charge", 0))
	setup.emp_offline = maxi(0, modifier_value("emp_pulse_offline"))
	setup.player_cards = player_pool()
	setup.identity_weights = acquired_draw_weights()
	var source_profile: Resource = enemy_data
	if source_profile == null:
		if index >= 0 and index < encounters.size() and encounters[index].kind == "battle":
			source_profile = encounters[index].get("enemy_data", Ships.ENEMIES[int(encounters[index].get("enemy", 0))])
	var built_in := source_profile != null and source_profile.resource_path.begins_with("res://ships/enemy/")
	var deployment: Dictionary = encounters[index].get("defense_deployment", {}) if index >= 0 and index < encounters.size() and is_defense() else {}
	var development: Dictionary = encounters[index].get("enemy_development", {}) if index >= 0 and index < encounters.size() else {}
	if not development.is_empty() and enemy_data == null:
		setup.enemy_cards = EnemyDevelopment.battle_cards(development)
		setup.enemy_draw_rates = Vector2(development.tier_two, development.tier_three)
		setup.enemy_state.skill_passives = development.passives.duplicate()
	elif not deployment.is_empty() and enemy_data == null:
		setup.enemy_cards = Defense.Warfare.card_pool(deployment, setup.enemy_profile)
		setup.enemy_draw_rates = Vector2(deployment.tier_two, deployment.tier_three)
	else:
		setup.enemy_cards = Deck.enemy_pool(setup.enemy_profile, system_number, built_in)
	if (development.is_empty() or enemy_data != null) and _deck.trap_starting_decks and built_in and setup.enemy_profile != null:
		setup.enemy_cards = Deck.Cards.enemy_trap_pool(setup.enemy_cards, setup.enemy_profile)
	return setup


func victory_salvage(result: BattleResult) -> int:
	if result.escaped_by_ftl:
		return 0
	var destruction: int = rules.destruction_salvage
	if (
		active_battle >= 0
		and active_battle < encounters.size()
		and encounters[active_battle].kind == "battle"
	):
		destruction = enemy_profile(encounters[active_battle]).destruction_salvage_reward
	var reward: int = destruction
	if _elite_defeated(result): reward *= rules.elite_salvage_multiplier
	return reward / 2 if is_warzone() and result.allied_support else reward


func _defense_salvage(result: BattleResult, unit: Dictionary) -> Dictionary:
	if defense.invasion != null and unit.get("mothership", false): return {}
	var tuning: Resource = defense.tuning
	var rank: int = 2 if unit.mothership else clampi(enemy_profile(encounters[active_battle]).enemy_rank, 0, 2)
	if result.escaped_by_ftl:
		return {"recovery": opening_salvage(maxi(0, tuning.emp_recovery_salvage[rank]), command_collapse(active_battle))}
	return {"standard": opening_salvage(victory_salvage(result), command_collapse(active_battle)),
		"victory": opening_salvage(maxi(0, tuning.victory_salvage_bonus[rank]), command_collapse(active_battle))}


func _elite_defeated(result: BattleResult) -> bool:
	return (
		result.winner == "player"
		and not result.escaped_by_ftl
		and active_battle >= 0
		and active_battle < encounters.size()
		and encounters[active_battle].kind == "battle"
		and enemy_profile(encounters[active_battle]).enemy_rank == 1
	)


func elite_resource_reward(result: BattleResult) -> int:
	var amount: int = rules.elite_resource_bonus if _elite_defeated(result) else 0
	return amount / 2 if is_warzone() and result.allied_support else amount


func _claim_evacuation() -> int:
	var convoy: RefCounted = defense.convoy
	if convoy == null or convoy.activity != "extracted" or convoy.reward_claimed: return 0
	convoy.reward_claimed = true
	salvage += convoy.reward
	return convoy.reward


# The secured reward is granted once, including when the final threat is a missile.
func _secure_defense(result: BattleResult = null) -> void:
	if not is_defense() or defense == null or not defense.complete or defense.secured_reward_claimed:
		return
	defense.secured_reward_claimed = true
	poi_effects.leave_system()
	salvage += opening_salvage(defense.tuning.secured_salvage)
	_remember_homeworld()
	_award_system_completion()
	if result != null:
		result.salvage_rewards.secured = opening_salvage(defense.tuning.secured_salvage)


func _remember_homeworld() -> void:
	if system_number == 1 and is_defense() and defense != null and defense.complete and defense.integrity > 0:
		homeworld_outcome = CampaignSupport.homeworld_outcome(self)


# Persist a result and complete the encounter once; escape resolves Boss navigation too.
# Defense currency is owned here. The result returns its committed balance and breakdown.
func record_battle(result: BattleResult) -> bool:
	if run_ended or _recorded_results.has(result.result_id):
		return false
	if result.system_number != system_number or result.encounter_index != active_battle:
		return false
	# Reject a stale/reopened result before copying its currency or queuing another reward.
	if (
		active_battle >= 0
		and active_battle < encounters.size()
		and encounters[active_battle].completed
	):
		return false
	var unit: Dictionary = {}
	if is_defense():
		if defense.complete or defense.failed(): return false
		unit = defense.unit_for(active_battle)
		if unit.is_empty() or not defense.available(unit) or defense.contact != active_battle: return false
		if result.escaped_by_ftl and result.winner != "player": return false
	if is_warzone() and not warzone.active(warzone_fleet(active_battle)):
		return false
	var warzone_contact := warzone_fleet(active_battle)
	var ally_id := -1
	var ally_strength := 0
	var report_start := 0
	if is_warzone():
		var ally: Dictionary = warzone.allied_support(warzone_contact.id)
		ally_id = ally.get("id", -1)
		ally_strength = ally.get("strength", 0)
		report_start = warzone.event_revision
	if result.winner == "player" and active_battle >= 0 and not _complete_encounter(active_battle):
		return false
	_recorded_results[result.result_id] = true
	if is_defense():
		result.salvage_rewards = _defense_salvage(result, unit) if result.winner == "player" else {}
		result.salvage = salvage
		for amount in result.salvage_rewards.values():
			result.salvage += amount
		poi_effects.completed_battle()
	hull = clampi(result.player_hull, 0, hull_capacity())
	salvage = result.salvage
	battles_won = result.battles_won
	if result.winner != "player":
		run_ended = true
		if is_warzone():
			warzone.player_defeat(warzone_contact.id, result.enemy_hull_fraction, result.winner == "draw")
			# NPCs still finish the time committed by the encounter. A lost
			# player contributes neither capture presence nor a victory.
			var absent := Vector3.UP * 10000
			warzone.advance(rules.defense_tuning.battle_seconds * Warzone.STEP_MS, absent, absent, false)
			_sync_warzone()
			result.strategic_summary = warzone.intervention_summary(warzone_contact.id, ally_id, ally_strength, report_start, false, false)
		poi_effects.stop_extraction()
		progress_committed.emit()
		return true
	if active_battle >= 0:
		encounters[active_battle].resolution = "escaped" if result.escaped_by_ftl else "defeated"
		if is_warzone():
			warzone.player_victory(warzone_fleet(active_battle).id, not result.escaped_by_ftl)
		if is_defense():
			defense.neutralize(active_battle)
			var evacuation := _claim_evacuation()
			if evacuation > 0: result.salvage_rewards.evacuation = evacuation
			_secure_defense(result)
			for remaining in defense.units:
				if remaining.status == "secured": encounters[remaining.encounter].completed = true
			defense_advanced.emit({"contact": -1, "arrivals": 0, "spawned": [], "convoy_reward":evacuation,
				"evacuation":[{"type":"extracted"}] if evacuation > 0 else []})
	if result.winner == "player" and not (is_defense() and defense.invasion != null and unit.get("mothership", false)):
		var elite_bonus: int = elite_resource_reward(result)
		if elite_bonus > 0:
			add_modifiers({"materials": elite_bonus, "energy": elite_bonus, "crew": elite_bonus})
		if result.earned_tactical:
			result.awarded_resource_bonus = result.tactical_resources
			add_modifiers(
				{
					"materials": result.tactical_resources,
					"energy": result.tactical_resources,
					"crew": result.tactical_resources
				}
			)
		if result.earned_strategic:
			result.awarded_shield_bonus = result.strategic_shields
			add_modifiers({"shields": result.strategic_shields})
		var count: int = battle_upgrade_count(result)
		if uses_skill_grid():
			result.skill_overflow = skills.exhausted(SkillGraph.nodes())
			result.skill_points = grant_skill_points(count)
			if count > 0:
				last_outcome = ("Combat victory. +%d Card Upgrades · Grid complete." if result.skill_overflow
					else "Combat victory. +%d Skill Points.") % count
			if not result.escaped_by_ftl:
				for id in skills.purchased:
					var node: Dictionary = SkillGraph.nodes()[id]
					if node.effect == "victory_salvage":
						var payout := opening_salvage(int(node.amount), command_collapse(active_battle))
						salvage += payout
						result.salvage_rewards["engineering"] = int(result.salvage_rewards.get("engineering", 0)) + payout
					elif node.effect == "victory_repair":
						hull = mini(hull_capacity(), hull + int(node.amount))
		elif count > 0:
			last_outcome = "Combat victory. Choose your reward."
			var rank: int = enemy_profile(encounters[active_battle]).enemy_rank
			if not encounters[active_battle].get("chasedown", false):
				# The mandatory convoy-loss response retains elite combat and upgrades.
				# A loss cannot manufacture an extra Tier 3 acquisition roll.
				_offer_battle_reward(count, rank >= 1 and not unit.get("punitive", false))
			else:
				start_upgrade_event(count)

	var before_activity := salvage
	var secured_was_claimed: bool = is_defense() and defense.secured_reward_claimed
	var convoy_was_claimed: bool = is_defense() and defense.convoy != null and defense.convoy.reward_claimed
	_commit_activity_time(defense.invasion.rules.battle_seconds if is_defense() and defense.invasion != null else rules.defense_tuning.battle_seconds)
	if is_warzone():
		result.strategic_summary = warzone.intervention_summary(warzone_contact.id, ally_id, ally_strength, report_start, true, result.escaped_by_ftl)
	var extra := salvage - before_activity
	if is_defense() and not secured_was_claimed and defense.secured_reward_claimed:
		result.salvage_rewards.secured = opening_salvage(defense.tuning.secured_salvage)
		extra -= opening_salvage(defense.tuning.secured_salvage)
	if is_defense() and defense.convoy != null and not convoy_was_claimed and defense.convoy.reward_claimed:
		result.salvage_rewards.evacuation = defense.convoy.reward
		extra -= defense.convoy.reward
	if extra > 0:
		result.salvage_rewards["operation" if is_warzone() else "extraction"] = extra
	result.salvage = salvage
	_award_system_completion()
	progress_committed.emit()
	return true


#endregion
