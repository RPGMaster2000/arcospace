extends Node3D
## A cosmetic asteroid sea in the arena's frozen authored-camera coordinates.
## Three batched depth bands, three rotating hero rocks, and two soft cloud sheets.
const Geometry = preload("res://scripts/presentation/environment_meshes.gd")
const Asteroids = preload("res://scripts/presentation/star_system/asteroid_fields.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Cloud = preload("res://shaders/viridian_cloud.gdshader")
const ROCK_MODELS = [
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_1.gltf"),
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_2.gltf"),
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_3.gltf")
]
const STONE_NORMAL = preload("res://third_party/valley_polyhaven/rocks_ground_01_normal.jpg")
static var _detail_rocks: Array[ArrayMesh] = []
const PLATES = [preload("res://assets/background/starfront_clouds/aquamarine-tide.webp"), preload("res://assets/background/starfront_clouds/silver-dawn.webp")]
var cosmetic_seed := 1701
var compact := false
var elapsed := 0.0
var _bands: Array[MultiMeshInstance3D] = []
var _heroes: Array[MeshInstance3D] = []
var _hero_poses: Array[Transform3D] = []
var _clouds: Array[ShaderMaterial] = []
var _planet: MeshInstance3D
var _rng := RandomNumberGenerator.new()

func set_cosmetic_seed(value: int) -> void:
	cosmetic_seed = value

func set_world_quality(value: bool) -> void:
	compact = value
	for band in _bands:
		band.multimesh.visible_instance_count = maxi(1, roundi(band.multimesh.instance_count * (0.62 if compact else 1.0)))

func _ready() -> void:
	_rng.seed = cosmetic_seed
	var rock := Asteroids.rock_mesh()
	var material := rock.surface_get_material(0).duplicate() as StandardMaterial3D
	# Large foreground rocks need readable contours and surface detail, not
	# magnified map silhouettes. Three existing authored stone shapes are
	# normalized once, keeping the original unit-radius clearance budget.
	material.vertex_color_use_as_albedo = false
	material.albedo_color = Color("a3b6b1")
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * 1.35
	material.normal_enabled = true
	material.normal_texture = STONE_NORMAL
	material.normal_scale = 0.42
	material.emission_enabled = true
	material.emission = Color("428478")
	material.emission_texture = material.albedo_texture
	material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	material.emission_energy_multiplier = 0.26
	var distant := rock.surface_get_material(0).duplicate() as StandardMaterial3D
	distant.vertex_color_use_as_albedo = false
	distant.albedo_color = Color("92aaa4")
	distant.emission_enabled = true
	distant.emission = Color("245248")
	distant.emission_energy_multiplier = 0.28
	_bands.append(Geometry.instances(self, "NearDrift", _detailed_rock(2), material, _layout(18, 38.0, 68.0, 1.2, 3.8)))
	_bands.append(Geometry.instances(self, "MiddleDrift", _detailed_rock(0), material, _layout(38, 72.0, 126.0, 1.0, 3.5)))
	_bands.append(Geometry.instances(self, "FarDrift", rock, distant, _layout(52, 140.0, 218.0, 1.4, 4.5)))
	for i in 3:
		var at: Vector3 = [Vector3(-23, -10, -38), Vector3(27, 12, -46), Vector3(-35, 18, -62)][i]
		var hero := Geometry.part(self, "HeroRock%d" % i, _detailed_rock(i), at, material)
		hero.scale = Vector3(5.8, 4.4, 5.2) * (1.0 + i * 0.12)
		hero.position = _clear_departure(at, hero.scale.length())
		hero.rotation = Vector3(_rng.randf_range(0, TAU), _rng.randf_range(0, TAU), _rng.randf_range(0, TAU))
		_heroes.append(hero)
		_hero_poses.append(hero.transform)
	# A low partial planetary limb is a distant silhouette, not a local obstacle.
	var sphere := SphereMesh.new()
	sphere.radius = 68.0
	sphere.height = 136.0
	sphere.radial_segments = 48
	sphere.rings = 24
	# Reuse the game's proven textured terrestrial material, with a subdued
	# mineral palette and single three-sample triplanar texture (no extra shell).
	var planet_mat := preload("res://third_party/naejimer_planets/materials/terrestrial.tres").duplicate() as ShaderMaterial
	planet_mat.set_shader_parameter("noise_scale", 2.15 / sphere.radius)
	planet_mat.set_shader_parameter("noise_offset", Vector3(_rng.randf()*20, _rng.randf()*20, _rng.randf()*20))
	planet_mat.set_shader_parameter("color_1", Color("183f48"))
	planet_mat.set_shader_parameter("color_2", Color("6e837c"))
	planet_mat.set_shader_parameter("color_3", Color("53756e"))
	planet_mat.set_shader_parameter("color_4", Color("3b665e"))
	planet_mat.set_shader_parameter("color_5", Color("7f9287"))
	planet_mat.set_shader_parameter("minimum_roughness", 0.75)
	planet_mat.set_shader_parameter("specular_strength", 0.12)
	planet_mat.set_shader_parameter("rim_fill", 0.08)
	planet_mat.set_shader_parameter("palette_blend", 0.045)
	_planet = Geometry.part(self, "DistantPlanet", sphere, Vector3(_rng.randf_range(-32.0, 32.0), -72, -238), planet_mat)
	_cloud("FarNebula", Vector3(-37, 19, -230), Vector2(280, 172), Color("3bceb1"), 0.65, 0)
	_cloud("MidNebula", Vector3(40, -8, -129), Vector2(151, 94), Color("218f86"), 0.45, 1)
	set_world_quality(compact)
	_sync_motion()
	Preferences.events.ui_motion_changed.connect(func(_value: int): _sync_motion())
	Preferences.events.battle_vfx_changed.connect(func(_value: bool): _sync_motion())

# Authored closed rock meshes with original normals; recenter and fit the
# vertices to the unit-radius envelope used by all existing clearance checks.
static func _detailed_rock(index: int) -> ArrayMesh:
	if _detail_rocks.is_empty():
		for source in ROCK_MODELS:
			var model: Node = (source as PackedScene).instantiate()
			var nodes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
			var instance: MeshInstance3D = model if model is MeshInstance3D else nodes[0]
			var source_mesh: ArrayMesh = instance.mesh as ArrayMesh
			var center := source_mesh.get_aabb().get_center()
			var radius := 0.0
			for surface_index in source_mesh.get_surface_count():
				for vertex in source_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]:
					radius = maxf(radius, (vertex as Vector3).distance_to(center))
			var result := ArrayMesh.new()
			for surface_index in source_mesh.get_surface_count():
				var arrays := source_mesh.surface_get_arrays(surface_index)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				for i in vertices.size():
					vertices[i] = (vertices[i] - center) / maxf(radius, 0.001)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				result.add_surface_from_arrays(source_mesh.surface_get_primitive_type(surface_index), arrays)
			_detail_rocks.append(result)
			model.free()
	return _detail_rocks[index]


func _layout(count: int, near_depth: float, far_depth: float, small: float, large: float) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for i in count:
		var depth := _rng.randf_range(near_depth, far_depth)
		var x := _rng.randf_range(-0.74, 0.74) * depth
		var y := _rng.randf_range(-0.36, 0.37) * depth
		var radius := _rng.randf_range(small, large)
		# Retain a dark open central composition behind the hulls, not an opaque wall.
		if absf(x) < depth * 0.20 and absf(y) < depth * 0.12:
			x += (-1.0 if x < 0 else 1.0) * depth * 0.20
		var basis := Basis.from_euler(Vector3(_rng.randf_range(0, TAU), _rng.randf_range(0, TAU), _rng.randf_range(0, TAU)))
		basis = basis.scaled_local(Vector3(radius, radius * _rng.randf_range(0.52, 0.95), radius * _rng.randf_range(0.70, 1.23)))
		result.append(Transform3D(basis, _clear_departure(Vector3(x, y, -depth), basis.get_scale().length())))
	return result

func _clear_departure(at: Vector3, radius: float) -> Vector3:
	var frame := get_parent() as Node3D
	var player := frame.get_parent().get_node("PlayerShip") as Node3D
	var world_at := frame.to_global(at)
	var closest := Geometry3D.get_closest_point_to_segment(world_at, player.global_position, player.to_global(Vector3.RIGHT * 80.0))
	if world_at.distance_to(closest) < radius + 9.0:
		at.y = (radius + 11.0) * (-1.0 if at.y < 0 else 1.0)
	return at

func _cloud(label: String, at: Vector3, size: Vector2, tint: Color, strength: float, index: int) -> void:
	var quad := QuadMesh.new()
	quad.size = size
	var material := ShaderMaterial.new()
	material.shader = Cloud
	material.set_shader_parameter("plate", PLATES[index])
	material.set_shader_parameter("veil", PLATES[1-index])
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("strength", strength)
	material.set_shader_parameter("phase", _rng.randf_range(0.0, TAU))
	var node := Geometry.part(self, label, quad, at, material)
	node.rotation.z = _rng.randf_range(-0.18, 0.18)
	_clouds.append(material)

func _sync_motion() -> void:
	set_process(Preferences.ui_motion() > 0 and Preferences.battle_vfx())

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	elapsed += delta
	for i in _bands.size():
		var t := elapsed * (0.14 - i * 0.025)
		_bands[i].position = Vector3(sin(t) * (1.4 + i), cos(t * 0.7) * 0.5 - 0.5, 0)
		_bands[i].rotation.z = sin(t * 0.6) * 0.009
	for i in _heroes.size():
		var t := elapsed * (0.13 + i * 0.03)
		var pose := _hero_poses[i]
		_heroes[i].position = pose.origin + Vector3(sin(t) * 1.2, sin(t * 0.65) * 0.8, 0)
		_heroes[i].basis = (pose.basis.orthonormalized() * Basis.from_euler(Vector3(t * 0.11, t * 0.15, t * 0.08))).scaled_local(pose.basis.get_scale())
	for material in _clouds:
		material.set_shader_parameter("elapsed", elapsed)
	_planet.rotation.y = elapsed * 0.006
