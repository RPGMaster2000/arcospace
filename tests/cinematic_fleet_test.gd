extends SceneTree
const Ships = preload("res://scripts/ships/ship_library.gd")
var failures: int = 0
func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
# Sweep the actual production lift/fly-out functions for every imported hull.
# Conservative AABB enclosure against the hangar's real solid BoxMesh geometry.
func check_hangar_clearance(showcase: Node3D) -> void:
	var hangar = showcase.hangar
	var solids: Array[MeshInstance3D] = []
	for part in hangar.find_children("*", "MeshInstance3D", true, false):
		if part.mesh is BoxMesh:
			solids.append(part)
	for index in showcase.models.size():
		showcase.select_ship(index, true)
		var mount: Node3D = showcase.models[index]
		var model: Node3D = mount.get_child(0)
		var baseline: Node3D = Ships.PLAYERS[index].model_scene.instantiate()
		check(model.scale.is_equal_approx(baseline.scale * showcase.HANGAR_SHIP_SCALE), "Hangar-only enlargement: " + mount.name)
		baseline.free()
		var start := mount.global_position
		var local_hull: AABB = model.measure_hull()
		var collision := false
		# Check the worst forward position of the moving service carriage at rest.
		hangar.carriages[index].position.z = -3.38
		collision = hull_intersects_hangar(model, local_hull, solids)
		for step in range(41):
			var amount := float(step) / 40.0
			hangar.launch_open(amount)
			showcase._lift_departure(amount, start)
			collision = hull_intersects_hangar(model, local_hull, solids) or collision
		for step in range(81):
			showcase._follow_departure(float(step) / 80.0, start)
			collision = hull_intersects_hangar(model, local_hull, solids) or collision
		check(not collision, "Parked hull and swept launch path clear all hangar solids: " + mount.name)
		mount.global_position = start
		hangar.launch_open(0.0)
	showcase.select_ship(0, true)

func hull_intersects_hangar(model: Node3D, local_hull: AABB, solids: Array[MeshInstance3D]) -> bool:
	var hull: AABB = model.global_transform * local_hull
	for part in solids:
		var solid: AABB = part.global_transform * part.get_aabb()
		if hull.intersects(solid):
			return true
	return false

func run() -> void:
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(menu)
	check(not menu.settings_button.visible and not menu.get_node("Legend").visible, "Initial black frame has no menu chrome")
	check(menu.selected_ship == 0 and menu.showcase.models.size() == 6, "Endeavour and six persistent models")
	check(menu.find_children("*", "SubViewport", true, false).size() == 1, "One shared viewport")
	var hangar = menu.showcase.hangar
	for index in menu.showcase.models.size():
		var mount: Node3D = menu.showcase.models[index]
		check(is_equal_approx(mount.position.x, hangar.bay_center(index)) and mount.basis.x.is_equal_approx(Vector3.BACK),
			"Each ship occupies the matching bay and faces its launch door")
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
		check(menu.get_node("Selection/Information/Margin/Scroll/Column/Description").text.begins_with(Ships.PLAYERS[index].summary), "Profile description")
	menu._navigate(1)
	check(menu.selected_ship == 5 and menu.next_ship.disabled, "Right boundary does not wrap")
	for step in range(12): menu._navigate(-1)
	check(menu.selected_ship == 0 and menu.previous_ship.disabled, "Rapid retarget ends at left boundary")
	await create_timer(0.65).timeout
	check(menu.showcase.camera.position.is_equal_approx(menu.showcase.selection_anchor.position), "Latest selection camera target")
	check_hangar_clearance(menu.showcase)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://fleet-stage-b.png")
	menu.free()
	print("Cinematic fleet: %d failures" % failures)
	quit(1 if failures else 0)
