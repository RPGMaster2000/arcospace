extends SceneTree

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
	var saved := Preferences.ui_motion()
	Preferences.set_ui_motion(0)
	for kind in ["mining_operation", "research_station", "quarantined_colony", "gas_giant", "fuel_depot", "sensor_relay", "ancient_navigation_array", "raider_cache", "pirate_debris_field", "radiation_nebula", "spatial_anomaly", "unstable_wormhole", "distress_signal"]:
		var miniature := Miniature.new()
		root.add_child(miniature)
		miniature.present(kind, 1234)
		check(is_instance_valid(miniature.model), kind + " has a destination model")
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
	Preferences.set_ui_motion(saved)
	print("PoI miniature: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))
