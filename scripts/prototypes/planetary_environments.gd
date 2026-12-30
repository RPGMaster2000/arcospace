extends RefCounted
# Ground, road, shoulder, rock, sky, ambient, sunlight, accent.
const PALETTES := [
	["a0b7c9", "35434a", "6b879f", "68665e", "607d94", "819dc7", "f6e8d4", "d4f1ff"],
	["bc9361", "5d5041", "9f754c", "a67c4e", "c69d6f", "c6ad90", "ffe3ad", "d6aa6e"],
	["39343a", "443b39", "72564d", "4c4148", "54444b", "8b7781", "ffb478", "ff6930"],
	["5f8052", "414c45", "829272", "59634b", "8ea9ba", "94b4c5", "fff0cf", "426a3c"],
	["77777e", "393a42", "56565e", "5a5960", "242a35", "818a9e", "f4f4f4", "484851"],
	["724e88", "483c5e", "80618a", "66527f", "53416d", "b19bc9", "ddb4ff", "6bf4df"],
]
const CANYON_TRIAL := 6
const VALLEY_TRIAL := 7
const LAST_VALLEY_TRIAL := 12
# Keep old maps and the first Temperate Valley test entry stable.
const VALLEY_THEMES := [3,0,1,2,4,5]
const MAP_NAMES := ["Frozen world", "Desert world", "Volcanic world", "Temperate world", "Barren moon", "Alien world", "Copper Canyon · LiteTerrain trial", "Temperate Valley · Procedural trial", "Frozen Uplands · Procedural trial", "Copper Desert · Procedural trial", "Volcanic Wastes · Procedural trial", "Barren Moon · Procedural trial", "Alien Badlands · Procedural trial"]
const DECORATION := ["ice", "dune", "lava", "vegetation", "crater", "crystal"]

# Each solid licensed exterior resolves to the closest authored ground biome.
# The same texture can belong to several orbital families (e.g. eyeball,
# swamp, red or irradiated), so its actual installed appearance takes priority.
# Ocean/archipelago/city surfaces use a temperate landfall, not a new biome.
const SURFACE_THEMES := {
	"ice": 0, "eyeball": 0,
	"desert": 1, "canyon": 1, "red": 1,
	"ash": 2, "lava": 2,
	"terra": 3, "archipelago": 3, "autumn": 3, "city": 3, "colony": 3,
	"deep-ocean": 3, "jungle": 3, "swamp": 3,
	"mercury": 4, "irradiated": 4,
	"crystal": 5, "fungal": 5, "coral": 5, "salt": 5,
}

static func chart_theme(kind: String, alien: bool, skin: String, fallback: int) -> int:
	if SURFACE_THEMES.has(skin): return int(SURFACE_THEMES[skin])
	match kind:
		"frozen": return 0
		"desert": return 1
		"volcanic": return 2
		"terrestrial": return 5 if alien else 3
		"barren", "rocky": return 4
	return clampi(fallback, 0, PALETTES.size() - 1)

static func valley_theme(index:int) -> int:
	return VALLEY_THEMES[clampi(index-VALLEY_TRIAL,0,VALLEY_THEMES.size()-1)]

static func palette(index: int) -> Dictionary:
	var terrain_index:=valley_theme(index) if index>=VALLEY_TRIAL else index
	var values: Array = PALETTES[clampi(terrain_index, 0, PALETTES.size() - 1)]
	if index == CANYON_TRIAL:
		values = ["ae7953", "343b43", "b88461", "714233", "8caeba", "d7b4ad", "ffca93", "f9d59a"]
	var result := {}
	var keys := ["ground", "road", "shoulder", "rock", "sky", "ambient", "sun", "accent"]
	for i in keys.size(): result[keys[i]] = Color(values[i])
	result.decoration = "dune" if index == CANYON_TRIAL else DECORATION[clampi(terrain_index, 0, DECORATION.size() - 1)]
	return result
