extends RefCounted
const Licensed = preload("res://scripts/presentation/star_system/licensed_planets.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Lighting = preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const Data = preload("res://scripts/presentation/star_system/visual_system.gd")
const StarfrontArt = preload("res://resources/presentation/starfront_art_profile.tres")
const STARFRONT_EXPOSURE := 1.06
const ART_PALETTES := [Color("56aabf"), Color("cda171"), Color("8c7fb5"), Color("a6b0bd")]
const PRESETS = {
	"rocky": preload("res://third_party/naejimer_planets/materials/no_atmosphere.tres"),
	"barren": preload("res://third_party/naejimer_planets/materials/no_atmosphere.tres"),
	"terrestrial": preload("res://third_party/naejimer_planets/materials/terrestrial.tres"),
	"desert": preload("res://third_party/naejimer_planets/materials/sand.tres"),
	"frozen": preload("res://third_party/naejimer_planets/materials/ice.tres"),
	"volcanic": preload("res://third_party/naejimer_planets/materials/lava.tres"),
	"gas_giant": preload("res://third_party/naejimer_planets/materials/gaseous.tres")}

static var _noise_cache: Dictionary = {}

static func detailed_noise(source: NoiseTexture2D, resolution: int) -> NoiseTexture2D:
	if resolution == source.width: return source
	var key := "%s:%d" % [source.resource_path, resolution]
	if not _noise_cache.has(key):
		var copy := source.duplicate() as NoiseTexture2D
		copy.width = resolution
		copy.height = resolution
		copy.generate_mipmaps = true
		_noise_cache[key] = copy
	return _noise_cache[key]

const MINERAL_TINTS := {"rocky": Color("c49c7a"), "barren": Color("95a7bf")}
const ATMOSPHERE_TINTS := {
	"terrestrial": Color("67bcff"), "frozen": Color("8ed8eb"),
	"desert": Color("e6ad76"), "volcanic": Color("ce7957"), "gas_giant": Color("e8bb91")
}
# Mineral/atmospheric families remain recognizable even when two occupied
# worlds share a tactical environment. These are map-only material tints.
const WORLD_TINTS := {
	"rocky": [Color("ba8d68"), Color("a0b7bc"), Color("b99a86")],
	"barren": [Color("858ca7"), Color("b8aa8a"), Color("8e948c")],
	"desert": [Color("e8b66d"), Color("be7051"), Color("e4d6a1")],
	"frozen": [Color("a7ddeb"), Color("c4b8e3"), Color("e8ebf3")],
	"volcanic": [Color("e07946"), Color("b69a67"), Color("a87a71")],
	"gas_giant": [Color("dfb179"), Color("7ab8ce"), Color("b69abb")],
	"terrestrial": [Color("72aa77"), Color("b1ad6c"), Color("69a6a6")]
}


## Exposure applies to existing map planet material instances, not battle or sky.
static func set_map_exposure(root: Node3D, gain: float = STARFRONT_EXPOSURE) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var material := node.material_override as ShaderMaterial
		if material != null and material.shader != null and material.shader.resource_path in Lighting.SHADERS:
			material.set_shader_parameter("planet_exposure", gain)


static func sphere(radius: float) -> SphereMesh:
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius*2
	mesh.radial_segments = 32
	mesh.rings = 16
	return mesh

static func build(data: Dictionary, settings: Resource, starfront_art := false) -> Node3D:
	var root = Node3D.new()
	root.name = "Planet%d" % data.index
	root.scale = Vector3.ONE*1.5
	root.set_meta("radius", data.radius*1.5)
	var body = Models.part(root, sphere(data.radius), Color.WHITE)
	body.name = "Surface"
	body.rotation.y = data.rotation
	var flatten_y := 0.87 if data.has("starfront_variant") and data.type == "gas_giant" else 1.0
	body.scale.y = flatten_y
	var skin: String = data.get("licensed_skin", "")
	var detailed: bool = data.get("licensed_detail", false)
	if settings.imported_planets and not skin.is_empty():
		var licensed := Licensed.surface(data.type, skin, detailed)
		if licensed != null:
			root.set_meta("licensed_skin", skin)
			if detailed:
				flatten_y = clampf(float(data.get("licensed_flatten", flatten_y)), 0.8, 1.0)
				body.scale.y = flatten_y
			Lighting.shader(licensed, settings)
			body.material_override = licensed
			if detailed:
				body.mesh.radial_segments = 96
				body.mesh.rings = 48
			if settings.clouds_enabled:
				var cloud_material := Licensed.clouds(skin, detailed)
				if cloud_material != null:
					var layer := Models.part(body, sphere(data.radius * 1.012), Color.WHITE)
					layer.name = "LicensedClouds"
					if detailed:
						layer.mesh.radial_segments = 72
						layer.mesh.rings = 36
					Lighting.shader(cloud_material, settings)
					layer.material_override = cloud_material
			add_atmosphere(root, data.radius, data.type, settings, flatten_y, Licensed.AIR_TINTS.get(skin, Color.TRANSPARENT))
			return root
	var material: ShaderMaterial
	if settings.imported_planets:
		material = PRESETS[data.type].duplicate()
		if settings.enhanced_planet_detail:
			var source := material.get_shader_parameter("noise") as NoiseTexture2D
			if source != null:
				material.set_shader_parameter("noise", detailed_noise(source, settings.planet_noise_resolution))
			material.set_shader_parameter("surface_detail", 0.24)
			material.set_shader_parameter("palette_blend", 0.012)
		material.set_shader_parameter("minimum_roughness",0.72 if data.type == "gas_giant" else 0.55)
		material.set_shader_parameter("specular_strength",0.18 if data.type == "gas_giant" else 0.26)
		material.set_shader_parameter("rim_fill", 0.17 if settings.refined_world else 0.12)
		if settings.enhanced_planet_detail and data.type == "terrestrial":
			material.set_shader_parameter("minimum_roughness", 0.16)
			material.set_shader_parameter("specular_strength", 0.48)
			material.set_shader_parameter("color_1", Color("174d91"))
			material.set_shader_parameter("color_3", Color("638d52"))
			material.set_shader_parameter("color_4", Color("355e39"))
		if settings.enhanced_planet_detail and data.get("alien", false):
			material.set_shader_parameter("color_1", Color("146e78"))
			material.set_shader_parameter("color_2", Color("a0e3c9"))
			material.set_shader_parameter("color_3", Color("9765ae"))
			material.set_shader_parameter("color_4", Color("533c78"))
		var rng = Data.random_for(data.material_seed, 0, "material")
		var pattern_range: Vector2 = StarfrontArt.noise_scale_range if starfront_art else Vector2(0.8, 2.3)
		material.set_shader_parameter("noise_scale", rng.randf_range(pattern_range.x, pattern_range.y) / data.radius)
		material.set_shader_parameter("noise_offset", Vector3(rng.randf()*20, rng.randf()*20, rng.randf()*20))
		# Expand cosmetic freedom without replacing the planet's material family.
		var hue_span: float = StarfrontArt.planetary_hue_span if starfront_art else 0.025
		if starfront_art and data.type == "terrestrial": hue_span *= 0.45
		var value_range: Vector2 = StarfrontArt.brightness_range if starfront_art else Vector2(0.85, 1.08)
		var hue: float = rng.randf_range(-hue_span, hue_span)
		var brightness: float = rng.randf_range(value_range.x, value_range.y)
		var ink: Color = ART_PALETTES[rng.randi_range(0, ART_PALETTES.size() - 1)] if starfront_art else Color.WHITE
		for index in range(1,6):
			var key: String = "color_%d" % index
			var color: Color = material.get_shader_parameter(key)
			if MINERAL_TINTS.has(data.type):
				color = color.lerp(MINERAL_TINTS[data.type] * Color(color.v, color.v, color.v, 1.0), 0.45)
			if starfront_art and data.type != "terrestrial":
				var accent := Color.from_hsv(ink.h, ink.s * color.s, color.v)
				color = color.lerp(accent, StarfrontArt.planetary_palette_mix)
			var value := clampf((color.v - 0.5) * 1.08 + 0.5, 0.0, 1.0)
			material.set_shader_parameter(key, Color.from_hsv(
				fposmod(color.h + hue, 1.0), minf(color.s * 1.03, 1.0), minf(value * brightness, 1.0)))
		if data.has("starfront_variant"):
			var variant: int = int(data.starfront_variant) % 3
			var palette: Array = WORLD_TINTS[data.type]
			var tint: Color = palette[variant]
			# Larger-scale land masses, alternating fine/coarse mineral patterns,
			# and unmistakable banded gas giants read at normal overview zoom.
			var pattern: float = [0.85, 1.65, 1.2][variant]
			if data.type == "gas_giant": pattern = [1.65, 2.4, 1.15][variant]
			material.set_shader_parameter("noise_scale", pattern / float(data.radius))
			for index in range(1, 6):
				if data.type == "terrestrial" and index not in [3, 4]: continue
				if data.type == "volcanic" and index == 1: continue
				var key := "color_%d" % index
				var color: Color = material.get_shader_parameter(key)
				var mineral := Color.from_hsv(tint.h, tint.s, color.v)
				material.set_shader_parameter(key, color.lerp(mineral, 0.55 if variant == 0 else 0.75))
			# Retain a modest surface contribution on the night side at map size.
			if data.index != 0: material.set_shader_parameter("emit", 0.26)
			if data.type == "volcanic":
				material.set_shader_parameter("color_1_treshold", 0.38)
				material.set_shader_parameter("color_2_treshold", 0.46)
				material.set_shader_parameter("color_3_treshold", 0.56)
	else:
		material = ShaderMaterial.new()
		material.shader = preload("res://shaders/planet_surface.gdshader")
		material.set_shader_parameter("land_color", Color.from_hsv(fposmod(data.material_seed*0.001,1), 0.35, 0.65))
	Lighting.shader(material,settings)
	body.material_override = material
	if settings.imported_planets and settings.clouds_enabled and data.type in ["terrestrial", "frozen"]:
		var cloud = Models.part(body, sphere(data.radius*1.015), Color.WHITE)
		var clouds = ShaderMaterial.new()
		clouds.shader = preload("res://third_party/naejimer_planets/shaders/clouds.gdshader")
		clouds.set_shader_parameter("noise_texture", material.get_shader_parameter("noise"))
		clouds.set_shader_parameter("brightness", 0.65)
		clouds.set_shader_parameter("threshold", 1.08 if settings.enhanced_planet_detail else 1.3)
		if settings.enhanced_planet_detail:
			clouds.set_shader_parameter("soft_edges", 0.16)
			clouds.set_shader_parameter("brightness", 0.95)
			clouds.set_shader_parameter("speed", 0.012)
		if data.has("starfront_variant"):
			var variant: int = int(data.starfront_variant) % 3
			clouds.set_shader_parameter("threshold", [1.19, 0.96, 1.35][variant])
			clouds.set_shader_parameter("soft_edges", 0.18)
			cloud.rotation.z = float(variant) * 0.32
		Lighting.shader(clouds,settings)
		cloud.material_override = clouds
	if settings.imported_planets:
		add_atmosphere(root, data.radius, data.type, settings, flatten_y)
	return root


static func add_atmosphere(root: Node3D, radius: float, kind: String, settings: Resource, flatten_y := 1.0, tint := Color.TRANSPARENT) -> void:
	if not settings.atmospheres_enabled or not ATMOSPHERE_TINTS.has(kind): return
	var air = Models.part(root, sphere(radius * (1.022 if settings.refined_world else 1.035)), Color.WHITE)
	air.scale.y = flatten_y
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = preload("res://third_party/naejimer_planets/shaders/atmosphere.gdshader")
	var dense_air := kind in ["terrestrial", "frozen", "gas_giant"]
	atmosphere.set_shader_parameter("color_2", ATMOSPHERE_TINTS[kind] if tint.a == 0.0 else tint)
	atmosphere.set_shader_parameter("alpha", 0.20 if dense_air else 0.095)
	atmosphere.set_shader_parameter("intensity", 1.55 if dense_air else 0.9)
	if settings.enhanced_planet_detail:
		atmosphere.set_shader_parameter("alpha", 0.32 if dense_air else 0.14)
		atmosphere.set_shader_parameter("intensity", 2.2 if dense_air else 1.25)
	var falloff := 4.7 if kind == "gas_giant" else 5.6
	atmosphere.set_shader_parameter("amount", falloff * (1.15 if settings.refined_world else 1.0))
	atmosphere.set_shader_parameter("emit", true)
	Lighting.shader(atmosphere, settings)
	air.material_override = atmosphere


static func orbit(data: Dictionary, settings: Resource) -> MeshInstance3D:
	# A camera-facing ribbon on the exact 3D orbit, extruded in screen pixels.
	var mesh = ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var segments: int = clampi(settings.orbit_segments, 32, 128)
	for i in range(segments+1):
		var angle: float = TAU*i/segments
		var at: Vector3 = Data.orbit_point(data, angle)
		var direction: Vector3 = (Data.orbit_point(data, angle+0.001)-at).normalized()
		# NORMAL carries the path tangent; UV.x selects the side of the ribbon.
		mesh.surface_set_normal(direction)
		mesh.surface_set_uv(Vector2(0,0))
		mesh.surface_add_vertex(at)
		mesh.surface_set_uv(Vector2(1,0))
		mesh.surface_add_vertex(at)
	mesh.surface_end()
	var node = MeshInstance3D.new()
	node.name = "Orbit%d" % data.get("index",0)
	node.mesh = mesh
	var material = ShaderMaterial.new()
	material.shader = preload("res://shaders/orbit_line.gdshader")
	material.set_shader_parameter("line_color",settings.orbit_color)
	material.set_shader_parameter("line_width",settings.orbit_line_width)
	material.render_priority = -10
	node.extra_cull_margin = 1.0
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
