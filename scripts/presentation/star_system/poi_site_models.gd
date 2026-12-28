extends RefCounted
## Site art only. Map landmarks keep the original anchors and selection radii.
## The dossier may request the richer version; all fittings are visual-only.
const Assembly = preload("res://scripts/presentation/world/industrial_assembly.gd")
const CARGO = preload("res://third_party/kenney_station_details/container-wide.glb")
const PIPE = preload("res://third_party/kenney_station_details/pipe-bend.glb")
const PANEL = preload("res://third_party/kenney_station_details/structure-panel.glb")
const TALL_CARGO = preload("res://third_party/kenney_station_details/container-tall.glb")
const PIPE_STRAIGHT = preload("res://third_party/kenney_station_details/pipe.glb")
const PIPE_END = preload("res://third_party/kenney_station_details/pipe-end.glb")
const WALL = preload("res://third_party/kenney_station_details/wall-detail.glb")
const WINDOW = preload("res://third_party/kenney_station_details/wall-window.glb")
const STATION = preload("res://third_party/viktor_stations/trading_outpost.tscn")
const ROCKS := [
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_1.gltf"),
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_2.gltf"),
	preload("res://third_party/quaternius_valley/glTF/Rock_Medium_3.gltf"),
]
# Source GLTF position bounds; normalize each to the requested local extent
# before embedding it. The raw assets are each more than three units wide.
const ROCK_BOUNDS := [
	AABB(Vector3(-1.727,-0.271,-1.150),Vector3(3.225,2.260,2.989)),
	AABB(Vector3(-1.714,-0.051,-1.159),Vector3(3.049,1.899,2.479)),
	AABB(Vector3(-1.824,-0.316,-0.890),Vector3(3.420,2.316,3.476)),
]
const WRECK = preload("res://assets/spacecraft/stage11/marauder_hull.obj")
const ARMOUR = preload("res://assets/spacecraft/stage11/marauder_armour.obj")
const RECLAIMER = preload("res://assets/spacecraft/stage11/reclaimer_hull.obj")
const ENDEAVOUR = preload("res://assets/spacecraft/stage11/endeavour_hull.obj")
const TERRAIN = preload("res://third_party/quaternius_rovers/hostile_rover.glb")
const NAVAL = preload("res://resources/presentation/materials/naval_base.tres")
# Other map landmarks already have their own distinct station/planet meshes.
const MAP_KINDS := ["fuel_depot", "sensor_relay", "ancient_navigation_array", "raider_cache",
	"pirate_debris_field", "quarantined_colony", "derelict_starship", "radiation_nebula"]
const CHART_KINDS := ["research_station", "mining_operation", "distress_signal", "spatial_anomaly", "unstable_wormhole"]
const HERO_KINDS := ["mining_operation", "research_station", "quarantined_colony",
	"fuel_depot", "sensor_relay", "ancient_navigation_array", "raider_cache",
	"pirate_debris_field", "derelict_starship", "radiation_nebula", "distress_signal",
	"occupied_planet", "gas_giant", "unstable_wormhole", "spatial_anomaly"]

static var _metals: Dictionary = {}
static var _shapes: Dictionary = {}

static func _metal(color: Color, emissive := false) -> StandardMaterial3D:
	var key := [color, emissive]
	if not _metals.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.62
		material.metallic = 0.25
		# StellarLighting duplicates shared structure materials before calibration.
		material.set_meta("shared_structure_material",true)
		if emissive:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.emission_enabled = true
			material.emission = color
			material.emission_energy_multiplier = 0.45
		_metals[key] = material
	return _metals[key]

static func _plating() -> StandardMaterial3D:
	if not _metals.has("industrial_plating"):
		var material := StandardMaterial3D.new()
		material.albedo_texture = preload("res://third_party/ambientcg/metalplates017a/panel_colour.webp")
		material.albedo_color = Color("9da6ac")
		material.normal_enabled = true
		material.normal_texture = preload("res://third_party/ambientcg/metalplates017a/panel_normal.webp")
		material.normal_scale = 0.35
		material.uv1_scale = Vector3(3, 3, 3)
		material.metallic = 0.25
		material.roughness = 0.75
		material.set_meta("shared_structure_material", true)
		_metals["industrial_plating"] = material
	return _metals["industrial_plating"]

static func _cylinder(segments: int) -> CylinderMesh:
	var key := "cyl%d" % segments
	if not _shapes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.5
		mesh.bottom_radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = segments
		mesh.rings = 1
		_shapes[key] = mesh
	return _shapes[key]

static func _sphere(segments: int) -> SphereMesh:
	var key := "sphere%d" % segments
	if not _shapes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		mesh.radial_segments = segments
		mesh.rings = maxi(4, segments / 2)
		_shapes[key] = mesh
	return _shapes[key]

static func _ring(segments: int) -> TorusMesh:
	var key := "ring%d" % segments
	if not _shapes.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.43
		mesh.outer_radius = 0.5
		mesh.rings = segments
		mesh.ring_segments = 6
		_shapes[key] = mesh
	return _shapes[key]

static func _shape(at: Vector3, extent: Vector3, rotation := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rotation).scaled_local(extent), at)

static func _instance(a: Assembly, mesh: Mesh, material: Material, at: Vector3, extent: Vector3, rotation := Vector3.ZERO) -> void:
	a._add(mesh, material, _shape(at, extent, rotation))

static func _tank(a: Assembly, at: Vector3, length: float, diameter: float, tint: Material, band: Material, detail: bool) -> void:
	var turn := Vector3(PI / 2.0, 0, 0)
	_instance(a, _cylinder(16 if detail else 8), tint, at, Vector3(diameter, length, diameter), turn)
	for side in [-1, 1]:
		_instance(a, _sphere(16 if detail else 8), tint, at + Vector3(0, 0, side * length * 0.5), Vector3(diameter, diameter, diameter * 0.5))
		_instance(a, _cylinder(16 if detail else 8), band, at + Vector3(0, 0, side * length * 0.31), Vector3(diameter * 1.06, 0.075, diameter * 1.06), turn)

static func _rock(a: Assembly, index: int, at: Vector3, extent: Vector3, rotation: Vector3) -> void:
	var i := index % ROCKS.size()
	var bounds: AABB = ROCK_BOUNDS[i]
	var pose := _shape(at,extent/bounds.size,rotation)
	pose.origin -= pose.basis * bounds.get_center()
	a.kit(ROCKS[i],pose)

static func _solar(a: Assembly, at: Vector3, extent: Vector3, frame: Material, cells: Material, detail: bool) -> void:
	a.box(at, extent, frame)
	var count := 5 if detail else 2
	for i in count:
		var offset := (float(i) + 0.5) / count - 0.5
		a.box(at + Vector3(extent.x * offset, extent.y * 0.6, 0), Vector3(extent.x / count * 0.91, 0.014, extent.z * 0.88), cells)

static func build(kind: String, seed_value: int, detail: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "PoISite"
	root.set_meta("poi_art_kind", kind)
	root.set_meta("poi_art_detail", detail)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var a := Assembly.new()
	var hull := _metal(Color("8198ab"))
	var dark := _metal(Color("323e4c"))
	var trim := _metal(Color("b69a76"))
	var gold := _metal(Color("ffc173"), true)
	var cyan := _metal(Color("72d8ff"), true)
	var red := _metal(Color("ff785d"), true)
	var cells := _metal(Color("355c91"))
	var segments := 24 if detail else 12
	match kind:
		"radiation_nebula", "unstable_wormhole", "spatial_anomaly":
			_phenomenon(root, kind, seed_value, detail)
			return root
		"ancient_navigation_array":
			# Asymmetric ancient gate: separated relic pillars and an energized core.
			_instance(a, _ring(segments), hull, Vector3.ZERO, Vector3.ONE * 2.45, Vector3(PI/2.0, 0, 0.0))
			var purple := _metal(Color("c2a6ff"), true)
			for i in (8 if detail else 4):
				var angle := TAU * float(i) / float(8 if detail else 4)
				var radial := Vector3(cos(angle), sin(angle), 0)
				var at := radial * 1.28
				a.box(at, Vector3(0.30, 0.55, 0.30), dark, Vector3(0, 0, angle - PI/2.0))
				a.box(at - radial * 0.08 + Vector3(0, 0, 0.17), Vector3(0.09, 0.39, 0.035), purple, Vector3(0, 0, angle - PI/2.0))
				if detail: a.box(at + radial * 0.17, Vector3(0.18, 0.26, 0.19), trim, Vector3(0, 0, angle - PI/2.0))
			_instance(a, _sphere(segments), purple, Vector3.ZERO, Vector3.ONE * 0.31)
			if detail:
				_instance(a, _ring(segments), cyan, Vector3.ZERO, Vector3.ONE * 1.02, Vector3(PI/3, 0.35, 0.45))
		"sensor_relay":
			# Tall antenna spine with dish, crossed solar receivers and navigation beacons.
			_instance(a, _cylinder(segments), dark, Vector3(0,-0.25,0), Vector3(0.55,1.35,0.55))
			_instance(a, _cylinder(segments), hull, Vector3(0,0.47,0), Vector3(0.18,0.62,0.18))
			_instance(a, _sphere(segments), hull, Vector3(0,0.90,0), Vector3(1.48,0.19,1.48))
			_instance(a, _ring(segments), dark, Vector3(0,0.97,0), Vector3.ONE*1.50)
			a.box(Vector3(0,1.12,0),Vector3(0.055,0.31,0.055),trim)
			_instance(a, _sphere(segments), cyan, Vector3(0,1.28,0), Vector3.ONE*0.10)
			for side in [-1, 1]:
				a.box(Vector3(side * 0.65,-0.35,0), Vector3(1.1,0.075,0.10), hull)
				_solar(a,Vector3(side*1.12,-0.35,0),Vector3(0.9,0.055,0.62),dark,cells,detail)
				if detail:
					a.kit(PANEL,_shape(Vector3(side*0.26,-0.18,0.28),Vector3(0.30,0.40,0.30)),trim)
					a.kit(PIPE,_shape(Vector3(side*0.25,-0.40,-0.22),Vector3.ONE*0.20),dark)
		"fuel_depot", "gas_giant":
			var gas := kind == "gas_giant"
			var bank := 3 if detail else 2
			for i in bank:
				var at := Vector3((float(i) - (bank - 1) * 0.5)*0.66, 0.12, 0)
				_tank(a, at, 1.62, 0.52, hull, trim, detail)
			a.box(Vector3(0,-0.21,0), Vector3(2.15,0.22,0.63), dark)
			_instance(a, _cylinder(segments), hull, Vector3(0,-0.42,0),Vector3(0.62,0.25,0.62))
			for side in [-1,1]:
				a.box(Vector3(side*1.0,0.41,0.2),Vector3(0.29,0.065,0.48),gold)
				if detail: a.kit(PIPE,_shape(Vector3(side*0.66,0.34,0.7),Vector3.ONE*0.55),trim)
			if detail:
				# Maintenance spine, pipe manifold and a small docking collar give
				# the tank bank an industrial scale without extra lights.
				a.box(Vector3(0,0.44,0), Vector3(1.90,0.09,0.13), dark)
				for i in 3:
					a.kit(PIPE_STRAIGHT,_shape(Vector3((i-1)*0.66,0.33,0.36),Vector3.ONE*0.38,Vector3(PI/2,0,0)),trim)
					a.kit(PIPE_END,_shape(Vector3((i-1)*0.66,-0.48,-0.42),Vector3.ONE*0.35),dark)
				for i in 5:
					a.box(Vector3((i - 2) * 0.34,0.50,0), Vector3(0.06,0.10,0.18), trim)
				a.box(Vector3(0,-0.25,0.76), Vector3(0.18,0.18,1.05), hull)
				_instance(a, _ring(segments), dark, Vector3(0,-0.25,1.25), Vector3.ONE * 0.42, Vector3(PI/2.0,0,0))
				for side in [-1,1]:
					a.kit(CARGO, _shape(Vector3(side * 0.73,-0.38,0.60), Vector3.ONE * 0.32), dark)
			if gas:
				root.set_meta("dossier_site","harvester")
				_instance(a, _cylinder(segments), dark,Vector3(0,-0.92,0),Vector3(0.48,0.92,0.48))
				_instance(a, _ring(segments), cyan,Vector3(0,-1.34,0),Vector3.ONE*0.80)
				for i in 3:
					_instance(a,_cylinder(segments),hull,Vector3(0,-0.5-i*0.25,0),Vector3(0.58,0.07,0.58))
		"research_station":
			if detail:
				# The textured, licensed station hull replaces the featureless
				# hero block. Its solar wings remain a separate silhouette.
				a.kit(STATION,_shape(Vector3(0,0.02,0),Vector3.ONE*0.43))
			else:
				a.box(Vector3.ZERO, Vector3(0.82,0.52,1.9), hull)
			if not detail:
				a.box(Vector3(0,0.38,-0.18), Vector3(0.66,0.27,0.83), dark)
			_instance(a,_sphere(segments),hull if detail else cyan,Vector3(0,0.32,-0.12),Vector3(0.36,0.22,0.44))
			for side in [-1,1]:
				a.box(Vector3(side*0.70,0,0.10),Vector3(0.82,0.14,0.18),trim)
				_solar(a,Vector3(side*1.14,0.03,0.10),Vector3(0.76,0.085,1.22),dark,cells,detail)
				if detail:
					a.kit(CARGO,_shape(Vector3(side*0.47,0.26,0.59),Vector3.ONE*0.65),hull)
					a.kit(PANEL,_shape(Vector3(side*0.39,-0.18,-0.63),Vector3(0.35,0.25,0.42),Vector3(0,side*0.3,0)),dark)
				for i in range(4 if detail else 2):
					a.box(Vector3(side*0.415,0.11,0.2+i*0.12),Vector3(0.024,0.11,0.07),cyan)
		"mining_operation":
			# Minehead attached to an actual imported asteroid, with conveyors and cargo.
			_rock(a,0,Vector3(-0.74,-0.08,-0.15),Vector3(1.62,1.28,1.28),Vector3(0.3,0.6,0.0))
			a.box(Vector3(0.3,0.05,0.1),Vector3(1.45,0.26,0.6),dark,Vector3(0,0,0.1))
			a.box(Vector3(0.57,0.42,0.08),Vector3(0.62,0.62,0.63),_plating() if detail else trim)
			a.box(Vector3(0.57,0.75,0.08),Vector3(0.44,0.10,0.53),hull)
			for side in [-1,1]:
				a.box(Vector3(0.49,0.38,side*0.32),Vector3(0.39,0.085,0.035),gold)
			if detail:
				a.kit(PANEL,_shape(Vector3(-0.15,0.31,0.45),Vector3(0.50,0.25,0.50)),dark)
				a.kit(PIPE,_shape(Vector3(0.62,0.35,-0.33),Vector3.ONE*0.30),trim)
				for i in 3:
					a.kit(CARGO,_shape(Vector3(1.03,-0.04,-0.44+i*0.39),Vector3.ONE*0.66),hull)
				for i in 4:
					_rock(a,i+1,Vector3(-0.78+0.38*i,-0.5,0.73),Vector3.ONE*rng.randf_range(0.17,0.35),Vector3(rng.randf(),rng.randf(),rng.randf()))
		"quarantined_colony", "raider_cache", "occupied_planet":
			var hostile := kind != "quarantined_colony"
			var occupation := kind == "occupied_planet"
			root.set_meta("dossier_site","occupation" if occupation else ("cache" if hostile else "colony"))
			var lamp := red if hostile else gold
			# An isolated installation, rather than a recolored whole planet.
			_rock(a,1,Vector3(0,-0.48,0),Vector3(2.05,0.78,1.90),Vector3(0.0,0.50,0.0))
			a.box(Vector3(0,-0.10,0),Vector3(2.25,0.20,1.76),dark)
			for side in [-1,1]:
				a.box(Vector3(side*0.62,0.20,-0.34),Vector3(0.56,0.52,0.88),_plating() if detail else (hull if hostile else trim))
				a.box(Vector3(side*0.62,0.48,-0.34),Vector3(0.65,0.095,0.95),dark)
				a.box(Vector3(side*0.62,0.23,0.11),Vector3(0.43,0.12,0.02),lamp)
				if hostile:
					a.box(Vector3(side*1.0,0.06,0.0),Vector3(0.16,0.35,1.58),dark)
					a.box(Vector3(side*0.88,0.20,0.64),Vector3(0.33,0.42,0.33),trim)
				if detail:
					a.kit(CARGO,_shape(Vector3(side*0.72,0.02,0.47),Vector3.ONE*0.55),hull)
					a.kit(WINDOW,_shape(Vector3(side*0.62,0.0,0.115),Vector3(0.48,0.42,0.20)),dark)
					a.kit(WALL,_shape(Vector3(side*0.62,0.46,-0.24),Vector3(0.50,0.30,0.50)),trim)
					a.kit(TALL_CARGO,_shape(Vector3(side*0.97,-0.06,0.50),Vector3.ONE*0.28),dark)
			a.box(Vector3(0,0.22,-0.57),Vector3(0.10,0.62,0.10),hull)
			_instance(a,_sphere(segments),lamp,Vector3(0,0.60,-0.57),Vector3.ONE*0.13)
			if occupation:
				a.kit(TERRAIN,_shape(Vector3(0,0.045,0.58),Vector3.ONE*0.22,Vector3(0,PI*0.5,0)))
			else:
				_instance(a,_ring(segments),lamp,Vector3(0,0.02,0.48),Vector3.ONE*0.63)
		"pirate_debris_field", "derelict_starship":
			var ship_at := Vector3(-0.21,0.06,-0.10)
			var wreck_finish := NAVAL.duplicate() as StandardMaterial3D
			wreck_finish.albedo_color = Color("7c7b80")
			_instance(a,WRECK,wreck_finish,ship_at,Vector3.ONE*0.91,Vector3(0.18,0.28,-0.12))
			if detail: _instance(a,ARMOUR,wreck_finish,ship_at,Vector3.ONE*0.91,Vector3(0.18,0.28,-0.12))
			for i in (12 if detail else 4):
				var angle := TAU * float(i) / float(12 if detail else 4) + rng.randf_range(-0.2,0.2)
				var at := Vector3(cos(angle)*1.5,rng.randf_range(-0.35,0.35),sin(angle)*0.66)
				var extent := Vector3(rng.randf_range(0.13,0.35),0.075,rng.randf_range(0.12,0.28))
				a.box(at,extent,dark if i%2 else trim,Vector3(rng.randf(),rng.randf(),rng.randf()))
			if detail and kind == "pirate_debris_field":
				_instance(a,RECLAIMER,wreck_finish,Vector3(0.83,-0.31,0.62),Vector3.ONE*0.45,Vector3(0.35,-0.7,0.56))
			_instance(a,_sphere(segments),red,Vector3(0.41,0.26,0.09),Vector3.ONE*0.09)
		"distress_signal":
			# Damaged lifeboat with a conspicuous rescue transmission mast.
			_tank(a,Vector3(0,0.0,0),1.48,0.8,hull,trim,detail)
			a.box(Vector3(0,0.40,0),Vector3(0.52,0.11,0.63),dark)
			a.box(Vector3(0,0.47,0.28),Vector3(0.32,0.05,0.26),red)
			for side in [-1,1]:
				a.box(Vector3(side*0.57,-0.14,-0.20),Vector3(0.46,0.12,0.98),dark,Vector3(0,0,side*0.19))
				_instance(a,_cylinder(segments),trim,Vector3(side*0.55,-0.04,0.48),Vector3(0.27,0.33,0.27),Vector3(PI/2,0,0))
			a.box(Vector3(0,0.65,-0.24),Vector3(0.05,0.37,0.05),hull)
			_instance(a,_sphere(segments),red,Vector3(0,0.86,-0.24),Vector3.ONE*0.11)
		_:
			a.box(Vector3.ZERO,Vector3.ONE,hull)
	a.mount(root,"SiteAssembly")
	if detail and kind in ["fuel_depot","gas_giant","mining_operation","research_station","sensor_relay"]:
		var traffic := Assembly.new()
		_instance(traffic,ENDEAVOUR,hull,Vector3(1.75,0.38,0.18),Vector3.ONE*0.14,Vector3(0,PI*0.5,0))
		_instance(traffic,_sphere(8),cyan,Vector3(1.75,0.38,0.34),Vector3.ONE*0.045)
		traffic.mount(root,"OrbitTraffic")
	if detail and kind in ["quarantined_colony","distress_signal","occupied_planet","derelict_starship","pirate_debris_field","raider_cache"]:
		var beacon := Assembly.new()
		var at := Vector3(0,0.63,-0.57)
		if kind == "distress_signal": at = Vector3(0,0.86,-0.24)
		elif kind in ["derelict_starship","pirate_debris_field"]: at = Vector3(0.41,0.26,0.09)
		_instance(beacon,_sphere(8),red,at,Vector3.ONE*0.10)
		beacon.mount(root,"SignalBeacon")
	return root

static func _phenomenon(root: Node3D, kind: String, seed_value: int, detail: bool) -> void:
	var cloud := MeshInstance3D.new()
	cloud.name = "Phenomenon"
	var plane := QuadMesh.new()
	plane.size = (Vector2(4.0,3.0) if detail else Vector2(2.2,1.45)) if kind == "radiation_nebula" else Vector2(3.2,3.2)
	cloud.mesh = plane
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/poi_phenomenon.gdshader")
	material.set_shader_parameter("cloud_texture",preload("res://assets/background/starfront_clouds/amethyst-veil.webp"))
	material.set_shader_parameter("noise_texture",preload("res://third_party/combat_vfx/qzforge/noise.png"))
	material.set_shader_parameter("variant",0 if kind == "radiation_nebula" else (1 if kind == "unstable_wormhole" else 2))
	material.set_shader_parameter("detail",1.0 if detail else 0.0)
	material.set_shader_parameter("seed_offset", float(posmod(seed_value,97))*0.013)
	cloud.material_override = material
	root.add_child(cloud)
	# No child process or live light on the map. The hero controller updates
	# its own presentation clock only while visible.
	root.set_meta("phenomenon_material",material)

static func pose(root: Node3D, seconds: float) -> void:
	var traffic := root.get_node_or_null("OrbitTraffic") as Node3D
	if traffic != null: traffic.rotation.y = seconds*0.23
	var beacon := root.get_node_or_null("SignalBeacon") as Node3D
	if beacon != null: beacon.visible = fmod(seconds,3.5) < 0.85
	if root.has_meta("phenomenon_material"):
		var material: ShaderMaterial = root.get_meta("phenomenon_material")
		material.set_shader_parameter("phase",seconds)
