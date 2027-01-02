extends Control
# Owns destination models, projected input and ship choreography; receives all run data.
signal arrived(index: int)
signal interrupted
signal travel_started
signal route_blocked
signal travel_boundary
var speed_profile: Callable
signal inspect_requested(index: int)
signal inspection_dismissed
signal destination_dismissed
signal free_move_requested(point: Vector3)
signal free_arrived
const Sound = preload("res://scripts/audio/sfx.gd")
const FrameTiming = preload("res://scripts/ui/frame_capture.gd")
const StrategicActivity = preload("res://scripts/expedition/strategic_activity.gd")
const DisplayPolicy = preload("res://scripts/presentation/display_profile.gd")
const MotionPreferences = preload("res://scripts/ui/menu_preferences.gd")
const DevBuild = preload("res://scripts/build_profile.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Camera = preload("res://scripts/presentation/star_system/map_camera.gd")
const TouchCamera = preload("res://scripts/presentation/cameras/touch_camera_gesture.gd")
const VisualSystem = preload("res://scripts/presentation/star_system/visual_system.gd")
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const EdgeContacts = preload("res://scripts/presentation/star_system/edge_contacts.gd")
var edge_contacts: Control
const Planets = preload("res://scripts/presentation/star_system/planet_models.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const StarfrontArt = preload("res://resources/presentation/starfront_art_profile.tres")
const Space = preload("res://scripts/presentation/star_system/space_environment.gd")
const AtmosphericAccents = preload("res://scripts/presentation/star_system/atmospheric_accents.gd")
var atmospheric_recipe: Dictionary = {}
var atmospheric_nodes: Array[Node3D] = []
const Lighting = preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const SolarVisual = preload("res://scripts/presentation/star_system/solar_interference.gd")
const StormVisual = preload("res://scripts/presentation/star_system/space_storm.gd")
const Evacuation = preload("res://scripts/expedition/evacuation_convoy.gd")
const ConvoyVisual = preload("res://scripts/presentation/star_system/convoy_visual.gd")
const RiftVisual = preload("res://scripts/presentation/star_system/temporal_rift_visual.gd")
const Variation = preload("res://scripts/expedition/system_variation.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
var layout_expansion: float = 0.0
var orbit_clearance: float = 0.0
var system_variation: Dictionary = {}
const SunLensEffects = preload("res://scripts/presentation/star_system/sun_lens_effects.gd")
var sun_lens = SunLensEffects.new()
var run_seed: int = 0
var system_number: int = 1
var system_profile: String = "industrial"
var _station_activity := 0.0
# Query-only world environment interface. Meshes are rebuilt from compact saved records.
var environment_source: Callable
var modifier_source: Callable
var storm_legend: PanelContainer
var presentation_blocked := false
var locator_exclusions: Callable
var convoy_route_visual: Node3D
var rift_visuals: Dictionary = {}
var rift_visual: Node3D:
	get: return rift_visuals.values().front() if not rift_visuals.is_empty() else null
const DecoyVisual = preload("res://scripts/presentation/star_system/decoy_visual.gd")
var decoy_preview: Node3D
var active_decoy: Node3D
var decoy_controls: Control
const MissileVisual = preload("res://scripts/presentation/star_system/missile_visual.gd")
var missile_ids: Dictionary = {}
var _intercepted_missile: Node3D
var _intercepted_missile_id := -1

func environment_instances() -> Array:
	return environment_source.call() if environment_source.is_valid() else []

var visual_data: Dictionary = {}
var visual_root: Node3D
const ChartLabels = preload("res://scripts/presentation/star_system/chart_labels.gd")
var chart_labels: Node3D
const SectorSummary = preload("res://scripts/presentation/star_system/chart_sector_summary.gd")
var sector_summary: Node3D
var destination_root: Node3D
var background: Node3D
var planet_nodes: Dictionary = {}
var orbit_nodes: Dictionary = {}
var poi_orbit_nodes: Array[MeshInstance3D] = []
@export var settings: Resource = preload("res://resources/presentation/star_system_settings.tres")
var _scene_lighting: Resource
var _map_environment: Environment
var viewport: SubViewport
var report_suspended := false
var world: Node3D
var camera: Camera3D
var _base_camera_far := 220.0
var _stellar_field: MeshInstance3D
var _stellar_shafts: Node3D
var _stellar_radius := 0.0
var _stellar_occluders: Array = []
var hud_regions: Array[Rect2] = []
var external_zoom_controls := false
var introducing := false
var opening_ink := 1.0
var opening_motion: Tween
var zoom_controls: HBoxContainer
var feedback: Node3D
var ship: Node3D
var objects: Dictionary = {}
var markers: Dictionary = {}
var selection_rings: Dictionary = {}
var input_allowed: Callable
var inspection_active: bool = false
var inspection_area: Callable
var destination_dismiss_allowed: Callable
var hold_index: int = -1
var hold_started: int = 0
var hold_fired: bool = false
enum Gesture { IDLE, PRESS, HOLD, DRAG, PINCH, CONSUMED }
var gesture: Gesture = Gesture.IDLE
var hold_threshold_msec: int = 400
const MOTHERSHIP_MODEL_SCALE: float = 2.5
const Routes = preload("res://scripts/expedition/poi_navigation.gd")
const RouteProjection = preload("res://scripts/presentation/star_system/route_projection.gd")
var route_for: Callable
var route_projection: MeshInstance3D
var destination_for: Callable
var before_travel: Callable
var intercept_travel: Callable
var before_free_travel: Callable
var intercept_free_travel: Callable
var interception_pending := false
var traveling := false
var travel_duration := 1.4
var defense_view: Dictionary = {}
var warzone_sector_name := ""
var warzone_view: RefCounted
var warzone_presentation: Node3D
var lattice_overlay_enabled := false
const WARZONE_ALLY_MARKER_BASE := 1000
const WarzonePresentation = preload("res://scripts/presentation/star_system/warzone_presentation.gd")
var physical_speed: float = 0.0
var keep_activity_focus := false
var strategic_time_active := false
var _strategic_defense_samples := {}
var defense_effects: Node3D
var motion: Tween
var impact_motion: Tween
var impact_layer: CanvasLayer
var selected_index := -1
var orbit_index := -1
var orbit_angle := 0.0
var focused := false
var tactical_snapshot: Dictionary = {}
var tactical_enemy: Node3D
var tactical_temporary := false
var tactical_light: OmniLight3D
var focus_orbit_enabled := false
var orbit_pointer := -2
var orbit_velocity := Vector2.ZERO
var focus_target := Vector3.ZERO
var focus_offset := Vector3.ZERO
var interactive := true
var player_profile: Resource
var configured_seed := 0
var travel_direction := Vector3.ZERO
var touches: Dictionary = {}
var pinch_distance: float = 0.0
var overview_gesture: int = TouchCamera.Mode.NONE
var overview_pair_ids: Array[int] = []
var overview_pair_start: Array[Vector2] = []
var _overview_rotation_was_allowed := false
var _overview_rotation_reset_pending := false
var overview_start_yaw := 0.0
var overview_start_tilt := 0.0
var overview_start_zoom := 1.0
var pinching: bool = false
var gesture_block_until: int = 0
var pinch_disabled: Dictionary = {}
var drag_origin := Vector2.ZERO
var mouse_down: bool = false
var dragging: bool = false


func _fit_render_scale() -> void:
	if is_instance_valid(viewport):
		var quality = get_node("/root/DisplayProfile").quality
		quality.apply_viewport_density(viewport, quality.density(DisplayPolicy.render_scale(get_window(), 1.0, 1.0)))


func _ready() -> void:
	edge_contacts = EdgeContacts.new()
	add_child(edge_contacts)
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(size.max(Vector2.ONE))
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if report_suspended else SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	_fit_render_scale()
	get_node("/root/DisplayProfile").quality.changed.connect(_fit_render_scale)
	resized.connect(_fit_render_scale)
	world = Node3D.new()
	viewport.add_child(world)
	camera = Camera.new()
	camera.process_priority = -1
	camera.fov = settings.field_of_view
	camera.far = _base_camera_far
	world.add_child(camera)
	camera.overview(settings, true)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = settings.space_color
	# Keep the world on the same linear response in both renderers. HUD lives outside this viewport.
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = settings.ambient_light_tint
	environment.environment.ambient_light_energy = settings.ambient_light_energy
	world.add_child(environment)
	_map_environment = environment.environment
	_scene_lighting = settings
	sun_lens.attach(environment, settings)
	visibility_changed.connect(func():
		if not is_visible_in_tree(): sun_lens.disable())
	var light := OmniLight3D.new()
	light.name = "SunLight"
	light.light_color = Color(1.0,0.88,0.70)
	light.light_energy = settings.sunlight_energy
	light.omni_range = settings.sunlight_range
	light.omni_attenuation = 0.42
	light.shadow_enabled = false
	world.add_child(light)
	# One cool, shadowless camera-relative fill for solid silhouettes only.
	# Planet shaders retain their own stellar response and contrast.
	var rim_fill := DirectionalLight3D.new()
	rim_fill.name = "SolidRimFill"
	rim_fill.rotation_degrees = Vector3(15, 60, 0)
	rim_fill.light_color = Color("b8d8ff")
	rim_fill.light_energy = settings.solid_fill_energy
	rim_fill.light_cull_mask = Lighting.SOLID_LIGHT_LAYER
	rim_fill.shadow_enabled = false
	camera.add_child(rim_fill)
	zoom_controls = HBoxContainer.new()
	zoom_controls.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	zoom_controls.grow_horizontal = GROW_DIRECTION_BEGIN
	zoom_controls.grow_vertical = GROW_DIRECTION_BEGIN
	zoom_controls.offset_left = -112
	zoom_controls.offset_top = -68
	zoom_controls.offset_right = -8
	zoom_controls.offset_bottom = -8
	zoom_controls.z_index = 50
	zoom_controls.add_theme_constant_override("separation",8)
	add_child(zoom_controls)
	for closer in [false,true]:
		var button := Button.new()
		button.text = "+" if closer else "−"
		button.tooltip_text = "Zoom in" if closer else "Zoom out"
		button.custom_minimum_size = Vector2(48,48)
		button.add_theme_font_size_override("font_size",26)
		preload("res://scripts/ui/encounter_presentation.gd").action(button, false, Holo.STRATEGIC)
		button.pressed.connect(func():
			if _zoom_enabled(): camera.zoom_by(1.15 if closer else 1.0/1.15))
		zoom_controls.add_child(button)


func configure(entries: Array, last_destination: int, duration: float, visual_seed: int = 0, budget = null) -> void:
	if is_instance_valid(ship) and configured_seed == visual_seed:
		for entry in entries:
			if markers.has(entry.index):
				markers[entry.index].disabled = entry.completed
				markers[entry.index].set_state(entry.completed,false,false)
				markers[entry.index].set_label(_marker_text(entry),_marker_icon(entry),visual_data.assignments.has(entry.index) or entry.get("profile") != null or entry.get("protected_service", false), _marker_kind(entry))
				markers[entry.index].set_objective(entry.get("objective_marker",""))
				markers[entry.index].tooltip_text = entry.tooltip
		if not defense_view.is_empty(): sync_defense(defense_view)
		if warzone_view != null: sync_warzone(warzone_view)
		overview()
		return
	if motion and motion.is_valid():
		motion.kill()
	traveling = false
	selected_index = -1
	_station_activity = 0.0
	configured_seed = visual_seed
	travel_duration = duration * Layout.scale_factor(layout_expansion)
	# Local visual calibration only. Never change the resource shared with
	# expedition generation or other maps, nor the physical stellar radius.
	var classic_space: bool = not defense_view.is_empty()
	_scene_lighting = settings.duplicate() if classic_space else settings
	if classic_space:
		_scene_lighting.ambient_light_energy = settings.ambient_light_energy * StarfrontArt.ambient_gain
		_scene_lighting.dark_side_fill = maxf(0.2, settings.dark_side_fill * StarfrontArt.night_fill_gain)
		_scene_lighting.day_night_contrast = minf(2.0, settings.day_night_contrast * StarfrontArt.day_night_contrast_gain)
		_scene_lighting.solid_fill_energy = settings.solid_fill_energy * StarfrontArt.solid_fill_gain * 1.38
		_scene_lighting.directional_rim_intensity = minf(0.3, settings.directional_rim_intensity * StarfrontArt.limb_gain)
	_map_environment.background_color = Color("010102") if classic_space else settings.space_color
	_map_environment.ambient_light_energy = _scene_lighting.ambient_light_energy
	if budget and not await budget.step(): return
	var cosmetic_seed: int = run_seed if run_seed != 0 else visual_seed
	var expanded_defense := not defense_view.is_empty() and layout_expansion > 0.0
	var environments := environment_instances()
	var solar_clearance := preload("res://scripts/expedition/environment_clearance.gd").solar_clearance(environments)
	var later_geometry: bool = system_variation.get("version") == 2
	if warzone_view != null and warzone_view.is_lattice():
		visual_data = VisualSystem.generate_sector(cosmetic_seed, system_number, entries, warzone_view)
	else:
		visual_data = VisualSystem.generate(cosmetic_seed, system_number, [] if expanded_defense else entries,
			settings, system_profile, layout_expansion, orbit_clearance, solar_clearance)
	if not warzone_sector_name.is_empty(): visual_data.name = warzone_sector_name
	if not defense_view.is_empty():
		var planet_sizes := {}
		var planet_types := {}
		for entry in entries.filter(VisualSystem.is_planetary):
			planet_sizes[entry.index] = Layout.planetary_radius(entry.model_kind) * float(system_variation.get("planet_scales", {}).get(str(entry.index), 1.0))
			planet_types[entry.index] = Layout.PLANETARY[entry.model_kind]
		preload("res://scripts/presentation/star_system/defense_presentation.gd").layout(
			visual_data, defense_view, planet_sizes.keys(), layout_expansion, orbit_clearance, planet_sizes, solar_clearance, system_variation, environments, planet_types)
	# New exploration runs use State's committed static battle anchors. Old saves
	# without anchors keep the historical cosmetic layout and neutral environment.
	if defense_view.is_empty():
		for entry in entries:
			var at: Array = entry.get("world_position", [])
			if at.size() == 3 and (warzone_view != null or entry.get("profile") != null):
				visual_data.anchors[entry.index] = Vector3(at[0], at[1], at[2])
	if budget and not await budget.step(): return
	for layer in [visual_root,destination_root,background]:
		if is_instance_valid(layer):
			world.remove_child(layer)
			layer.queue_free()
	for button in markers.values(): button.queue_free()
	objects.clear()
	markers.clear()
	cancel_missile_interception()
	missile_ids.clear()
	selection_rings.clear()
	planet_nodes.clear()
	orbit_nodes.clear()
	poi_orbit_nodes.clear()
	visual_root = Node3D.new()
	visual_root.name = "GeneratedSystem"
	world.add_child(visual_root)
	chart_labels = null
	sector_summary = null
	if defense_view.has("invasion") and warzone_view == null:
		ChartLabels.name_planets(visual_data, cosmetic_seed, system_number, defense_view.invasion)
		chart_labels = ChartLabels.new()
		chart_labels.name = "StarfrontChartLabels"
		chart_labels.hide()
		visual_root.add_child(chart_labels)
		sector_summary = SectorSummary.new()
		sector_summary.name = "StarfrontSectorSummary"
		visual_root.add_child(sector_summary)
	destination_root = Node3D.new()
	destination_root.name = "EncounterRepresentations"
	world.add_child(destination_root)
	background = Space.new()
	background.name = "BackgroundEnvironment"
	world.add_child(background)
	_base_camera_far = 220.0 * maxf(1.0, Layout.scale_factor(layout_expansion) / 1.2) if later_geometry else 220.0
	camera.far = _base_camera_far
	_stellar_field = null
	_stellar_shafts = null
	_stellar_occluders.clear()
	camera.set_layout_expansion(layout_expansion, later_geometry, 8.0 if is_instance_valid(chart_labels) else 0.0)
	camera.overview(settings, true)
	background.configure(camera, settings, VisualSystem.random_for(cosmetic_seed,system_number,"background"),
		VisualSystem.random_for(cosmetic_seed,system_number,"stardust"), visual_data.atmosphere_strength,
		system_variation, classic_space, visual_data.name, is_instance_valid(chart_labels))
	_map_environment.ambient_light_color = settings.ambient_light_tint.lerp(background.ambient_palette, 0.45) if classic_space else settings.ambient_light_tint
	var licensed_skins := Planets.Licensed.assign(visual_data.planets, Planets.Licensed.available()) if is_instance_valid(chart_labels) and settings.imported_planets else {}
	for p in visual_data.planets:
		if budget and not await budget.step(): return
		if not visual_data.get("starless", false):
			var orbit: MeshInstance3D = Planets.orbit(p,settings)
			visual_root.add_child(orbit)
			orbit_nodes[p.index] = orbit
		var presentation: Dictionary = p.duplicate()
		presentation["licensed_skin"] = licensed_skins.get(p.index, "")
		var planet: Node3D = Planets.build(presentation, _scene_lighting, classic_space)
		if is_instance_valid(chart_labels):
			Planets.set_map_exposure(planet)
			planet.set_meta("chart_body_type", p.type)
		if classic_space and settings.imported_planets:
			var surface: ShaderMaterial = planet.get_node("Surface").material_override
			surface.set_shader_parameter("starfront_crescent", 0.76)
			surface.set_shader_parameter("starfront_fill_gain", 1.42)
			surface.set_shader_parameter("starfront_fill_tint", background.body_fill)
		planet.position = p.position
		visual_root.add_child(planet)
		planet_nodes[p.index] = planet
		if p.encounter != -1: objects[p.encounter] = planet
		var label = Label3D.new()
		label.text = p.name
		label.position.y = p.radius+0.4/1.5
		label.scale = Vector3.ONE/1.5
		label.font_size = 24
		label.pixel_size = 0.012
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate = Color(0.65,0.78,0.9,0.8)
		label.name = "OverviewName"
		label.hide()
		planet.add_child(label)
	for index in visual_data.poi_orbits:
		var orbit: MeshInstance3D = Planets.orbit(visual_data.poi_orbits[index], settings)
		orbit.name = "DestinationOrbit%d" % index
		orbit.set_meta("destination_index", index)
		visual_root.add_child(orbit)
		poi_orbit_nodes.append(orbit)
	var starless: bool = visual_data.get("starless", false)
	var disc: MeshInstance3D
	var core_scale: float = Variation.star_radius(system_variation,
		settings.sun_core_scale * SolarVisual.Solar.CORE_RADIUS_PER_SCALE) / SolarVisual.Solar.CORE_RADIUS_PER_SCALE
	var stellar: Array = Variation.STARS[int(system_variation.star)] if later_geometry else []
	if later_geometry: visual_data.star_color = Color(stellar[4])
	world.get_node("SunLight").visible = not starless
	if starless:
		var fill := DirectionalLight3D.new()
		fill.name = "SectorFill"
		fill.rotation_degrees = Vector3(-46, -35, 0)
		fill.light_color = Color("b8d6ee")
		fill.light_energy = 0.93
		visual_root.add_child(fill)
	else:
		var sun := QuadMesh.new()
		sun.size = Vector2(18, 18)
		disc = Models.part(visual_root, sun, Color.WHITE)
		disc.name = "Sun"
		# Billboard vertices rotate outside the original flat quad bounds.
		disc.custom_aabb = AABB(Vector3.ONE*-9.0,Vector3.ONE*18.0)
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/menu_sun.gdshader")
		material.set_shader_parameter("sun_color", visual_data.star_color)
		var solar: Dictionary = SolarVisual.primary(environments)
		if not solar.is_empty():
			disc.position = Vector3(solar.position[0], solar.position[1], solar.position[2])
			core_scale = float(solar.configuration.star_radius) / SolarVisual.Solar.CORE_RADIUS_PER_SCALE
		world.get_node("SunLight").position = disc.position
		world.get_node("SunLight").light_energy = settings.sunlight_energy * (float(stellar[2]) if later_geometry else 1.0)
		world.get_node("SunLight").light_color = Color.WHITE.lerp(visual_data.star_color, 0.35) if layout_expansion > 0.0 else Color(1.0, 0.88, 0.70)
		material.set_shader_parameter("core_scale", core_scale)
		material.set_shader_parameter("corona_spread", settings.sun_corona_spread * (StarfrontArt.corona_spread_gain if classic_space else 1.0))
		material.set_shader_parameter("corona_strength", settings.sun_corona_strength * (float(stellar[3]) if later_geometry else 1.0) * (StarfrontArt.corona_strength_gain if classic_space else 1.0))
		material.set_shader_parameter("core_whitening", settings.sun_core_whitening)
		if classic_space:
			material.set_shader_parameter("starfront_surface_heat", 0.78)
		material.set_shader_parameter("map_corona_visibility", true)
		material.set_shader_parameter("flare_intensity", 0.026)
		visual_root.add_child(SolarVisual.build(solar, visual_data.star_color))
		material.render_priority = 10
		disc.material_override = material
		objects[-100] = disc
		# Cosmetic companion: no light, target, collider or solar influence source.
		var companion: Dictionary = system_variation.get("companion", {})
		if not companion.is_empty():
			var companion_mesh := QuadMesh.new()
			companion_mesh.size = Vector2.ONE * float(companion.radius) / (0.14 if later_geometry else 0.07)
			var companion_node := Models.part(visual_root, companion_mesh, Color.WHITE)
			companion_node.name = "VisualCompanionStar"
			companion_node.position = Vector3(companion.position[0], companion.position[1], companion.position[2])
			companion_node.custom_aabb = AABB(Vector3.ONE * -4, Vector3.ONE * 8)
			var companion_material := ShaderMaterial.new()
			companion_material.shader = material.shader
			companion_material.set_shader_parameter("sun_color", Color(companion.color))
			companion_material.set_shader_parameter("corona_strength", 0.4)
			companion_material.set_shader_parameter("flare_intensity", 0.04)
			companion_node.material_override = companion_material
	for item in environments:
		if budget and not await budget.step(): return
		if item.type == "SPACE_STORM" and StormVisual.Storms.valid(item):
			# Keep each storm identifiable when several roots share a base name.
			visual_root.add_child(StormVisual.build(item), true)
	for entry in entries:
		if budget and not await budget.step(): return
		var index: int = entry.index
		if not objects.has(index):
			var replacement: PackedScene = settings.destination_scenes.get(entry.get("model_kind", ""))
			var model_entry: Dictionary = entry.duplicate()
			model_entry["starfront_chart"] = not defense_view.is_empty()
			var model := Models.build(model_entry, VisualSystem.random_for(cosmetic_seed,system_number,"model-%d" % index),
				replacement, settings.refined_world, settings.compact_structures or OS.has_feature("android"))
			if replacement == null and settings.imported_planets and entry.get("model_kind") == "gas_giant" and entry.get("profile") == null:
				Planets.add_atmosphere(model, float(model.get_meta("radius")), "gas_giant", settings)
			if is_instance_valid(chart_labels) and entry.get("model_kind") == "gas_giant" and entry.get("profile") == null:
				Planets.set_map_exposure(model)
			var phenomenon: bool = entry.get("profile") == null and entry.get("model_kind", "") in ["radiation_nebula", "spatial_anomaly", "unstable_wormhole", "gas_giant"]
			var size_factor: float = 1.5 if phenomenon else 0.5
			size_factor *= float(system_variation.get("planet_scales", {}).get(str(index), 1.0))
			if entry.get("mothership", false): size_factor *= MOTHERSHIP_MODEL_SCALE
			model.scale *= size_factor
			if model.has_meta("radius"):
				model.set_meta("radius", float(model.get_meta("radius"))*size_factor)
			if not model.has_meta("radius"):
				model.set_meta("radius",visual_data.placement[index].radius * (MOTHERSHIP_MODEL_SCALE if entry.get("mothership", false) else 1.0))
			model.position = visual_data.anchors[index]
			destination_root.add_child(model)
			objects[index] = model
		var button := preload("res://scripts/presentation/star_system/poi_marker.gd").new()
		button.tooltip_text = entry.tooltip if defense_view.is_empty() else entry.get("name", "") + "\n" + entry.tooltip
		button.flat = true
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.lattice_tag = starless and index >= 0 and not entry.get("independent_discovery", false)
		button.contrast = warzone_view != null or (not defense_view.is_empty() and entry.get("profile") != null)
		button.tactical = not defense_view.is_empty()
		button.urgent = entry.get("mothership", false)
		button.combat_contact = button.tactical and entry.get("profile") != null
		if is_instance_valid(chart_labels):
			button.set_meta("chart_holo", true)
			if not button.combat_contact:
				var kind := _marker_kind(entry)
				button.set_meta("chart_poi_kind", kind)
				button.set_meta("chart_poi_title", _marker_text(entry))
				if visual_data.assignments.has(index):
					var planet_root: Node3D = planet_nodes.get(visual_data.assignments[index])
					if is_instance_valid(planet_root):
						planet_root.set_meta("chart_planet_site", ChartLabels.Site.from_seed(cosmetic_seed,
							system_number, index, kind, planet_root.get_meta("chart_body_type") == "gas_giant"))
		button.contact_shape = "mothership" if entry.get("mothership", false) else "fighter"
		button.style_tag(Color("ff6978") if button.combat_contact else entry.color)
		if warzone_view != null:
			var marker_font: Font = ThemeDB.fallback_font if button.lattice_tag else Holo.STRATEGIC.font
			button.add_theme_font_override("font", marker_font)
		button.set_label(_marker_text(entry),_marker_icon(entry),visual_data.assignments.has(index) or entry.get("profile") != null or entry.get("protected_service", false), _marker_kind(entry))
		if entry.get("protected_service", false):
			button.set_meta("protected_service", true)
		button.set_objective(entry.get("objective_marker",""))
		button.hit_allowed = func(point): return not point_is_reserved(point)
		button.nearest_hit = func(point): return nearest_marker(point) == index
		button.disabled = entry.completed
		button.set_state(entry.completed,false,false)
		preload("res://scripts/audio/sfx.gd").bind_ui(button)
		button.pressed.connect(travel.bind(index))
		button.hide()
		add_child(button)
		markers[index] = button
		var ring := preload("res://scripts/presentation/star_system/selectable_ring.gd").new()
		visual_root.add_child(ring)
		ring.configure(float(objects[index].get_meta("radius", 0.65)), button.accent)
		selection_rings[index] = ring
	# Build scenery after final physical positions/scales (including defense layout).
	var exclusions: Array = [] if starless else [{"position": disc.position, "radius": SolarVisual.Solar.CORE_RADIUS_PER_SCALE * core_scale}]
	for planet in planet_nodes.values():
		exclusions.append({"position": planet.position, "radius": float(planet.get_meta("radius")) * 1.035})
	for index in markers:
		var body: Node3D = objects[index]
		exclusions.append({"position": body.position, "radius": float(body.get_meta("radius", 0.65))})
	if budget and not await budget.step(): return
	visual_root.add_child(preload("res://scripts/presentation/star_system/asteroid_fields.gd").build(environments, OS.has_feature("android"), exclusions))
	if budget and not await budget.step(): return
	atmospheric_nodes.clear()
	atmospheric_recipe = AtmosphericAccents.recipe(cosmetic_seed, system_number, visual_data,
		system_variation, settings.atmospheric_accents, layout_expansion, environments, exclusions)
	await background.add_atmospheric_accent(atmospheric_recipe.sky, camera, not defense_view.is_empty(), budget)
	if budget and not await budget.step(): return
	atmospheric_nodes = AtmosphericAccents.build_world(atmospheric_recipe, visual_root,
		planet_nodes, settings.atmospheric_accents, _scene_lighting)
	if classic_space: _refresh_orbit_ink()
	if not starless:
		_stellar_radius = SolarVisual.Solar.CORE_RADIUS_PER_SCALE * core_scale
		_stellar_occluders = planet_nodes.values()
		for entry in entries:
			if entry.get("model_kind", "") == "gas_giant" and objects.has(entry.index) and not _stellar_occluders.has(objects[entry.index]):
				_stellar_occluders.append(objects[entry.index])
		_stellar_occluders.sort_custom(func(a,b): return float(a.get_meta("radius")) > float(b.get_meta("radius")))
	if is_instance_valid(ship):
		ship.queue_free()
	ship = Models.ship(player_profile, false, defense_view.is_empty())
	ship.scale = Vector3.ONE * settings.player_model_scale
	var fill_light := camera.get_node("SolidRimFill") as DirectionalLight3D
	fill_light.light_energy = _scene_lighting.solid_fill_energy
	fill_light.light_color = background.ambient_palette if classic_space else Color("b8d8ff")
	world.add_child(ship)
	for model_root in [visual_root,destination_root,ship]:
		if budget and not await budget.step(): return
		Lighting.calibrate(model_root,_scene_lighting,Vector3(-30, 30, 20) if starless else disc.position)
	if is_instance_valid(chart_labels):
		for entry in entries:
			if entry.get("profile") == null and not visual_data.assignments.has(entry.index) and entry.get("model_kind", "") != "gas_giant":
				preload("res://scripts/presentation/star_system/poi_contrast.gd").apply(objects[entry.index], StarfrontArt.poi_contrast_strength)
	if is_instance_valid(feedback): feedback.queue_free()
	feedback = preload("res://scripts/presentation/star_system/map_feedback.gd").new()
	feedback.canvas = self
	feedback.camera = camera
	feedback.ship = ship
	feedback.defense_contrast = not defense_view.is_empty()
	feedback.exclusion_regions = func():
		var areas: Array = locator_exclusions.call() if locator_exclusions.is_valid() else []
		if is_instance_valid(defense_effects) and is_instance_valid(defense_effects.home_panel) and defense_effects.home_panel.visible:
			var rect: Rect2 = defense_effects.home_panel.get_global_rect()
			rect.position -= global_position
			areas.append(rect)
		return areas
	world.add_child(feedback)
	edge_contacts.clear()
	ship.position = _initial_ship_position() if defense_view.is_empty() else _defense_point(defense_view.start)
	orbit_index = last_destination if objects.has(last_destination) else -1
	if orbit_index != -1:
		ship.position = objects[orbit_index].position + Vector3(_orbit_radius(orbit_index), 0, 0)
	if is_instance_valid(defense_effects):
		world.remove_child(defense_effects)
		defense_effects.queue_free()
		defense_effects = null
	if not defense_view.is_empty():
		defense_effects = preload("res://scripts/presentation/star_system/defense_presentation.gd").new()
		world.add_child(defense_effects)
		defense_effects.configure(self)
		sync_defense(defense_view)
	if warzone_view != null:
		warzone_presentation = WarzonePresentation.new()
		warzone_presentation.overlay_enabled = lattice_overlay_enabled
		destination_root.add_child(warzone_presentation)
		sync_warzone(warzone_view)
	if is_instance_valid(storm_legend):
		storm_legend.hide()
		storm_legend.queue_free()
		storm_legend = null
	focused = false
	interactive = true


var _name_dwell: Dictionary = {}
var _name_delta := 0.0

func _starfront_name_alpha(key: int, point: Vector2) -> float:
	var alpha := EdgeContacts.name_alpha(point, size)
	var elapsed := EdgeContacts.name_dwell(float(_name_dwell.get(key, 0.0)), alpha, _name_delta)
	_name_dwell[key] = elapsed
	return alpha if elapsed >= 0.5 else 0.0

func cycle_starfront_label_mode() -> void:
	settings.starfront_label_mode = (settings.starfront_label_mode + 1) % 3
	_name_dwell.clear()

# Isolated legacy rendering fixture; no runtime preference mounts this volume.
func _sync_stellar_shafts(enabled: bool) -> void:
	if not is_instance_valid(visual_root) or not objects.has(-100): return
	if not enabled:
		if is_instance_valid(_stellar_shafts):
			visual_root.remove_child(_stellar_shafts)
			_stellar_shafts.queue_free()
			_stellar_shafts = null
			_stellar_field = null
			camera.far = _base_camera_far
		return
	if is_instance_valid(_stellar_shafts): return
	var shafts := preload("res://scripts/presentation/star_system/stellar_shafts.gd").new()
	visual_root.add_child(shafts)
	shafts.strength = settings.stellar_dust_density
	var bounds := Layout.bounds(layout_expansion, settings.system_bounds)
	var navigation_radius := 0.0
	for corner in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y), Vector2(bounds.end.x, bounds.position.y)]:
		navigation_radius = maxf(navigation_radius, corner.length())
	shafts.field_radius = maxf(44.0, navigation_radius * 1.40)
	shafts.configure(objects[-100], _stellar_radius, _stellar_occluders, visual_data.star_color)
	_stellar_shafts = shafts
	_stellar_field = shafts.field
	_fit_stellar_depth()


func _chart_geometry_far_depth() -> float:
	# The entire navigable region, including orbit and cloud extents, must
	# remain inside the frustum at the wide chart fit. Allow extra vertical
	# and horizontal clearance for planets/models beyond their anchors.
	var bounds := Layout.bounds(layout_expansion, settings.system_bounds).grow(6.0)
	var center := Vector3(bounds.get_center().x, 0.0, bounds.get_center().y)
	var extent := Vector3(bounds.size.x * 0.5, 12.0, bounds.size.y * 0.5)
	var forward := -camera.global_basis.z
	var depth := forward.dot(center - camera.global_position) + extent.dot(forward.abs())
	return ceilf(depth) + 1.0


func _fit_stellar_depth() -> void:
	if not is_instance_valid(_stellar_field) and not is_instance_valid(sector_summary): return
	var required_far: float = _base_camera_far
	if is_instance_valid(_stellar_field):
		# The dust shader renders the far faces of its expanded box. Clipping
		# those faces can erase light even while the sun itself is in frame.
		var bounds := _stellar_field.custom_aabb
		var field_transform := _stellar_field.global_transform
		var forward := -camera.global_basis.z
		var center_depth := forward.dot(field_transform * bounds.get_center() - camera.global_position)
		var extent := bounds.size * 0.5
		var axes := field_transform.basis
		var radius := absf(forward.dot(axes.x)) * extent.x + absf(forward.dot(axes.y)) * extent.y + absf(forward.dot(axes.z)) * extent.z
		required_far = maxf(required_far, ceilf(center_depth + radius) + 1.0)
	# Perimeter labels extend beyond the celestial field even when stellar
	# shafts are disabled. Fit their actual glyph bounds independently.
	if is_instance_valid(sector_summary):
		required_far = maxf(required_far, maxf(_chart_geometry_far_depth(), sector_summary.required_far_depth(camera)))
	if camera.far != required_far:
		camera.far = required_far


func _process(delta: float) -> void:
	var started := FrameTiming.begin_work()
	_update_map_frame(delta)
	FrameTiming.end_work("map_update", started)


func _update_map_frame(delta: float) -> void:
	_name_delta = delta
	# Relocking Developer Access or disabling the override returns a previously
	# rotated chart to its fixed authored bearing, even after a cinematic.
	if is_instance_valid(chart_labels):
		var rotation_allowed := _overview_rotation_allowed()
		if _overview_rotation_was_allowed and not rotation_allowed: _overview_rotation_reset_pending = true
		_overview_rotation_was_allowed = rotation_allowed
		if _overview_rotation_reset_pending and camera.viewing == &"overview" and not (camera.motion and camera.motion.is_running()):
			camera.set_overview_angles(0.0, 0.0)
			_overview_rotation_reset_pending = false
	if focused or introducing or report_suspended:
		_name_dwell.clear()
	if gesture == Gesture.PRESS and hold_index != -1 and not hold_fired and Time.get_ticks_msec() - hold_started >= hold_threshold_msec:
		hold_fired = true
		gesture = Gesture.HOLD
		inspect_requested.emit(hold_index)
	if (not defense_view.is_empty() or warzone_view != null) and interactive and traveling and motion and motion.is_valid():
		if input_allowed.is_valid() and not input_allowed.call(): motion.pause()
		elif not motion.is_running(): motion.play()
	# Keep the last rendered map under the modal and skip cosmetic marker work.
	# The existing travel guard above still owns movement pause/resume.
	if report_suspended: return
	if is_instance_valid(route_projection):
		if traveling: route_projection.advance(delta, ship.position)
		elif route_projection.visible: _clear_route()
	if focus_orbit_enabled and camera.viewing == &"destination" and not (camera.motion and camera.motion.is_running()):
		if orbit_velocity.length_squared() > 0.000001:
			var offset: Vector3 = focus_offset
			offset = offset.rotated(Vector3.UP,orbit_velocity.x*delta)
			var axis: Vector3 = offset.cross(Vector3.UP).normalized()
			var pitched: Vector3 = offset.rotated(axis,orbit_velocity.y*delta)
			if pitched.normalized().y > 0.12 and pitched.normalized().y < 0.85: offset = pitched
			# Preserve the existing left-side screen composition while orbiting.
			var right: Vector3 = -offset.cross(Vector3.UP).normalized()
			var shift: Vector3 = right*offset.length()*tan(deg_to_rad(camera.fov*0.5))*viewport.size.x/viewport.size.y*0.52
			focus_offset = offset
			camera.position = focus_target+offset+shift
			camera.look_at(focus_target+shift,Vector3.UP)
			orbit_velocity *= exp(-7.0*delta)
	var lens_started := FrameTiming.begin_work()
	_fit_stellar_depth()
	sun_lens.update(is_visible_in_tree(), viewport, camera, objects.get(-100), visual_data.get("star_color", Color.WHITE))
	FrameTiming.end_work("map_lens_depth", lens_started)
	if not is_instance_valid(ship):
		return
	if camera.viewing == &"destination" and MotionPreferences.ui_motion() > 0 and objects.has(selected_index):
		var station := objects[selected_index].get_node_or_null("StationPresentation") as Models.Station
		if station != null:
			_station_activity += delta
			station.pose_activity(_station_activity)
	if warzone_view != null and is_instance_valid(warzone_presentation):
		warzone_presentation.animate_movement(delta)
		if not focused and not introducing and (strategic_time_active or (
			traveling and (not input_allowed.is_valid() or input_allowed.call()))):
			warzone_presentation.animate_engagements(delta)
	zoom_controls.visible = _zoom_enabled() and not external_zoom_controls
	if is_instance_valid(feedback): feedback.suppressed = introducing or presentation_blocked
	for p in visual_data.get("planets",[]):
		var show_name: bool = not is_instance_valid(chart_labels) and p.encounter == -1 and not focused and not introducing
		if show_name and not defense_view.is_empty() and settings.starfront_label_mode != 0 and p.index != 0:
			show_name = show_name and settings.starfront_label_mode == 1 and camera.zoom_scale > settings.default_zoom * 1.25
		planet_nodes[p.index].get_node("OverviewName").visible = show_name
		planet_nodes[p.index].get_node("Surface").rotate_y(delta*p.rotation_speed)
	if traveling and travel_direction.length_squared() > 0.0:
		_face(travel_direction, delta * 7.0)
	if orbit_index != -1 and not traveling and defense_view.is_empty() and warzone_view == null:
		orbit_angle += delta * settings.orbit_speed
		var center: Vector3 = objects[orbit_index].position
		var next: Vector3 = center + Vector3(cos(orbit_angle), 0.15, sin(orbit_angle)) * _orbit_radius(orbit_index)
		_face(next - ship.position, delta * 5)
		ship.position = next
	var chart_opacity := 1.0
	var poi_text_alpha := 1.0
	var modern_chart: bool = is_instance_valid(chart_labels) and camera.viewing == &"overview"
	if modern_chart:
		var ratio: float = camera.zoom_scale / camera.chart_fitted_overview_zoom(settings)
		chart_opacity = ChartLabels.zoom_name_opacity(ratio)
		poi_text_alpha = ChartLabels.poi_name_opacity(ratio)
	var markers_started := FrameTiming.begin_work()
	var projection := camera.get_viewport().get_visible_rect()
	var blocked := not interactive or interception_pending or pinching or dragging or Time.get_ticks_msec() < gesture_block_until
	for index in markers:
		var button = markers[index]
		var point: Vector3 = objects[index].position
		var center := Spatial.project_world(camera, point, projection)
		var opening_labels := opening_motion != null and opening_ink > 0.03
		# Commit final chart visibility only once. Faded services used to
		# show then hide every frame even at a settled, fully zoomed-out view.
		var shown: bool = not focused and (not introducing or opening_labels) and center.is_finite() and objects[index].visible
		if not modern_chart: button.visible = shown
		button.set_state(button.completed,blocked,index==selected_index)
		var ignore := blocked
		if not center.is_finite():
			button.mouse_filter = MOUSE_FILTER_IGNORE if blocked else MOUSE_FILTER_STOP
			if modern_chart: button.visible = false
			selection_rings[index].sync(button, objects[index], not modern_chart or button.combat_contact)
			continue
		var occupied := false
		if modern_chart and not button.combat_contact and index != Evacuation.MARKER:
			var post: Dictionary = defense_view.get("invasion", {}).get("planets", {}).get(str(index), {})
			occupied = not post.is_empty() and not post.get("liberated", false)
			if button.get_meta("chart_occupied", false) != occupied:
				button.set_meta("chart_occupied", occupied)
				button.queue_redraw()
			var surface_site := false
			if not occupied and visual_data.assignments.has(index) and objects[index].has_meta("chart_planet_site"):
				var body: Node3D = objects[index]
				var site: Dictionary = body.get_meta("chart_planet_site")
				# The geographic site has a stable world direction, independent
				# of the slowly spinning decorative planet surface.
				var at: Vector3 = ChartLabels.Site.map_point(body, site)
				var site_screen := Spatial.project_world(camera, at, projection)
				if button.get_meta("chart_site_world", Vector3.INF) != at: button.set_meta("chart_site_world", at)
				surface_site = not site.orbital
				if site_screen.is_finite():
					center = site_screen
					point = at
				else:
					shown = false
			if not button.has_meta("chart_surface_site") or button.get_meta("chart_surface_site") != surface_site:
				button.set_meta("chart_surface_site", surface_site)
			var target_alpha := 1.0 if occupied else chart_opacity * ChartLabels.holo_edge_opacity(center, size)
			var old_alpha: float = button.get_meta("chart_alpha", target_alpha)
			var alpha := lerpf(old_alpha, target_alpha, 1.0 - exp(-12.0 * maxf(delta, 0.0)))
			if absf(alpha-target_alpha) < 0.001: alpha = target_alpha
			if old_alpha != alpha or not button.has_meta("chart_alpha"): button.set_meta("chart_alpha", alpha)
			if not is_equal_approx(button.modulate.a, alpha): button.modulate.a = alpha
			shown = shown and alpha > 0.002
			if alpha < 0.12: ignore = true
		elif modern_chart:
			if not button.has_meta("chart_holo"): button.set_meta("chart_holo", true)
			if button.modulate.a != 1.0: button.modulate.a = 1.0
		var filter_mode := MOUSE_FILTER_IGNORE if ignore else MOUSE_FILTER_STOP
		if button.mouse_filter != filter_mode: button.mouse_filter = filter_mode
		var top: Vector2 = camera.unproject_position(point+Vector3.UP*float(objects[index].get_meta("radius",0.65)))
		if modern_chart and index != Evacuation.MARKER and visual_data.assignments.has(index) and not occupied and objects[index].has_meta("chart_planet_site"):
			var site: Dictionary = objects[index].get_meta("chart_planet_site")
			var side := -1.0 if float(site.direction.x) < 0.0 else 1.0
			var radius: float = objects[index].get_meta("radius", 1.0)
			var pin := point + Vector3(side * (radius * 0.70 + 0.65), 0.4, -radius * 0.70 - 0.5)
			top = camera.unproject_position(pin)
		var lift := Vector2.ZERO if button.lattice_tag else Vector2(settings.label_offset.x, -absf(settings.label_offset.y))
		if modern_chart and index != Evacuation.MARKER:
			# One authored anchor, never relocate when a neighbor or HUD crosses it.
			# Lower the icon/leader continuously into the strategic overview plane.
			var ground_center := camera.unproject_position(Vector3(point.x, 0.0, point.z))
			button.position = ground_center.lerp(top + lift, chart_opacity) - button.icon_center
			center = ground_center.lerp(center, chart_opacity)
		elif index == Evacuation.MARKER and not defense_view.is_empty():
			# Evacuation starts close to the homeworld, whose integrity/Defenses
			# card occupies the upper anchor. Use a fixed lower model-relative
			# anchor for the convoy, never a free screen slot or HUD-relative offset.
			button.position = center + Vector2(-button.size.x * 0.5, 12.0)
		else:
			button.position = top + lift - Vector2(button.size.x * 0.5, button.size.y)
		if defense_view.is_empty() and not button.tactical and index != Evacuation.MARKER:
			for rect in hud_regions:
				if not rect.intersects(button.get_global_rect().grow(14)): continue
				if button.contrast and rect.position.y < get_viewport_rect().size.y * 0.5:
					button.position.y = rect.end.y + 15.0
				elif button.has_meta("protected_service"):
					button.position.y = rect.position.y - button.size.y - 15.0
				else:
					shown = false
					if not modern_chart: button.visible = false
		if not button.tactical and inspection_active and inspection_area.is_valid() and inspection_area.call().intersects(button.get_global_rect().grow(14)):
			shown = false
			if not modern_chart: button.visible = false
		if modern_chart and button.visible != shown: button.visible = shown
		selection_rings[index].sync(button, objects[index], not modern_chart or button.combat_contact)
		var anchor: Vector2 = center - button.position
		if not modern_chart or button.anchor_point != anchor:
			button.anchor_point = anchor
			button.queue_redraw()
	# Keep high-priority names readable when projections overlap. Warzone
	# places objective names before the smaller hostile contact markers.
	var placed_enemies: Array[Control] = []
	var label_order: Array = markers.keys() if defense_view.is_empty() else []
	if warzone_view != null:
		label_order.reverse()
	for index in label_order:
		var button = markers[index]
		if not defense_view.is_empty() or not button.visible or not button.contrast or button.tactical or index == Evacuation.MARKER: continue
		if system_variation.get("version") == 2: continue
		for other in placed_enemies:
			if button.get_global_rect().intersects(other.get_global_rect().grow(4)):
				var right: float = other.position.x + other.size.x + 5.0
				button.position.x = other.position.x - button.size.x - 5.0 if warzone_view != null and right + button.size.x > size.x else right
				button.anchor_point = camera.unproject_position(objects[index].position) - button.position
		placed_enemies.append(button)
	if is_instance_valid(feedback) and is_instance_valid(feedback.direction_caption):
		feedback.direction_caption.modulate.a = _map_label_opacity(chart_opacity, feedback.direction_arrow.position)
	FrameTiming.end_work("map_marker_projection", markers_started)
	var labels_started := FrameTiming.begin_work()
	if is_instance_valid(chart_labels): chart_labels.update(self, delta)
	if warzone_view != null and warzone_view.is_lattice():
		_space_lattice_names(placed_enemies)
	elif system_variation.get("version") == 2 or not defense_view.is_empty():
		_space_environment_markers(chart_opacity, poi_text_alpha)
	if is_instance_valid(convoy_route_visual):
		convoy_route_visual.project_beacon(self)
		var label_center: Vector2 = convoy_route_visual.extraction_label.get_global_rect().get_center() - global_position
		convoy_route_visual.extraction_label.modulate.a = _map_label_opacity(chart_opacity, label_center)
		if chart_opacity <= 0.001: convoy_route_visual.extraction_label.hide()
	FrameTiming.end_work("map_labels", labels_started)
	var edge_started := FrameTiming.begin_work()
	_refresh_edge_contacts()
	FrameTiming.end_work("map_edge_contacts", edge_started)
	var placement_started := FrameTiming.begin_work()
	# Read each Control rectangle once. Keep sibling order for equal priorities.
	var visible_markers: Array[Control] = []
	var boxes: Array[Rect2] = []
	for button in markers.values():
		if button.visible:
			visible_markers.append(button)
			boxes.append(button.get_rect())
	for index in markers:
		var button = markers[index]
		var behind := false
		var bounds: Rect2 = button.get_rect()
		for i in boxes.size():
			if not bounds.intersects(boxes[i]): continue
			var other = visible_markers[i]
			if other == button: continue
			if other.priority() > button.priority() or (other.priority() == button.priority() and other.get_index() > button.get_index()):
				behind = true
				break
		var name_was_visible: bool = button.planet_name.is_visible_in_tree()
		button.set_secondary(behind)
		# Do not resurrect names which the preceding collision pass rejected.
		if is_instance_valid(chart_labels): button.planet_name.visible = name_was_visible
		# Secondary emphasis can refresh marker styles after layout; it must
		# not bring back a suppressed map name or a screen-facing planet name.
		if is_instance_valid(chart_labels) and (settings.starfront_label_mode == 2 or button.get_meta("chart_occupied", false) or (button.combat_contact and chart_opacity <= 0.001)):
			button.planet_name.hide()
	FrameTiming.end_work("map_marker_overlap", placement_started)
	var summary_started := FrameTiming.begin_work()
	if is_instance_valid(sector_summary):
		var had_integrity: bool = sector_summary.shows_integrity()
		sector_summary.update(self, delta)
		# Layout can place a group beyond the old far plane in this frame.
		if sector_summary.required_far_depth(camera) > camera.far: _fit_stellar_depth()
		if had_integrity != sector_summary.shows_integrity() and is_instance_valid(defense_effects):
			defense_effects._place_homeworld()

	FrameTiming.end_work("map_sector_summary", summary_started)


func _refresh_edge_contacts() -> void:
	if defense_view.is_empty() or focused or introducing or presentation_blocked or camera.viewing != &"overview":
		edge_contacts.clear()
		return
	var subjects: Array[Dictionary] = []
	var reserved: Array = []
	for rect: Rect2 in hud_regions:
		reserved.append(Rect2(rect.position - global_position, rect.size).grow(4.0))
	if inspection_active and inspection_area.is_valid():
		var rect: Rect2 = inspection_area.call()
		reserved.append(Rect2(rect.position - global_position, rect.size))
	if is_instance_valid(defense_effects) and defense_effects.home_panel.visible:
		var rect: Rect2 = defense_effects.home_panel.get_global_rect()
		reserved.append(Rect2(rect.position - global_position, rect.size))
	if is_instance_valid(feedback):
		# Use current projection, not the previous child process frame.
		feedback.update_direction(camera.unproject_position(ship.global_position), camera.is_position_behind(ship.global_position))
		if feedback.direction_arrow.visible:
			reserved.append(Rect2(feedback.direction_arrow.position - Vector2(32, 32), Vector2(64, 64)))
		else:
			reserved.append(Rect2(camera.unproject_position(ship.global_position) - Vector2(18, 18), Vector2(36, 36)))
	for index in markers:
		var marker = markers[index]
		if marker.visible:
			var rect: Rect2 = marker.get_global_rect()
			reserved.append(Rect2(rect.position - global_position, rect.size))
			if marker.planet_name.visible:
				var label_rect: Rect2 = marker.planet_name.get_global_rect()
				reserved.append(Rect2(label_rect.position - global_position, label_rect.size))
		if not _defense_hostile(index) or not objects[index].visible or marker.completed: continue
		var at: Vector3 = objects[index].global_position
		var projected := Spatial.project_world(camera, at, Rect2(Vector2.ZERO, size))
		if marker.visible and projected.is_finite() and Rect2(Vector2.ZERO, size).grow(-8.0).has_point(projected): continue
		var kind := "missile" if missile_ids.has(index) else ("mothership" if marker.urgent else "enemy")
		subjects.append({"index": index, "world": at, "kind": kind})
	# Critical contacts get first choice of unobstructed space.
	subjects.sort_custom(func(a, b): return (0 if a.kind == "mothership" else (1 if a.kind == "missile" else 2)) < (0 if b.kind == "mothership" else (1 if b.kind == "missile" else 2)))
	edge_contacts.refresh(camera, subjects, reserved)


func _player_locator_hit(point: Vector2) -> bool:
	return is_instance_valid(feedback) and feedback.direction_arrow.visible \
		and point.distance_to(global_position + feedback.direction_arrow.position) <= 32.0


func _recenter_player() -> void:
	if not _zoom_enabled() or not is_instance_valid(ship): return
	var target: Vector3 = ship.position - settings.overview_target
	camera.pan_offset = Vector2(target.x, target.z)
	camera.overview(settings)


func _space_environment_markers(chart_opacity: float, poi_text_alpha := 1.0) -> void:
	if not defense_view.is_empty() and is_instance_valid(chart_labels):
		# Keep every world anchor and touch target fixed. Only move contact
		# captions, giving the mothership first choice in crowded openings.
		var occupied := hud_regions.duplicate()
		var projected: Array = []
		for index in markers:
			var marker = markers[index]
			if not marker.visible: continue
			occupied.append(marker.get_global_rect())
			if marker.urgent: projected.push_front(index)
			else: projected.append(index)
		var viewport_bounds := get_global_rect()
		for index in projected:
			var marker = markers[index]
			var label: Label = marker.planet_name
			var alpha := chart_opacity if marker.combat_contact or index == Evacuation.MARKER else poi_text_alpha
			if settings.starfront_label_mode == 2 or marker.get_meta("chart_occupied", false): alpha = 0.0
			var minimum := label.get_combined_minimum_size()
			var at := Vector2((marker.size.x - minimum.x) * 0.5, -minimum.y - 4.0)
			var shown := alpha > 0.001 and not label.text.is_empty()
			if shown and marker.combat_contact:
				shown = false
				for offset: Vector2 in [at, Vector2(at.x, marker.size.y + 4.0)]:
					var plate := Rect2(marker.global_position + offset, minimum).grow_individual(6, 2, 6, 2)
					if not viewport_bounds.encloses(plate): continue
					var blocked := false
					for other in occupied:
						if other.intersects(plate):
							blocked = true
							break
					if blocked: continue
					occupied.append(plate)
					at = offset
					shown = true
					break
			if label.size != minimum or label.position != at or not is_equal_approx(label.modulate.a, alpha) or label.visible != shown:
				label.size = minimum
				label.position = at
				label.modulate.a = alpha
				label.visible = shown
				marker.queue_redraw()
		return
	var placed: Array = hud_regions.duplicate()
	var defensive := not defense_view.is_empty()
	if is_instance_valid(chart_labels) and chart_labels.visible:
		for rect: Rect2 in chart_labels.footprints:
			placed.append(Rect2(rect.position + global_position, rect.size).grow(4.0))
	if is_instance_valid(defense_effects) and is_instance_valid(defense_effects.home_panel) and defense_effects.home_panel.visible:
		placed.append(defense_effects.home_panel.get_global_rect())
	var visible: Array = markers.keys().filter(func(index): return markers[index].visible)
	if visible.is_empty(): return
	var bounds := get_global_rect().grow(-4.0)
	if inspection_active and inspection_area.is_valid(): placed.append(inspection_area.call())
	if defensive:
		_space_defense_markers(visible, bounds, placed, chart_opacity)
		return
	visible.sort_custom(func(a, b): return markers[a].priority() > markers[b].priority())
	for index in visible:
		var marker: Control = markers[index]
		var anchor: Vector2 = marker.position + marker.anchor_point
		if not Rect2(Vector2.ZERO, size).grow(12).has_point(anchor): continue
		var box := marker.get_global_rect()
		var step := box.size.x * 0.76
		var offsets := [Vector2.ZERO, Vector2(-step, 0), Vector2(step, 0),
			Vector2(0, -box.size.y - 4), Vector2(0, box.size.y + 4), Vector2(-step, box.size.y),
			Vector2(step, box.size.y)]
		for offset in offsets:
			var position: Vector2 = (box.position + offset).clamp(bounds.position, bounds.end - box.size)
			var candidate := Rect2(position, box.size)
			if placed.any(func(other): return other.grow(3.0).intersects(candidate)): continue
			marker.global_position = position
			marker.anchor_point = anchor - marker.position
			placed.append(candidate)
			break


func _defense_marker_order(index: int) -> int:
	if is_instance_valid(chart_labels):
		if index == Evacuation.MARKER: return 5
		if markers[index].urgent: return 4
		if markers[index].combat_contact: return 3
		if markers[index].get_meta("chart_occupied", false): return 2
	if index == Evacuation.MARKER: return 3
	if markers[index].urgent: return 2
	return 0 if markers[index].completed else 1


func _space_defense_markers(visible: Array, bounds: Rect2, placed: Array, chart_opacity: float) -> void:
	# Allocate actual touch targets before optional names. A long urgent
	# label must not suppress a usable station icon in the same cluster.
	visible.sort_custom(func(a: int, b: int):
		var first := _defense_marker_order(a)
		var second := _defense_marker_order(b)
		return a < b if first == second else first > second)
	var accepted: Array[int] = []
	for index in visible:
		var marker = markers[index]
		var anchor: Vector2 = marker.global_position + marker.anchor_point
		var box: Rect2 = marker.get_global_rect()
		if not bounds.grow(8.0).has_point(anchor):
			marker.hide()
			continue
		var candidates: Array[Rect2] = [box]
		# Service icons can choose a few fixed, nearby model-relative anchors
		# if their preferred projection is occupied. No screen-edge clamping or
		# floating HUD slots. Their leader always terminates at the real model.
		if index >= 0 and not marker.combat_contact and not marker.completed:
			var half: Vector2 = box.size * 0.5
			for offset in [Vector2(0, half.y + 12), Vector2(-half.x - 12, 0),
					Vector2(half.x + 12, 0), Vector2(-half.x - 12, half.y + 12),
					Vector2(half.x + 12, half.y + 12), Vector2(0, -half.y - 12)]:
				candidates.append(Rect2(anchor + offset - half, box.size))
		var found := false
		var named_service: bool = is_instance_valid(chart_labels) and settings.starfront_label_mode != 2 and not marker.combat_contact and index != Evacuation.MARKER and not marker.get_meta("chart_occupied", false)
		var name_size: Vector2 = marker.planet_name.get_minimum_size()
		if named_service:
			marker.planet_name.size = name_size
			# Include the complete compact holo tag in candidate placement.
			var shift := name_size.x * 0.5 + 14.0
			for offset in [Vector2(shift, -44), Vector2(-shift, -44), Vector2(shift, 26), Vector2(-shift, 26)]:
				candidates.append(Rect2(anchor + offset - box.size * 0.5, box.size))
		for candidate in candidates:
			var footprint := candidate
			if named_service:
				var name_rect := Rect2(candidate.position + Vector2((candidate.size.x - name_size.x) * 0.5, -name_size.y - 4.0), name_size)
				footprint = footprint.merge(name_rect.grow(6.0))
			if not bounds.encloses(footprint): continue
			var reservations: Array = placed
			if is_instance_valid(chart_labels) and (marker.combat_contact or marker.get_meta("chart_occupied", false)):
				reservations = placed.filter(func(area: Rect2):
					return not chart_labels.footprints.any(func(rect: Rect2):
						return Rect2(rect.position + global_position, rect.size).grow(4.0) == area))
			if reservations.any(func(area: Rect2): return area.intersects(footprint)): continue
			marker.global_position = candidate.position
			marker.anchor_point = anchor - marker.global_position
			placed.append(footprint)
			accepted.append(index)
			found = true
			break
		marker.visible = found
	for key in _name_dwell.keys():
		if not accepted.has(key): _name_dwell.erase(key)
	# Names claim only remaining negative space, never a selectable icon.
	for index in accepted:
		var marker = markers[index]
		if not marker.tactical and index != Evacuation.MARKER: continue
		var label: Label = marker.planet_name
		if (is_instance_valid(chart_labels) and (settings.starfront_label_mode == 2 or marker.get_meta("chart_occupied", false))) or (chart_opacity <= 0.001 and (not is_instance_valid(chart_labels) or marker.combat_contact or index == Evacuation.MARKER)):
			label.hide()
			continue
		label.position = Vector2((marker.size.x - label.size.x) * 0.5, -label.size.y - 4.0)
		if is_instance_valid(chart_labels) and not marker.combat_contact and index != Evacuation.MARKER:
			label.modulate.a = 1.0
			label.show()
			continue
		var label_rect := label.get_global_rect()
		var alpha := 1.0 if index == Evacuation.MARKER or marker.highlighted() or marker.urgent else 0.0
		var post: Dictionary = defense_view.get("invasion", {}).get("planets", {}).get(str(index), {})
		if settings.starfront_label_mode == 0:
			if not marker.combat_contact and index >= 0: alpha = 1.0
		elif settings.starfront_label_mode == 1:
			if not post.is_empty() and not post.get("liberated", false):
				alpha = 1.0
			elif index >= 0 and not marker.combat_contact:
				alpha = maxf(alpha, _starfront_name_alpha(index, marker.position + marker.anchor_point))
		if is_instance_valid(chart_labels):
			# The hologram is one instrument: icon, name and leader fade together.
			# Threat names appear at the same tier but their icons never fade out.
			alpha = chart_opacity if marker.combat_contact or index == Evacuation.MARKER else 1.0
		else:
			alpha = _map_label_opacity(alpha * chart_opacity, label_rect.get_center() - global_position)
		label.modulate.a = alpha
		label.visible = alpha > 0.001 and not label.text.is_empty() and bounds.encloses(label_rect) \
			and not placed.any(func(area: Rect2): return area.intersects(label_rect))
		if label.visible: placed.append(label_rect)


func _map_label_opacity(zoom_alpha: float, point: Vector2) -> float:
	return zoom_alpha * ChartLabels.screen_name_opacity(point, size) if is_instance_valid(chart_labels) else zoom_alpha


static func _defense_marker_slot(box: Rect2, bounds: Rect2, placed: Array) -> Rect2:
	var limit := (bounds.end - box.size).max(bounds.position)
	var preferred := Rect2(box.position.clamp(bounds.position, limit), box.size)
	var blocked := func(candidate: Rect2) -> bool:
		return placed.any(func(area: Rect2): return area.grow(3.0).intersects(candidate))
	if not blocked.call(preferred): return preferred
	var choices: Array[Vector2] = []
	for area: Rect2 in placed:
		choices.append(Vector2(area.position.x - box.size.x - 4.0, box.position.y))
		choices.append(Vector2(area.end.x + 4.0, box.position.y))
		choices.append(Vector2(box.position.x, area.position.y - box.size.y - 4.0))
		choices.append(Vector2(box.position.x, area.end.y + 4.0))
	var best := Rect2()
	var distance := INF
	for choice in choices:
		var position := choice.clamp(bounds.position, limit)
		var offset := position.distance_squared_to(box.position)
		if offset >= distance: continue
		var candidate := Rect2(position, box.size)
		if blocked.call(candidate): continue
		best = candidate
		distance = offset
	return best


# The map keeps compact icons selectable when nearby labels would overlap.
func _space_lattice_names(visible_markers: Array[Control]) -> void:
	var occupied_names: Array[Rect2] = []
	# The final mission label claims space before lesser station names.
	var ordered := visible_markers.duplicate()
	ordered.sort_custom(func(a, b): return a.warzone_importance > b.warzone_importance)
	for marker in ordered:
		if not marker.lattice_tag or not marker.lattice_show_name:
			continue
		var name_rect: Rect2 = marker.planet_name.get_global_rect()
		var blocked: bool = not get_global_rect().encloses(name_rect)
		for rect in hud_regions:
			if rect.intersects(name_rect):
				blocked = true
				break
		if marker.warzone_importance != 2:
			for other in visible_markers:
				if other != marker and other.get_global_rect().grow(4).intersects(name_rect):
					blocked = true
					break
		for area in occupied_names:
			if area.intersects(name_rect):
				blocked = true
				break
		marker.set_lattice_name_occluded(blocked)
		if not blocked or marker.highlighted(): occupied_names.append(name_rect)


func _select_destination(index: int) -> void:
	selected_index = index
	_refresh_orbit_ink()
	for key in markers:
		var marker = markers[key]
		marker.set_state(marker.completed,marker.unavailable,key==index)


func _face(direction: Vector3, weight: float = 1.0) -> void:
	if direction.length_squared() < 0.00001:
		return
	var forward := direction.normalized()
	var bank: float = 0.0
	if traveling:
		bank = clampf(ship.basis.x.signed_angle_to(forward, Vector3.UP) * 0.18, -0.16, 0.16)
	var basis_to: Basis = _facing_basis(direction, bank)
	ship.quaternion = ship.quaternion.slerp(basis_to.get_rotation_quaternion(), clampf(weight, 0, 1))


func _facing_basis(direction: Vector3, bank: float = 0.0) -> Basis:
	var forward := direction.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	return Basis(forward, side.cross(forward), side) * Basis(Vector3.RIGHT, bank)


func travel(index: int) -> void:
	if inspection_active or is_instance_valid(decoy_preview): return
	if not interactive or interception_pending or pinching or Time.get_ticks_msec() < gesture_block_until or not markers.has(index) or markers[index].disabled:
		return
	if markers[index].has_meta("warzone_ally") or index == Evacuation.MARKER:
		inspect_requested.emit(index)
		return
	if before_travel.is_valid() and not before_travel.call(index):
		return
	var intercepted: bool = intercept_travel.is_valid() and intercept_travel.call(index)
	if not interactive or focused: return
	_select_destination(index)
	feedback.acknowledge(objects[index].position,float(objects[index].get_meta("radius",0.65)),markers[index].accent)
	var destination: Vector3 = objects[index].position + (Vector3(_orbit_radius(index), 0.15, 0) if defense_view.is_empty() or not _defense_hostile(index) else Vector3.ZERO)
	if destination_for.is_valid(): destination = destination_for.call(index, ship.position, destination)
	_start_journey(destination, index, intercepted)


# Free movement uses exactly the same presentation and interception path as PoI travel.
# The coordinator authorizes intent; this map never changes expedition state.
func travel_to_position(point: Vector3, check_eligibility: bool = true) -> void:
	if inspection_active or is_instance_valid(decoy_preview): return
	if not interactive or interception_pending or focused:
		return
	if check_eligibility and before_free_travel.is_valid() and not before_free_travel.call(point):
		return
	var intercepted: bool = check_eligibility and intercept_free_travel.is_valid() and intercept_free_travel.call(point)
	if not interactive or focused: return
	_select_destination(-1)
	feedback.acknowledge(point,0.45,Color("8de8ff"))
	_start_journey(point, -3, intercepted)


func _start_journey(destination: Vector3, index: int, intercepted: bool) -> void:
	if motion and motion.is_valid(): motion.kill()
	if not traveling: feedback.set_travel(true)
	traveling = true
	interception_pending = intercepted
	travel_started.emit()
	orbit_index = -1
	var origin: Vector3 = ship.position
	var path := PackedVector3Array([origin, destination])
	if route_for.is_valid() and not intercepted:
		path = route_for.call(origin, destination, index)
		if path.size() < 2:
			traveling = false
			feedback.set_travel(false)
			_clear_route()
			_select_destination(-1)
			route_blocked.emit()
			return
		_project_route(path)
	travel_direction = path[1] - origin
	var seconds: float = origin.distance_to(destination) / physical_speed if physical_speed > 0 else travel_duration
	motion = create_tween().set_trans(Tween.TRANS_LINEAR if physical_speed > 0 else Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if warzone_view != null: motion.set_ignore_time_scale(true)
	if intercepted:
		var fraction := minf(0.5 / maxf(travel_duration, 0.6), 0.8)
		motion.tween_property(ship, "position", origin.lerp(destination, fraction), 0.5 / StrategicActivity.PLAYBACK_SPEED)
		motion.tween_callback(_impact)
		motion.tween_interval(1.0)
		motion.tween_callback(func(): traveling = false; interrupted.emit())
	else:
		if route_for.is_valid() and physical_speed > 0:
			_tween_route(path)
		elif physical_speed > 0 and speed_profile.is_valid():
			var distance := origin.distance_to(destination)
			var consumed := 0.0
			for segment in speed_profile.call(distance):
				consumed += segment.x
				var point: Vector3 = origin.lerp(destination,minf(1.0,consumed/maxf(0.000001,distance)))
				motion.tween_property(ship,"position",point,maxf(0.001,segment.x/(physical_speed*segment.y*StrategicActivity.PLAYBACK_SPEED)))
				motion.tween_callback(func(): travel_boundary.emit())
		else:
			motion.tween_property(ship, "position", destination, maxf(0.001, seconds / StrategicActivity.PLAYBACK_SPEED))
		motion.tween_callback(func():
			traveling = false
			_clear_route()
			feedback.set_travel(false,true)
			if index == -3:
				free_arrived.emit()
			else:
				var object: Node3D = objects[index]
				var berth := object.get_node_or_null("StationPresentation/DockingPort") as Marker3D
				var contact := berth.global_position if berth != null and camera.viewing == &"destination" else object.position
				feedback.acknowledge(contact,float(object.get_meta("radius",0.65)),markers[index].accent)
				orbit_index = index
				orbit_angle = 0.0
				arrived.emit(index))


func _project_route(path: PackedVector3Array) -> void:
	if not is_instance_valid(route_projection) or route_projection.get_parent() != visual_root:
		route_projection = RouteProjection.new()
		route_projection.name = "PlayerRouteProjection"
		visual_root.add_child(route_projection)
	route_projection.project(path)

func _clear_route() -> void:
	if is_instance_valid(route_projection): route_projection.clear()

func _tween_route(path: PackedVector3Array) -> void:
	var total := Routes.length(path)
	var profiles: Array[Vector2] = speed_profile.call(total) if speed_profile.is_valid() else [Vector2(total, 1.0)]
	var profile_index := 0
	var profile_remaining := profiles[0].x if not profiles.is_empty() else 0.0
	for i in range(1, path.size()):
		var from := path[i - 1]
		var to := path[i]
		var direction := to - from
		motion.tween_callback(func(): travel_direction = direction)
		var remaining := direction.length()
		while remaining > 0.000001:
			var distance := minf(remaining, profile_remaining)
			var point := from.move_toward(to, distance)
			motion.tween_property(ship, "position", point, distance / (physical_speed * profiles[profile_index].y * StrategicActivity.PLAYBACK_SPEED))
			motion.tween_callback(func(): travel_boundary.emit())
			from = point
			remaining -= distance
			profile_remaining -= distance
			if profile_remaining <= 0.000001:
				if profile_index + 1 < profiles.size():
					profile_index += 1
					profile_remaining = profiles[profile_index].x
				else: profile_remaining = INF

func apply_navigation_position(point: Vector3) -> void:
	_clear_route()
	if motion and motion.is_valid(): motion.kill()
	traveling = false
	orbit_index = -1
	ship.position = point
	if is_instance_valid(feedback): feedback.set_travel(false)

func retarget_pursuit(index: int, destination: Vector3) -> void:
	if traveling:
		_start_journey(destination, index, false)


func _impact() -> void:
	_clear_route()
	feedback.set_travel(false)
	_select_destination(-1)
	_clear_impact()
	var layer := CanvasLayer.new()
	impact_layer = layer
	layer.layer = 100
	add_child(layer)
	var flash := ColorRect.new()
	flash.color = Color(1, 0, 0, 0)
	flash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	flash.mouse_filter = MOUSE_FILTER_STOP
	layer.add_child(flash)
	var effect := create_tween()
	impact_motion = effect
	effect.tween_method(func(progress: float):
		# Retain the existing interception's two red pulses and decaying impact shake.
		var first: float = maxf(0.0, 1.0 - absf(progress - 0.06) / 0.06)
		var second: float = maxf(0.0, 1.0 - absf(progress - 0.24) / 0.06)
		flash.color.a = 0.35 * maxf(first, second)
		camera.h_offset = sin(progress * 93.0) * 0.12 * (1.0 - progress)
		camera.v_offset = sin(progress * 127.0) * 0.12 * (1.0 - progress)
	, 0.0, 1.0, 1.0)
	effect.tween_callback(_clear_impact)


func focus(index: int) -> void:
	var preserve := keep_activity_focus and focused and selected_index == index
	keep_activity_focus = false
	if preserve: return
	_restore_tactical()
	focus_orbit_enabled = true
	orbit_velocity = Vector2.ZERO
	_end_pinch()
	focused = true
	interactive = false
	if not objects.has(index):
		return
	_select_destination(index)
	focus_target = objects[index].position
	focus_offset = settings.destination_offset*maxf(1.0,float(objects[index].get_meta("radius",0.0))*1.2)
	camera.focus(focus_target, settings, float(objects[index].get_meta("radius", 0.0)))


func overview() -> void:
	keep_activity_focus = false
	interception_pending = false
	_restore_tactical()
	focus_orbit_enabled = false
	orbit_pointer = -2
	orbit_velocity = Vector2.ZERO
	if motion and motion.is_valid():
		motion.kill()
	traveling = false
	if is_instance_valid(feedback): feedback.set_travel(false)
	_select_destination(-1)
	focused = false
	interactive = true
	camera.overview(settings)


func set_active(active: bool) -> void:
	if not active: sun_lens.disable()
	if is_instance_valid(background): background.set_active(active)
	if not active:
		_end_pinch()
	visible = active
	if is_instance_valid(feedback):
		feedback.set_process(active)
		if not active: feedback.cancel()
	set_process(active)
	# Keeping the map mounted preserves its camera and strategic visuals. Park
	# the entire 3D presentation while another scene owns the screen.
	viewport.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active and not report_suspended else SubViewport.UPDATE_DISABLED


func set_report_suspended(suspended: bool) -> void:
	if report_suspended == suspended: return
	report_suspended = suspended
	if suspended: consume_gesture()
	if is_instance_valid(viewport):
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible and not suspended else SubViewport.UPDATE_DISABLED


func depart() -> void:
	traveling = true
	orbit_index = -1
	var flyby: Vector3 = camera.position + camera.basis.x * settings.departure_side_offset
	var direction: Vector3 = (flyby - ship.position).normalized()
	travel_direction = direction
	motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var end: Vector3 = ship.position + direction * settings.departure_speed * settings.departure_duration
	motion.tween_property(ship, "position", end, settings.departure_duration)


func _zoom_enabled() -> bool:
	return (
		_ui_touches.is_empty() and not _ui_mouse_down and
		is_visible_in_tree() and interactive and not focused and not inspection_active
		and camera.viewing == &"overview" and not (camera.motion and camera.motion.is_running())
		and (not input_allowed.is_valid() or input_allowed.call())
	)


func _unhandled_input(event: InputEvent) -> void:
	if not _zoom_enabled():
		return
	if event is InputEventMouseButton and event.pressed and get_global_rect().has_point(event.position):
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step: float = 1.0 + settings.wheel_zoom_step
			camera.zoom_by(step if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / step)
			get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture and get_global_rect().has_point(event.position):
		camera.zoom_by(event.factor)
		get_viewport().set_input_as_handled()


var _dismiss_pointer := -2
var _destination_pointer := -2
var _destination_press := Vector2.ZERO
var _destination_dragged := false
var ui_gesture_region: Callable
var _ui_touches: Dictionary = {}
var _ui_mouse_down := false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_ui_touches.clear()
		_ui_mouse_down = false
		_dismiss_pointer = -2
		_destination_pointer = -2
		_cancel_map_pointer()


func _cancel_map_pointer() -> void:
	_destination_dragged = true
	_end_pinch()
	orbit_pointer = -2
	orbit_velocity = Vector2.ZERO


func _ui_owns_gesture(event: InputEvent) -> bool:
	var owned := not _ui_touches.is_empty() or _ui_mouse_down
	if event is InputEventScreenTouch:
		if event.pressed and (owned or _point_owned_by_ui(event.position)):
			_ui_touches[event.index] = true
			_cancel_map_pointer()
			return true
		if not event.pressed and _ui_touches.erase(event.index): return true
	elif event is InputEventMouseButton and event.device != -1 and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and (owned or _point_owned_by_ui(event.position)):
			_ui_mouse_down = true
			_cancel_map_pointer()
			return true
		if not event.pressed and _ui_mouse_down:
			_ui_mouse_down = false
			return true
	return owned


func _point_owned_by_ui(at: Vector2) -> bool:
	return (input_allowed.is_valid() and not input_allowed.call()) or point_is_reserved(at) \
		or (ui_gesture_region.is_valid() and ui_gesture_region.call(at))

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	# Finish an existing UI gesture first. A new press outside an inspection
	# belongs to the inspection, so it can also consume the matching release.
	if (not _ui_touches.is_empty() or _ui_mouse_down) and _ui_owns_gesture(event): return
	var pointer := -2
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		pointer = event.index
	elif event is InputEventMouseButton and event.device != -1 and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = -1
	if _dismiss_pointer != -2:
		if pointer == _dismiss_pointer or (event is InputEventMouseButton and event.device == -1):
			if not event is InputEventScreenDrag and not event.pressed and pointer == _dismiss_pointer:
				_dismiss_pointer = -2
				gesture = Gesture.IDLE
			get_viewport().set_input_as_handled()
			return
		if pointer != -2:
			get_viewport().set_input_as_handled()
			return
	if inspection_active and (not input_allowed.is_valid() or input_allowed.call()):
		if pointer != -2 and not event is InputEventScreenDrag and event.pressed \
			and not point_is_reserved(event.position) \
			and (not inspection_area.is_valid() or not inspection_area.call().has_point(event.position)):
			_dismiss_pointer = pointer
			consume_gesture()
			get_viewport().set_input_as_handled()
			inspection_dismissed.emit()
		return
	if _ui_owns_gesture(event): return
	if gesture == Gesture.CONSUMED:
		if (event is InputEventScreenTouch or event is InputEventMouseButton) and not event.pressed:
			gesture = Gesture.IDLE
			get_viewport().set_input_as_handled()
			return
		# A new physical press after keyboard Back is a fresh gesture.
		if pointer == -2 or event is InputEventScreenDrag or not event.pressed: return
		gesture = Gesture.IDLE
	if _destination_leave_input(event, pointer): return
	if focused and focus_orbit_enabled and is_visible_in_tree() and (not input_allowed.is_valid() or input_allowed.call()):
		_focus_input(event)
		return
	if not _zoom_enabled():
		_end_pinch()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if point_is_reserved(event.position) or not get_global_rect().has_point(event.position): return
			if touches.is_empty():
				drag_origin = event.position
				hold_index = nearest_marker(event.position)
				hold_started = Time.get_ticks_msec()
				hold_fired = false
				gesture = Gesture.PRESS
			touches[event.index] = event.position
			if touches.size() >= 2:
				pinching = true
				gesture = Gesture.PINCH
				hold_index = -1
				pinch_distance = _touch_distance()
				_begin_overview_pair()
				_block_markers()
			# Capture presses as well as releases so native Button activation cannot duplicate the map intent.
			get_viewport().set_input_as_handled()
		else:
			if not touches.has(event.index): return
			var tap: bool = not hold_fired and not pinching and not dragging and event.position.distance_to(drag_origin) < settings.pan_drag_threshold
			touches.erase(event.index)
			if pinching:
				_begin_overview_pair()
				pinch_distance = _touch_distance()
			if tap and touches.is_empty(): _touch_tap(event.position)
			if pinching or dragging: gesture_block_until = Time.get_ticks_msec() + 180
			if touches.is_empty(): _end_pinch()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and touches.has(event.index):
		var previous: Vector2 = touches[event.index]
		touches[event.index] = event.position
		if pinching:
			var distance: float = _touch_distance()
			if not defense_view.is_empty(): _update_overview_pair()
			elif distance > 1.0 and pinch_distance > 1.0: camera.zoom_by(distance / pinch_distance)
			pinch_distance = distance
			get_viewport().set_input_as_handled()
		elif touches.size() == 1: _drag_map(previous, event.position)
	elif event is InputEventMouseButton and event.device != -1 and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if point_is_reserved(event.position) or not get_global_rect().has_point(event.position): return
			mouse_down = true
			drag_origin = event.position
			hold_index = nearest_marker(event.position)
			hold_started = Time.get_ticks_msec()
			hold_fired = false
			gesture = Gesture.PRESS
			get_viewport().set_input_as_handled()
		elif mouse_down:
			var tap: bool = not hold_fired and not dragging and event.position.distance_to(drag_origin) < settings.pan_drag_threshold
			if tap: _tap_at(event.position)
			if dragging: gesture_block_until = Time.get_ticks_msec() + 180
			_end_pinch()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != -1:
		if mouse_down: _drag_map(event.position - event.relative, event.position)
		var nearest: int = nearest_marker(event.position)
		for index in markers: markers[index]._set_hovered(index == nearest)


# Treat an outside press/release as a dismissal, not a navigation gesture.
# Keep existing orbit behavior for drags, and never close on multitouch.
func _destination_leave_input(event: InputEvent, pointer: int) -> bool:
	var allowed := destination_dismiss_allowed.is_valid() and bool(destination_dismiss_allowed.call())
	if _destination_pointer != -2:
		if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == -1:
			get_viewport().set_input_as_handled()
			return true
		if event is InputEventScreenDrag or event is InputEventMouseMotion:
			if pointer == _destination_pointer or (event is InputEventMouseMotion and _destination_pointer == -1):
				if event.position.distance_to(_destination_press) >= settings.pan_drag_threshold:
					_destination_dragged = true
				if allowed and focus_orbit_enabled: _focus_input(event)
				get_viewport().set_input_as_handled()
				return true
		elif pointer != -2:
			if pointer != _destination_pointer:
				if event.pressed: _destination_dragged = true
				get_viewport().set_input_as_handled()
				return true
			if not event.pressed:
				var leave: bool = allowed and not _destination_dragged \
					and event.position.distance_to(_destination_press) < settings.pan_drag_threshold \
					and _outside_destination(event.position)
				_destination_pointer = -2
				orbit_pointer = -2
				get_viewport().set_input_as_handled()
				if leave:
					consume_gesture()
					destination_dismissed.emit()
				return true
			get_viewport().set_input_as_handled()
			return true
		return false
	if not allowed or pointer == -2 or event is InputEventScreenDrag or not event.pressed:
		return false
	if not _outside_destination(event.position): return false
	_destination_pointer = pointer
	_destination_press = event.position
	_destination_dragged = false
	if focus_orbit_enabled: _focus_input(event)
	get_viewport().set_input_as_handled()
	return true


func _outside_destination(point: Vector2) -> bool:
	return get_global_rect().has_point(point) and not point_is_reserved(point) \
		and (not inspection_area.is_valid() or not inspection_area.call().has_point(point))


# The same nearest-target arbitration is used for native touch, mouse and GUI hit tests.
func nearest_marker(point: Vector2) -> int:
	if is_instance_valid(decoy_preview): return -1
	if point_is_reserved(point) or not get_global_rect().has_point(point): return -1
	if _player_locator_hit(point) or edge_contacts.hit(point - global_position): return -1
	var nearest: int = -1
	var distance: float = INF
	for index in markers:
		var button = markers[index]
		if button.disabled or button.unavailable or not button.is_visible_in_tree() or button.modulate.a < 0.12: continue
		# Explicit taps inside the critical convoy icon beat adjacent world-anchor
		# hit halos, matching its priority in the visible marker layout.
		if (index == Evacuation.MARKER or not defense_view.is_empty()) and button.get_global_rect().has_point(point): return index
		var candidate: float = button.hit_distance(point - button.global_position)
		if candidate == INF: continue
		if candidate < distance or (is_equal_approx(candidate,distance) and index > nearest):
			nearest = index
			distance = candidate
	return nearest


# A short native touch uses the same legal travel path as a mouse click.
func _touch_tap(point: Vector2) -> void:
	_tap_at(point)

func consume_gesture() -> void:
	_end_pinch()
	gesture = Gesture.CONSUMED

func _tap_at(point: Vector2) -> void:
	if is_instance_valid(decoy_preview): return
	if inspection_active:
		inspection_dismissed.emit()
		return
	if interception_pending or point_is_reserved(point) or Time.get_ticks_msec() < gesture_block_until: return
	if _player_locator_hit(point):
		_recenter_player()
		return
	if edge_contacts.hit(point - global_position): return
	var index: int = nearest_marker(point)
	if index != -1:
		travel(index)
		return
	# Completed tags, ships and celestial objects never turn into empty-space movement.
	for button in markers.values():
		if button.visible and button.hit_distance(point-button.global_position) != INF: return
	if _point_on_object(point): return
	var target: Vector3 = screen_to_navigation(point)
	free_move_requested.emit(target)


func screen_to_navigation(point: Vector2) -> Vector3:
	var target := _project_navigation_plane(point)
	var bounds := Layout.bounds(layout_expansion, settings.system_bounds)
	if warzone_view != null and warzone_view.is_lattice():
		for node in warzone_view.objectives:
			bounds = bounds.expand(Vector2(node.position.x, node.position.z))
		bounds = bounds.grow(3.0)
	return Vector3(clampf(target.x,bounds.position.x,bounds.end.x-0.001),0,clampf(target.z,bounds.position.y,bounds.end.y-0.001))

func _project_navigation_plane(point: Vector2) -> Vector3:
	var local: Vector2 = point - global_position
	var origin: Vector3 = camera.project_ray_origin(local)
	var direction: Vector3 = camera.project_ray_normal(local)
	if absf(direction.y) < 0.0001: return ship.position
	return origin + direction * (-origin.y/direction.y)

func decoy_point() -> Vector3:
	return _project_navigation_plane(get_global_rect().get_center())


func _point_on_object(point: Vector2) -> bool:
	var local: Vector2 = point-global_position
	var models: Array = objects.values()
	models.append(ship)
	for model in models:
		if not model.visible: continue
		var at: Vector3 = model.position
		if camera.is_position_behind(at): continue
		var center: Vector2 = camera.unproject_position(at)
		var edge: Vector2 = camera.unproject_position(at+camera.basis.x*float(model.get_meta("radius",0.65)))
		if local.distance_to(center) < maxf(12,center.distance_to(edge)): return true
	return false


func _drag_map(previous: Vector2, current: Vector2) -> void:
	if not dragging and current.distance_to(drag_origin) < settings.pan_drag_threshold:
		return
	if not dragging:
		hold_index = -1
		gesture = Gesture.DRAG
		dragging = true
		_block_markers()
		previous = drag_origin
	camera.pan_screen(previous - global_position, current - global_position)
	gesture_block_until = Time.get_ticks_msec() + 180
	get_viewport().set_input_as_handled()


func _block_markers() -> void:
	for index in markers:
		if not pinch_disabled.has(index):
			pinch_disabled[index] = markers[index].disabled
		markers[index].disabled = true


func _touch_distance() -> float:
	var points: Array = touches.values()
	return points[0].distance_to(points[1]) if points.size() == 2 else 0.0


func _overview_rotation_allowed() -> bool:
	return not is_instance_valid(chart_labels) or (DevBuild.developer_tools() and MotionPreferences.starfront_free_rotation())


func _begin_overview_pair() -> void:
	overview_gesture = TouchCamera.Mode.NONE
	overview_pair_ids.clear()
	overview_pair_start.clear()
	if touches.size() != 2 or defense_view.is_empty(): return
	for id in touches:
		overview_pair_ids.append(int(id))
		overview_pair_start.append(touches[id])
	overview_start_yaw = camera.overview_yaw
	overview_start_tilt = camera.overview_tilt
	overview_start_zoom = camera.zoom_target


func _update_overview_pair() -> void:
	if overview_pair_ids.size() != 2 or touches.size() != 2: return
	var first: Vector2 = touches[overview_pair_ids[0]]
	var second: Vector2 = touches[overview_pair_ids[1]]
	var base := overview_pair_start[1] - overview_pair_start[0]
	var current := second - first
	if base.length() < 12.0 or current.length() < 8.0: return
	var ratio := current.length() / base.length()
	var twist := rad_to_deg(base.angle_to(current))
	var a := first - overview_pair_start[0]
	var b := second - overview_pair_start[1]
	if not _overview_rotation_allowed():
		# In the fixed chart, only distance changes can become a pinch. A twist
		# or parallel vertical drag can no longer tilt the camera accidentally.
		if overview_gesture == TouchCamera.Mode.NONE and absf(log(maxf(0.001, ratio))) >= TouchCamera.PINCH_THRESHOLD:
			overview_gesture = TouchCamera.Mode.PINCH
		if overview_gesture == TouchCamera.Mode.PINCH:
			camera.zoom_by(overview_start_zoom * ratio / maxf(0.001, camera.zoom_target))
		return
	if overview_gesture == TouchCamera.Mode.NONE:
		overview_gesture = TouchCamera.classify(a,b,ratio,twist)
	match overview_gesture:
		TouchCamera.Mode.PINCH:
			camera.zoom_by(overview_start_zoom * ratio / maxf(0.001,camera.zoom_target))
		TouchCamera.Mode.TWIST:
			camera.set_overview_angles(overview_start_yaw - twist,overview_start_tilt)
		TouchCamera.Mode.TILT:
			camera.set_overview_angles(overview_start_yaw,overview_start_tilt + (a.y+b.y)*0.5*TouchCamera.TILT_SENSITIVITY)


func _end_pinch() -> void:
	if gesture != Gesture.CONSUMED: gesture = Gesture.IDLE
	hold_index = -1
	hold_started = 0
	for index in pinch_disabled:
		if markers.has(index):
			markers[index].disabled = pinch_disabled[index]
	pinch_disabled.clear()
	touches.clear()
	_begin_overview_pair()
	pinching = false
	dragging = false
	mouse_down = false
	pinch_distance = 0.0


# Cinematic execution stays with the map/camera; the controller owns legality/checkpoints.
func battle_entry(curtain: CanvasLayer) -> bool:
	curtain.block()
	curtain.curtain.color = Color(Color("#152638"), curtain.curtain.color.a)
	interactive = false
	traveling = true
	camera.close_ship(ship.position, settings.battle_zoom_duration, &"battle")
	if not await curtain.pause(maxf(0.0, settings.battle_zoom_duration - settings.white_fade_duration)):
		return false
	return await curtain.fade(1.0, settings.white_fade_duration)


func ftl_departure(curtain: CanvasLayer) -> bool:
	curtain.block()
	interactive = false
	traveling = true
	orbit_index = -1
	travel_direction = Vector3.ZERO
	var view: Transform3D = camera.ship_view(ship.position)
	var facing: Quaternion = _facing_basis(view.origin + view.basis.x * settings.departure_side_offset - ship.position).get_rotation_quaternion()
	motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(ship, "quaternion", facing, settings.departure_turn_duration)
	if not await curtain.pause(settings.departure_turn_duration):
		return false
	ship.quaternion = facing
	camera.close_ship(ship.position, settings.camera_duration, &"ftl")
	if not await curtain.pause(settings.camera_duration + 0.15):
		return false
	if not defense_view.is_empty(): Sound.starfront(&"ftl_departure", self)
	depart()
	if not await curtain.pause(maxf(0.0, settings.departure_duration - settings.white_fade_duration)):
		return false
	return await curtain.fade(1.0, settings.white_fade_duration)


func cancel_presentation() -> void:
	_clear_route()
	interception_pending = false
	if is_instance_valid(feedback): feedback.cancel()
	if motion and motion.is_valid():
		motion.kill()
	if is_instance_valid(camera):
		camera.cancel()
	_clear_impact()
	traveling = false
	travel_direction = Vector3.ZERO
	_end_pinch()
	if introducing:
		finish_introduction()


func _clear_impact() -> void:
	if impact_motion and impact_motion.is_valid():
		impact_motion.kill()
	if is_instance_valid(impact_layer):
		impact_layer.queue_free()
	impact_layer = null
	if is_instance_valid(camera):
		camera.h_offset = 0
		camera.v_offset = 0


func _exit_tree() -> void:
	cancel_presentation()


func _orbit_radius(index: int) -> float:
	return maxf(settings.orbit_radius,float(objects[index].get_meta("radius",0.0))+1.0)

func planet_display_name(index: int, fallback: String) -> String:
	if is_instance_valid(chart_labels) and visual_data.assignments.has(index):
		return str(visual_data.planets[visual_data.assignments[index]].name)
	return fallback


# Only the model that actually mounted the surface carries licensed_skin.
# A chosen but missing/unloadable paid texture therefore uses the underlying
# procedural chart class, not an unavailable art variant.
func planet_assault_theme(index: int, fallback: int) -> int:
	if not visual_data.get("assignments", {}).has(index): return fallback
	var planet: Dictionary = visual_data.planets[visual_data.assignments[index]]
	var model: Node3D = planet_nodes.get(planet.index)
	if not is_instance_valid(model): return fallback
	return preload("res://scripts/prototypes/planetary_environments.gd").chart_theme(
		str(planet.type), bool(planet.get("alien", false)), str(model.get_meta("licensed_skin", "")), fallback)


func _marker_text(entry: Dictionary) -> String:
	if is_instance_valid(chart_labels) and entry.get("profile") == null:
		if entry.get("model_kind") == "gas_giant": return "ATMOSPHERIC HARVESTER"
		return str(entry.get("service_name", entry.get("name", entry.text))).to_upper()
	if visual_data.get("assignments",{}).has(entry.index):
		return visual_data.planets[visual_data.assignments[entry.index]].name
	return entry.get("name",entry.text)

func _marker_kind(entry: Dictionary) -> String:
	if entry.get("protected_service", false): return "trading_outpost"
	return "battle" if entry.get("profile") != null else entry.get("model_kind", "unknown")

func _marker_icon(entry: Dictionary) -> String:
	if entry.get("protected_service", false): return "T"
	return preload("res://scripts/presentation/star_system/poi_marker.gd").icon_for(_marker_kind(entry))

func _initial_ship_position() -> Vector3:
	for at in [Vector3(0,0,3),Vector3(-3,0,0),Vector3(3,0,0),Vector3(0,0,-3),Vector3(-2,0,2),Vector3(2,0,-2)]:
		if visual_data.planets.all(func(p): return at.distance_to(p.position)>p.radius*1.5+1.25):
			return at
	return Vector3(0,1.5,3)

func point_is_reserved(point: Vector2) -> bool:
	if is_instance_valid(decoy_controls) and decoy_controls.visible and decoy_controls.get_global_rect().has_point(point): return true
	if is_instance_valid(storm_legend) and storm_legend.is_visible_in_tree():
		if storm_legend.get_global_rect().has_point(point): return true
	return hud_regions.any(func(rect): return rect.has_point(point)) or (is_instance_valid(zoom_controls) and zoom_controls.visible and zoom_controls.get_global_rect().has_point(point))

func fit_overview() -> void:
	var points: Array[Vector3] = []
	for p in visual_data.planets:
		if visual_data.get("starless", false): points.append(p.position)
		else:
			for i in range(64): points.append(VisualSystem.orbit_point(p,TAU*i/64.0))
	for orbit in visual_data.poi_orbits.values():
		for i in range(32): points.append(VisualSystem.orbit_point(orbit, TAU * i / 32.0))
	var sector: bool = warzone_view != null and warzone_view.is_lattice()
	var bounds := Layout.bounds(layout_expansion)
	for key in objects:
		var at: Vector3 = objects[key].position
		if sector and not bounds.has_point(Vector2(at.x, at.z)): continue
		var radius: float = float(objects[key].get_meta("radius",2.6 if key==-100 else 1.0))+2.0
		for x in [-1,1]:
			for y in [-1,1]:
				for z in [-1,1]: points.append(at+Vector3(x,y,z)*radius)
	if is_instance_valid(convoy_route_visual) and convoy_route_visual.visible:
		points.append(convoy_route_visual.extraction)
	camera.fit_system(points, settings, sector)

func _hide_overview_labels() -> void:
	edge_contacts.clear()
	for marker in markers.values(): marker.hide()
	for planet in planet_nodes.values(): planet.get_node("OverviewName").hide()
	if is_instance_valid(convoy_route_visual): convoy_route_visual.extraction_label.hide()


# Only the selected orbit is bright, and only its shader parameters change.
func _refresh_orbit_ink(amount := 1.0) -> void:
	var planet: int = visual_data.get("assignments", {}).get(selected_index, -1)
	var starfront := not defense_view.is_empty()
	var idle: Color = settings.orbit_color
	var selected_ink := Color(Holo.STRATEGIC.friendly.darkened(0.35), 0.7)
	if starfront:
		idle.a *= StarfrontArt.inactive_orbit_gain
		selected_ink = StarfrontArt.selected_orbit_color
	for key in orbit_nodes:
		_style_orbit(orbit_nodes[key], selected_ink if key == planet else idle, key == planet, amount)
	for orbit in poi_orbit_nodes:
		var selected: bool = starfront and selected_index >= 0 and orbit.get_meta("destination_index", -1) == selected_index
		_style_orbit(orbit, selected_ink if selected else idle, selected, amount)


func _style_orbit(orbit: MeshInstance3D, ink: Color, selected: bool, amount: float) -> void:
	orbit.material_override.set_shader_parameter("line_color", Color(ink, ink.a * amount))
	orbit.material_override.set_shader_parameter("line_width", settings.orbit_line_width * (1.25 if selected else 1.0))


# Shared by the animated and skipped launch. Ordinary Continue and camera
# navigation retain their existing framing; this is only the first entry.
func apply_opening_zoom() -> void:
	if system_number != 1 or not is_instance_valid(chart_labels): return
	var regional_zoom: float = camera.chart_fitted_overview_zoom(settings) * (ChartLabels.ZOOM_LABELS_FULL + 0.03)
	camera.zoom_by(maxf(1.035, regional_zoom / maxf(0.001, camera.zoom_target)))
	camera.zoom_scale = camera.zoom_target
	camera.overview(settings, true)


# The title keeps gameplay paused while it prepares its destination. Seed
# first-frame label visibility, projection and lens position explicitly;
# this runs with zero delta, without moving entities or opening interactions.
func prime_projection(first_frame := false) -> void:
	if not is_instance_valid(ship) or not is_visible_in_tree(): return
	if first_frame:
		for marker in markers.values():
			if marker.has_meta("chart_alpha"): marker.remove_meta("chart_alpha")
	_update_map_frame(0.0)


func begin_introduction(opening_seconds := 0.0) -> void:
	cancel_presentation()
	introducing = true
	_hide_overview_labels()
	interactive = false
	apply_opening_zoom()
	if opening_seconds <= 0.0:
		camera.introduce(settings)
		return
	camera.introduce_from_ship(ship.position, settings, opening_seconds)
	_draw_opening_chart(0.0)
	opening_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_trans(Tween.TRANS_SINE)
	opening_motion.tween_method(_draw_opening_chart, 0.0, 1.0, opening_seconds * 0.24).set_delay(opening_seconds * 0.68)


func _draw_opening_chart(amount: float) -> void:
	opening_ink = amount
	if not defense_view.is_empty():
		_refresh_orbit_ink(amount)
	else:
		for orbit in orbit_nodes.values() + poi_orbit_nodes:
			var ink: Color = settings.orbit_color
			orbit.material_override.set_shader_parameter("line_color", Color(ink, ink.a * amount))
	for marker in markers.values():
		marker.modulate.a = amount


func finish_introduction() -> void:
	if opening_motion != null:
		opening_motion.kill()
		opening_motion = null
		_draw_opening_chart(1.0)
	camera.finish_introduction()
	introducing = false
	interactive = true

# Only ephemeral transforms are held here. Neither ship identity nor travel state changes.
func tactical_focus(index: int, pursuit: bool = false, profile: Resource = null) -> void:
	_restore_tactical()
	focus_orbit_enabled = false
	focused = true
	interactive = false
	_end_pinch()
	if motion and motion.is_valid(): motion.kill()
	var enemy: Node3D = objects.get(index)
	if enemy == null:
		if profile == null: return
		enemy = Models.ship(profile)
		enemy.scale = Vector3.ONE*0.275
		world.add_child(enemy)
		Lighting.calibrate(enemy,_scene_lighting,_lighting_star())
		tactical_temporary = true
		enemy.position = ship.position+Vector3(-3,0,0)
		if pursuit: enemy.rotation = ship.rotation
	tactical_enemy = enemy
	tactical_snapshot = {"enemy":enemy.transform,"ship":ship.transform,"orbit":orbit_index}
	orbit_index = -1
	var center: Vector3 = enemy.position
	if not is_instance_valid(tactical_light):
		tactical_light = OmniLight3D.new()
		tactical_light.light_color = Color("a9cced")
		tactical_light.light_energy = 1.2
		tactical_light.omni_range = 8
		tactical_light.shadow_enabled = false
		world.add_child(tactical_light)
	tactical_light.position = center+Vector3(0,2,3)
	tactical_light.show()
	var enemy_radius: float = _ship_extent(enemy)
	var player_radius: float = _ship_extent(ship)
	var separation: float = maxf(ship.position.distance_to(enemy.position), enemy_radius + player_radius + 0.3)
	var target: Vector3 = (ship.position + enemy.position) * 0.5
	var offset: Vector3 = Vector3(2.5,3.2,7.5)*maxf(1.0,(separation+enemy_radius+player_radius)/2.7)
	var right: Vector3 = -offset.cross(Vector3.UP).normalized()
	var shift: Vector3 = right*offset.length()*tan(deg_to_rad(camera.fov*0.5))*viewport.size.x/viewport.size.y*0.50
	camera.frame(target+offset+shift,target+shift,settings.camera_duration,&"tactical")
	if is_instance_valid(feedback):
		feedback.tactical = true
		feedback.moving = pursuit

# Compose the locked pair inside the actual scenery pane. The existing
# tactical snapshot continues to own the models and the battle handoff.
func fit_contact_assessment(area: Rect2) -> void:
	if not is_instance_valid(tactical_enemy) or area.size.x < 1.0 or area.size.y < 1.0: return
	if not tactical_snapshot.has("assessment_grade") and is_instance_valid(background.sky):
		var sky: ShaderMaterial = background.sky.material_override
		var cloud: float = sky.get_shader_parameter("cloud_intensity")
		var exposure: float = sky.get_shader_parameter("nebula_exposure")
		tactical_snapshot.assessment_grade = [sky, cloud, exposure]
		sky.set_shader_parameter("cloud_intensity", cloud * 0.70)
		sky.set_shader_parameter("nebula_exposure", exposure - 0.24)
		var service_light := OmniLight3D.new()
		service_light.position = ship.position + Vector3(-0.5, 0.45, 0.6)
		service_light.light_color = Color("ffc790").lerp(settings.ambient_light_tint, 0.25)
		service_light.omni_range = 1.8
		service_light.light_energy = 0.95
		world.add_child(service_light)
		tactical_snapshot.assessment_light = service_light
	var target := (ship.position + tactical_enemy.position) * 0.5
	var separation := tactical_enemy.position - ship.position
	var across := Vector3(separation.x, 0, separation.z).normalized()
	if across.is_zero_approx(): across = Vector3.RIGHT
	var eye := (across.cross(Vector3.UP) + Vector3.UP * 0.37).normalized()
	var basis := Basis.looking_at(-eye, Vector3.UP)
	var radius := maxf(_ship_extent(ship), _ship_extent(tactical_enemy))
	var pane := area.size / size
	var tangent := tan(deg_to_rad(camera.fov * 0.5))
	var aspect := size.aspect()
	var horizontal := (separation.length() * 0.5 + radius * 1.25) / (tangent * aspect * pane.x * 0.92)
	var vertical := radius * 1.6 / (tangent * pane.y)
	var distance := maxf(2.5, maxf(horizontal, vertical))
	var center := area.get_center() / size
	var shift := basis.x * (0.5 - center.x) * distance * tangent * aspect * 2.0
	shift += basis.y * (center.y - 0.5) * distance * tangent * 2.0
	camera.frame(target + eye * distance + shift, target + shift, 0.0, &"tactical")


func _restore_tactical() -> void:
	if tactical_snapshot.is_empty(): return
	if tactical_snapshot.has("assessment_grade"):
		var grade: Array = tactical_snapshot.assessment_grade
		grade[0].set_shader_parameter("cloud_intensity", grade[1])
		grade[0].set_shader_parameter("nebula_exposure", grade[2])
		var service_light: OmniLight3D = tactical_snapshot.assessment_light
		if is_instance_valid(service_light):
			service_light.hide()
			service_light.queue_free()
	if is_instance_valid(ship): ship.transform = tactical_snapshot.ship
	orbit_index = tactical_snapshot.orbit
	if is_instance_valid(tactical_enemy):
		if tactical_temporary:
			tactical_enemy.hide()
			tactical_enemy.queue_free()
		else: tactical_enemy.transform = tactical_snapshot.enemy
	tactical_enemy = null
	tactical_temporary = false
	tactical_snapshot.clear()
	if is_instance_valid(tactical_light): tactical_light.hide()
	if is_instance_valid(feedback): feedback.tactical = false
	if is_instance_valid(feedback): feedback.set_travel(false)

func _focus_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == -1: return
	# Persistent edge HUD and Back remain exclusively GUI-owned.
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		for rect in hud_regions:
			if rect.has_point(event.position):
				orbit_pointer = -2
				return
	var region := Rect2(global_position+Vector2(0,80),Vector2(size.x*0.56,size.y-80))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		orbit_pointer = -1 if event.pressed and region.has_point(event.position) else -2
	elif event is InputEventScreenTouch:
		if event.pressed and region.has_point(event.position): orbit_pointer = event.index
		elif not event.pressed and orbit_pointer == event.index: orbit_pointer = -2
	elif event is InputEventMouseMotion and orbit_pointer == -1:
		orbit_velocity = Vector2(-event.relative.x,event.relative.y)*0.06
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and orbit_pointer == event.index:
		orbit_velocity = Vector2(-event.relative.x,event.relative.y)*0.06
		get_viewport().set_input_as_handled()

func _ship_extent(model: Node3D) -> float:
	var extent: float = 0.1
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		if not mesh.is_visible_in_tree() or mesh.mesh == null: continue
		var bounds: AABB = mesh.mesh.get_aabb()
		for i in range(8):
			extent = maxf(extent,(mesh.to_global(bounds.get_endpoint(i))-model.global_position).length())
	return extent

static func _defense_point(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])


func sync_warzone(operation: RefCounted) -> void:
	if not is_instance_valid(warzone_presentation) or operation == null:
		return
	warzone_presentation.refresh(operation, objects)
	var forecasts: Dictionary = operation.engagement_predictions() if operation.is_lattice() and not operation.complete else {}
	for fleet in operation.fleets:
		var allied: bool = fleet.side == "allied"
		if allied and not operation.is_lattice(): continue
		var index: int = WARZONE_ALLY_MARKER_BASE + fleet.id if allied else operation.encounter_for_fleet(fleet)
		if allied and not markers.has(index):
			_add_warzone_ally(index, fleet.id)
		if not objects.has(index): continue
		var marker: Button = markers[index]
		marker.disabled = not operation.active(fleet) or operation.complete
		var status: String = operation.fleet_status(fleet)
		var glyph := "×" if fleet.engaged >= 0 else "H"
		if operation.is_lattice():
			if operation.complete: status = "Regrouping" if allied else "Withdrawing"
			glyph = {"Moving": "›", "Retreating": "‹", "Capturing": "⌖", "Defending": "◇",
				"Resupplying": "+", "Regrouping": "◇", "Withdrawing": "‹",
				"Intercepting": "⌖", "Assisting": "+", "Reinforcing": "+", "Pursuing": "!"}.get(status, glyph)
			var tint := WarzonePresentation.ALLIED if allied else WarzonePresentation.HOSTILE
			if marker.accent != tint:
				marker.accent = tint
				marker._refresh_state()
			marker.set_warzone_readout(0.0, WarzonePresentation.CONTESTED, fleet.engaged >= 0 and not operation.complete,
				float(fleet.strength) / maxi(1, fleet.strength_limit))
		if marker.text != glyph:
			marker.set_label("", glyph, false)
		var order: String = operation.fleet_order_text(fleet) if operation.is_lattice() else operation.objective_name(fleet.destination)
		marker.tooltip_text = "%s %s · Strength %d · %s\n→ %s" % [
			fleet.side.capitalize(), fleet.role, fleet.strength, status, order]
		marker.set_forecast(forecasts.get(fleet.id, {}))
		if not marker.forecast.is_empty():
			var share: float = marker.forecast.allied_share
			var favored := "Even" if is_equal_approx(share, 0.5) else ("Allied favored" if share > 0.5 else "Hostile favored")
			marker.tooltip_text += "\n%s · Estimated %ds" % [favored, marker.forecast.seconds]
		if modifier_source.is_valid() and not allied:
			var modifier: int = modifier_source.call(index)
			if modifier > 0: marker.tooltip_text += "\n" + preload("res://scripts/combat_modifier.gd").NAMES[modifier]
		marker.accessibility_name = marker.tooltip_text
	for offset in operation.objectives.size():
		var index: int = operation.HOSTILE_GROUPS + offset
		if not markers.has(index): continue
		var objective: Dictionary = operation.objectives[offset]
		var marker: Button = markers[index]
		var tint := WarzonePresentation.objective_color(objective)
		if marker.get_meta("warzone_tint", Color.TRANSPARENT) != tint:
			marker.set_meta("warzone_tint", tint)
			# Only the accent changes after creation. Reuse the marker's input bindings.
			marker.accent = tint
			marker._refresh_state()
		var glyph: String = operation.objective_glyph(offset) if operation.is_lattice() else "◇"
		var scrambling: bool = operation.is_lattice() and not operation.complete \
			and offset == operation.scramble_site and operation.scramble_until > operation.clock_ms
		if scrambling: glyph = "⌁"
		var final_active: bool = operation.is_lattice() and offset == operation.final_command and not operation.complete
		var display_name: String = ("FINAL · " if final_active else "") + operation.objective_name(offset)
		if marker.text != glyph or marker.planet_name == null or marker.planet_name.text != display_name:
			marker.set_label(display_name, glyph, true)
		var tag: String = "Contested" if objective.contested else objective.owner.capitalize()
		var consolidation: float = -1.0
		if operation.is_lattice():
			var strategic: bool = offset in operation.command_sites() or offset == operation.root("allied") \
				or offset in warzone_presentation.bottlenecks
			consolidation = float(operation.consolidation) / maxf(1.0, operation.tuning.consolidation_seconds) \
				if final_active and objective.owner == "allied" and operation.is_supplied(offset) else -1.0
			marker.set_warzone_importance(2 if final_active else (1 if strategic else 0), consolidation)
			var show_name: bool = offset == operation.final_command or offset in operation.command_sites() or offset == operation.root("allied") or (warzone_presentation.overlay_enabled and (offset in warzone_presentation.bottlenecks
				or offset in [operation.site("relay"), operation.site("depot")]))
			marker.set_lattice_name_visible(show_name)
			var remaining: int = operation.facility_cooldowns.get(offset, 0)
			var duration: int = operation.Operations.cooldown(operation.facility(offset), operation.tuning)
			marker.set_recharge(1.0 - float(remaining) / duration if remaining > 0 and not operation.complete else -1.0)
			tag = "×" if objective.contested else ("A" if objective.owner == "allied" else "H")
			if warzone_presentation.overlay_enabled:
				if operation.disrupted.has(offset): tag += "!"
				elif not operation.is_supplied(offset) or operation.capture_cutoffs.has(offset): tag += "/"
				elif offset in warzone_presentation.bottlenecks: tag += "+"
			var capture: float = float(objective.progress) / operation.capture_requirement(offset, objective.capturing, operation._player_position)
			var capture_tint := WarzonePresentation.ALLIED if objective.capturing == "allied" else WarzonePresentation.HOSTILE
			marker.set_warzone_readout(capture, WarzonePresentation.CONTESTED if objective.contested else capture_tint, objective.contested)
		marker.set_objective(tag)
		marker.tooltip_text = operation.objective_brief(offset)
		if final_active:
			marker.tooltip_text = "FINAL OBJECTIVE · " + operation.objective_name(offset) + "\n" + marker.tooltip_text
			if consolidation >= 0.0:
				marker.tooltip_text += "\nConsolidation · %d/%ds" % [operation.consolidation, operation.tuning.consolidation_seconds]
			else:
				marker.tooltip_text += "\nSecure allied control and supply to begin consolidation"
		if scrambling:
			marker.tooltip_text += "\nScramble active · %ds" % ceili((operation.scramble_until - operation.clock_ms) / 1000.0)
		if operation.is_lattice() and not operation.complete:
			var remaining: int = operation.facility_cooldowns.get(offset, 0)
			if remaining > 0: marker.tooltip_text += "\nOperation recharges in %ds" % remaining
		marker.accessibility_name = marker.tooltip_text


func _add_warzone_ally(index: int, id: int) -> void:
	var model: Node3D = warzone_presentation.models[id]
	objects[index] = model
	var marker := preload("res://scripts/presentation/star_system/poi_marker.gd").new()
	marker.set_meta("warzone_ally", id)
	marker.lattice_tag = true
	marker.contrast = true
	marker.style_tag(WarzonePresentation.ALLIED)
	marker.add_theme_font_override("font", ThemeDB.fallback_font)
	marker.hit_allowed = func(point): return not point_is_reserved(point)
	marker.nearest_hit = func(point): return nearest_marker(point) == index
	marker.pressed.connect(travel.bind(index))
	marker.hide()
	add_child(marker)
	markers[index] = marker
	var ring := preload("res://scripts/presentation/star_system/selectable_ring.gd").new()
	visual_root.add_child(ring)
	ring.configure(0.65, marker.accent)
	selection_rings[index] = ring


func set_lattice_overlay(enabled: bool) -> void:
	lattice_overlay_enabled = enabled
	if is_instance_valid(warzone_presentation):
		warzone_presentation.overlay_enabled = enabled
		sync_warzone(warzone_view)


func _set_defense_position(index: int, position_now: Vector3) -> void:
	if not strategic_time_active:
		objects[index].position = position_now
		return
	var prior: Vector3 = _strategic_defense_samples.get(index, {}).get("to", objects[index].position)
	if not objects[index].visible or (missile_ids.has(index) == false and index not in visual_data.anchors):
		prior = position_now
	_strategic_defense_samples[index] = {"from": prior, "to": position_now}


func blend_strategic_defense(fraction: float) -> void:
	for index in _strategic_defense_samples:
		if not objects.has(index): continue
		var span: Dictionary = _strategic_defense_samples[index]
		objects[index].position = (span.from as Vector3).lerp(span.to, fraction)


func finish_strategic_time() -> void:
	blend_strategic_defense(1.0)
	_strategic_defense_samples.clear()
	strategic_time_active = false


func _defense_hostile(index: int) -> bool:
	if missile_ids.has(index): return true
	for unit in defense_view.get("units", []):
		if int(unit.encounter) == index: return true
	return false
func sync_defense(snapshot: Dictionary) -> void:
	var started := FrameTiming.begin_work()
	defense_view = snapshot
	_sync_occupied_planets(snapshot)
	_sync_temporal_rifts(snapshot.get("temporal_rifts", []))
	var beacon: Dictionary = snapshot.get("decoy", {})
	if is_instance_valid(active_decoy) and (beacon.is_empty() or active_decoy.get_parent() != visual_root):
		active_decoy.hide()
		active_decoy.queue_free()
		active_decoy = null
	if not beacon.is_empty() and not is_instance_valid(active_decoy):
		active_decoy = DecoyVisual.new()
		active_decoy.position = _defense_point(beacon.position)
		active_decoy.configure(beacon.radius, false)
		visual_root.add_child(active_decoy)
	_sync_missiles(snapshot.get("missiles", {}).get("active", []), _defense_point(snapshot.home))
	_sync_convoy(snapshot.get("convoy", {}))
	for unit in snapshot.units:
		var index: int = int(unit.encounter)
		if not objects.has(index) and unit.get("punitive", false) and snapshot.has("punitive_profile") and unit.status == "active":
			var vessel := Models.ship(snapshot.punitive_profile, true)
			vessel.scale = Vector3.ONE * 0.55
			_add_contact_marker(index, vessel, "Punitive Elite", "×", Color("fa9f88"))
		if not objects.has(index): continue
		var target := _defense_point(unit.position)
		_set_defense_position(index, target)
		var active: bool = unit.status == "active" and (not unit.mothership or snapshot.revealed) and not snapshot.complete
		objects[index].visible = active
		markers[index].disabled = not active
		var tooltip := "Mothership · Neutralize it, then clear remaining threats to unlock FTL" if unit.mothership else "Incoming attacker → HOMEWORLD"
		var hunter: bool = unit.get("target_kind") in ["convoy", "player"]
		if hunter != markers[index].has_meta("evacuation_pursuit"):
			if hunter: markers[index].set_meta("evacuation_pursuit", true)
			else: markers[index].remove_meta("evacuation_pursuit")
			markers[index].set_objective("➤" if hunter else "")
		match unit.get("target_kind"):
			"convoy": tooltip = "Pursuing evacuation convoy · ETA %.1fs" % unit.convoy_eta
			"player": tooltip = "Pursuing your ship · Can force interception"
			"decoy": tooltip = "Diverted toward tactical decoy"
			"holding": tooltip = "Punitive elite · Holding near Homeworld"
		var disarray: bool = snapshot.get("command_collapse", false) and not unit.mothership
		if disarray != markers[index].has_meta("command_collapse"):
			if disarray: markers[index].set_meta("command_collapse", true)
			else: markers[index].remove_meta("command_collapse")
			markers[index].set_objective("!" if disarray else ("➤" if hunter else ""))
		if disarray: tooltip += "\nCommand Collapse · weakened fleet"
		var pulse: Dictionary = snapshot.get("pulses", {})
		var ion_left: float = pulse.get("ion", {}).get(str(index), 0.0)
		var slow_left: float = pulse.get("slow", 0.0)
		var pulse_text := ""
		if ion_left > 0.0:
			tooltip += "\nIon Pulse · Immobilized %ds" % ceili(ion_left)
			pulse_text = "I%d" % ceili(ion_left)
		elif slow_left > 0.0 and active:
			tooltip += "\nDisruption · Travel slowed 40%% · %ds" % ceili(slow_left)
			pulse_text = "D%d" % ceili(slow_left)
		var badge := pulse_text if not pulse_text.is_empty() else ("!" if disarray else ("➤" if hunter else ""))
		if markers[index].objective_value != badge: markers[index].set_objective(badge)
		if modifier_source.is_valid():
			var modifier: int = modifier_source.call(index)
			if modifier != 0: tooltip += "\n" + preload("res://scripts/combat_modifier.gd").NAMES[modifier]
		if snapshot.get("invasion", {}).get("attacks", {}).has(str(index)):
			tooltip += "\nAttacking Homeworld · Next strike %.1fs" % snapshot.invasion.attacks[str(index)]
		elif unit.mothership and snapshot.get("mothership_advancing", false):
			tooltip += "\nAdvancing · ETA %.1fs" % snapshot.mothership_eta
		if markers[index].tooltip_text != tooltip: markers[index].tooltip_text = tooltip
		visual_data.anchors[index] = target
	FrameTiming.end_work("map_defense_contacts", started)
	if is_instance_valid(defense_effects):
		started = FrameTiming.begin_work()
		defense_effects.refresh(snapshot)
		FrameTiming.end_work("map_defense_trails", started)


func _sync_occupied_planets(snapshot: Dictionary) -> void:
	for key in snapshot.get("invasion", {}).get("planets", {}):
		var index := int(key)
		var post: Dictionary = snapshot.invasion.planets[key]
		if not objects.has(index): continue
		var planet: Node3D = objects[index]
		var halo := planet.get_node_or_null("OccupationHalo") as MeshInstance3D
		if halo == null:
			halo = MeshInstance3D.new()
			halo.name = "OccupationHalo"
			var mesh := PlaneMesh.new()
			var radius: float = planet.get_meta("radius", 1.2)
			mesh.size = Vector2.ONE * radius * 3.25
			halo.mesh = mesh
			var material := ShaderMaterial.new()
			material.shader = preload("res://shaders/occupation_perimeter.gdshader")
			halo.material_override = material
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			planet.add_child(halo)
		var tint := Color("44b7ff") if post.liberated else Color("ff6978")
		if not halo.has_meta("liberated") or halo.get_meta("liberated") != post.liberated:
			halo.set_meta("liberated", post.liberated)
			halo.material_override.set_shader_parameter("ring_color", tint)
		if markers.has(index):
			var name := planet_display_name(index, str(post.name))
			markers[index].tooltip_text = (name + " · Liberated\n" + str(markers[index].get_meta("chart_poi_title", ""))) if post.liberated else name + " · Enemy occupied"
			if not post.liberated and post.cooldown > 0: markers[index].tooltip_text += " · Retry in %ds" % ceili(post.cooldown)

func planet_liberated(index: int) -> void:
	if not objects.has(index): return
	var halo := objects[index].get_node_or_null("OccupationHalo") as MeshInstance3D
	if halo == null: return
	if MotionPreferences.skip_cinematics() or MotionPreferences.ui_motion() == 0: return
	halo.material_override.set_shader_parameter("ring_color", Color("ff6978"))
	var motion := halo.create_tween().set_parallel(true)
	motion.tween_property(halo.material_override, "shader_parameter/ring_color", Color("44b7ff"), 1.2)
	motion.tween_property(halo, "scale", Vector3.ONE * 1.22, 0.7)
	motion.chain().tween_property(halo, "scale", Vector3.ONE, 0.65)

func _lighting_star() -> Vector3:
	return objects[-100].position if objects.has(-100) else Vector3(-30, 30, 20)


func _add_contact_marker(index: int, model: Node3D, title: String, glyph: String, tint: Color) -> void:
	destination_root.add_child(model)
	Lighting.calibrate(model,_scene_lighting,_lighting_star())
	objects[index] = model
	var marker := preload("res://scripts/presentation/star_system/poi_marker.gd").new()
	marker.combat_contact = not defense_view.is_empty() and index != Evacuation.MARKER
	marker.compact_contact = index == Evacuation.MARKER
	marker.style_tag(Color("ff4050") if marker.combat_contact else tint)
	marker.set_label(title, glyph, true)
	marker.contrast = true
	marker.hit_allowed = func(at): return not point_is_reserved(at)
	marker.nearest_hit = func(at): return nearest_marker(at) == index
	marker.pressed.connect(travel.bind(index))
	marker.hide()
	add_child(marker)
	markers[index] = marker
	var ring := preload("res://scripts/presentation/star_system/selectable_ring.gd").new()
	visual_root.add_child(ring)
	ring.configure(0.85, marker.accent)
	selection_rings[index] = ring


func _sync_convoy(record: Dictionary) -> void:
	if record.is_empty() or not is_instance_valid(destination_root): return
	var index := Evacuation.MARKER
	var active: bool = record.activity == "traveling"
	if active and not objects.has(index):
		var model := Models.ship(preload("res://ships/player/ganymede.tres"), true)
		model.scale = Vector3.ONE * 0.46
		_add_contact_marker(index, model, "Evacuation Convoy", "🚀", ConvoyVisual.TINT)
	if not objects.has(index): return
	if active and (not is_instance_valid(convoy_route_visual) or convoy_route_visual.get_parent() != visual_root):
		convoy_route_visual = ConvoyVisual.new()
		visual_root.add_child(convoy_route_visual)
		convoy_route_visual.configure(record.route, self)
	if is_instance_valid(convoy_route_visual): convoy_route_visual.visible = active
	objects[index].visible = active
	markers[index].disabled = not active
	if not active: return
	var position_now := _defense_point(record.position)
	_set_defense_position(index, position_now)
	visual_data.anchors[index] = position_now
	var next := _defense_point(record.route[mini(int(record.leg) + 1, record.route.size() - 1)])
	if position_now.distance_squared_to(next) > 0.00001:
		objects[index].basis = _facing_basis(next - position_now) * Basis.from_scale(Vector3.ONE * 0.46)
	markers[index].set_integrity(record.integrity, record.maximum_integrity)
	var caption := "Evacuation Convoy · %d/%d" % [record.integrity, record.maximum_integrity]
	if markers[index].tooltip_text != caption:
		markers[index].set_label(caption, "🚀", true)
		markers[index].tooltip_text = caption

func _sync_missiles(records: Array, home: Vector3) -> void:
	if not is_instance_valid(destination_root): return
	var present := {}
	for record in records:
		var id := int(record.id)
		present[id] = true
		if not missile_ids.has(id):
			var model := MissileVisual.build()
			destination_root.add_child(model)
			Lighting.calibrate(model,_scene_lighting,_lighting_star())
			objects[id] = model
			var marker := preload("res://scripts/presentation/star_system/poi_marker.gd").new()
			marker.combat_contact = true
			marker.style_tag(Color("ff6638"))
			marker.set_label("Missile", "➤", true)
			marker.contrast = true
			marker.hit_allowed = func(at): return not point_is_reserved(at)
			marker.nearest_hit = func(at): return nearest_marker(at) == id
			marker.pressed.connect(travel.bind(id))
			marker.hide()
			add_child(marker)
			markers[id] = marker
			var ring := preload("res://scripts/presentation/star_system/selectable_ring.gd").new()
			visual_root.add_child(ring)
			ring.configure(0.48, marker.accent)
			selection_rings[id] = ring
		var body: Node3D = objects[id]
		_set_defense_position(id, _defense_point(record.position))
		var target := home
		if record.has("path"):
			var points := PackedVector3Array()
			for p in record.path: points.append(_defense_point(p))
			target = Routes.leg(points, float(record.remaining)).target
		if body.position.distance_squared_to(target) > 0.00001: body.look_at(target, Vector3.UP)
		markers[id].tooltip_text = "Incoming missile · Hull %d" % record.hull
	for id in missile_ids:
		if present.has(id): continue
		for collection in [objects, markers, selection_rings]:
			collection[id].hide()
			collection[id].queue_free()
			collection.erase(id)
	missile_ids = present
	if is_instance_valid(_intercepted_missile):
		_intercepted_missile.visible = not present.has(_intercepted_missile_id)

# Gameplay removes the missile immediately so it cannot strike the Homeworld
# while interception time elapses. Keep only a noninteractive silhouette at
# that exact committed position until the strategic activity has settled.
func hold_missile_interception(id: int, at: Vector3, target: Vector3) -> void:
	cancel_missile_interception()
	if not is_instance_valid(visual_root): return
	_intercepted_missile_id = id
	_intercepted_missile = MissileVisual.build()
	_intercepted_missile.name = "InterceptedMissileSilhouette"
	visual_root.add_child(_intercepted_missile)
	_intercepted_missile.position = at
	if at.distance_squared_to(target) > 0.00001: _intercepted_missile.look_at(target, Vector3.UP)
	Lighting.calibrate(_intercepted_missile, _scene_lighting, _lighting_star())
	_intercepted_missile.visible = not missile_ids.has(id)


func cancel_missile_interception() -> void:
	if is_instance_valid(_intercepted_missile):
		_intercepted_missile.hide()
		_intercepted_missile.queue_free()
	_intercepted_missile = null
	_intercepted_missile_id = -1


func finish_missile_interception() -> void:
	if not is_instance_valid(_intercepted_missile): return
	var at := _intercepted_missile.position
	cancel_missile_interception()
	Sound.starfront(&"missile_neutralized", self)
	if not is_instance_valid(visual_root) or MotionPreferences.skip_cinematics() or MotionPreferences.ui_motion() == 0: return
	MissileVisual.destroy(visual_root, at)


func flash_strategic_pulse(origin: Vector3, target: Vector3, ion: bool) -> void:
	if not is_instance_valid(visual_root) or MotionPreferences.ui_motion() == 0: return
	var color := Color("7cd8ff") if ion else Color("c4a0ff")
	feedback.acknowledge(target, 1.5 if ion else 9.0, color)
	if not ion: return
	var line := ImmediateMesh.new()
	line.surface_begin(Mesh.PRIMITIVE_LINES)
	line.surface_add_vertex(origin + Vector3.UP * 0.3)
	line.surface_add_vertex(target + Vector3.UP * 0.3)
	line.surface_end()
	var trace := MeshInstance3D.new()
	trace.name = "IonPulseTrace"
	trace.mesh = line
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	trace.material_override = material
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual_root.add_child(trace)
	var motion := trace.create_tween()
	motion.tween_property(material, "albedo_color:a", 0.0, 0.5)
	motion.tween_callback(trace.queue_free)


func flash_missile_shots(shots: Array) -> void:
	if not is_instance_valid(visual_root): return
	if not shots.is_empty() and is_visible_in_tree() and not defense_view.is_empty(): Sound.starfront(&"turret_fire", self, &"", 0.55)
	for shot in shots:
		MissileVisual.shot(visual_root, _defense_point(shot.from), _defense_point(shot.to), shot.destroyed)

func _sync_temporal_rifts(records: Array) -> void:
	var old := rift_visuals.keys()
	for record in records:
		var id: String = record.id
		var visual: Node3D = rift_visuals.get(id)
		old.erase(id)
		if not is_instance_valid(visual) or visual.get_parent() != visual_root:
			visual = RiftVisual.new()
			visual.configure(record)
			visual_root.add_child(visual)
			rift_visuals[id] = visual
		else:
			visual.update_lifetime(record.simulation.remaining)
	for id in old:
		var visual: Node3D = rift_visuals[id]
		if is_instance_valid(visual): visual.expire()
		rift_visuals.erase(id)
