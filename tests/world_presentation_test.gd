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
	await run_cases(["stations", "environment", "preview"])


# Separate processes on software Vulkan isolate resource teardown between fixtures.
func run_cases(cases: Array[String]) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(320, 180)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	if "stations" in cases:
		await check_stations(view)
	if "environment" in cases:
		await check_environment(view)
	if "preview" in cases:
		await check_preview(view, true, true)
	if "preview_hangar" in cases:
		await check_preview(view, true, false)
	if "preview_station" in cases:
		await check_preview(view, false, true)
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.queue_free()
	# Let rendered frames retire the viewport and its images before engine exit.
	for frame in range(3): await settle_frame()
	print("World presentation: %d checks, %d failures" % [checks, failures])
	call_deferred("quit", int(failures > 0))


func check_stations(view: SubViewport) -> void:
	for kind in ["research_station", "mining_operation", "distress_signal", "trading_outpost"]:
		var legacy_rng := RandomNumberGenerator.new()
		var revised_rng := RandomNumberGenerator.new()
		legacy_rng.seed = 419
		revised_rng.seed = 419
		var fixture := {"model_kind": kind}
		var original := Models.build(fixture, legacy_rng, null, false)
		var updated := Models.build(fixture, revised_rng)
		var compact := Models.build(fixture, RandomNumberGenerator.new(), null, true, true)
		for specimen in [original, updated, compact]: view.add_child(specimen)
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


func check_environment(view: SubViewport) -> void:
	var field := Field.instantiate() as Node3D
	view.add_child(field)
	var sky := field.get_node("MeshInstance3D") as MeshInstance3D
	var environment := Binding.new(field, Backdrop.new(sky))
	var planet := field.get_node("BackgroundObjects/Planet") as Node3D
	var original_pose := planet.transform
	environment.apply(Aureline, true)
	var orbital := field.get_node("BackgroundObjects/AurelineOrbitalStation") as Station
	check(orbital != null and orbital.compact and not orbital.has_node("ServiceFittings"),
		"Environment profile applies the renderer quality tier to its orbital landmark")
	await settle_frame()
	environment.apply(Aureline, true, 1701, false)
	check(not field.has_node("BackgroundObjects/AurelineOrbitalStation"), "Planetary lighting profile can omit its station landmark")
	await settle_frame()
	environment.apply(null, false)
	check(not field.has_node("BackgroundObjects/AurelineOrbitalStation") and planet.transform == original_pose,
		"Clearing the environment restores its authored scenery")
	await settle_frame()
	field.queue_free()
	await settle_frame()


func check_preview(view: SubViewport, include_hangar: bool, include_station: bool) -> void:
	var preview := Preview.new()
	preview.ship_profile = preload("res://ships/player/endeavour.tres")
	view.add_child(preview)
	if include_hangar:
		preview.show_case(0, {"compact": true, "motion": false})
		check(preview.hangar.compact and not preview.hangar.get_node("ServiceKey").shadow_enabled,
			"Compact hangar retains the warm key without an active shadow map")
		check(preview.hangar.has_node("Bay01/ServiceGantry") and preview.hangar.carriages.size() == 1,
			"Lab builds the production hangar and retains its carriage")
		check(not preview.hangar.get_parent().has_node("OrbitalStage"),
			"Hangar auditions skip the unused orbital title scene")
		preview.play_travel(false)
		check(preview._playback == null, "Reduced-motion audition remains stationary")
		await settle_frame()
	if include_station:
		preview.show_case(2, {"motion": true})
		preview.play_travel(false)
		check(preview.station != null and preview.craft != null and preview._playback.is_valid(),
			"Scoped docking preview uses the existing ship and station anchors")
		preview._playback.pause()
		await settle_frame()
		preview.show_case(3, {"motion": false})
		await settle_frame()
		check(preview.craft == null and preview.get_child_count() == 1, "Rebuilding retires the previous effect and camera")
	preview._clear()
	await settle_frame()
	check(preview.get_child_count() == 0 and preview.camera == null and preview._playback == null,
		"Explicit retirement releases the preview content, camera and playback before viewport teardown")
	preview.queue_free()
	await settle_frame()


func settle_frame() -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame


func settings_isolated(model: Node3D, profile: Station.Profile) -> bool:
	var original: StandardMaterial3D = Station.materials(profile).armour
	var before := original.rim_enabled
	Lighting.calibrate(model, Settings.new(), Vector3(3, 5, 6))
	return original.rim_enabled == before
