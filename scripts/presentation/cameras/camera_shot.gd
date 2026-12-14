extends Resource
## A framing recipe. The caller supplies scene transforms and bounds.
enum Framing { AUTHORED, ENCOUNTER, SUBJECT, PURSUIT }

@export var title := "Camera shot"
@export var framing := Framing.ENCOUNTER
## Encounter offset uses the subject-to-target axis, world up, and the authored camera side.
## Subject offset uses the subject's local axes. The magnitude is a minimum distance in hull radii.
@export var offset := Vector3(-0.5, 0.6, 1.0)
@export_range(5.0, 85.0, 0.1) var fov := 30.0
@export_range(0.0, 1.0, 0.01) var primary_weight := 0.5
## Limits are fractions of the viewport half-width and half-height. Above 1 permits cropping.
@export var hull_limit := Vector2(0.96, 0.96)
@export var center_limit := Vector2(0.74, 0.75)
## Preferred projected hull widths as fractions of the complete screen.
@export var preferred_widths := Vector2.ZERO
## Extra width at the outer edges of a gameplay composition.
@export_range(0.0, 0.10, 0.01) var edge_crop := 0.0
@export_range(0.0, 3.0, 0.01) var transition_seconds := 0.0
@export var scenic := false
