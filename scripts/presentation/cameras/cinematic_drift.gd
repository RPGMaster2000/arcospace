extends Resource
## Ambient pose relative to an immutable gameplay shot.
@export_range(0.0, 15.0, 0.1) var horizontal_degrees := 4.5
@export_range(0.0, 3.0, 0.1) var vertical_degrees := 1.25
@export_range(0.0, 0.03, 0.001) var distance_fraction := 0.018
@export_range(20.0, 120.0, 1.0) var cycle_seconds := 60.0


func pose(reference: Transform3D, focus: Vector3, elapsed: float, weight: float) -> Transform3D:
	var phase := elapsed * TAU / maxf(1.0, cycle_seconds)
	var yaw := deg_to_rad(horizontal_degrees) * sin(phase) * weight
	var pitch := deg_to_rad(vertical_degrees) * sin(phase * 2.0) * weight
	var offset := reference.origin - focus
	offset = offset.rotated(reference.basis.x, pitch).rotated(Vector3.UP, yaw)
	offset *= 1.0 + distance_fraction * sin(phase) * weight
	var basis := reference.basis.rotated(reference.basis.x, pitch).rotated(Vector3.UP, yaw)
	return Transform3D(basis, focus + offset)
