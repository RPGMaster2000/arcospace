extends SceneTree
const Ships = preload("res://scripts/ships/ship_library.gd")
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
# Sweep real production poses in each radial berth's local frame. Batches
# contribute each actual mesh transform, not one misleading group AABB.
func check_hangar_clearance(showcase: Node3D) -> void:
	var hangar = showcase.hangar
	for index in showcase.models.size():
		showcase.select_ship(index, true)
		var bay: Node3D = hangar.bays[index]
		var mount: Node3D = showcase.models[index]
		var model: Node3D = mount.get_child(0)
		var baseline: Node3D = Ships.PLAYERS[index].model_scene.instantiate()
		check(model.scale.is_equal_approx(baseline.scale * showcase.HANGAR_SHIP_SCALE), "Drydock-only enlargement: " + mount.name)
		baseline.free()
		var start := mount.global_position
		var local_hull: AABB = model.measure_hull()
		check_gantry_sightline(showcase, mount, index, "parked")
		check(bay.get_node_or_null("BerthNumber") == null, "Reused dock has no berth text")
		var collision := false
		hangar.carriages[index].position.z = -3.0
		collision = hull_intersects_berth(bay, model, local_hull)
		for step in range(41):
			var amount := float(step) / 40.0
			hangar.launch_open(amount)
			showcase._lift_departure(amount, start)
			check(is_equal_approx(mount.global_position.y, start.y), "Clamp release is level")
			collision = hull_intersects_berth(bay, model, local_hull) or collision
		for step in range(81):
			showcase._follow_departure(float(step) / 80.0, start)
			check(is_equal_approx(mount.global_position.y, start.y), "Flight is level")
			collision = hull_intersects_berth(bay, model, local_hull) or collision
			if step in [0, 20, 40, 60, 80]:
				check_gantry_sightline(showcase, mount, index, "departure %d" % step)
		check(not collision, "Parked hull and swept radial launch clear their berth: " + mount.name)
		mount.global_position = start
		hangar.launch_open(0.0)
	showcase.select_ship(0, true)


# Test actual batched geometry in mesh space, not the combined dock bounds.
# The same fixed camera origin persists for the launch; only its aim changes.
func check_gantry_sightline(showcase: Node3D, mount: Node3D, index: int, stage: String) -> void:
	var bounds: AABB = showcase._hull_bounds[index]
	var from: Vector3 = showcase.camera.global_position
	for x in [0.20, 0.50, 0.80]:
		for z in [0.25, 0.50, 0.75]:
			var target: Vector3 = mount.to_global(bounds.position + bounds.size * Vector3(x, 0.65, z))
			var blocked := false
			for bay: Node3D in showcase.hangar.bays:
				var gantry := bay.get_node("ServiceGantry")
				for part: MeshInstance3D in gantry.find_children("*", "MeshInstance3D", true, false):
					if part.mesh == null: continue
					var inv := part.global_transform.affine_inverse()
					blocked = blocked or part.mesh.get_aabb().intersects_segment(inv * from, inv * target) != null
				for batch: MultiMeshInstance3D in gantry.find_children("*", "MultiMeshInstance3D", true, false):
					for pose: Transform3D in batch.get_meta("assembly_poses", []):
						var inv := (batch.global_transform * pose).affine_inverse()
						blocked = blocked or batch.multimesh.mesh.get_aabb().intersects_segment(inv * from, inv * target) != null
			check(not blocked, "Gantry leaves upper hull sightline open: %s %s %.2f %.2f" % [mount.name, stage, x, z])


func hull_intersects_berth(bay: Node3D, model: Node3D, local_hull: AABB) -> bool:
	var inverse := bay.global_transform.affine_inverse()
	var hull: AABB = (inverse * model.global_transform) * local_hull
	# Stay outside the central hub and inside this berth's angular wedge.
	var berth_radius: float = bay.position.length()
	if hull.position.z + berth_radius < 20.0: return true
	if maxf(absf(hull.position.x), absf(hull.end.x)) > (hull.position.z + berth_radius) * tan(PI / 6.0):
		return true
	for part in bay.find_children("*", "MeshInstance3D", true, false):
		if part.mesh != null and hull.intersects((inverse * part.global_transform) * part.mesh.get_aabb()):
			return true
	for batch in bay.find_children("*", "MultiMeshInstance3D", true, false):
		var local: Transform3D = inverse * batch.global_transform
		for pose: Transform3D in batch.get_meta("assembly_poses", []):
			if hull.intersects((local * pose) * batch.multimesh.mesh.get_aabb()):
				return true
	return false


func check_orbit(showcase: Node3D) -> void:
	showcase.select_ship(0, true)
	var origin: Transform3D = showcase.camera.transform
	showcase.select_ship(3, true)
	var goal: Transform3D = showcase._selection_pose()
	var center: Vector3 = showcase.hangar.position
	var minimum := Vector2(origin.origin.x - center.x, origin.origin.z - center.z).length() - 0.01
	for i in range(21):
		showcase._orbit_selection(float(i) / 20.0, origin, goal)
		var at: Vector3 = showcase.camera.position - center
		check(Vector2(at.x, at.z).length() >= minimum, "Opposite berths orbit outside the station")
		check(is_equal_approx(at.y, origin.origin.y - center.y), "Orbit keeps the camera level")
	check(showcase.camera.transform.is_equal_approx(goal), "Orbit ends exactly at the selected ship framing")
	check(showcase._selection_seconds(origin, goal, true) < showcase._selection_seconds(origin, goal, false),
		"Rapid retargets move faster without changing the horizontal track")
	# Changing berths still orbits; once a berth is selected the camera
	# itself is completely still while service traffic and engines animate.
	var lens: float = showcase.camera.fov
	for i in range(3):
		showcase._process(0.5)
		check(showcase.camera.transform.is_equal_approx(goal) and is_equal_approx(showcase.camera.fov, lens),
			"Selected drydock camera has no idle transform or lens drift")
	var offset: Vector3 = showcase.selection_anchor.position - showcase.hangar.position
	for index in showcase.models.size():
		showcase.select_ship(index, true)
		var frame: Transform3D = showcase.hangar.transform * showcase.hangar.berth_frame(index)
		var real: Vector3 = frame.affine_inverse() * showcase.camera.position
		var expected: Vector3 = Basis(Vector3.UP, deg_to_rad(-10.0)) * offset
		check(real.is_equal_approx(expected), "Every settled berth is framed ten degrees left at the same lens distance and height")
	var dock = showcase.hangar
	var drone: Node3D = dock.drones[0]
	var before := drone.position
	dock.idle(1.0)
	check(not before.is_equal_approx(drone.position) and absf(drone.position.x) > 6.3, "Service traffic stays outside the launch corridor")
	check(dock.get_node("PlanetBelow").position.y < -60.0, "Planet is underneath the drydock")
	showcase.select_ship(0, true)


func run() -> void:
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(menu)
	check(not menu.settings_button.visible and not menu.get_node("Legend").visible, "Initial black frame has no menu chrome")
	check(menu.selected_ship == 0 and menu.showcase.models.size() == 6, "Endeavour and six persistent models")
	check(menu.find_children("*", "SubViewport", true, false).size() == 1, "One shared viewport")
	var hangar = menu.showcase.hangar
	for index in menu.showcase.models.size():
		var mount: Node3D = menu.showcase.models[index]
		var frame: Transform3D = hangar.berth_frame(index)
		var bay: Node3D = hangar.bays[index]
		check(bay.transform.is_equal_approx(frame) and (mount.position * Vector3(1, 0, 1)).is_equal_approx(frame.origin)
			and mount.basis.x.is_equal_approx(frame.basis.z),
			"Each ship occupies the matching radial berth and faces open space")
	check(hangar.bays.size() == 6 and hangar.drones.size() == 6, "Six production berths each have service traffic")
	for index in range(6):
		var shadow := hangar.bays[index].get_node_or_null("DockedHullShadow") as MeshInstance3D
		check(shadow != null, "Every ship has an actual deck-projected shadow")
		if shadow != null:
			var material := shadow.material_override as StandardMaterial3D
			var mask: Image = shadow.get_meta("shadow_mask")
			var duplicate_shadow: MeshInstance3D = hangar.HullShadow.mount(hangar.bays[index], menu.showcase.models[index].get_child(0))
			var second_material := duplicate_shadow.material_override as StandardMaterial3D
			check(duplicate_shadow.mesh == shadow.mesh and second_material.albedo_texture == material.albedo_texture
				and second_material != material, "A second mount reuses receiver and mask with independent fade")
			duplicate_shadow.free()
			var peak := 0.0
			for y in range(mask.get_height()):
				for x in range(mask.get_width()):
					peak = maxf(peak, mask.get_pixel(x, y).a)
			check(peak > 0.8 and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Shadow silhouette contains a real authored hull mask without a shadow-map pass")
			check(shadow.get_aabb().end.y < 0.0, "The shadow mesh rests on the actual berth deck, not on the hull")
			var shaded_area := 0
			for y in range(mask.get_height()):
				for x in range(mask.get_width()):
					if mask.get_pixel(x, y).a > 0.6: shaded_area += 1
			check(shaded_area > 40 and shaded_area < mask.get_width() * mask.get_height() / 2,
				"Shadow fills part of the berth, not a featureless dark plane")
			check(material.albedo_texture != null, "Silhouette has a real GPU texture")

	menu.showcase.skip_cinematics = true
	menu.showcase.advance()
	menu.showcase.advance()
	await menu.showcase.selection_ready
	var right := InputEventKey.new()
	right.keycode = KEY_RIGHT
	right.pressed = true
	root.push_input(right)
	check(menu.selected_ship == 1, "Arrow navigation works while Begin has keyboard focus")
	menu.info_overlay.show_legend()
	root.push_input(right)
	check(menu.selected_ship == 1, "Legend input cannot browse behind modal")
	menu.info_overlay.dismiss()
	for index in range(6):
		menu._select(index)
		var model = menu.showcase.models[index].get_child(0)
		check(model.scene_file_path == Ships.PLAYERS[index].model_scene.resource_path, "Correct model order")
		check(not model.get_node("Shield").visible and not model.is_processing(), "No combat animation or shields")
		check(menu.get_node("Selection/Information/Margin/Scroll/Column/Identity/Description").text.begins_with(Ships.PLAYERS[index].summary), "Profile description")
	menu.next_ship.pressed.emit()
	check(menu.selected_ship == 0 and not menu.next_ship.disabled, "Next wraps from berth six to one")
	menu.previous_ship.pressed.emit()
	check(menu.selected_ship == 5 and not menu.previous_ship.disabled, "Previous wraps from berth one to six")
	menu.showcase.skip_cinematics = false
	for step in range(11): menu._navigate(-1)
	check(menu.selected_ship == 0, "Rapid retarget reaches the latest selected berth")
	menu.showcase.camera_tween.custom_step(1.0)
	check(menu.showcase.camera.transform.is_equal_approx(menu.showcase._selection_pose()), "Latest selection lands at the exact framing")
	check_orbit(menu.showcase)
	check_hangar_clearance(menu.showcase)
	menu.showcase.select_ship(2, true)
	var shadow := hangar.bays[2].get_node("DockedHullShadow") as MeshInstance3D
	var material := shadow.material_override as StandardMaterial3D
	var parked_alpha := material.albedo_color.a
	var start: Vector3 = menu.showcase.selected_model.global_position
	menu.showcase._lift_departure(0.5, start)
	check(material.albedo_color.a < parked_alpha and shadow.visible, "Departing hull shadow fades during level departure")
	menu.showcase._lift_departure(1.0, start)
	check(not shadow.visible, "Once the ship leaves there is no static shadow left on the deck")
	menu.showcase.selected_model.global_position = start
	menu.showcase.select_ship(0, true)

	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://fleet-stage-b.png")
	menu.free()
	print("Cinematic fleet: %d failures" % failures)
	quit(1 if failures else 0)
