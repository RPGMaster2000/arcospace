extends RefCounted
## Expedition-scoped progression ledger. The caller commits all gameplay changes together.
const LEGACY := 1
const GRID := 2
const UNIVERSAL := "universal"
const MILESTONE := 5
const SHIP_DISCIPLINES := ["endeavour", "thunderbolt", "titania", "ganymede", "callisto", "orion"]

var version := LEGACY
var earned := 0
var unspent := 0
var upgrades := 0
var purchased: Dictionary = {}
var disciplines: Array[String] = []
var pending_disciplines := 0
var choices: Dictionary = {}
var completed_system := 0


func begin(discipline: String, progression_version: int) -> void:
	version = progression_version
	if version == GRID:
		disciplines.assign([discipline, UNIVERSAL])


func award(amount: int, exhausted := false) -> int:
	amount = maxi(0, amount)
	earned += amount
	if exhausted:
		upgrades += amount
	else:
		unspent += amount
	return amount


func accessible(node: Dictionary, nodes: Dictionary) -> bool:
	if node.is_empty() or node.region not in disciplines or purchased.has(node.id):
		return false
	for required in node.get("requires", []):
		if not purchased.has(required):
			return false
	for neighbor in node.links:
		if purchased.has(neighbor) or nodes[neighbor].effect == "start":
			return node.effect != "start"
	return false


func purchase(node: Dictionary, nodes: Dictionary, choice := "") -> bool:
	if unspent < 1 or not accessible(node, nodes):
		return false
	if node.effect == "production_choice" and choice not in ["synthesizer", "reactor", "quarters"]:
		return false
	if node.effect != "production_choice" and not choice.is_empty():
		return false
	unspent -= 1
	upgrades += 1
	purchased[node.id] = true
	if not choice.is_empty():
		choices[node.id] = choice
	pending_disciplines = _pending(nodes)
	if exhausted(nodes):
		upgrades += unspent
		unspent = 0
	return true


func ship_nodes(nodes: Dictionary) -> int:
	var count := 0
	for id in purchased:
		if nodes[id].region != UNIVERSAL:
			count += 1
	return count


func _pending(nodes: Dictionary) -> int:
	return maxi(0, mini(SHIP_DISCIPLINES.size() - 1, ship_nodes(nodes) / MILESTONE)
		- (disciplines.size() - 2))


func unlock(discipline: String, nodes: Dictionary) -> bool:
	if pending_disciplines <= 0 or discipline not in SHIP_DISCIPLINES or discipline in disciplines:
		return false
	disciplines.append(discipline)
	pending_disciplines = _pending(nodes)
	return true


func exhausted(nodes: Dictionary) -> bool:
	return not nodes.is_empty() and purchased.size() == nodes.size() - SHIP_DISCIPLINES.size() - 1


func snapshot() -> Dictionary:
	return {"earned": earned, "unspent": unspent, "upgrades": upgrades,
		"purchased": purchased.keys(), "disciplines": disciplines.duplicate(),
		"pending_disciplines": pending_disciplines, "choices": choices.duplicate(),
		"completed_system": completed_system}


func restore(data: Variant, starting_discipline: String, nodes: Dictionary, system: int) -> bool:
	if not data is Dictionary:
		return false
	for key in ["earned", "unspent", "upgrades", "pending_disciplines", "completed_system"]:
		if not valid_count(data.get(key)):
			return false
	if data.completed_system > system or data.unspent > data.earned:
		return false
	if (not data.get("disciplines") is Array or not data.get("purchased") is Array
		or not data.get("choices") is Dictionary):
		return false
	if data.disciplines.size() < 2 or data.disciplines[0] != starting_discipline or data.disciplines[1] != UNIVERSAL:
		return false
	disciplines.clear()
	for region in data.disciplines:
		if (region != UNIVERSAL and region not in SHIP_DISCIPLINES) or region in disciplines:
			return false
		disciplines.append(region)
	purchased.clear()
	for id in data.purchased:
		if not id is String or not nodes.has(id) or purchased.has(id):
			return false
		var node: Dictionary = nodes[id]
		if not accessible(node, nodes):
			return false
		purchased[id] = true
		if node.effect == "production_choice" and data.choices.get(id) not in ["synthesizer", "reactor", "quarters"]:
			return false
	for id in data.choices:
		if not purchased.has(id) or nodes[id].effect != "production_choice":
			return false
	var starting_nodes := 0
	for id in purchased:
		starting_nodes += int(nodes[id].region == starting_discipline)
	var opened := disciplines.size() - 2
	if (purchased.size() + data.unspent > data.earned or data.pending_disciplines != _pending(nodes)
		or (opened > 0 and starting_nodes < MILESTONE) or ship_nodes(nodes) < opened * MILESTONE):
		return false
	earned = int(data.earned)
	unspent = int(data.unspent)
	upgrades = int(data.upgrades)
	pending_disciplines = int(data.pending_disciplines)
	completed_system = int(data.completed_system)
	choices = data.choices.duplicate()
	return true


static func valid_count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 1000000000 and floor(value) == value
