extends SceneTree
# Inspect actual production hull scenes, not a stand-in mesh.
const WindowMaterial = preload("res://resources/presentation/materials/habitation_windows.tres")
const Detail = preload("res://scripts/presentation/mechanical_detail.gd")
const COUNTS := [56, 113, 140, 54, 89, 41]
const SCREENSHOTS := "res://.godot/testlogs/habitation-windows"
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := "%s/%s-%s.png" % [SCREENSHOTS, RenderingServer.get_current_rendering_method(), name]
	check(root.get_texture().get_image().save_png(filename) == OK, "Captured " + name)

func read_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func check_visible_windows(window: Detail, camera: Camera3D, name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	window.hide()
	var before := await read_frame()
	window.show()
	var after := await read_frame()
	var faces := window.mesh.get_faces()
	var changed := 0
	# Probe the projected center of each authored triangle, not the engines or UI.
	for i in range(0, faces.size(), 3):
		var center := window.to_global((faces[i] + faces[i+1] + faces[i+2]) / 3.0)
		if camera.is_position_behind(center): continue
		var point := Vector2i(camera.unproject_position(center))
		if point.x < 2 or point.y < 2 or point.x >= after.get_width()-2 or point.y >= after.get_height()-2: continue
		var visible := false
		for dy in range(-1,2):
			for dx in range(-1,2):
				var a := after.get_pixel(point.x+dx, point.y+dy).get_luminance()
				var b := before.get_pixel(point.x+dx, point.y+dy).get_luminance()
				if a-b > 0.045: visible = true
		if visible: changed += 1
	print(name, ": illuminated triangle samples visible = ", changed)
	check(changed >= 6, name + " windows measurably brighten the rendered hull")

func run() -> void:
	root.size = Vector2i(1608,720)
	DirAccess.make_dir_recursive_absolute(SCREENSHOTS)
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	camera.fov = 33.0
	stage.add_child(camera)
	camera.make_current()
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#070c19")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#90acd1")
	environment.ambient_light_energy = 0.32
	world.environment = environment
	stage.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35,-40,0)
	sun.light_energy = 1.7
	sun.light_color = Color("#fff1da")
	stage.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(20,130,0)
	fill.light_energy = 0.35
	fill.light_color = Color("#97bcff")
	stage.add_child(fill)
	var names := ["endeavour", "thunderbolt", "titania", "ganymede", "callisto", "orion"]
	for index in range(names.size()):
		var name: String = names[index]
		var profile = load("res://ships/player/%s.tres" % name)
		var model: Node3D = profile.model_scene.instantiate()
		stage.add_child(model)
		model.set_process(false)
		var window := model.get_node_or_null("Body/HabitationWindows") as Detail
		check(window != null, name + " owns its authored windows")
		if window == null:
			model.free()
			continue
		check(window.mesh.get_surface_count() == 1, name + " one opaque batch")
		check(window.mesh.get_faces().size() == COUNTS[index] * 6, name + " exact authored quad budget")
		check(window.material_override == WindowMaterial and window.material_overlay == null
			and window.material_override.next_pass == null, name + " shared emission only")
		check(window.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, name + " no shadow caster")
		check(window.get_child_count() == 0 and not window.include_in_breakup, name + " no extra light nodes or wreck fragments")
		check(not model.hull_meshes().has(window), name + " no hit geometry or framing influence")
		var bounds: AABB = model.measure_hull()
		var local_box := (model.global_transform.affine_inverse() * window.global_transform) * window.get_aabb()
		check(bounds.grow(0.005).encloses(local_box), name + " windows within hull envelope")
		model.set_compact_details(true)
		check(window.visible and model.measure_hull().is_equal_approx(bounds), name + " mobile compact detail stays visible")
		model.set_compact_details(false)
		model.set_hull_color(Color("#789dcc"))
		check(window.material_override == WindowMaterial, name + " hull paint preserves independent emission")
		var center: Vector3 = model.to_global(bounds.get_center())
		var span: float = bounds.size.length() * model.scale.x
		camera.position = center + Vector3(0.32,0.22,1.0).normalized() * span * 1.42
		camera.look_at(center)
		await check_visible_windows(window, camera, name)
		await capture(name + "-starboard")
		camera.position = center + Vector3(-0.25,0.30,-1.0).normalized() * span * 1.42
		camera.look_at(center)
		await capture(name + "-port")
		model.free()
		await process_frame
	stage.free()
	await process_frame
	print("Habitation windows: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
