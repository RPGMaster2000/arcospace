extends SceneTree

const Models := preload("res://scripts/presentation/star_system/destination_models.gd")
const Station := preload("res://scripts/presentation/world/station_presentation.gd")
const Preview := preload("res://scripts/presentation/world/world_preview.gd")
const Settings := preload("res://scripts/presentation/star_system/map_settings.gd")
const Planets := preload("res://scripts/presentation/star_system/planet_models.gd")
const Lighting := preload("res://scripts/presentation/star_system/stellar_lighting.gd")
const Field := preload("res://scenes/battlefield_planetary_orbit.tscn")
const Aureline := preload("res://resources/presentation/environments/aureline_orbit.tres")
const Binding := preload("res://scripts/presentation/environments/environment_binding.gd")
const Backdrop := preload("res://scripts/presentation/surfaces/backdrop_binding.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	for kind in ["research_station", "mining_operation", "distress_signal", "trading_outpost"]:
		var legacy_rng := RandomNumberGenerator.new()
		var revised_rng := RandomNumberGenerator.new()
		legacy_rng.seed = 419
		revised_rng.seed = 419
		var fixture := {"model_kind": kind}
		var original := Models.build(fixture, legacy_rng, null, false)
		var updated := Models.build(fixture, revised_rng)
		var compact := Models.build(fixture, RandomNumberGenerator.new(), null, true, true)
		for specimen in [original, updated, compact]: root.add_child(specimen)
		var decor := updated.get_node("StationPresentation")
		check(original.get_node_or_null("StationPresentation") == null and original.transform == updated.transform,
			"Comparison keeps the original map anchor " + kind)
		check(legacy_rng.state == revised_rng.state and not updated.has_meta("radius"),
			"Detail consumes no additional RNG or selection radius " + kind)
		check(decor.find_children("*", "CollisionObject3D", true, false).is_empty()
			and decor.find_children("*", "MultiMeshInstance3D", true, false).size() > 0,
			"Station details batch geometry without colliders " + kind)
		check(not compact.has_node("StationPresentation/ServiceFittings"),
			"Compact tier excludes fine geometry " + kind)
		if kind != "trading_outpost":
			var dock := decor.get_node("DockingPort") as Marker3D
			var approach := decor.get_node("DockingApproach") as Marker3D
			check(approach.position.z > dock.position.z and dock.position.z > 0.0, "Anchors face the docking plane")
			var rail: Node3D = decor.get_node("OrbitalRail")
			decor.pose_activity(4.0)
			check(not is_zero_approx(rail.rotation.y) and not is_zero_approx(dock.position.z), "Only the rail turns")
			check(settings_isolated(updated, decor.profile), "Map lighting does not mutate the authored station palette")
		else:
			check(updated.get_node("Base").mesh == original.get_node("Base").mesh
				and updated.get_node("Ring").mesh == original.get_node("Ring").mesh,
				"Viktor's authored trade outpost remains the base mesh")
		for specimen in [original, updated, compact]: specimen.queue_free()
		await process_frame
	var field := Field.instantiate() as Node3D
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	view.add_child(field)
	var sky := field.get_node("MeshInstance3D") as MeshInstance3D
	var environment := Binding.new(field, Backdrop.new(sky))
	var planet := field.get_node("BackgroundObjects/Planet") as Node3D
	var original_pose := planet.transform
	environment.apply(Aureline, true)
	var orbital := field.get_node("BackgroundObjects/AurelineOrbitalStation") as Station
	check(orbital != null and orbital.compact and not orbital.has_node("ServiceFittings"),
		"Environment profile applies the renderer quality tier to its orbital landmark")
	environment.apply(null, false)
	check(not field.has_node("BackgroundObjects/AurelineOrbitalStation") and planet.transform == original_pose,
		"Clearing the environment restores its authored scenery")
	view.queue_free()
	await process_frame
	var preview := Preview.new()
	preview.ship_profile = preload("res://ships/player/endeavour.tres")
	root.add_child(preview)
	preview.show_case(0, {"compact": true, "motion": false})
	check(preview.hangar.compact and not preview.hangar.get_node("ServiceKey").shadow_enabled,
		"Compact hangar retains the warm key without an active shadow map")
	check(preview.hangar.has_node("Bay01/ServiceGantry") and preview.hangar.carriages.size() == 1,
		"Lab builds the production hangar and retains its carriage")
	preview.play_travel(false)
	check(preview._playback == null, "Reduced-motion audition remains stationary")
	preview.show_case(2, {"motion": true})
	preview.play_travel(false)
	check(preview.station != null and preview.craft != null and preview._playback.is_valid(),
		"Scoped docking preview uses the existing ship and station anchors")
	preview.show_case(3, {"motion": false})
	await process_frame
	check(preview.craft == null and preview.get_child_count() == 1, "Rebuilding retires the previous effect and camera")
	preview.queue_free()
	await process_frame
	print("World presentation: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func settings_isolated(model: Node3D, profile: Station.Profile) -> bool:
	var original: StandardMaterial3D = Station.materials(profile).armour
	var before := original.rim_enabled
	Lighting.calibrate(model, Settings.new(), Vector3(3, 5, 6))
	return original.rim_enabled == before
