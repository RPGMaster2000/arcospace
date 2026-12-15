extends Resource
## Scene-independent inputs. Direction is local to the supplied light nodes.

@export var title := "Cinematic"
@export_group("Key")
@export var key_rotation := Vector3(-37, -34, 0)
@export var key_color := Color(1.0, 0.83, 0.67)
@export_range(0.0, 6.0, 0.05) var key_energy := 2.15
@export_range(0.0, 1.0, 0.05) var key_specular := 0.7
@export var key_shadows := false
@export_group("Fill")
@export var fill_rotation := Vector3(-16, 136, 0)
@export var fill_color := Color(0.52, 0.66, 1.0)
@export_range(0.0, 4.0, 0.05) var fill_energy := 0.65
@export_range(0.0, 3.0, 0.05) var local_fill_energy := 0.55
## Optional slow ambient sweep, anchored to the authored fill transform.
@export_range(0.0, 45.0, 1.0) var fill_sweep_yaw := 0.0
@export_range(0.0, 20.0, 1.0) var fill_sweep_pitch := 0.0
@export_range(8.0, 60.0, 1.0) var fill_sweep_period := 18.0
@export_range(0.0, 0.25, 0.01) var fill_sweep_depth := 0.0
@export_group("Environment")
@export var ambient_color := Color(0.56, 0.64, 0.79)
@export_range(0.0, 2.0, 0.05) var ambient_energy := 0.34
@export var panorama: Texture2D
@export_range(0.0, 2.0, 0.05) var reflection_energy := 0.38
@export_range(-180.0, 180.0, 1.0) var reflection_yaw := -28.0
@export_range(0.25, 2.0, 0.05) var exposure := 1.0
@export_enum("Linear", "Reinhard", "Filmic", "ACES", "AgX") var tonemap: int = Environment.TONE_MAPPER_FILMIC
@export var glow := false
@export_range(0.0, 1.0, 0.05) var glow_strength := 0.20
