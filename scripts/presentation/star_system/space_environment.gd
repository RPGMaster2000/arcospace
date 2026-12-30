extends Node3D
# One camera-relative sky in the existing viewport; no independent update loop.
const Cutouts = preload("res://scripts/presentation/star_system/celestial_cutouts.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Accents = preload("res://scripts/presentation/star_system/atmospheric_accents.gd")
var sky: MeshInstance3D
var layers: Array[MeshInstance3D] = []
var dust: Array[MultiMeshInstance3D] = []
var origin := Vector3.ZERO
var dust_basis := Basis.IDENTITY
var settings: Resource
var atmospheric_accent: MeshInstance3D
const StarfrontArt = preload("res://resources/presentation/starfront_art_profile.tres")
# Choose a single CC0 tile; the existing sky draw samples it directly.
const NEBULA_TILES = [
	preload("res://third_party/screaming_brain_space/blue-2.png"),
	preload("res://third_party/screaming_brain_space/purple-6.png"),
	preload("res://third_party/screaming_brain_space/green-6.png"),
]
const PAINTED_BANK_TILT := 6.5
var classic_space := false
var _art: Resource
var _art_seed := 0
var ambient_palette := Color.WHITE
var body_fill := Vector3.ONE
var painted_bank_id := -1
var _cutout_group: Node3D
var _cutout_mode := false

static func dust_position(rng: RandomNumberGenerator, near_depth: float, depth_span: float) -> Vector3:
	return Vector3(rng.randf_range(-12, 12), rng.randf_range(-6, 6), -rng.randf_range(near_depth, near_depth + depth_span))


func configure(camera: Camera3D, calibration: Resource, rng: RandomNumberGenerator, dust_rng: RandomNumberGenerator = null, atmosphere_strength: float = 1.0, variation: Dictionary = {}, defense_grade: bool = false, system_name: String = "", painted_clouds: bool = false) -> void:
	settings = calibration
	classic_space = defense_grade
	_art = StarfrontArt if defense_grade else null
	_art_seed = rng.seed
	origin = camera.position
	dust_basis = camera.basis
	var backdrop := QuadMesh.new()
	backdrop.size = Vector2(2, 2)
	sky = Models.part(self, backdrop, Color.WHITE)
	var space = ShaderMaterial.new()
	space.shader = preload("res://shaders/map_sky.gdshader")
	# The far-depth sky must draw before every transparent celestial object.
	space.render_priority = -128
	space.set_shader_parameter("reference_origin",origin)
	# Rotate sampling directions back by the fixed authored camera pitch,
	# keeping the approved painted banks and star distribution aligned.
	if painted_clouds and camera.has_method("sky_compensation"):
		space.set_shader_parameter("sky_world_to_art", camera.sky_compensation(settings))
	space.set_shader_parameter("parallax",settings.starfield_parallax)
	for entry in [
		["space_color", _art.space_color if _art else settings.space_color],
		["cloud_color", _art.cloud_color if _art else settings.nebula_color],
		["accent_color", _art.accent_color if _art else settings.nebula_accent]
	]:
		var ink: Color = entry[1]
		space.set_shader_parameter(entry[0], Vector3(ink.r, ink.g, ink.b))
	space.set_shader_parameter("classic_space", classic_space)
	space.set_shader_parameter("star_density", _art.star_density if _art else settings.star_density)
	space.set_shader_parameter("star_resolution", _art.star_resolution if _art else 220.0)
	space.set_shader_parameter("fine_stars", _art != null)
	space.set_shader_parameter("star_brightness", _art.star_brightness if _art else settings.star_brightness)
	space.set_shader_parameter("star_jitter",0.9)
	space.set_shader_parameter("star_size", _art.star_size if _art else 1.0)
	space.set_shader_parameter("variation_seed",rng.randf_range(1,99))
	space.set_shader_parameter("cloud_intensity", (_art.cloud_intensity if _art else 0.15) * settings.background_strength * atmosphere_strength)
	if _art: _configure_nebula_bank(space, system_name, painted_clouds)
	sky.material_override = space
	sky.extra_cull_margin = 1000.0
	var sparse: bool = rng.randf()<0.3
	var authored_layers: Array = settings.background_layers if variation.is_empty() else []
	# A photo patch takes the secondary slot on legacy Starfront skies.
	if _art and _art.add_quiet_sky_panorama and _art.panorama_opacity > 0.0:
		authored_layers = authored_layers.slice(0, 1)
	for specification in authored_layers:
		if specification == null: continue
		var quad = QuadMesh.new()
		quad.size = specification.apparent_size
		var node = Models.part(self,quad,Color.WHITE)
		var material = ShaderMaterial.new()
		material.shader = preload("res://shaders/cosmic_layer.gdshader")
		material.set_shader_parameter("use_texture",specification.texture != null)
		if specification.texture != null: material.set_shader_parameter("source_texture",specification.texture)
		material.set_shader_parameter("classic_space", classic_space)
		material.set_shader_parameter("galaxy",specification.kind == 1)
		material.set_shader_parameter("tint",specification.tint)
		var opacity: float = specification.opacity * settings.background_strength * atmosphere_strength * (0.15 if sparse else 1.0)
		material.set_shader_parameter("opacity", minf(0.75, opacity * 1.55) if classic_space else opacity)
		material.set_shader_parameter("rotation",deg_to_rad(specification.rotation_degrees))
		material.set_shader_parameter("variation",rng.randf_range(0,TAU))
		node.material_override = material
		var yaw: float = deg_to_rad(specification.angular_position.x+rng.randf_range(-25,25))
		var pitch: float = deg_to_rad(specification.angular_position.y+rng.randf_range(-12,12))
		material.set_shader_parameter("camera_relative",true)
		material.set_shader_parameter("foreground_protection",specification.foreground_protection)
		material.set_shader_parameter("sky_direction",Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch)))
		material.set_shader_parameter("reference_origin",origin)
		material.set_shader_parameter("sky_parallax",specification.parallax)
		material.render_priority = -100+layers.size()
		node.extra_cull_margin = 1000.0
		layers.append(node)
	for specification in variation.get("background", []):
		_add_generated_layer(specification, atmosphere_strength)
	if dust_rng == null: dust_rng = rng
	if settings.stardust_enabled:
		for level in range(2):
			var mesh = QuadMesh.new()
			# Soft white points, with finite pixel footprints at both depth layers.
			mesh.size = Vector2.ONE * ((0.045 if level == 0 else 0.055) * _art.dust_size if _art else (0.035 if level == 0 else 0.045))
			var material = ShaderMaterial.new()
			material.shader = preload("res://shaders/stardust.gdshader")
			material.set_shader_parameter("opacity",(_art.dust_opacity * (1.0 if level == 0 else 0.75)) if _art else settings.stardust_opacity)
			material.set_shader_parameter("reference_origin",origin)
			material.set_shader_parameter("reference_basis",dust_basis)
			material.set_shader_parameter("parallax",settings.stardust_parallax*(1.0 if level==0 else 0.5))
			var near_depth := 5.0 + level * 5.0
			var depth_span := 28.0 + level * 8.0 if _art else 4.0
			material.set_shader_parameter("near_depth", near_depth)
			material.set_shader_parameter("depth_span", depth_span)
			mesh.material = material
			var node = MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.mesh = mesh
			node.multimesh.instance_count = clampi(settings.stardust_density,0,160)/2
			for i in range(node.multimesh.instance_count):
				var at := dust_position(dust_rng, near_depth, depth_span)
				node.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
			# Shader positioning bypasses CPU transforms; do not cull against the origin.
			node.extra_cull_margin = 1000.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			dust.append(node)
	if _art:
		Preferences.events.celestial_cutouts_changed.connect(_refresh_cutouts)
		_refresh_cutouts(Preferences.celestial_cutouts())
		var grade := get_node_or_null("/root/CinematicGrade")
		if grade != null:
			grade.changed.connect(_refresh_grade)
			_refresh_grade(grade.sky_parameters())
	set_active(true)

func _configure_nebula_bank(space: ShaderMaterial, system_name: String, painted_clouds: bool) -> void:
	var nebula_rng := RandomNumberGenerator.new()
	nebula_rng.seed = _art_seed ^ 0x37A5
	var index: int = _art.legacy_bank_index(system_name, nebula_rng)
	var painted_index: int = _art.painted_bank_index(index, _art_seed, system_name) if painted_clouds else index
	var palette: Array = _art.painted_palette(painted_index) if painted_clouds else _art.system_palette(index)
	var shadow: Color = _art.cloud_color.lerp(palette[0], 0.70)
	var highlight: Color = palette[1]
	# Muted scene fill borrows the main hue, never the distant cloud.
	ambient_palette = Color("b8c6df").lerp(highlight, 0.34)
	var dominant := Vector3(highlight.r, highlight.g, highlight.b) / maxf(highlight.v, 0.001)
	body_fill = Vector3(0.60, 0.62, 0.67).lerp(dominant, 0.52)
	space.set_shader_parameter("starfront_atmosphere", true)
	space.set_shader_parameter("clean_nebula_texture", NEBULA_TILES[0])
	space.set_shader_parameter("atmosphere_hue_limit", _art.PAINTED_HUE_LIMITS[painted_index])
	var distant: Vector3 = [Vector3(0.061, 0.034, 0.082), Vector3(0.020, 0.055, 0.071),
		Vector3(0.046, 0.031, 0.078)][index]
	space.set_shader_parameter("distant_cloud_tint", distant * (0.66 if posmod(_art_seed, 3) == 1 else 0.30))
	space.set_shader_parameter("cloud_color", Vector3(shadow.r, shadow.g, shadow.b))
	space.set_shader_parameter("nebula_highlight_tint", Vector3(highlight.r, highlight.g, highlight.b))
	space.set_shader_parameter("nebula_bank_enabled", _art.nebula_bank_enabled)
	space.set_shader_parameter("nebula_bank_texture", NEBULA_TILES[index])
	space.set_shader_parameter("nebula_bank_gain", _art.nebula_bank_gain)
	space.set_shader_parameter("nebula_bank_peak", _art.nebula_bank_peak)
	space.set_shader_parameter("nebula_chart_protection", _art.nebula_chart_protection)
	space.set_shader_parameter("nebula_edge_boost", _art.nebula_edge_boost)
	space.set_shader_parameter("nebula_fade_variation", _art.nebula_fade_variation)
	space.set_shader_parameter("nebula_punctuated", _art.nebula_punctuated)
	# Relative highlight levels of the three licensed source tiles.
	space.set_shader_parameter("nebula_source_gain", [1.50, 1.08, 1.34][index])
	space.set_shader_parameter("nebula_black_floor", _art.nebula_black_floor)
	space.set_shader_parameter("nebula_filament_peak", _art.nebula_filament_peak)
	space.set_shader_parameter("nebula_uv_scale", Vector2(maxf(1.0, roundf(_art.nebula_uv_scale.x)), maxf(0.5, _art.nebula_uv_scale.y)))
	space.set_shader_parameter("nebula_uv_offset", Vector2(nebula_rng.randf(), nebula_rng.randf()))
	space.set_shader_parameter("nebula_bank_slope", 0.62 if nebula_rng.randf() < 0.5 else -0.62)
	space.set_shader_parameter("nebula_copper_mix", 0.70 if index == 1 else 0.0)
	if painted_clouds: _bind_painted_bank(space, painted_index)


func _bind_painted_bank(space: ShaderMaterial, index: int) -> void:
	var plate: Texture2D = _art.painted_bank_texture(index)
	if plate == null: return
	var home_bearing: Vector3 = settings.overview_position - settings.overview_target
	var right := Vector3.UP.cross(home_bearing.normalized())
	if right.length_squared() < 0.001: return
	# Fix the artwork in world space using the authored camera direction,
	# not the current viewport size, zoom, touch orbit or previous system.
	var bearing := home_bearing.normalized().rotated(right.normalized(), deg_to_rad(-PAINTED_BANK_TILT))
	var half_height := tan(deg_to_rad(settings.field_of_view * 0.5)) * 1.28
	space.set_shader_parameter("authored_cloud_basis", Basis.looking_at(-bearing, Vector3.UP).inverse())
	space.set_shader_parameter("authored_cloud_half_span", Vector2(half_height * (float(plate.get_width()) / float(plate.get_height())), half_height))
	space.set_shader_parameter("authored_cloud_texture", plate)
	space.set_shader_parameter("authored_cloud_bank", true)
	painted_bank_id = index
	space.set_shader_parameter("authored_residual_tint_gain", 1.10)
	space.set_shader_parameter("starfront_sky_dither", true)

func _refresh_grade(values: Vector4) -> void:
	# A detached sky can still receive a grade change before it is freed.
	if not is_inside_tree() or not is_instance_valid(sky) or not _art: return
	var material := sky.material_override as ShaderMaterial
	material.set_shader_parameter("nebula_exposure", values.x)
	material.set_shader_parameter("nebula_black_floor", clampf(_art.nebula_black_floor + values.y, 0.01, 0.56))
	material.set_shader_parameter("nebula_filament_peak", _art.nebula_filament_peak * values.z)
	material.set_shader_parameter("star_brightness", _art.star_brightness * values.w)
	var grade := get_node_or_null("/root/CinematicGrade")
	var calibration: Vector4 = grade.atmosphere_parameters() if grade != null else Vector4.ONE
	material.set_shader_parameter("atmosphere_grade", calibration)
	material.set_shader_parameter("star_size", _art.star_size * calibration.w)



func _refresh_cutouts(enabled: bool) -> void:
	if not is_inside_tree() or not is_instance_valid(sky) or not _art: return
	_cutout_mode = enabled
	sky.material_override.set_shader_parameter("nebula_bank_enabled", not enabled and _art.nebula_bank_enabled)
	for layer in layers:
		layer.visible = not enabled
	if enabled and not is_instance_valid(_cutout_group):
		_cutout_group = Cutouts.build(self, dust_basis, origin, _art_seed)
	if is_instance_valid(_cutout_group):
		_cutout_group.visible = enabled


func set_active(enabled: bool) -> void:
	# All sky/debris placement uses render-camera matrices. No pre-draw callbacks.
	visible = enabled


# Localized spherical panorama sampling in the existing far-depth layer pipeline.
# No full-sky replacement, new viewport, camera callback or gameplay object.
func add_atmospheric_accent(specification: Dictionary, camera: Camera3D, defense_grade: bool = false, budget = null) -> void:
	var fallback := specification.is_empty()
	if fallback:
		# In quiet Starfront skies, add one off-axis image from the existing pack.
		# A busy sky retains its authored layers; do not stack another landmark.
		if not _art or not _art.add_quiet_sky_panorama or _art.panorama_opacity <= 0.0 or layers.size() >= 2:
			return
		var art_rng := RandomNumberGenerator.new()
		art_rng.seed = _art_seed
		var palette := ["nebula", "galaxy"]
		var choice: int = _art.panorama_choice - 1
		var key: String = palette[art_rng.randi_range(0, palette.size() - 1) if choice < 0 else choice]
		specification = {
			"asset": key, "yaw": art_rng.randf_range(0.17, 0.28) * (-1 if art_rng.randf() < 0.5 else 1),
			"pitch": art_rng.randf_range(0.065, 0.13), "roll": art_rng.randf_range(-0.45, 0.45),
			"extent": _art.panorama_extent, "opacity": _art.panorama_opacity, "brightness": 1.0
		}
	if budget:
		budget.prefetch([Accents.PANORAMAS[specification.asset]])
		if not await budget.assets_ready(): return
	var direction: Vector3 = (
		camera.basis
		* Vector3(
			sin(specification.yaw) * cos(specification.pitch),
			sin(specification.pitch),
			-cos(specification.yaw) * cos(specification.pitch)
		)
	)
	var center := (
		Vector2(0.50, 0.43)
		if specification.asset == "anomaly"
		else (Vector2(0.50, 0.38) if specification.asset == "galaxy" else Vector2(0.45, 0.46))
	)
	var mesh := _panorama_patch_mesh(
		direction,
		specification.roll,
		specification.extent,
		center,
		(
			2.0
			if specification.asset == "nebula"
			else (10.0 if specification.asset == "anomaly" else 5.0)
		)
	)
	var node := Models.part(self, mesh, Color.WHITE)
	node.name = "AtmosphericPanoramaAccent"
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cosmic_layer.gdshader")
	material.set_shader_parameter("source_texture", load(Accents.PANORAMAS[specification.asset]))
	material.set_shader_parameter("panorama_patch", true)
	material.set_shader_parameter("patch_extent", specification.extent)
	# Mobile blends the translucent panorama in linear space. Keep its
	# low-opacity pixels from lifting the black level around the chart.
	var panorama_gain := 1.0 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.63
	# Grade only the existing localized licensed panorama, not the entire
	# starfield. Keep dark pixels dark; richer gas and core highlights can
	# show through the soft angular mask without washing out map telemetry.
	var grade_gain := 1.60 if defense_grade else 1.0
	if _art: grade_gain = _art.panorama_gain * (1.10 if fallback else grade_gain)
	material.set_shader_parameter("panorama_gain", specification.brightness * panorama_gain * grade_gain)
	material.set_shader_parameter("panorama_grade", 1.0 if defense_grade else 0.0)
	material.set_shader_parameter("classic_space", defense_grade)
	material.set_shader_parameter("tint", Color.WHITE)
	var opacity: float = float(specification.opacity) * settings.background_strength
	if _art: opacity = minf(opacity, _art.panorama_opacity * settings.background_strength)
	material.set_shader_parameter("opacity", minf(0.70, opacity * 1.35) if defense_grade else opacity * 0.44)
	material.set_shader_parameter("camera_relative", true)
	material.set_shader_parameter("sky_direction", direction)
	material.set_shader_parameter("sky_parallax", 0.0)
	material.set_shader_parameter("foreground_protection", _art.foreground_protection if _art else 0.82)
	material.render_priority = -90
	node.material_override = material
	node.extra_cull_margin = 1000
	atmospheric_accent = node
	node.visible = not _cutout_mode
	layers.append(node)

# The same far-depth, direction-stable layer pipeline as the calibrated sky.
# At most four generated quads; no per-frame nodes/material allocations.
func _add_generated_layer(specification: Dictionary, atmosphere_strength: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(specification.size[0], specification.size[1])
	var node := Models.part(self, quad, Color.WHITE)
	node.name = "StellarPhenomenon%d" % int(specification.kind)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/cosmic_layer.gdshader")
	material.set_shader_parameter("classic_space", classic_space)
	material.set_shader_parameter("phenomenon", int(specification.kind))
	material.set_shader_parameter("galaxy", int(specification.kind) == 1)
	material.set_shader_parameter("tint", Color(specification.color))
	var opacity: float = float(specification.opacity) * settings.background_strength * atmosphere_strength
	material.set_shader_parameter("opacity", minf(0.42, opacity * _art.generated_layer_gain) if _art else opacity)
	material.set_shader_parameter("rotation", float(specification.rotation))
	material.set_shader_parameter("variation", float(specification.variation))
	material.set_shader_parameter("camera_relative", true)
	material.set_shader_parameter("foreground_protection", 0.65)
	var yaw: float = specification.yaw
	var pitch: float = specification.pitch
	material.set_shader_parameter("sky_direction", Vector3(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch)))
	material.set_shader_parameter("reference_origin", origin)
	material.set_shader_parameter("sky_parallax", 0.015)
	material.render_priority = -100 + layers.size()
	node.material_override = material
	node.extra_cull_margin = 1000
	layers.append(node)


# A small angular cap, not a flattened 2:1 panorama. UVs are equirectangular
# longitudes/latitudes; UV2 retains angular distance for the soft circular mask.
func _panorama_patch_mesh(
	direction: Vector3, roll: float, extent: float, center: Vector2, crop_scale: float
) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var basis := Basis.looking_at(direction, Vector3.UP).rotated(direction, roll)
	for y in 6:
		for x in 6:
			for corner in [
				Vector2(0, 0),
				Vector2(1, 0),
				Vector2(1, 1),
				Vector2(0, 0),
				Vector2(1, 1),
				Vector2(0, 1)
			]:
				var angles: Vector2 = (
					(Vector2(x, y) + corner) / 6.0 * extent * 2.0 - Vector2.ONE * extent
				)
				var ray := (
					basis
					* Vector3(
						sin(angles.x) * cos(angles.y), sin(angles.y), -cos(angles.x) * cos(angles.y)
					)
				)
				surface.set_normal(-ray)
				surface.set_uv(center + angles * crop_scale * Vector2(1.0 / TAU, -1.0 / PI))
				surface.set_uv2(angles)
				surface.add_vertex(ray * 55.0)
	return surface.commit()
