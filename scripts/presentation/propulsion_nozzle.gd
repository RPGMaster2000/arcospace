extends Marker3D
## Optional authored aperture. Local -Z points out of the nozzle.

@export var engine_mesh: MeshInstance3D
@export_range(0.005, 2.0, 0.005, "or_greater") var radius := 0.1
@export_range(0.02, 8.0, 0.02, "or_greater") var exhaust_length := 0.8
@export_range(0.0, 2.0, 0.05) var intensity := 1.0
@export var exhaust_color := Color.TRANSPARENT
@export var active := true
