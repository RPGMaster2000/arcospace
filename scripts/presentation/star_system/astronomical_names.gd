extends RefCounted
# IAU WGSN catalog; identifications and provenance in docs/astronomical_names.md.
const NAMES = [
  "Absolutno",
  "Acubens",
  "Aiolos",
  "Albali",
  "Alderamin",
  "Algedi",
  "Alioth",
  "Alkes",
  "Alnasl",
  "Alpheratz",
  "Alruba",
  "Alshain",
  "Alula Borealis",
  "Anadolu",
  "Antares",
  "Arin-majlep",
  "Asterope",
  "Aurwandilsta",
  "Bade",
  "Baltesha",
  "Belel",
  "Blaze Star",
  "Buna",
  "Capella",
  "Celaeno",
  "Chara",
  "Copernicus",
  "Dajiangjunbei",
  "Deneb Algedi",
  "Diphda",
  "Dust-Ball",
  "Elkurud",
  "Errai",
  "Fenmu",
  "Frosty Leo",
  "Gacrux",
  "Geminga",
  "Gnomon",
  "Gudja",
  "Hamal",
  "Heze",
  "Horna",
  "Illyrian",
  "Itonda",
  "Jordanus",
  "Kamelos",
  "Kaus Media",
  "Khepdenreret",
  "Kornephoros",
  "Kulou",
  "Lembu",
  "Ligong",
  "Maasym",
  "Mahsati",
  "Marsic",
  "Mebsuta",
  "Menkar",
  "Merope",
  "Mintaka",
  "Misam",
  "Moth",
  "Muphrid",
  "Naledi",
  "Neichu",
  "Niandao",
  "Nunki",
  "Orkaria",
  "Paushna",
  "Pherkad",
  "Ping",
  "Poerava",
  "Prima Hyadum",
  "Qedty",
  "Rapeto",
  "Red Rectangle",
  "Rotanev",
  "Sadalbari",
  "Saiph",
  "Sarvvis",
  "Seginus",
  "Shangwei",
  "Sheliak",
  "Situla",
  "Speedy Mic",
  "Subra",
  "Taika",
  "Tapecue",
  "Tejat",
  "Tevel",
  "Tiancang",
  "Tianjinnan",
  "Tislit",
  "Torcular",
  "Tusizuo",
  "Uridim",
  "Wasat",
  "Wurren",
  "Yed Posterior",
  "Zaurak",
  "Zibbatu"
]

static func system_name(seed_value: int, number: int) -> String:
	var order: Array = NAMES.duplicate()
	var rng = RandomNumberGenerator.new()
	rng.seed = hash("%d:system-names-v1" % seed_value)
	for i in range(order.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var value: String = order[i]
		order[i] = order[j]
		order[j] = value
	return order[posmod(number - 1, order.size())]

# Compact, distinct chart names from the same sourced catalog. They are
# borrowed for fictional planets, not claims about real-world exoplanets.
# Freeze this order independently of the star-name catalog and never consume
# expedition, encounter, invasion or cosmetic geometry random streams.
const PLANET_NAMES = [
	"Aiolos", "Albali", "Algedi", "Alioth", "Alkes", "Alnasl", "Alruba",
	"Belel", "Chara", "Diphda", "Errai", "Fenmu", "Gacrux", "Gnomon",
	"Gudja", "Hamal", "Heze", "Horna", "Itonda", "Kulou", "Lembu",
	"Ligong", "Maasym", "Marsic", "Menkar", "Merope", "Misam", "Naledi",
	"Neichu", "Nunki", "Qedty", "Rapeto", "Saiph", "Situla", "Subra",
	"Taika", "Tejat", "Tevel", "Tislit", "Uridim", "Wasat", "Wurren", "Zaurak"
]


static func planet_names(seed_value: int, number: int) -> Array:
	var order: Array = PLANET_NAMES.duplicate()
	order.erase(system_name(seed_value, number))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:planet-names-v1" % [seed_value, number])
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value: String = order[i]
		order[i] = order[j]
		order[j] = value
	return order
