extends Resource
## Starfront's cosmetic controls. These do not change positions, categories, or saves.

# Cloud ink, highlight ink, and a subtle fill tint for solid objects. The
# base sky and tactical inks never participate in these palettes.
const SYSTEM_PALETTES := [
	[Color("264982"), Color("528dff"), Color("8ba7ed")], # blue / amber daylight
	[Color("54366f"), Color("e88969"), Color("b195d6")], # violet / copper
	[Color("473367"), Color("4de6a1"), Color("afa1e5")], # violet / emerald
]

# Painted banks extend the three original palette indices without changing
# the legacy CC0 selector or its seeded random stream.
const PAINTED_PALETTES := SYSTEM_PALETTES + [
	[Color("503c22"), Color("e6af60"), Color("dcc2a2")], # amber
	[Color("4b2938"), Color("dc8290"), Color("c2a0a9")], # subdued crimson
	[Color("214d56"), Color("63ced0"), Color("98cad0")], # aquamarine
	[Color("332859"), Color("a99bea"), Color("ada9e0")], # amethyst
	[Color("374558"), Color("c1cbd8"), Color("c4d2e3")], # silver
	[Color("533a50"), Color("e4a397"), Color("c6a9c1")], # coral
]
const PAINTED_BANKS := [
	"res://assets/background/starfront_clouds/moonlit-blue.webp",
	"res://assets/background/starfront_clouds/rose-violet.webp",
	"res://assets/background/starfront_clouds/jade-amber.webp",
	"res://assets/background/starfront_clouds/amber-crown.webp",
	"res://assets/background/starfront_clouds/crimson-ember.webp",
	"res://assets/background/starfront_clouds/aquamarine-tide.webp",
	"res://assets/background/starfront_clouds/amethyst-veil.webp",
	"res://assets/background/starfront_clouds/silver-dawn.webp",
	"res://assets/background/starfront_clouds/coral-horizon.webp",
]
const PAINTED_HUE_LIMITS := [1.0, 0.77, 0.83, 0.83, 0.65, 0.84, 0.82, 0.88, 0.76]

# Stable index shared by map and combat. Paths are never accepted from saves.
static func valid_painted_bank(index: int) -> bool:
	return index >= 0 and index < PAINTED_BANKS.size()

func painted_bank_texture(index: int) -> Texture2D:
	return load(PAINTED_BANKS[index]) as Texture2D if valid_painted_bank(index) else null

func legacy_bank_index(system_name: String, nebula_rng: RandomNumberGenerator) -> int:
	var index := nebula_bank_choice - 1
	if index < 0:
		index = preferred_bank(system_name, nebula_rng.randi_range(0, SYSTEM_PALETTES.size() - 1))
	return clampi(index, 0, SYSTEM_PALETTES.size() - 1)

func resolve_painted_bank(cosmetic_seed: int, system_name: String) -> int:
	var nebula_rng := RandomNumberGenerator.new()
	nebula_rng.seed = cosmetic_seed ^ 0x37A5
	return painted_bank_index(legacy_bank_index(system_name, nebula_rng), cosmetic_seed, system_name)

func painted_palette(index: int) -> Array:
	return PAINTED_PALETTES[clampi(index, 0, PAINTED_PALETTES.size() - 1)]

func painted_bank_index(legacy_index: int, cosmetic_seed: int, system_name: String = "") -> int:
	if painted_bank_choice > 0:
		return clampi(painted_bank_choice - 1, 0, PAINTED_PALETTES.size() - 1)
	# Keep the existing manual and named-system choices; seeded systems have
	# a separate cosmetic roll. No gameplay or existing sky rolls are consumed.
	if nebula_bank_choice > 0 or system_name in ["Belel", "Capella"]:
		return legacy_index
	var rng := RandomNumberGenerator.new()
	rng.seed = cosmetic_seed ^ 0x7D45
	return legacy_index + rng.randi_range(0, 2) * 3

func preferred_bank(system_name: String, seeded_index: int) -> int:
	match system_name:
		"Belel": return 0
		"Capella": return 2
	return seeded_index

func system_palette(index: int) -> Array:
	return SYSTEM_PALETTES[clampi(index, 0, SYSTEM_PALETTES.size() - 1)]

@export_group("Stars")
@export_range(0.0, 1.0, 0.005) var star_density := 0.076
@export_range(220.0, 800.0, 1.0) var star_resolution := 590.0
@export_range(0.0, 1.0, 0.01) var star_brightness := 0.53
@export_range(0.4, 1.3, 0.01) var star_size := 0.69
@export_range(0.0, 1.0, 0.01) var dust_opacity := 0.11
@export_range(0.3, 1.3, 0.01) var dust_size := 0.68

@export_group("Sky color")
@export var space_color := Color(0.002, 0.003, 0.006)
@export var cloud_color := Color("223c66")
@export var accent_color := Color("59415e")
@export_range(0.0, 0.35, 0.005) var cloud_intensity := 0.042
@export_range(0.0, 2.0, 0.01) var generated_layer_gain := 0.68

@export_group("CC0 nebula banks")
@export var nebula_bank_enabled := true
@export_enum("Seeded mix", "Blue filament", "Violet / Copper", "Green curtain") var nebula_bank_choice := 0
@export_range(0.0, 3.0, 0.01) var nebula_bank_gain := 1.9
@export_range(0.0, 0.60, 0.01) var nebula_bank_peak := 0.38
@export_range(0.0, 1.0, 0.01) var nebula_chart_protection := 0.68
@export_range(0.0, 0.7, 0.01) var nebula_edge_boost := 0.34
@export_range(0.0, 0.65, 0.01) var nebula_fade_variation := 0.42
@export var nebula_punctuated := true
@export_range(0.08, 0.42, 0.01) var nebula_black_floor := 0.16
@export_range(0.38, 0.80, 0.01) var nebula_filament_peak := 0.74
@export var nebula_uv_scale := Vector2(5.0, 4.0)

@export_group("Painted skies")
@export_enum("Seeded mix", "Moonlit Blue", "Rose & Violet", "Jade & Amber", "Amber Crown", "Crimson Ember", "Aquamarine Tide", "Amethyst Veil", "Silver Dawn", "Coral Horizon") var painted_bank_choice := 0

@export_group("Panorama")
@export var add_quiet_sky_panorama := true
@export_enum("Seeded mix", "Nebula", "Galaxy") var panorama_choice := 0
@export_range(0.0, 0.60, 0.01) var panorama_opacity := 0.20
@export_range(0.0, 1.8, 0.01) var panorama_gain := 1.0
@export_range(0.08, 0.42, 0.01) var panorama_extent := 0.31
@export_range(0.0, 1.0, 0.01) var foreground_protection := 0.90

@export_group("Planet surface variety")
@export_range(0.0, 0.25, 0.005) var planetary_hue_span := 0.11
@export_range(0.0, 1.0, 0.01) var planetary_palette_mix := 0.20
@export var noise_scale_range := Vector2(0.53, 2.85)
@export var brightness_range := Vector2(0.77, 1.12)

@export_group("Map object separation")
@export_range(0.0, 1.0, 0.01) var poi_contrast_strength := 1.0
@export_range(0.0, 1.0, 0.01) var ambient_gain := 0.96
@export_range(0.0, 1.0, 0.01) var night_fill_gain := 0.92
@export_range(1.0, 1.4, 0.01) var day_night_contrast_gain := 1.12
@export_range(0.0, 1.0, 0.01) var solid_fill_gain := 0.86
@export_range(0.8, 1.5, 0.01) var limb_gain := 1.14
@export_range(0.5, 1.0, 0.01) var corona_spread_gain := 0.84
@export_range(0.0, 1.0, 0.01) var corona_strength_gain := 0.88

@export_group("Tactical contrast")
@export_range(0.15, 1.0, 0.01) var inactive_orbit_gain := 0.72
@export var selected_orbit_color := Color(0.42, 0.88, 0.98, 0.74)
@export var marker_name_color := Color("dceaf2")
@export var priority_name_color := Color("f5fcff")
@export_range(0.0, 1.0, 0.01) var secondary_reticle_ink := 0.71
@export_range(0.0, 1.0, 0.01) var homeworld_plate_opacity := 0.84
