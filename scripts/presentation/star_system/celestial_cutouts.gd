extends RefCounted
## Opt-in 100%-material-opacity backdrop layers; never create gameplay objects.
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Cloud := "res://third_party/screaming_brain_space/purple-6.png"
const Bodies := [
	"res://third_party/screaming_brain_planets/blue-giant.png",
	"res://third_party/screaming_brain_planets/lunar.png",
]


static func build(root: Node3D, basis: Basis, origin: Vector3, seed: int) -> Node3D:
	var group := Node3D.new()
	group.name = "CelestialCutoutPreview"
	root.add_child(group)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed ^ 0x32199
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	# Compose the brightest cloud outside the play area's center. The image
	# itself supplies its opacity; there is no screen-centered fade on these layers.
	_add(group, "NebulaFilament", Cloud, basis, origin, -side * 0.31, 0.13,
		Vector2(31.0, 14.0), -side * 0.27, 2, -96, 0.006)
	var choice: int = rng.randi_range(0, Bodies.size() - 1)
	_add(group, "DistantCelestialBody", Bodies[choice], basis, origin, side * 0.29, 0.13,
		Vector2.ONE * (4.4 if choice == 0 else 3.0), 0.0, 1, -95, 0.012)
	return group


static func _add(group: Node3D, label: String, path: String, basis: Basis, origin: Vector3,
		yaw: float, pitch: float, size: Vector2, roll: float, mode: int, priority: int, parallax: float) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var node := Models.part(group, quad, Color.WHITE)
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 1000
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cosmic_layer.gdshader")
	material.render_priority = priority
	material.set_shader_parameter("use_texture", true)
	material.set_shader_parameter("source_texture", load(path))
	material.set_shader_parameter("cutout_mode", mode)
	material.set_shader_parameter("tint", Color.WHITE)
	material.set_shader_parameter("opacity", 1.0)
	material.set_shader_parameter("rotation", roll)
	material.set_shader_parameter("camera_relative", true)
	material.set_shader_parameter("reference_origin", origin)
	material.set_shader_parameter("sky_parallax", parallax)
	material.set_shader_parameter("sky_direction",
		basis * Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)))
	node.material_override = material
