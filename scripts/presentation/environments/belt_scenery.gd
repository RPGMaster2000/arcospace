extends Node3D
## A sparsely composed belt. All positions are relative to the original arena stage.
const Geometry = preload("res://scripts/presentation/environment_meshes.gd")
const LEDGE := [
	Vector4(-26, -8, -51, 7.7), Vector4(-36, -10, -63, 3.0), Vector4(-43, -12, -78, 2.8),
	Vector4(-33, -16, -86, 4.3), Vector4(29, 9.5, -67, 4.8), Vector4(41, 13, -86, 2.8),
	Vector4(27, -17, -110, 4.7), Vector4(23, -22, -124, 3.0), Vector4(11, 12, -97, 3.2),
]
const FAR := [
	Vector4(-94, -15, -175, 7), Vector4(-78, -13, -183, 3.6), Vector4(-71, -18, -166, 4.5),
	Vector4(-58, -20, -179, 2.2), Vector4(75, 28, -167, 6), Vector4(85, 23, -154, 3.4),
	Vector4(103, 37, -170, 3), Vector4(34, -26, -193, 5.4), Vector4(53, -29, -194, 2.8),
]


func _ready() -> void:
	var rock := Geometry.faceted_rock()
	var near_material := Geometry.material(Color("65504a"))
	var far_material := Geometry.material(Color("383f51"))
	Geometry.instances(self, "OutlyingSlabs", rock, near_material, _transforms(LEDGE, 0.16))
	Geometry.instances(self, "DistantArc", rock, far_material, _transforms(FAR, 1.75),
		0.66 if OS.has_feature("android") else 1.0)


func _transforms(placements: Array, turn: float) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for index in placements.size():
		var point: Vector4 = placements[index]
		var rotation := Basis.from_euler(Vector3(index * 0.71 + turn, index * 1.31, index * 0.48))
		var shape := Vector3(1.0, 0.52 + fmod(index * 0.31, 0.37), 0.74 + fmod(index * 0.11, 0.49))
		result.append(Transform3D(rotation.scaled(shape * point.w), Vector3(point.x, point.y, point.z)))
	return result
