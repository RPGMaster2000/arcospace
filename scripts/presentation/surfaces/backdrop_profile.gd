extends Resource
## An equirectangular panorama with optional higher angular resolution around the front.
@export var title := "Space backdrop"
@export var panorama: Texture2D
@export_file("*.webp") var panorama_path := ""
@export_file("*.webp") var compact_panorama_path := ""
@export var panorama_center := Vector2(0.48, 0.49)
@export_range(0.0, 2.0, 0.01) var panorama_energy := 0.4
## XY are normalized equirectangular half-spans. ZW are the corresponding image half-spans.
@export var angular_focus := Vector4(0.25, 0.25, 0.25, 0.25)

@export_group("Treatment")
@export var orientation := Vector3.ZERO
@export var tint := Color.WHITE
## Packed panoramas carry cloud colour in RGB and independent stars in alpha.
@export var packed_stars := false
## Sharp stars, faint dust and secondary cloud structure in the existing sky pass.
@export var angular_detail := Vector3.ZERO
## Optional angular cloud window (normalized longitude/latitude half-spans).
## Zero preserves the original all-sky treatment. Stars are independent.
@export var cloud_window := Vector2.ZERO
## Soft perceptual brightness gate for clouds only. Zero disables it.
@export var cloud_black_point := Vector2.ZERO
## Saturation, contrast, mip softness, and attenuation around combatants.
@export var playable_grade := Vector4(1, 1, 0, 0)
@export var scenic_grade := Vector4(1, 1, 0, 0)
## Exposure, stars and nebula gain.
@export var playable_light := Vector3.ONE
@export var scenic_light := Vector3.ONE


func resolve_panorama(compact: bool) -> Texture2D:
	if compact and not compact_panorama_path.is_empty() and ResourceLoader.exists(compact_panorama_path):
		return load(compact_panorama_path) as Texture2D
	return load(panorama_path) as Texture2D if not panorama_path.is_empty() and ResourceLoader.exists(panorama_path) else panorama
