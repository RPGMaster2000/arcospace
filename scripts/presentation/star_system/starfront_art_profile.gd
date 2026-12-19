extends Resource
## Starfront's cosmetic controls. These do not change positions, categories, or saves.

@export_group("Stars")
@export_range(0.0, 1.0, 0.01) var star_density := 0.095
@export_range(0.0, 1.0, 0.01) var star_brightness := 0.38
@export_range(0.4, 1.3, 0.01) var star_size := 0.70
@export_range(0.0, 1.0, 0.01) var dust_opacity := 0.11
@export_range(0.3, 1.3, 0.01) var dust_size := 0.68

@export_group("Sky color")
@export var space_color := Color(0.002, 0.004, 0.008)
@export var cloud_color := Color("223c66")
@export var accent_color := Color("59415e")
@export_range(0.0, 0.35, 0.005) var cloud_intensity := 0.105
@export_range(0.0, 2.0, 0.01) var generated_layer_gain := 1.12

@export_group("Panorama")
@export var add_quiet_sky_panorama := true
@export_enum("Seeded mix", "Nebula", "Galaxy") var panorama_choice := 0
@export_range(0.0, 0.60, 0.01) var panorama_opacity := 0.34
@export_range(0.0, 1.8, 0.01) var panorama_gain := 1.0
@export_range(0.08, 0.42, 0.01) var panorama_extent := 0.31
@export_range(0.0, 1.0, 0.01) var foreground_protection := 0.90

@export_group("Planet surface variety")
@export_range(0.0, 0.25, 0.005) var planetary_hue_span := 0.11
@export_range(0.0, 1.0, 0.01) var planetary_palette_mix := 0.20
@export var noise_scale_range := Vector2(0.53, 2.85)
@export var brightness_range := Vector2(0.77, 1.12)
