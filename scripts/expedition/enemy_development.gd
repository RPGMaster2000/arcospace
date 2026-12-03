extends RefCounted

const Doctrines = preload("res://scripts/expedition/faction_doctrines.gd")
const Tuning = preload("res://resources/enemy_development.tres")
const Deck = preload("res://scripts/expedition/expedition_deck.gd")
const Preferences = preload("res://scripts/cards/card_preferences.gd")
const Ship = preload("res://scripts/combat/ship_combat_state.gd")
const STATS = ["hull_capacity", "shields"] + Ship.RESOURCES + Ship.PRODUCTION
const VERSION := 1
const AFFINITIES := {
	"iron_directorate": ["materials", "energy"],
	"axiom_collective": ["energy", "crew"],
	"hollow_choir": ["crew", "materials"],
}
const TACTIC_DEFAULTS := {"damage": 1.0, "shields": 0.4, "hull": 1.0, "production": 4.0, "disruption": 0.4}
const PREFERRED_OPERATIONS := {
	"shield_damage": ["break_shields", "shield_collapse", "shield_collapse_below"],
	"hull_damage": ["pierce"], "sacrifice_hull": ["hull_sacrifice"],
	"enemy_reactor": ["enemy_production", "sabotage", "random_sabotage"],
	"enemy_quarters": ["enemy_production", "sabotage", "random_sabotage"],
	"enemy_synthesizer": ["enemy_production", "sabotage", "random_sabotage"],
	"steal_crew": ["steal"], "steal_materials": ["steal"], "steal_energy": ["steal"],
}


static func develop(profile: Resource, system: int, rank: int, faction: String, doctrine_id: String,
		seed: int, include_traps: bool, treatment := 7) -> Dictionary:
	var doctrine: Dictionary = Doctrines.DEFINITIONS.get(doctrine_id, {}) if treatment >= 4 else {}
	var cards := Deck.enemy_pool(profile, 1, true)
	if include_traps:
		cards = Deck.Cards.enemy_trap_pool(cards, profile)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var stage := system + rank
	var scaling: Vector4i = Tuning.statistics(system)
	var stats := _stats(profile, scaling)
	if treatment >= 3:
		_refine(cards, doctrine, stage, profile, stats)
	_allocate_production(stats, scaling.w, cards, profile, faction if treatment >= 4 else "", doctrine)
	var upgrades := _upgrade(cards, profile, doctrine, rng, stats,
		Tuning.upgrade_budget(system, rank) if treatment >= 2 else 0)
	var rarity: Vector2i = Tuning.rarity(system, rank) if treatment >= 3 else Vector2i(15, 0)
	var passives: Dictionary = {}
	if treatment >= 6:
		for id in doctrine.get("passives", []).slice(0, Tuning.passive_limit(system, rank)):
			passives[id] = Doctrines.PASSIVES[id][2]
	return {"version": VERSION, "seed": str(seed), "rank": rank, "doctrine": doctrine_id,
		"stats": stats, "cards": upgrades, "tier_two": rarity.x, "tier_three": rarity.y,
		"passives": passives, "planning": clampf((stage - 1) * 0.16, 0.0, 1.0) if treatment >= 5 else 0.0}


static func _stats(profile: Resource, scaling: Vector4i) -> Dictionary:
	var stats := {}
	for stat in STATS:
		stats[stat] = int(profile.get(stat))
	stats.hull_capacity += scaling.x
	stats.shields += scaling.y
	for family in Ship.RESOURCES:
		stats[family] += scaling.z
	return stats


static func _allocate_production(stats: Dictionary, points: int, cards: Array[Resource], profile: Resource,
		faction: String, doctrine: Dictionary) -> void:
	var preference: Array = Array(profile.enemy_production_preferences)
	if preference.is_empty():
		preference = doctrine.get("families", AFFINITIES.get(faction, []))
	var demand := {}
	for family in Ship.RESOURCES:
		demand[family] = 0.0
	for card in cards:
		demand[card.family] += sqrt(maxi(0, card.cost)) * (1.0 if card.tier == 1 else 0.55)
	for allocations in points:
		var family_index := -1
		var best := -1.0
		for i in Ship.RESOURCES.size():
			var family: String = Ship.RESOURCES[i]
			var priority := preference.find(family)
			var affinity := 2.4 if priority == 0 else (1.35 if priority == 1 else 1.0)
			var score: float = affinity * demand[family] * float(profile.card_family_weights.get(family, 1.0)) \
				/ pow(1 + stats[Ship.PRODUCTION[i]], 1.20)
			if score > best:
				best = score
				family_index = i
		if best > 0.0:
			stats[Ship.PRODUCTION[family_index]] += 1


static func _refine(cards: Array[Resource], doctrine: Dictionary, stage: int, profile: Resource, stats: Dictionary) -> void:
	var candidates := []
	var catalog := Doctrines.card_catalog()
	for depth in range(2, mini(6, stage + 1)):
		for key in doctrine.get("stages", {}).get(depth, []):
			var candidate: Resource = catalog.get("res://cards/" + key + ".tres")
			if candidate != null:
				candidates.append(candidate)
	if doctrine.is_empty() and stage >= 2:
		var fallback: Array = Deck.Cards.SYNERGY_CARDS.filter(func(card): return card.tier <= (3 if stage >= 5 else 2))
		fallback.sort_custom(func(a, b): return _priority(a, profile, {}, stats) > _priority(b, profile, {}, stats))
		candidates = fallback.slice(0, stage + 1)
	var protected := {}
	for candidate in candidates:
		if candidate in cards:
			protected[candidate] = true
			continue
		var weakest := -1
		var least := INF
		for i in cards.size():
			var old: Resource = cards[i]
			if protected.has(old) or old.family != candidate.family or old.effects.has("trap"):
				continue
			if old.tier == 1 and old.cost <= 5 and (candidate.tier > 1 or candidate.cost > 5):
				continue
			if old.effects.has("hull") and not candidate.effects.has("hull"):
				continue
			if old.allocation_category == "offense" and candidate.allocation_category != "offense":
				continue
			var score := _priority(old, profile, doctrine, stats)
			if score < least:
				least = score
				weakest = i
		if weakest >= 0:
			cards[weakest] = candidate
			protected[candidate] = true


static func _priority(card: Resource, profile: Resource, doctrine: Dictionary, stats: Dictionary) -> float:
	var score := Preferences.draw_weight(card, profile.card_family_weights, profile.card_effect_weights)
	var preferred: Array = doctrine.get("families", [])
	score *= 1.20 if not preferred.is_empty() and card.family == preferred[0] else 1.0
	var categories := Preferences.categories(card)
	for key in doctrine.get("effects", []):
		var operations: Array = PREFERRED_OPERATIONS.get(key, [])
		if card.effects.has(key) or key in categories or key == card.effects.get("hand_tactic", {}).get("kind", "") \
			or operations.any(func(operation): return card.effects.has(operation)):
			score += 0.32
	for stage in doctrine.get("stages", {}).values():
		if card.identity_key().get_file().get_basename() in stage:
			score += 0.70
	var production: int = stats[Ship.PRODUCTION[Ship.RESOURCES.find(card.family)]]
	score *= clampf(float(stats[card.family] + production * 3) / maxf(1, card.cost), 0.35, 1.0)
	return score


static func _upgrade(cards: Array[Resource], profile: Resource, doctrine: Dictionary,
		rng: RandomNumberGenerator, stats: Dictionary, budget: int) -> Dictionary:
	var priorities := {}
	var levels := {}
	for card in cards:
		var id: String = card.identity_key()
		if levels.has(id):
			continue
		levels[id] = 0
		priorities[card] = _priority(card, profile, doctrine, stats) * rng.randf_range(0.92, 1.08)
	for entitlement in budget:
		var best: Resource
		var strongest := -1.0
		for card in priorities:
			var level: int = levels[card.identity_key()]
			if level >= mini(card.max_upgrades, card.upgrade_effects.size()):
				continue
			var score: float = priorities[card] / (1.0 + 0.42 * level)
			if score > strongest:
				best = card
				strongest = score
		if best == null:
			break
		levels[best.identity_key()] += 1
	return levels


static func battle_profile(base: Resource, record: Dictionary) -> Resource:
	var profile := base.duplicate()
	for key in STATS:
		profile.set(key, int(record.stats[key]))
	profile.enemy_rank = int(record.rank)
	profile.enemy_planning = float(record.planning)
	if profile.enemy_planning > 0.0:
		var doctrine: Dictionary = Doctrines.DEFINITIONS.get(record.doctrine, {})
		profile.tactical_weights = base.tactical_weights.duplicate()
		for key in doctrine.get("tactics", {}):
			var baseline: float = profile.tactical_weights.get(key, TACTIC_DEFAULTS[key])
			profile.tactical_weights[key] = baseline * lerpf(1.0, doctrine.tactics[key], profile.enemy_planning)
		profile.tactical_variation *= 1.0 - 0.58 * profile.enemy_planning
	return profile


static func battle_cards(record: Dictionary) -> Array[Resource]:
	var result: Array[Resource] = []
	var catalog := Doctrines.card_catalog()
	var identities: Array = record.cards.keys()
	identities.sort()
	for id in identities:
		var card: Resource = catalog[id]
		var level: int = int(record.cards[id])
		result.append(card if level == 0 else card.with_upgrade(level))
	return result


static func valid_record(record: Variant, catalog: Dictionary) -> bool:
	if not record is Dictionary or record.get("version") != VERSION or not str(record.get("seed", "")).is_valid_int():
		return false
	if not record.get("doctrine", "") in Doctrines.DEFINITIONS and record.get("doctrine", "") != "":
		return false
	if not _integer(record.get("rank"), 0, 2) or not record.get("stats") is Dictionary:
		return false
	for stat in STATS:
		if not _integer(record.stats.get(stat), 1 if stat == "hull_capacity" else 0, 1000):
			return false
	if not record.get("cards") is Dictionary or record.cards.is_empty() or record.cards.size() > 80:
		return false
	for id in record.cards:
		if not catalog.has(id) or not _integer(record.cards[id], 0, mini(catalog[id].max_upgrades, catalog[id].upgrade_effects.size())):
			return false
	if not _integer(record.get("tier_two"), 0, 100) or not _integer(record.get("tier_three"), 0, 100):
		return false
	if record.tier_two + record.tier_three > 100 or not record.get("passives") is Dictionary:
		return false
	for id in record.passives:
		if not Doctrines.PASSIVES.has(id) or not _integer(record.passives[id], 1, 100):
			return false
	var planning: Variant = record.get("planning")
	return (planning is float or planning is int) and planning >= 0 and planning <= 1


static func restored_record(record: Dictionary) -> Dictionary:
	var result := record.duplicate(true)
	for key in ["version", "rank", "tier_two", "tier_three"]:
		result[key] = int(result[key])
	for values in [result.stats, result.cards, result.passives]:
		for key in values: values[key] = int(values[key])
	return result


static func _integer(value: Variant, lower: int, upper: int) -> bool:
	return (value is int or value is float) and floor(value) == value and value >= lower and value <= upper
