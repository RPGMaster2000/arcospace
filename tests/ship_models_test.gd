extends SceneTree
# Run headless for assignments/isolation; with a rendering driver also save comparisons.
const MechanicalDetail = preload("res://scripts/presentation/mechanical_detail.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const ImportedVFX = preload("res://scripts/effects/imported_combat_vfx.gd")
const ProductionPilots = [
	preload("res://ships/player/endeavour.tres"),
	preload("res://ships/enemy/rustjack.tres"),
	preload("res://ships/enemy/reclaimer.tres"),
	preload("res://ships/enemy/marauder.tres"),
	preload("res://ships/enemy/sentinel.tres")
]
const CAPITALS = [
	preload("res://ships/enemy/marauder_vanguard.tres"),
	preload("res://ships/enemy/sentinel_dreadnought.tres")
]
var failures: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs")
	var error: Error = root.get_texture().get_image().save_png("res://.godot/testlogs/" + label + ".png")
	check(error == OK, "Saved " + label)

func check_frame(model: Node3D, viewport: Viewport, camera: Camera3D) -> void:
	var area := Rect2(Vector2.ZERO, Vector2(viewport.get_visible_rect().size))
	for part in model.get_node("Body").find_children("*", "MeshInstance3D", true, false):
		var bounds: AABB = part.mesh.get_aabb()
		for corner in range(8):
			var point: Vector3 = part.to_global(bounds.get_endpoint(corner))
			check(not camera.is_position_behind(point) and area.has_point(camera.unproject_position(point)), "Geometry fits camera: " + model.scene_file_path + "/" + str(part.name))

func check_level(model: Node3D) -> void:
	for path in ["Body", "Shield"]:
		var part := model.get_node(path) as Node3D
		var basis := part.transform.basis
		check(basis.x.normalized().is_equal_approx(Vector3.RIGHT) and basis.y.normalized().is_equal_approx(Vector3.UP) and basis.z.normalized().is_equal_approx(Vector3.BACK), "Neutral local alignment: " + model.scene_file_path + "/" + path)

func check_authored_alignment() -> void:
	var paths: Array[String] = [
		"res://scenes/ship_3d.tscn",
		"res://scenes/ships/axiom_7.tscn",
		"res://scenes/ships/axiom_command_nexus.tscn",
		"res://scenes/ships/axiom_enforcer.tscn",
		"res://scenes/ships/axiom_scout.tscn",
		"res://scenes/ships/bastion_frigate.tscn",
		"res://scenes/ships/callisto.tscn",
		"res://scenes/ships/choir_guardian.tscn",
		"res://scenes/ships/choir_leviathan.tscn",
		"res://scenes/ships/choir_spore.tscn",
		"res://scenes/ships/clan_war_barge.tscn",
		"res://scenes/ships/endeavour.tscn",
		"res://scenes/ships/ganymede.tscn",
		"res://scenes/ships/hollow_choir.tscn",
		"res://scenes/ships/marauder.tscn",
		"res://scenes/ships/marauder_vanguard.tscn",
		"res://scenes/ships/orion.tscn",
		"res://scenes/ships/reclaimer.tscn",
		"res://scenes/ships/rustjack.tscn",
		"res://scenes/ships/scrap_skiff.tscn",
		"res://scenes/ships/sentinel.tscn",
		"res://scenes/ships/sentinel_dreadnought.tscn",
		"res://scenes/ships/siege_monitor.tscn",
		"res://scenes/ships/thunderbolt.tscn",
		"res://scenes/ships/titania.tscn",
		"res://scenes/ships/wreckbreaker.tscn",
	]
	for path in paths:
		var model := (load(path) as PackedScene).instantiate() as Node3D
		check_level(model)
		model.free()
	for field in ["3d", "asteroid_belt", "ion_storm", "metal_storm", "nebula", "planetary_orbit", "psionic_storm", "solar_flare", "temporal_rift"]:
		var battlefield := (load("res://scenes/battlefield_%s.tscn" % field) as PackedScene).instantiate()
		for ship_name in ["PlayerShip", "EnemyShip"]:
			var model := battlefield.get_node(ship_name) as Node3D
			check_level(model)
			check(model.transform.basis.y.normalized().is_equal_approx(Vector3.UP), "Battlefield ship root remains upright")
		battlefield.free()

func check_mechanical_quality() -> void:
	var scene: PackedScene = Ships.PLAYERS[0].model_scene
	var original = scene.instantiate()
	var upgraded = scene.instantiate()
	var shared_material := StandardMaterial3D.new()
	var full := BoxMesh.new()
	var simplified := BoxMesh.new()
	full.size = Vector3(0.12, 0.06, 0.10)
	simplified.size = Vector3(0.09, 0.04, 0.07)
	var panel := MechanicalDetail.new()
	panel.mesh = full
	panel.compact_mesh = simplified
	panel.material_override = shared_material
	upgraded.get_node("Body").add_child(panel)
	var fasteners := MechanicalDetail.new()
	fasteners.mesh = full
	fasteners.omit_in_compact = true
	fasteners.material_override = shared_material
	upgraded.get_node("Body/Details").add_child(fasteners)
	root.add_child(original)
	root.add_child(upgraded)
	var bound: AABB = original.measure_hull()
	check(upgraded.measure_hull().is_equal_approx(bound), "Detail meshes leave measured hull geometry stable")
	check(panel.material_override == fasteners.material_override and panel.material_override != shared_material
		and shared_material.next_pass == null and panel.material_override.next_pass == upgraded.damage_material,
		"Detail copies share an instance-local material and receive hull effects")
	check(panel.material_overlay == null and fasteners.material_overlay == null, "Internal fittings leave the silhouette rim to structural meshes")
	upgraded.set_compact_details(true)
	check(panel.mesh == simplified and not fasteners.visible and upgraded.measure_hull().is_equal_approx(bound),
		"Compact swaps or hides detail while keeping the hull envelope")
	upgraded.set_compact_details(false)
	check(panel.mesh == full and fasteners.visible, "Restoring Full brings back authored meshes and visibility")
	var tint: Color = panel.material_override.albedo_color
	upgraded.set_hull_color(Color.MAGENTA)
	check(panel.material_override.albedo_color == tint, "Hull tint preserves the mechanical material palette")
	original.free()
	upgraded.free()


func check_production_assembly(first, second, profile) -> void:
	var name: String = profile.ship_name
	var fittings: MechanicalDetail = first.get_node("Body/Details/Machinery")
	var full_mesh := fittings.mesh
	var hull: MeshInstance3D = first.get_node("Body/Hull")
	var bounds: AABB = first.measure_hull()
	var fittings_bounds: AABB = (first.global_transform.affine_inverse() * fittings.global_transform) * fittings.get_aabb()
	check(bounds.grow(.001).encloses(fittings_bounds) and fittings.mesh.get_faces().size() > 900,
		name + " real fittings stay inside the measured structure")
	first.apply_surface_set(first.authored_surface_set())
	second.apply_surface_set(second.authored_surface_set())
	check(fittings.material_override == hull.material_override
		and fittings.material_override != second.get_node("Body/Details/Machinery").material_override
		and fittings.material_override.next_pass == first.damage_material, name + " grouped atlas preserves local damage and repair")
	first.set_compact_details(true)
	check(not fittings.visible and first.measure_hull().is_equal_approx(bounds)
		and first.propulsion.nozzles.size() == 2, name + " Compact removes tertiary geometry only")
	first.set_compact_details(false)
	check(fittings.visible and fittings.mesh == full_mesh, name + " Full restores the real fitting batch")
	var max_radius := 0.0
	for part in first.hull_meshes() + [fittings]:
		for vertex in part.mesh.get_faces():
			max_radius = maxf(max_radius, first.shield.to_local(part.to_global(vertex)).length())
	check(max_radius <= 1.001, name + " shield contains all assembled geometry")
	for nozzle in first.propulsion.nozzles:
		var anchor: Marker3D = nozzle.anchor
		check(anchor != null and anchor.transform.basis.z.dot(Vector3.RIGHT) > .999
			and anchor.position.x < nozzle.mount.get_aabb().get_center().x
			and Vector2(anchor.position.y, anchor.position.z).distance_to(Vector2(
				nozzle.mount.get_aabb().get_center().y, nozzle.mount.get_aabb().get_center().z)) < .002,
			name + " exhaust points out of its own drive throat")
	var origin: Vector3 = first.to_global(Vector3(5, .15, .16))
	var contact: Vector3 = ImportedVFX.weapon_endpoint(origin, first, false, true)
	var intercepted: Vector3 = ImportedVFX.weapon_endpoint(origin, first, true, true)
	check(first.authored_hull_contact(origin, ImportedVFX.beam_origin(first)).is_equal_approx(contact)
		and intercepted.distance_to(origin) < contact.distance_to(origin), name + " hull and shield receive distinct contact points")
	check(first.get_node("Body/WeaponMuzzles").get_child_count() >= 2
		and first.body.find_children("ShieldEmitter*", "Marker3D", true, false).size() == 2,
		name + " has authored weapons and shield mounts")


func check_crescent_prototype() -> void:
	var profile = Ships.PLAYERS[0]
	var scene: PackedScene = profile.experimental_model_scene
	check(scene != null, "Endeavour has an optional Crescent preview")
	if scene == null: return
	var first = scene.instantiate()
	var second = scene.instantiate()
	root.add_child(first)
	root.add_child(second)
	check_level(first)
	var hull := first.get_node("Body/Hull") as MeshInstance3D
	var other_hull := second.get_node("Body/Hull") as MeshInstance3D
	check(hull.mesh != null and hull.mesh == other_hull.mesh, "Crescent shares immutable imported structural batches")
	check(first.hull_material != second.hull_material, "Crescent hull effects are instance-local")
	for key in ["Hull", "Details/Deck", "Details/Frame", "Details/Recess"]:
		var panel := first.body.get_node_or_null(key) as MeshInstance3D
		check(panel != null, "Crescent structural batch " + key)
		if panel == null: continue
		var surface := panel.material_override as BaseMaterial3D
		check(surface != null and surface.albedo_texture != null and surface.normal_enabled and surface.normal_texture != null and surface.uv1_triplanar, "Crescent structural PBR maps " + key)
		var normals: PackedVector3Array = panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		check(not normals.is_empty() and Array(normals).all(func(n): return n.length_squared() > 0.9), "Crescent unit face normals " + key)
		var rim := panel.material_overlay as ShaderMaterial
		check(rim != null and is_equal_approx(float(rim.get_shader_parameter("strength")), 0.12), "Crescent restrained blue rim " + key)
	check(first.propulsion.nozzles.size() == 3 and first.engine_materials.size() == 3, "Crescent has three working authored drives")
	check(first.body.get_node("WeaponMuzzles").get_child_count() == 6, "Crescent has six authored weapon mounts")
	var decal := first.get_node_or_null("Body/Details/Decals") as MeshInstance3D
	check(decal != null and decal.material_override is BaseMaterial3D, "Crescent retains window and marking batch")
	if decal != null and decal.material_override is BaseMaterial3D:
		var material := decal.material_override as BaseMaterial3D
		check(material.albedo_texture != null and material.emission_enabled and material.emission_texture != null, "Crescent retains imported decal and emission atlases")
		check(material.next_pass == null, "Crescent cutout decals do not acquire a solid damage overlay")
	var max_radius := 0.0
	for part in first.hull_meshes():
		for vertex in part.mesh.get_faces():
			max_radius = maxf(max_radius, first.shield.to_local(part.to_global(vertex)).length())
	check(max_radius > 0.0 and max_radius <= 1.001, "Crescent assembled structure fits shield")
	check(first.damage_material != second.damage_material, "Crescent damage shaders are independently owned")
	check(first.damage_material.get_shader_parameter("damage") == 0.0 and second.damage_material.get_shader_parameter("damage") == 0.0, "Crescent damage uniforms start clear")
	first.set_hull_strength(3)
	check(first.damage_material.get_shader_parameter("damage") == 1.0 and second.damage_material.get_shader_parameter("damage") == 0.0, "Crescent damage stays instance-local")
	first.free()
	second.free()


func run() -> void:
	check_crescent_prototype()
	check_authored_alignment()
	check_mechanical_quality()
	var paths: Dictionary = {}
	var profiles: Array = []
	profiles.append_array(Ships.PLAYERS)
	profiles.append_array(CAPITALS)
	profiles.append_array(ProductionPilots.slice(1))
	for profile in profiles:
		check(profile.model_scene != null, profile.ship_name + " model assigned")
		var path: String = profile.model_scene.resource_path
		check(not paths.has(path), "Unique scene " + profile.ship_name)
		paths[path] = true
		var first = profile.model_scene.instantiate()
		var second = profile.model_scene.instantiate()
		root.add_child(first)
		root.add_child(second)
		check(first.has_node("Body/Hull") and first.has_node("Body/Engine") and first.has_node("Shield"), "Animation node contract")
		var mesh_a: MeshInstance3D = first.get_node("Body/Hull")
		var mesh_b: MeshInstance3D = second.get_node("Body/Hull")
		if profile in ProductionPilots:
			check(mesh_a.mesh == mesh_b.mesh, "Production ships instance one immutable authored hull")
			check_production_assembly(first, second, profile)
		else:
			check(mesh_a.mesh != mesh_b.mesh, "Geometry isolated between instances")
		if profile in Ships.PLAYERS:
			var player_name: String = profile.ship_name
			var expected_engines: int = 5 if player_name == "Ganymede" else 2
			check(mesh_a.mesh is ArrayMesh and mesh_a.mesh.get_surface_count() > 0, player_name + " uses imported hull geometry")
			check(first.hull_material.albedo_texture != null, player_name + " uses original texture")
			if first.hull_material.albedo_texture != null:
				var expected_texture: String = "res://assets/spacecraft/stage11/naval_colour.webp" if player_name == "Endeavour" else "res://third_party/quaternius_player_fleet/%s/hull.png" % player_name.to_lower()
				check(first.hull_material.albedo_texture.resource_path == expected_texture, player_name + " distinct texture assignment")
			check(first.engine_materials.size() == expected_engines and second.engine_materials.size() == expected_engines, player_name + " animated engine groups")
			for i in range(mini(first.engine_materials.size(), second.engine_materials.size())):
				check(first.engine_materials[i] != second.engine_materials[i] and first.engine_materials[i].emission_enabled, player_name + " isolated emissive engine")
			var expected_parts: Array[String] = ["PortAssembly", "StarboardAssembly"]
			if player_name == "Endeavour":
				expected_parts = ["Armour", "Machinery", "EngineStarboard"]
			else:
				expected_parts.append("Engine2")
			if player_name == "Callisto":
				expected_parts.append("RingAssembly")
			if player_name == "Ganymede":
				expected_parts.append_array(["Engine3", "Engine4", "Engine5"])
			for part_name in expected_parts:
				var part := first.get_node_or_null("Body/Details/" + part_name) as MeshInstance3D
				check(part != null and part.mesh is ArrayMesh and part.mesh.get_surface_count() > 0, player_name + " imported part " + part_name)
			if player_name != "Endeavour":
				# Every actual hull vertex must fit within the authored shield ellipsoid.
				var max_radius := 0.0
				for part in first.hull_meshes():
					for vertex in part.mesh.get_faces():
						var local_point: Vector3 = first.shield.to_local(part.to_global(vertex))
						max_radius = maxf(max_radius, local_point.length())
				check(max_radius > 0.0 and max_radius <= 1.001, player_name + " fitted shield contains imported geometry")
		var original_size: Vector3 = mesh_b.mesh.get_aabb().size
		# Primitive hull resources remain independently editable, including the interceptor wedge.
		if mesh_a.mesh is BoxMesh or mesh_a.mesh is PrismMesh:
			mesh_a.mesh.size *= 0.5
			check(mesh_b.mesh.get_aabb().size == original_size, "Geometry edit stays local")
		var original_color: Color = second.hull_material.albedo_color
		first.set_hull_color(Color.MAGENTA)
		check(second.hull_material.albedo_color == original_color, "Hull tint stays local")
		second.set_hull_strength(30)
		first.set_hull_strength(3)
		check(second.damage_material.get_shader_parameter("damage") == 0.0, "Damage stays local")
		first.set_shield_strength(0)
		check(not first.shield.visible and not second.shield.visible and second.shield_strength > 0,
			"Idle shields stay hidden and shield strength stays local")
		second.persistent_shield_preview = true
		check(second.shield.visible and not first.shield.visible, "Persistent comparison is instance-local")
		var detail_a: MeshInstance3D = first.get_node("Body/Details").get_child(0)
		var detail_b: MeshInstance3D = second.get_node("Body/Details").get_child(0)
		check(detail_a.material_override != detail_b.material_override, "Accent material stays local")
		var tween: Tween = first.create_tween()
		first.animate_hit(tween, true, 0.01)
		first.animate_repair(tween, 0.01)
		first.animate_shield(tween, 0.01, true)
		first.animate_explosions(tween, 0.01)
		await tween.finished
		first.free()
		second.free()
	# Exercise the real preview loader and preserve all six profile tints.
	root.size = Vector2i(1280,720)
	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(menu)
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu.showcase.logo.modulate.a = 0.0
	menu.showcase.phase = menu.showcase.Phase.SHIP_SELECTION
	menu._selection_ready()
	for index in range(6):
		menu._select(index)
		menu.showcase.select_ship(index, true)
		var viewport: SubViewport = menu.get_node("World/Viewport")
		var displayed = menu.showcase.models[index].get_child(0)
		check(displayed.scene_file_path == Ships.PLAYERS[index].model_scene.resource_path, "Correct selection model")
		await process_frame
		check_frame(displayed, viewport, menu.showcase.camera)
		await capture("ship-models-selection-%d" % index)
	menu.free()
	# Real combat loader, mirrored enemy transform, every battlefield, compact and wide views.
	for index in range(8):
		for field in range(6):
			var board = load("res://scenes/board_3d.tscn").instantiate()
			board.setup_settings = {"player_ship":mini(index,5),"modifier":field}
			if index >= 6:
				board.setup_settings["enemy_data"] = CAPITALS[index-6]
			board.get_node("BattleEffects").enabled = false
			root.add_child(board)
			# This audit measures the authored gameplay frame. The introduction owns
			# a deliberately different camera until dismissed; dedicated cinematic
			# tests measure those shots. Exercise normal Skip restoration here.
			if board._presentation_locked():
				board.cinematic_director.skip()
			check(not board._presentation_locked(), "Gameplay camera restored before geometry audit")
			board.enemy_timer.stop()
			var player = board.get_node("BattleView/Viewport/Battlefield/PlayerShip")
			check_level(player)
			check(player.scene_file_path == Ships.PLAYERS[mini(index,5)].model_scene.resource_path, "Correct combat player model")
			var enemy = board.get_node("BattleView/Viewport/Battlefield/EnemyShip")
			check_level(enemy)
			if index >= 6:
				check(enemy.scene_file_path == CAPITALS[index-6].model_scene.resource_path, "Correct capital model")
			for dimensions in [Vector2i(1280,720), Vector2i(960,540)]:
				root.size = dimensions
				await process_frame
				await process_frame
				var viewport: SubViewport = board.get_node("BattleView/Viewport")
				var camera: Camera3D = viewport.get_node("Battlefield/Camera3D")
				check_frame(player, viewport, camera)
				check_frame(enemy, viewport, camera)
			if field == 0:
				player.set_shield_strength(0)
				enemy.set_shield_strength(0)
				await capture("ship-models-combat-%d" % index)
			board.free()
	# Ordinary enemy fallback and custom scenes still instantiate in real combat.
	for index in range(Ships.ENEMIES.size()):
		var board = load("res://scenes/board_3d.tscn").instantiate()
		board.setup_settings = {"player_ship":0,"enemy_ship":index}
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		board.enemy_timer.stop()
		var enemy = board.get_node("BattleView/Viewport/Battlefield/EnemyShip")
		check_level(enemy)
		check(enemy.has_node("Body/Hull") and enemy.has_node("Shield"), "Ordinary enemy functional")
		board.free()
	print("Ship models: %d failures" % failures)
	quit(1 if failures else 0)
