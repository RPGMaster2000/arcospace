extends SceneTree

const Lighting = preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const SiteArt = preload("res://scripts/presentation/star_system/poi_site_models.gd")
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
class AnimatedFixture extends Node3D:
	var pose_time := -1.0
	func poi_pose(seconds: float) -> void: pose_time = seconds

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	check(Catalogue.frame("fuel_depot") == 2.45 and Catalogue.frame("unknown") == 3.0, "Catalogue keeps authored framing and unknown fallback")
	var config := ConfigFile.new()
	config.set_value("fuel_depot", "frame", 4.0)
	config.set_value("fuel_depot", "map_scene", "res://scenes/ship_3d.tscn")
	check(config.save("user://poi_catalog_test.cfg") == OK, "Private configuration fixture saves")
	Catalogue._private_entries = Catalogue.read_config("user://poi_catalog_test.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://poi_catalog_test.cfg"))
	check(Catalogue.frame("fuel_depot") == 4.0, "Private configuration overrides public framing")
	var injected := Catalogue.optional_model("fuel_depot", false)
	check(injected != null, "Private configuration supplies the optional map model")
	if injected != null: injected.free()
	Catalogue._private_entries = {
		"trading_outpost": {"dossier_scene": "res://third_party/viktor_stations/trading_outpost.tscn", "dossier_marker": Vector3(1,2,3)},
		"derelict_starship": {"dossier_scene": "res://third_party/viktor_stations/trading_outpost.tscn", "dossier_marker": Vector3(2,1,3)}
	}
	var port = preload("res://scripts/presentation/star_system/outpost_arrival.gd").new()
	root.add_child(port)
	port.present(null, Vector2.ZERO, false, false)
	check(is_instance_valid(port._replacement) and port._berth == Vector3(1,2,3), "Outpost vignette mounts the private model and marker")
	port.free()
	var wreck = preload("res://scripts/presentation/star_system/derelict_arrival.gd").new()
	root.add_child(wreck)
	wreck.present(null, false, false, Vector2.ZERO)
	check(is_instance_valid(wreck._replacement) and wreck._beacon == Vector3(2,1,3), "Derelict vignette mounts the private model and marker")
	wreck.free()
	# Keep public fallback assertions independent of the owner's installed pack.
	Catalogue._private_entries = {}
	var combined := Catalogue.merge_configs({"fuel_depot": {"map_scene": "generated", "frame": 2.4}}, {"fuel_depot": {"frame": 3.1}})
	check(combined["fuel_depot"]["map_scene"] == "generated" and combined["fuel_depot"]["frame"] == 3.1, "Manual settings override generated keys without removing other supplied art")
	Catalogue._private_entries = {"research_station": {"map_scene": "res://third_party/viktor_stations/trading_outpost.tscn"}}
	var chart_rng_fixture := RandomNumberGenerator.new()
	var legacy := Models.build({"model_kind": "research_station"}, chart_rng_fixture)
	check(legacy.has_node("StationPresentation"), "The optional Starfront map never replaces docking anchors in unrelated world previews")
	legacy.free()
	var chart_private := Models.build({"model_kind": "research_station", "starfront_chart": true}, chart_rng_fixture)
	check(chart_private.name == "PoIReplacement", "Only the Starfront chart uses private map scenes")
	for mesh in chart_private.find_children("*", "MeshInstance3D", true, false):
		check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Private map meshes never cast dynamic shadows")
	chart_private.free()
	Catalogue._private_entries = {}
	check(Catalogue.load_entry({"map_scene": "res://missing-optional-model.tscn"}, false) == null, "Missing optional scene preserves public fallback")
	var replacement := Catalogue.load_entry({"map_scene": "res://scenes/ship_3d.tscn", "map_offset": Vector3(1,2,3), "map_scale": Vector3.ONE * 2.0}, false)
	check(replacement != null and replacement.get_child(0).position == Vector3(1,2,3) and replacement.get_child(0).scale == Vector3.ONE * 2.0, "Optional scene receives its wrapper transform")
	if replacement != null: replacement.free()
	var sample := MeshInstance3D.new()
	sample.mesh = BoxMesh.new()
	var original := StandardMaterial3D.new()
	original.albedo_color = Color.WHITE
	sample.material_override = original
	Catalogue.apply_accent(sample, Color(0.5, 0.7, 0.9))
	check(sample.material_override != original and original.albedo_color == Color.WHITE
		and sample.material_override.albedo_color.is_equal_approx(Color(0.5, 0.7, 0.9)),
		"Optional accent duplicates material without mutating its source")
	sample.free()
	var wrapper := Node3D.new()
	wrapper.name = "PoIReplacement"
	var animated := AnimatedFixture.new()
	wrapper.add_child(animated)
	Catalogue.pose(wrapper, 3.25)
	check(is_equal_approx(animated.pose_time, 3.25), "Optional model receives the bounded dossier pose")
	Catalogue.pose(wrapper, 0.0)
	check(is_zero_approx(animated.pose_time), "Reduced-motion reset restores the still pose")
	wrapper.free()
	var chart_rng := RandomNumberGenerator.new()
	chart_rng.seed = 1234
	var chart_model := Models.build({"model_kind": "research_station", "starfront_chart": true}, chart_rng)
	check(chart_model.get_meta("poi_art_kind", "") == "research_station", "Starfront uses the compact research-site model")
	chart_model.free()
	var preview_model := Models.build({"model_kind": "research_station"}, chart_rng)
	check(preview_model.has_node("StationPresentation"), "World preview retains its docking station anchors")
	preview_model.free()
	var saved := Preferences.ui_motion()
	Preferences.set_ui_motion(0)
	for kind in ["mining_operation", "research_station", "quarantined_colony", "gas_giant", "fuel_depot", "sensor_relay", "ancient_navigation_array", "raider_cache", "pirate_debris_field", "radiation_nebula", "spatial_anomaly", "unstable_wormhole", "distress_signal", "occupied_planet"]:
		var miniature := Miniature.new()
		root.add_child(miniature)
		miniature.present(kind, 1234)
		check(is_instance_valid(miniature.model), kind + " has a destination model")
		check(miniature.model.get_meta("poi_art_kind", "") == kind and miniature.model.get_meta("poi_art_detail", false), kind + " owns its detailed local site")
		check(miniature.model.find_children("*", "CollisionObject3D", true, false).is_empty(), kind + " is presentation-only")
		if kind in SiteArt.MAP_KINDS or kind in SiteArt.CHART_KINDS:
			var map_site := SiteArt.build(kind, 1234, false)
			check(map_site.get_meta("poi_art_kind") == kind and not map_site.get_meta("poi_art_detail"), kind + " retains a compact independent map site")
			check(not map_site.has_node("OrbitTraffic") and not map_site.has_node("SignalBeacon"), kind + " adds no animated map fitting")
			map_site.free()
		if kind in ["radiation_nebula","spatial_anomaly","unstable_wormhole"]:
			var material: ShaderMaterial = miniature.model.get_meta("phenomenon_material")
			check(material.get_shader_parameter("detail") == 1.0 and material.get_shader_parameter("phase") == 0.0, kind + " initializes detailed still phenomenon")
		if kind == "occupied_planet":
			check(miniature.model.get_meta("dossier_site","") == "occupation", "Liberation shows unique fortified site")
		if kind == "mining_operation" and miniature._quality != null:
			var quality = miniature._quality
			var prior: int = quality.preset
			quality.preset = quality.Preset.MOBILE
			quality.changed.emit()
			check(miniature.viewport.size == Vector2i(640, 360), "Mobile quality uses a bounded miniature viewport")
			quality.preset = quality.Preset.HIGH
			quality.changed.emit()
			check(miniature.viewport.size == Vector2i(768, 432), "High quality retains the authored viewport")
			quality.preset = prior
			quality.changed.emit()
		if kind == "gas_giant": check(miniature.model.get_meta("dossier_site", "") == "harvester", "Gas destination shows the local harvester")
		if kind == "quarantined_colony": check(miniature.model.get_meta("dossier_site", "") == "colony", "Quarantine destination shows the colony site")
		check(miniature.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, kind + " renders once with reduced motion")
		check(not miniature.is_processing(), kind + " does not animate with reduced motion")
		miniature.hide()
		check(miniature.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, kind + " stops rendering while hidden")
		miniature.show()
		check(miniature.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, kind + " redraws once when shown")
		var viewport_id := miniature.viewport.get_instance_id()
		miniature.queue_free()
		await process_frame
		await process_frame
		check(not is_instance_id_valid(viewport_id), kind + " releases its viewport on close")
	for profile in preload("res://scripts/ships/ship_library.gd").ENEMIES:
		var hostile := Miniature.new()
		root.add_child(hostile)
		hostile.present("hostile_ship", 0, profile)
		var cameras := hostile.viewport.find_children("*", "Camera3D", true, false)
		var camera: Camera3D = cameras[0] as Camera3D if not cameras.is_empty() else null
		var hull: Node3D = hostile.model.get_child(0)
		var local_paint: BaseMaterial3D = hull.get("hull_material")
		check(local_paint != null and local_paint.emission_enabled and is_equal_approx(local_paint.emission_energy_multiplier, 0.30),
			profile.ship_name + " receives the local dossier fill")
		var bounds: AABB = hull.transform * hull.measure_hull()
		var center: Vector3 = hostile.model.transform * bounds.get_center()
		var fits := camera != null
		var occupied := Vector2.ZERO
		if camera != null:
			for corner in 8:
				var point: Vector3 = hostile.model.transform * bounds.get_endpoint(corner)
				var local: Vector3 = camera.basis.inverse() * (point - center)
				var fraction := Vector2(absf(local.x) / (camera.size * 0.5 * 2.84), absf(local.y) / (camera.size * 0.5))
				occupied = occupied.max(fraction)
				fits = fits and fraction.y <= 0.88 and fraction.x <= 0.79
		check(fits and (occupied.x >= 0.70 or occupied.y >= 0.80),
			profile.ship_name + " fills its measured frame with a safe border")
		var facing: Vector3 = hostile.model.rotation
		hostile._process(2.0)
		check(hostile.model.rotation.is_equal_approx(facing), profile.ship_name + " keeps its measured silhouette during the dossier")
		hostile.queue_free()
		await process_frame
		var portrait := Miniature.new()
		portrait.contact_portrait = true
		root.add_child(portrait)
		portrait.present("hostile_ship", 0, profile)
		var portrait_camera: Camera3D = portrait.viewport.find_children("*", "Camera3D", true, false)[0]
		var portrait_hull: Node3D = portrait.model.get_child(0)
		var portrait_bounds: AABB = portrait_hull.transform * portrait_hull.measure_hull()
		var aspect := float(portrait.viewport.size.x) / float(portrait.viewport.size.y)
		var portrait_fits := true
		var fixed_camera: Transform3D = portrait_camera.global_transform
		var fixed_size := portrait_camera.size
		# Test actual transformed corners all the way around every real enemy.
		for yaw_step in 72:
			portrait._set_contact_angle(TAU * yaw_step / 72.0)
			var portrait_center: Vector3 = portrait.model.transform * portrait_bounds.get_center()
			portrait_fits = portrait_fits and portrait_center.length() < 0.001
			for corner in 8:
				var point: Vector3 = portrait.model.transform * portrait_bounds.get_endpoint(corner)
				var local: Vector3 = portrait_camera.basis.inverse() * (point - portrait_center)
				portrait_fits = portrait_fits and absf(local.x) / (portrait_camera.size * 0.5 * aspect) <= 0.87 \
					and absf(local.y) / (portrait_camera.size * 0.5) <= 0.88
		check(portrait_fits and portrait_camera.global_transform == fixed_camera and portrait_camera.size == fixed_size,
			profile.ship_name + " fits its full turn without drift, clipping or camera pumping")
		var still := portrait.model.rotation.y
		portrait._process(2.0)
		check(is_equal_approx(portrait.model.rotation.y, still), profile.ship_name + " remains still under Reduced Motion")
		var old_skip := Preferences.skip_cinematics()
		Preferences.set_skip_cinematics(false)
		Preferences.set_ui_motion(1)
		check(portrait.is_processing(), profile.ship_name + " spins while visible")
		portrait._process(1.0)
		check(is_equal_approx(portrait.model.rotation.y, fposmod(still + Miniature.CONTACT_SPIN_RATE, TAU)),
			profile.ship_name + " uses the Command Center's slow turn rate")
		var prior := portrait.model.rotation.y
		# Exercise the real touch-drag entry point; no state or camera movement.
		var drag := InputEventScreenDrag.new()
		drag.relative = Vector2(30, 0)
		portrait._gui_input(drag)
		check(not portrait.contact_spin and not portrait.is_processing()
			and is_equal_approx(portrait.model.rotation.y, fposmod(prior + 0.27, TAU)),
			profile.ship_name + " can be dragged just like the Command Center")
		Preferences.set_ui_motion(0)
		Preferences.set_skip_cinematics(old_skip)
		portrait.hide()
		check(portrait.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			profile.ship_name + " stops rendering when hidden")
		portrait.queue_free()
		await process_frame
	var map_service := SiteArt.build("fuel_depot", 1234, false)
	root.add_child(map_service)
	var shared := SiteArt._metal(Color("8198ab"))
	var rim_before := shared.rim_enabled
	Lighting.calibrate(map_service, preload("res://resources/presentation/star_system_settings.tres"), Vector3.ZERO)
	check(shared.rim_enabled == rim_before,"Map lighting does not mutate hero palettes")
	map_service.free()
	Preferences.set_ui_motion(saved)
	Catalogue._private_entries = null
	print("PoI miniature: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
