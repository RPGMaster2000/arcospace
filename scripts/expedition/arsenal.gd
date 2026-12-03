extends RefCounted
## Per-system shop state, with a separate carryover for purchased preparation.
const Catalog = preload("res://scripts/expedition/skill_catalog.gd")
const Progress = preload("res://scripts/expedition/skill_progression.gd")
const VISIBLE_SIZE := 7
const RANDOM_SIZE := 3
const SHIELD_STEP := 5
const SHIELD_LIMIT := 15

var inventory: Array[String] = []
var sold: Array[String] = []
var random_offers: Array[String] = []
var random_bought := false
var research_bought := false
var upgrades_bought := 0
var shields := 0


func generate(seed: int, system: int, owned: Array) -> void:
	inventory = sample(seed, system, "merchant", owned, VISIBLE_SIZE)
	sold.clear()
	random_offers.clear()
	random_bought = false
	research_bought = false
	upgrades_bought = 0


static func eligible(owned: Array) -> Array[String]:
	var excluded := {}
	for card in owned:
		excluded[card.identity_key()] = true
	var result: Array[String] = []
	for id in Catalog.MERCHANT:
		if not excluded.has(id):
			result.append(id)
	return result


static func sample(seed: int, system: int, stream: String, owned: Array, count: int) -> Array[String]:
	var candidates := eligible(owned)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:%s:v1" % [seed, system, stream])
	var result: Array[String] = []
	for index in mini(count, candidates.size()):
		result.append(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
	return result


func snapshot() -> Dictionary:
	return {"inventory": inventory.duplicate(), "sold": sold.duplicate(),
		"random_offers": random_offers.duplicate(), "random_bought": random_bought,
		"research_bought": research_bought, "upgrades_bought": upgrades_bought, "shields": shields}


func restore(data: Variant, owned: Dictionary) -> bool:
	if not data is Dictionary:
		return false
	if not _valid_ids(data.get("inventory"), VISIBLE_SIZE) or not _valid_ids(data.get("sold"), VISIBLE_SIZE):
		return false
	if not _valid_ids(data.get("random_offers"), RANDOM_SIZE):
		return false
	if not Progress.valid_count(data.get("upgrades_bought")) or not Progress.valid_count(data.get("shields")):
		return false
	if int(data.shields) not in [0, SHIELD_STEP, SHIELD_STEP * 2, SHIELD_LIMIT]:
		return false
	if not data.get("research_bought") is bool or not data.get("random_bought") is bool:
		return false
	if not data.random_offers.is_empty() and (not data.random_bought or data.random_offers.size() != RANDOM_SIZE):
		return false
	for id in data.sold:
		if id not in data.inventory or not owned.has(id):
			return false
	for id in data.random_offers:
		if owned.has(id):
			return false
	inventory.assign(data.inventory)
	sold.assign(data.sold)
	random_offers.assign(data.random_offers)
	random_bought = data.random_bought
	research_bought = data.research_bought
	upgrades_bought = int(data.upgrades_bought)
	shields = int(data.shields)
	return true


static func _valid_ids(value: Variant, maximum: int) -> bool:
	if not value is Array or value.size() > maximum:
		return false
	var seen := {}
	for id in value:
		if id not in Catalog.MERCHANT or seen.has(id):
			return false
		seen[id] = true
	return true
