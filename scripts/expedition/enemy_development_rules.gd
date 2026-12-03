extends Resource
## Each row is cumulative. Upgrade and draw columns are Standard, Elite and Boss
## budgets, and Tier II / Tier III percentages, respectively.
@export var hull: PackedInt32Array = [0, 3, 6, 9, 12, 15, 18, 21]
@export var shields: PackedInt32Array = [0, 3, 5, 7, 9, 11, 13, 15]
@export var reserves: PackedInt32Array = [0, 2, 4, 6, 7, 8, 9, 10]
@export var production: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7]
@export var upgrades: Array[Vector3i] = [
	Vector3i(0, 3, 6), Vector3i(3, 7, 10), Vector3i(6, 11, 16), Vector3i(10, 15, 22),
	Vector3i(15, 21, 28), Vector3i(20, 28, 36), Vector3i(26, 35, 44), Vector3i(32, 42, 52)]
@export var draw_rates: Array[Vector2i] = [
	Vector2i(10, 0), Vector2i(15, 0), Vector2i(25, 0), Vector2i(30, 5),
	Vector2i(30, 10), Vector2i(35, 10), Vector2i(35, 15), Vector2i(40, 15)]
@export var passive_limits: Array[Vector3i] = [
	Vector3i(0, 0, 1), Vector3i(0, 1, 2), Vector3i(1, 1, 2),
	Vector3i(1, 2, 3), Vector3i(2, 3, 4)]
@export var extension_limit: int = 4
@export var extension_stats: Vector4i = Vector4i(2, 1, 1, 1)
@export var extension_upgrades: int = 3


func statistics(system: int) -> Vector4i:
	var row := clampi(system - 1, 0, hull.size() - 1)
	var extension := clampi(system - hull.size(), 0, extension_limit)
	return Vector4i(hull[row], shields[row], reserves[row], production[row]) + extension_stats * extension


func upgrade_budget(system: int, rank: int) -> int:
	return upgrades[clampi(system - 1, 0, upgrades.size() - 1)][rank] \
		+ extension_upgrades * clampi(system - upgrades.size(), 0, extension_limit)


func rarity(system: int, rank: int) -> Vector2i:
	return draw_rates[clampi(system - 1 + (1 if rank > 0 else 0), 0, draw_rates.size() - 1)]


func passive_limit(system: int, rank: int) -> int:
	return passive_limits[clampi(system - 1, 0, passive_limits.size() - 1)][rank]
