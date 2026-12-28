extends SceneTree

const Lighting = preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const SiteArt = preload("res://scripts/presentation/star_system/poi_site_models.gd")
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Miniature = preload("res://scripts/presentation/star_system/poi_miniature.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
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
	check(Catalogue.load_entry({"map_scene": "res://missing-optional-model.tscn"}, false) == null, "Missing optional scene preserves public fallback")
	var replacement := Catalogue.load_entry({"map_scene": "res://scenes/ship_3d.tscn", "map_offset": Vector3(1,2,3), "map_scale": Vector3.ONE * 2.0}, false)
	check(replacement != null and replacement.get_child(0).position == Vector3(1,2,3) and replacement.get_child(0).scale == Vector3.ONE * 2.0, "Optional scene receives its wrapper transform")
	if replacement != null: replacement.free()
	var saved := Preferences.ui_motion()
	Preferences.set_ui_motion(0)
	for kind in ["mining_operation", "research_station", "quarantined_colony", "gas_giant", "fuel_depot", "sensor_relay", "ancient_navigation_array", "raider_cache", "pirate_debris_field", "radiation_nebula", "spatial_anomaly", "unstable_wormhole", "distress_signal", "occupied_planet"]:
		var miniature := Miniature.new()
		root.add_child(miniature)
		miniature.present(kind, 1234)
		check(is_instance_valid(miniature.model), kind + " has a destination model")
		check(miniature.model.get_meta("poi_art_kind", "") == kind and miniature.model.get_meta("poi_art_detail", false), kind + " owns its detailed local site")
		check(miniature.model.find_children("*", "CollisionObject3D", true, false).is_empty(), kind + " is presentation-only")
		if kind in SiteArt.MAP_KINDS:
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
	var map_service := SiteArt.build("fuel_depot", 1234, false)
	root.add_child(map_service)
	var shared := SiteArt._metal(Color("8198ab"))
	var rim_before := shared.rim_enabled
	Lighting.calibrate(map_service, preload("res://resources/presentation/star_system_settings.tres"), Vector3.ZERO)
	check(shared.rim_enabled == rim_before,"Map lighting does not mutate hero palettes")
	map_service.free()
	Preferences.set_ui_motion(saved)
	print("PoI miniature: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
