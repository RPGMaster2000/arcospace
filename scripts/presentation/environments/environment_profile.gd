extends Resource
## Authored appearance for a scene. Paths are relative to the supplied scenery root.
const Backdrop = preload("res://scripts/presentation/surfaces/backdrop_profile.gd")
const Lighting = preload("res://scripts/presentation/lighting/light_profile.gd")

@export var title := "Environment"
@export var backdrop: Backdrop
@export var lighting: Lighting
@export var poses: Dictionary[NodePath, Transform3D] = {}
@export var materials: Dictionary[NodePath, Material] = {}
@export var hidden: Array[NodePath] = []
@export var scenery: PackedScene
@export var scenery_mount := NodePath(".")
## Optional landmark for the workbench positioning control.
@export var planet: NodePath
