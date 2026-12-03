extends SceneTree
## Regenerate the review catalogue from the runtime definitions.
const Graph = preload("res://scripts/expedition/skill_graph.gd")


func _initialize() -> void:
	var errors := Graph.validate()
	for error in errors:
		push_error(error)
	if not errors.is_empty():
		quit(1)
		return
	var file := FileAccess.open("res://docs/skill_grid_catalogue.md", FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_line("# Expedition Skill Grid catalogue")
	file.store_line("")
	file.store_line("This catalogue is generated from the game with `tools/skill_grid_catalogue.gd`. Each connection is bidirectional. Starts are free. Every other row costs 1 SP and grants one card upgrade entitlement in addition to its listed effect.")
	for id in Graph.Catalog.REGIONS:
		var region: Dictionary = Graph.Catalog.REGIONS[id]
		file.store_line("\n## %s · %s\n" % [region.ship, region.name])
		file.store_line("| Node ID | Name | Primary effect | Connections in this discipline |")
		file.store_line("| --- | --- | --- | --- |")
		for node in Graph.nodes().values():
			if node.region != id:
				continue
			var effect: String = node.description
			if node.effect == "card":
				var card: Resource = Graph.cards()[node.card]
				effect = "Own Tier %d card · `%s`" % [card.tier, card.identity_key()]
			var links: PackedStringArray = []
			for connection in node.links:
				links.append("`%s`" % connection.get_slice("/", 1))
			file.store_line("| `%s` | %s | %s | %s |" % [node.id, node.name, effect, ", ".join(links)])
	file.store_line("\n## Trading station arsenal\n")
	file.store_line("| Tier | Card | Identity | Printed cost | Visible shop price |")
	file.store_line("| --- | --- | --- | --- | --- |")
	var rules: Resource = preload("res://encounters/expedition_rules.tres")
	for id in Graph.Catalog.MERCHANT:
		var card: Resource = Graph.cards()[id]
		var price: int = rules.merchant_base_price + card.cost + (rules.merchant_tier_two_premium if card.tier == 2 else 0)
		file.store_line("| %d | %s | `%s` | %d %s | %d Salvage |" %
			[card.tier, card.card_name, id, card.cost, card.family.capitalize(), price])
	file.close()
	print("Skill grid catalogue written")
	quit()
