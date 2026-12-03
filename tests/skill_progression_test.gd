extends SceneTree

const Progression = preload("res://scripts/expedition/skill_progression.gd")


func _initialize() -> void:
	var nodes := {}
	for region in ["thunderbolt", "orion", "universal"]:
		for i in range(7):
			var id := "%s_%d" % [region, i]
			var links := []
			if i > 0:
				links.append("%s_%d" % [region, i - 1])
			if i < 6:
				links.append("%s_%d" % [region, i + 1])
			nodes[id] = {"id": id, "region": region, "links": links,
				"effect": "start" if i == 0 else "stat"}
	var progress := Progression.new()
	progress.begin("thunderbolt", Progression.GRID)
	progress.award(20)
	assert(not progress.purchase(nodes.thunderbolt_2, nodes))
	assert(not progress.purchase(nodes.orion_1, nodes))
	assert(progress.purchase(nodes.universal_1, nodes))
	for i in range(1, 6):
		assert(progress.purchase(nodes["thunderbolt_%d" % i], nodes))
	assert(progress.pending_disciplines == 1 and progress.upgrades == 6 and progress.unspent == 14)
	var restored := Progression.new()
	restored.begin("thunderbolt", Progression.GRID)
	assert(restored.restore(JSON.parse_string(JSON.stringify(progress.snapshot())), "thunderbolt", nodes, 1))
	assert(restored.unlock("orion", nodes))
	assert(not restored.unlock("orion", nodes))
	assert(not restored.purchase(nodes.thunderbolt_1, nodes))
	assert(restored.purchase(nodes.thunderbolt_6, nodes))
	for i in range(1, 5):
		assert(restored.purchase(nodes["orion_%d" % i], nodes))
	assert(restored.pending_disciplines == 1 and restored.upgrades == 11 and restored.unspent == 9)
	print("Skill progression: 0 failures")
	quit()
