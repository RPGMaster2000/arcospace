extends RefCounted
## Designation, Health, starting Armor, maximum Armor, and defensive firepower.
## Hull/Shields keys are the existing card resolver's combatant interface.
const COUNT := 3
const CONFIG := [
	[["Ridge Outpost", 9, 1, 5, 3.0], ["Watchtower", 13, 3, 7, 4.0], ["Summit Battery", 17, 4, 8, 5.0]],
	[["Outer Gate", 8, 3, 7, 3.0], ["Command Bunker", 12, 5, 9, 4.0], ["Sector HQ", 16, 6, 10, 5.0]],
	[["Freight Post", 10, 0, 4, 3.0], ["Foundry Wall", 14, 2, 6, 4.5], ["Refinery Core", 18, 3, 7, 5.0]],
]
const Persistent = preload("res://scripts/combat/persistent_effects.gd")

const Invasion = preload("res://scripts/expedition/starfront_invasion.gd")

static func deploy(lane: int, opening_relief := false, command_collapse := false) -> Array[Dictionary]:
	var posts: Array[Dictionary] = []
	for spec in CONFIG[lane]:
		var health: int = Invasion.reduced_start(spec[1]) if opening_relief else spec[1]
		var armor: int = roundi(spec[2] * Invasion.COLLAPSE_SHIELDS) if command_collapse else spec[2]
		posts.append({"designation": spec[0], "hull": health, "hull_capacity": health,
			"shields": armor, "armor_capacity": spec[3], "firepower": spec[4],
			Persistent.HISTORY: Persistent.history()})
	return posts
