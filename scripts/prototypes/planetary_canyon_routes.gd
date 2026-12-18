extends RefCounted
## Copper Canyon only: one paved road, a raised shelf, and the ruins of a refinery.
const POINTS := [
	[Vector3(-19,.12,-8.5), Vector3(-13,1.3,-12), Vector3(-7,2.4,-12.7), Vector3(0,2.0,-8.1), Vector3(7,2.8,-9.6), Vector3(13,2.0,-13.1), Vector3(19,1.5,-11.8)],
	[Vector3(-19,.12,0), Vector3(-13,.12,-1), Vector3(-7,.12,-3.0), Vector3(0,.12,-.9), Vector3(6,.12,2.1), Vector3(13,.12,-.65), Vector3(19,.12,0)],
	[Vector3(-19,.12,8), Vector3(-13,.42,12), Vector3(-6,.62,11.3), Vector3(0,.42,7.9), Vector3(6,.42,10.6), Vector3(12,.75,12.7), Vector3(19,.5,9.3)]
]
const NAMES := ["RELAY RIDGE", "COMMAND ROAD", "REFINERY RUINS"]
const SURFACES := [Color("c09969"), Color("40505a"), Color("78716a")]
const EDGES := [Color("a46542"), Color("786352"), Color("584941")]
const ARCH = preload("res://third_party/quaternius_canyon/Door_Frame_SquareTall.gltf")
const PIPES = preload("res://third_party/quaternius_canyon/Column_Pipes.gltf")
const WALL = preload("res://third_party/quaternius_canyon/WallAstra_Straight_Broken.gltf")
const PLATE = preload("res://third_party/quaternius_canyon/Platform_3Plates.gltf")


static func decorate(field: Node3D, index: int, curve: Curve3D, width: float) -> void:
	var length := curve.get_baked_length()
	match index:
		0:
			# Narrow shelf above rust-colored shoulders. Relay pipes and flags break the skyline.
			for fraction in [0.20, 0.53, 0.81]:
				var distance: float = length * fraction
				var side: Vector3 = field.direction(index, distance).cross(Vector3.UP).normalized() * -1.0
				var station := curve.sample_baked(distance) + side * (width * .5 + .55)
				_prop(field, PIPES, station - Vector3.UP * .38, Vector3(.9,.48,.9), 0.0, "RidgeRelay")
				field._box(field, station + Vector3.UP * 1.94, Vector3(.8,.19,.64), Color("57a9ac"))
			for j in range(3, int(length / 1.65)):
				var distance := j * 1.65
				var side: Vector3 = field.direction(index, distance).cross(Vector3.UP).normalized()
				var post := curve.sample_baked(distance) + side * (width * .5 + .1)
				field._box(field, post + Vector3.UP * .28, Vector3(.15,.55,.15), Color("534b40"))
				field._box(field, post + Vector3.UP * .57, Vector3(.20,.08,.20), Color("ebc878"))
		1:
			# Frame the paved S-bend without putting walls in the actual road surface.
			for fraction in [0.36, 0.70]:
				var distance: float = length * fraction
				var forward: Vector3 = field.direction(index, distance)
				_prop(field, ARCH, curve.sample_baked(distance), Vector3(1.37,.64,1.0),
					atan2(forward.x, forward.z), "CommandGantry")
		2:
			# Raised concrete pads, fractured sidewalls and exposed refinery piping.
			for j in range(4, int(length / 2.45)):
				var distance := j * 2.45
				var forward: Vector3 = field.direction(index, distance)
				var seam: MeshInstance3D = field._box(field, curve.sample_baked(distance) - Vector3.UP * .055,
					Vector3(.08,.02,width * .92), Color("403633"))
				seam.rotation.y = atan2(-forward.z, forward.x)
			for fraction in [0.23, 0.43, 0.67, 0.81]:
				var distance: float = length * fraction
				var forward: Vector3 = field.direction(index, distance)
				var yaw := atan2(-forward.z, forward.x)
				var side := forward.cross(Vector3.UP).normalized()
				var at := curve.sample_baked(distance) + side * (width * .5 + .72)
				var wall := _prop(field, WALL, at - side * 1.1 - Vector3.UP * .2,
					Vector3(.65,.48,.77), yaw + PI * .5, "RefineryWall")
				wall.rotation.z = .14 if fraction < .5 else -.12
				_prop(field, PLATE, at + side * 1.2 - Vector3.UP * .29,
					Vector3(.8,.8,.8), yaw, "RefinerySlab")
				if fraction == .43 or fraction == .81:
					_prop(field, PIPES, at + side * 1.7 - Vector3.UP * .28,
						Vector3(1.4,.74,1.4), yaw, "RefineryStack")


static func _prop(parent: Node3D, scene: PackedScene, at: Vector3, size: Vector3, yaw: float, label: String) -> Node3D:
	var prop := scene.instantiate() as Node3D
	prop.name = label
	prop.position = at
	prop.scale = size
	prop.rotation.y = yaw
	parent.add_child(prop, true)
	return prop
