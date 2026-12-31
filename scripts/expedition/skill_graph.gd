extends RefCounted
## Read-only graph definitions assembled from the authored catalogue.
const Catalog = preload("res://scripts/expedition/skill_catalog.gd")
const Cards = preload("res://scripts/cards/card_library.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const STAT_LABELS := {"energy": "Starting Energy", "crew": "Starting Crew",
	"materials": "Starting Materials", "shields": "Starting Shields", "hull_capacity": "Maximum Hull",
	"reactor": "Starting Reactor", "synthesizer": "Starting Synthesizer", "quarters": "Starting Quarters"}
const PASSIVES := preload("res://scripts/combat/skill_passives.gd").IDS

static var _nodes: Dictionary
static var _cards: Dictionary


static func cards() -> Dictionary:
	if _cards.is_empty():
		for card in Cards.CARDS:
			_cards[card.identity_key()] = card
	return _cards


static func nodes() -> Dictionary:
	if not _nodes.is_empty():
		return _nodes
	for region in Catalog.REGIONS:
		var definition: Dictionary = Catalog.REGIONS[region]
		var start: String = region + "/start"
		_nodes[start] = {"id": start, "region": region, "name": definition.name,
			"description": "Free starting position", "effect": "start", "icon": "start",
			"kind": "start", "position": Catalog.POSITIONS.get(start, Vector2(-254, -148) if region == "universal" else Vector2(-280, 0)), "links": []}
		for index in definition.nodes.size():
			var source: Array = definition.nodes[index]
			var id: String = region + "/" + source[0]
			assert(not _nodes.has(id), "Duplicate skill ID " + id)
			_nodes[id] = _definition(region, id, source, Catalog.POSITIONS.get(id, _position(region, index)))
			_nodes[id].requires = Catalog.REQUIREMENTS.get(id, [])
	for region in Catalog.LINKS:
		for edge in Catalog.LINKS[region]:
			_connect(region + "/" + edge[0], region + "/" + edge[1])
	return _nodes


static func _connect(a: String, b: String) -> void:
	if _nodes.has(a):
		_nodes[a].links.append(b)
	if _nodes.has(b):
		_nodes[b].links.append(a)


static func _position(region: String, index: int) -> Vector2:
	# Presentation-only: the same graph IDs, authored edges and progression.
	# Universal keeps its circular circuit with a distinct entry, inner loop and core.
	if region == "universal":
		return [
			Vector2(-155, -148), Vector2(0, -178), Vector2(155, -148), Vector2(250, 0),
			Vector2(155, 148), Vector2(0, 178), Vector2(-155, 148), Vector2(-250, 0),
			Vector2(-100, -78), Vector2(100, -78), Vector2(100, 78), Vector2(-100, 78),
			Vector2(-40, 0), Vector2(40, 0),
		][index]
	if index == 0:
		return Vector2(-204, 0)
	# Six evenly spaced columns after the shared entry. Putting the third
	# authored branch between the first two keeps all 23 ship links crossing-free.
	var depth: int = (index - 1) / 3
	var lane: int = [-1, 1, 0][(index - 1) % 3]
	return Vector2(-126 + depth * 80, lane * 120)


static func _definition(region: String, id: String, source: Array, position: Vector2) -> Dictionary:
	var node := {"id": id, "region": region, "effect": source[1], "position": position, "links": []}
	match String(source[1]):
		"card":
			var card: Resource = cards().get(source[2])
			node.merge({"card": source[2], "name": card.card_name if card != null else source[0],
				"description": "Gain ownership of this card for the expedition.",
				"icon": "card", "kind": "capstone" if card != null and card.tier == 3 else "card"})
		"stat":
			var label := "+%d %s" % [source[3], STAT_LABELS.get(source[2], source[2])]
			node.merge({"stat": source[2], "amount": source[3], "description": label,
				"name": label if source[4].is_empty() else source[4], "icon": source[2],
				"kind": "advanced" if source[3] >= 6 or source[2] in ["reactor", "quarters", "synthesizer"] else "stat"})
		"victory_salvage", "victory_repair":
			var repair: bool = source[1] == "victory_repair"
			node.merge({"amount": source[3], "name": source[4], "kind": "passive",
				"icon": "repair" if repair else "salvage", "description":
				"Restore %d expedition Hull after a conventional victory." % source[3] if repair
				else "Earn +%d Salvage after a conventional victory." % source[3]})
		_:
			node.merge({"amount": source[2], "name": source[3], "description": source[4],
				"icon": source[5], "kind": "advanced" if source[1] == "production_choice" else "passive",
				"passive": source[0]})
	return node


static func stat_bonuses(purchased: Dictionary, choices: Dictionary) -> Dictionary:
	var result := {}
	for id in purchased:
		var node: Dictionary = nodes()[id]
		var stat: String = node.get("stat", choices.get(id, ""))
		if not stat.is_empty():
			result[stat] = int(result.get(stat, 0)) + int(node.amount)
	return result


static func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	var graph := nodes()
	var library := cards()
	var starter := {}
	for ship in Ships.PLAYERS + [Ships.TITANIA_LEGACY, Ships.TITANIA_SIEGE]:
		for card in ship.starting_cards: starter[card.identity_key()] = true
	# Siege Doctrine deliberately starts with these four former merchant-only
	# cards. Keep merchant stock for other ships; Arsenal.eligible excludes
	# the player's owned identities on each run.
	var siege_merchant_overlap := [
		"res://cards/05_structural_reinforcement.tres",
		"res://cards/16_missile_team.tres",
		"res://cards/45_emergency_bulkheads.tres",
		"res://cards/62_emergency_medical_team.tres",
	]
	var classified := starter.duplicate()
	var merchant_ids := {}
	for id in Catalog.MERCHANT:
		if not library.has(id) or merchant_ids.has(id) or (starter.has(id) and id not in siege_merchant_overlap) or library[id].tier not in [1, 2] or library[id].upgrade_level != 0:
			errors.append("Invalid merchant identity: " + id)
		merchant_ids[id] = true
		classified[id] = true
	for id in graph:
		var node: Dictionary = graph[id]
		for requirement in node.get("requires", []):
			if not graph.has(requirement) or graph[requirement].region != node.region or requirement == id:
				errors.append("Invalid prerequisite: %s to %s" % [id, requirement])
		for link in node.links:
			if not graph.has(link) or graph[link].region != node.region or id not in graph[link].links or id == link:
				errors.append("Invalid connection: %s to %s" % [id, link])
			if node.links.count(link) != 1:
				errors.append("Duplicate connection: %s to %s" % [id, link])
		match node.effect:
			"start":
				continue
			"card":
				var card: Resource = library.get(node.card)
				if card == null or classified.has(node.card) or card.upgrade_level != 0:
					errors.append("Invalid card unlock: " + id)
				classified[node.card] = true
			"stat":
				if not STAT_LABELS.has(node.stat) or node.amount <= 0:
					errors.append("Invalid starting bonus: " + id)
			"passive":
				if node.passive not in PASSIVES or node.amount <= 0:
					errors.append("Invalid passive: " + id)
			"victory_salvage", "victory_repair", "production_choice":
				if node.amount <= 0:
					errors.append("Invalid reward: " + id)
			_:
				errors.append("Unknown effect: " + id)
	for id in library:
		if not classified.has(id):
			errors.append("Unclassified card: " + id)
	for region in Catalog.REGIONS:
		var queue: Array = [region + "/start"]
		var visited := {}
		while not queue.is_empty():
			var id: String = queue.pop_front()
			if visited.has(id) or not graph.has(id):
				continue
			visited[id] = true
			queue.append_array(graph[id].links)
		for id in graph:
			if graph[id].region == region and not visited.has(id):
				errors.append("Unreachable skill: " + id)
	return errors
