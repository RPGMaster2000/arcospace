extends Resource
## An equirectangular panorama with optional higher angular resolution around the front.
@export var title := "Space backdrop"
@export var panorama: Texture2D
@export var panorama_center := Vector2(0.48, 0.49)
@export_range(0.0, 2.0, 0.01) var panorama_energy := 0.4
## XY are normalized equirectangular half-spans. ZW are the corresponding image half-spans.
@export var angular_focus := Vector4(0.25, 0.25, 0.25, 0.25)
