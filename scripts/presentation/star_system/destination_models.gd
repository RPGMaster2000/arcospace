extends RefCounted
# Replace these primitive assemblies later without changing navigation or encounter data.
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Station = preload("res://scripts/presentation/world/station_presentation.gd")
const SiteArt = preload("res://scripts/presentation/star_system/poi_site_models.gd")
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const MotionPreferences = preload("res://scripts/ui/menu_preferences.gd")
const TRADING_OUTPOST_PILOT := "res://third_party/viktor_stations/trading_outpost.tscn"
static func part(parent: Node3D, mesh: Mesh, color: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	node.material_override = material
	parent.add_child(node)
	return node


static func beacon(parent: Node3D, at: Vector3, color: Color, size: float = 0.12) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size*2
	mesh.radial_segments = 8
	mesh.rings = 4
	var lamp := part(parent,mesh,color,at)
	lamp.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.material_override.emission_enabled = true
	lamp.material_override.emission = color

static func ship(profile: Resource, fleet: bool = false, idle_exhaust_beacons := true) -> Node3D:
	var mount := Node3D.new()
	var legacy_beacons := true
	if profile != null:
		# Standard enemies use the same legacy hull as the battlefield; variants provide model_scene.
		var scene: PackedScene = (
			profile.model_scene if profile.model_scene != null
			else preload("res://scenes/ship_3d.tscn")
		)
		var model: Node3D = scene.instantiate()
		var surfaces = model.authored_surface_set()
		legacy_beacons = surfaces == null
		mount.add_child(model)
		model.ready.connect(func():
			if fleet:
				model.set_compact_details(true)
			elif surfaces != null:
				model.apply_surface_set(surfaces)
			if model.has_method("set_hull_color"):
				model.set_hull_color(profile.hull_color.lightened(0.12))
			if model.has_method("set_hull_strength"):
				model.set_hull_strength(profile.hull_capacity)
			model.set_process(false)
			for node in model.find_children("*", "Light3D", true, false):
				node.hide()
			var shield := model.get_node_or_null("Shield")
			if shield != null:
				shield.hide()
			if model.has_method("set_propulsion"):
				model.set_propulsion(Propulsion.Mode.STANDBY if idle_exhaust_beacons else Propulsion.Mode.OFFLINE, 0.045 if idle_exhaust_beacons else 0.0, 0.0, true)
			if fleet:
				var stripped := {}
				for part in model.find_children("*", "MeshInstance3D", true, false):
					part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var material: Material = part.material_override
					# Map hulls use baked materials and steady engine emission.
					# Battle damage and repair passes stay on the battle instances.
					if material != null and material.next_pass != null:
						if not stripped.has(material):
							var simplified := material.duplicate() as Material
							simplified.next_pass = null
							stripped[material] = simplified
						part.material_override = stripped[material]
		)
	else:
		push_warning("Star map: missing ship model; using a primitive placeholder")
		var mesh := PrismMesh.new()
		mesh.size = Vector3(2.5, 0.5, 1)
		part(mount, mesh, Color.SLATE_GRAY)
	if not fleet and legacy_beacons and idle_exhaust_beacons:
		beacon(mount,Vector3(-1.2,0,0.25),Color("5edbff"),0.2)
		beacon(mount,Vector3(-1.2,0,-0.25),Color("5edbff"),0.2)
	return mount


static func ring(parent: Node3D, radius: float, tint: Color, at := Vector3.ZERO) -> MeshInstance3D:
	var mesh = TorusMesh.new()
	mesh.inner_radius = radius*0.88
	mesh.outer_radius = radius
	mesh.rings = 24
	mesh.ring_segments = 8
	return part(parent, mesh, tint, at)

static func build(entry: Dictionary, rng: RandomNumberGenerator, replacement: PackedScene = null,
		revised := true, compact := false) -> Node3D:
	if entry.get("profile") != null:
		var model := ship(entry.profile, entry.get("fleet", false))
		model.set_meta("ship_profile", entry.profile)
		model.scale = Vector3.ONE*0.55
		return model
	if replacement != null:
		return replacement.instantiate()
	var kind: String = entry.get("model_kind", "research_station")
	var key := kind
	# New prototype encounters reuse existing procedural geometry and scene effects.
	key = {"fuel_depot":"trading_outpost","sensor_relay":"research_station","ancient_navigation_array":"spatial_anomaly","raider_cache":"pirate_debris_field"}.get(key,key)
	var color = Color.from_hsv(rng.randf(),0.24,0.55)
	# New visual-only landmarks use their separate cheap map silhouette.
	# Existing scene overrides and legacy presentation remain available.
	if revised and entry.get("starfront_chart", false):
		var optional := Catalogue.optional_model(kind, false)
		if optional != null: return optional
	if revised and (kind in SiteArt.MAP_KINDS or (entry.get("starfront_chart", false) and kind in SiteArt.CHART_KINDS)):
		return SiteArt.build(kind, int(rng.state), false)
	# Only the actual Trading Outpost uses the pilot; fuel-depot aliases stay procedural.
	# Preserve explicit scene overrides and the original cosmetic RNG draw.
	if kind == "trading_outpost" and ResourceLoader.exists(TRADING_OUTPOST_PILOT):
		var authored := load(TRADING_OUTPOST_PILOT) as PackedScene
		if authored != null:
			var pilot := authored.instantiate() as Node3D
			if revised: _decorate_station(pilot, Station.Profile.Form.TRADE, compact, true)
			return pilot
	# The public experiment remains usable before the optional model is uploaded.
	var root = Node3D.new()
	var station_tint: Color = {
		"trading_outpost": Color("467c79"), "research_station": Color("507799"),
		"distress_signal": Color("917370"), "mining_operation": Color("8f765e")
	}.get(key, color)
	if key == "gas_giant":
		var sphere := SphereMesh.new()
		sphere.radius = 1.25
		sphere.height = 2.5
		sphere.radial_segments = 32
		sphere.rings = 16
		var body := part(root,sphere,Color.WHITE)
		body.name = "Surface"
		body.material_override = preload("res://third_party/naejimer_planets/materials/gaseous.tres").duplicate()
		root.set_meta("radius",1.25)
		return root
	if key == "derelict_starship":
		var profile = preload("res://ships/enemy/marauder.tres").duplicate(false)
		profile.hull_color = Color("394047")
		var wreck = ship(profile)
		wreck.rotation = Vector3(0.4,0.8,0.6)
		wreck.scale = Vector3.ONE*0.5
		beacon(root,Vector3(0,0.2,0),Color("b54b37"),0.09)
		root.add_child(wreck)
	if key in ["mining_operation","derelict_starship","pirate_debris_field"]:
		var ore := SiteArt.Assembly.new()
		for i in range(7):
			var mesh = BoxMesh.new()
			mesh.size = Vector3.ONE*rng.randf_range(0.25,0.7)
			var at = Vector3(rng.randf_range(-1.5,1.5),rng.randf_range(-0.4,0.4),rng.randf_range(-1.1,1.1))
			var pose = Vector3(rng.randf(),rng.randf(),rng.randf())*PI
			if revised and key == "mining_operation":
				SiteArt._rock(ore,i,at,mesh.size,pose)
			else:
				var node = part(root,mesh,color,at)
				node.rotation = pose
		if revised and key == "mining_operation": ore.mount(root,"OreField")
		if key != "mining_operation": return root
	if key == "radiation_nebula":
		var quad = QuadMesh.new()
		quad.size = Vector2(3.2,2.0)
		var cloud = part(root,quad,Color.WHITE)
		var material = ShaderMaterial.new()
		material.shader = preload("res://shaders/cosmic_layer.gdshader")
		material.set_shader_parameter("billboard",true)
		material.set_shader_parameter("tint",Color("9876ab"))
		material.set_shader_parameter("opacity",0.55)
		material.set_shader_parameter("variation",rng.randf_range(0,99))
		cloud.material_override = material
		return root
	# The ancient navigation array aliases the previous anomaly geometry.
	if kind == "spatial_anomaly":
		var quad := QuadMesh.new()
		quad.size = Vector2(3.5, 3.5)
		var rift := part(root, quad, Color.WHITE)
		rift.name = "SpatialRift"
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/spatial_anomaly.gdshader")
		material.set_shader_parameter("noise_tex", preload("res://third_party/combat_vfx/qzforge/noise.png"))
		rift.material_override = material
		var sync_motion := func(profile: int): material.set_shader_parameter("motion_rate", 0.0 if profile == 0 else 1.0)
		sync_motion.call(MotionPreferences.ui_motion())
		root.tree_entered.connect(func():
			sync_motion.call(MotionPreferences.ui_motion())
			MotionPreferences.events.ui_motion_changed.connect(sync_motion))
		root.tree_exiting.connect(func(): MotionPreferences.events.ui_motion_changed.disconnect(sync_motion))
		return root
	if key in ["spatial_anomaly","unstable_wormhole"]:
		var core = SphereMesh.new()
		core.radius = 0.7
		core.height = 1.4
		core.radial_segments = 20
		core.rings = 10
		var dark = part(root,core,Color.BLACK)
		dark.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var halo = ring(root,1.25,Color.WHITE)
		if key == "unstable_wormhole": halo.rotation.x = PI*0.5
		else: halo.rotation.z = 0.25
		var material = ShaderMaterial.new()
		material.shader = preload("res://shaders/anomaly_ring.gdshader")
		material.set_shader_parameter("tint",Color("7e9cec") if key == "unstable_wormhole" else Color("c298f1"))
		halo.material_override = material
		return root
	if revised and Station.FORMS.has(kind):
		_decorate_station(root, Station.FORMS[kind], compact)
		return root
	# A hub, service ring, radial docks and small emissive windows; no dynamic lights.
	var hub = CylinderMesh.new()
	hub.top_radius = 0.42
	hub.bottom_radius = 0.65
	hub.height = 1.15
	hub.radial_segments = 12
	part(root,hub,station_tint)
	var station_ring := ring(root,1.3,station_tint.lightened(0.15))
	if key == "distress_signal":
		station_ring.rotation.z = PI / 3.0
		beacon(root, Vector3(0, 0.86, 0), Color("ff8c70"), 0.16)
	if key == "trading_outpost":
		var service_ring = ring(root,0.9,Color("9dc5c9"),Vector3(0,0.7,0))
		service_ring.rotation.x = 0.25
	for i in range(4):
		var angle: float = i*PI*0.5
		var at = Vector3(cos(angle),0,sin(angle))
		var beam = BoxMesh.new()
		beam.size = Vector3(1.35,0.12,0.2)
		var spoke = part(root,beam,station_tint,at*0.75)
		spoke.rotation.y = -angle
		var dock = BoxMesh.new()
		dock.size = Vector3(0.55,0.45,0.7)
		part(root,dock,station_tint.lightened(0.1),at*1.4)
		var window = BoxMesh.new()
		window.size = Vector3(0.25,0.05,0.3)
		var accent = part(root,window,Color("75c8df"),at*1.4+Vector3(0,0.25,0))
		accent.material_override.emission_enabled = true
		var glow: Color = {
			"mining_operation": Color("ffb457"), "research_station": Color("92ddff"),
			"distress_signal": Color("ff8c70")
		}.get(key, Color("75d6bd"))
		accent.material_override.emission = glow
		accent.material_override.albedo_color = glow
		beacon(root,at*1.5+Vector3(0,0.35,0),glow,0.1)
	return root


static func _decorate_station(root: Node3D, form: Station.Profile.Form, compact: bool, fittings := false) -> void:
	var appearance := Station.new()
	appearance.name = "StationPresentation"
	appearance.profile = Station.preset(form)
	appearance.compact = compact
	appearance.fittings_only = fittings
	root.add_child(appearance)
