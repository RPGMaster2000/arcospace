extends Resource
## Rendering budget for the six developer-only procedural valley scenes.
@export_range(0.85, 1.0, 0.05) var render_scale := 0.90
@export_range(60.0, 110.0, 5.0) var shadow_distance := 90.0
@export_enum("1024:1024", "2048:2048", "4096:4096") var shadow_atlas_size := 2048
@export_range(0.5, 1.0, 0.05) var scatter_density := 0.80
@export_range(0.0, 1.0, 0.05) var atmosphere_density := 0.65
@export var efficient_terrain_sampling := true
