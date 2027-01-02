extends SceneTree

const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const ContactLook = preload("res://scripts/presentation/environments/contact_look.gd")
var failures := 0
var checks := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)

func until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 18000
	while not condition.call() and Time.get_ticks_msec() < deadline: await process_frame
	return condition.call()

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/engagement")
	root.get_texture().get_image().save_webp("res://.godot/testlogs/engagement/" + label + "-" + RenderingServer.get_current_rendering_method() + ".webp")

func crescent_geometry() -> void:
	var pose := Transform3D(Basis.from_euler(Vector3(-0.15, 0.4, 0.0)), Vector3(3, 5, 10))
	var variation := {}
	var fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(56.0) * 0.5) / (1280.0 / 395.0)))
	for seed_value in range(96):
		var art := ContactLook.orbital_composition({"seed": seed_value})
		var center: Vector3 = pose.origin + pose.basis * Vector3(art.side * art.distance * art.edge * 0.37, art.distance * art.height, -art.distance)
		var direction := ContactLook.orbital_sun_direction(pose, center, art, 49.25, fov)
		var phase := direction.dot((pose.origin - center).normalized())
		# Orthographic projected phase fraction is (1 + dot(view,sun))/2.
		# A deliberately negative phase leaves substantially over half dark;
		# the margin accommodates nearby battle director camera variations.
		check(direction.is_normalized() and phase >= ContactLook.ORBITAL_PHASE_MIN - 0.001
			and phase <= ContactLook.ORBITAL_PHASE_MAX + 0.001
			and direction == ContactLook.orbital_sun_direction(pose, center, art, 49.25, fov),
			"Seeded orbital source gives a deterministic 19–30% illuminated disk")
		for aspect in [1.50, 16.0/9.0, 2.24]:
			var normals := ContactLook.visible_surface_normals(pose, center, 49.25, fov, aspect)
			var fraction := ContactLook.illuminated_fraction(normals, direction)
			check(normals.size() > 0 and fraction >= 0.05 and fraction <= 0.48,
				"Seeded cropped planet keeps more than half of the visible disk dark with lit rim")
		variation[int(art.vertical)] = true
	check(variation.size() == 2, "Sun can illuminate either upper or lower limb")


func crescent_pixels() -> void:
	if DisplayServer.get_name() == "headless": return
	# Actual licensed-surface shader with a deliberately excessive bright
	# synthetic emission texture (no private assets in hosted CI). Compare
	# identical view, key, fill and material with the orbital switch off/on.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 256)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("7ea1d8")
	environment.ambient_light_energy = 0.09
	world.environment = environment
	viewport.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.5
	camera.position = Vector3(0, 0, 4)
	viewport.add_child(camera)
	camera.current = true
	var direction := Vector3(0.65, 0.55, -0.5).normalized()
	var key := DirectionalLight3D.new()
	key.light_energy = 3.55
	viewport.add_child(key)
	key.look_at(-direction)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.43
	viewport.add_child(fill)
	fill.look_at(Vector3(-0.6, -0.35, -0.75))
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color("cabea0"))
	var paint := ImageTexture.create_from_image(image)
	image.fill(Color.WHITE)
	var emissive := ImageTexture.create_from_image(image)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/licensed_planet_surface.gdshader")
	material.set_shader_parameter("surface_color", paint)
	material.set_shader_parameter("surface_emission", emissive)
	material.set_shader_parameter("has_emission", true)
	material.set_shader_parameter("detail", true)
	material.set_shader_parameter("stellar_lighting_enabled", true)
	material.set_shader_parameter("stellar_position", direction * ContactLook.STAR_DISTANCE)
	material.set_shader_parameter("stellar_dark_fill", 0.56)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 64
	sphere.rings = 32
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.material_override = material
	viewport.add_child(mesh)
	for frame in range(4): await process_frame
	await RenderingServer.frame_post_draw
	var previous: Image = viewport.get_texture().get_image()
	material.set_shader_parameter("orbital_crescent", true)
	material.set_shader_parameter("stellar_dark_fill", ContactLook.ORBITAL_NIGHT_FILL)
	for frame in range(4): await process_frame
	await RenderingServer.frame_post_draw
	var current: Image = viewport.get_texture().get_image()
	var dark_sum := 0.0
	var old_dark_sum := 0.0
	var lit_sum := 0.0
	var dark_samples := 0
	var lit_samples := 0
	for x in range(31,225,4):
		for y in range(31,225,4):
			var xy := Vector2((x + 0.5 - 128.0) / 102.4, (128.0 - y - 0.5) / 102.4)
			var r2 := xy.length_squared()
			if r2 > 0.94: continue
			var normal := Vector3(xy.x, xy.y, sqrt(1.0-r2))
			var elevation := normal.dot(direction)
			if elevation < -0.25:
				dark_sum += current.get_pixel(x,y).get_luminance()
				old_dark_sum += previous.get_pixel(x,y).get_luminance()
				dark_samples += 1
			elif elevation > 0.30:
				lit_sum += current.get_pixel(x,y).get_luminance()
				lit_samples += 1
	var night := dark_sum / maxf(1, dark_samples)
	var old_night := old_dark_sum / maxf(1, dark_samples)
	var day := lit_sum / maxf(1, lit_samples)
	check(dark_samples > lit_samples and lit_samples > 16 and night < old_night * 0.50 and night < day * 0.48,
		"GPU samples: emissive night hemisphere is subdued and actual crescent remains bright (old %.3f, night %.3f, day %.3f)" % [old_night, night, day])
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/engagement")
	var suffix := RenderingServer.get_current_rendering_method() + ".png"
	previous.save_png("res://.godot/testlogs/engagement/orbital-before-" + suffix)
	current.save_png("res://.godot/testlogs/engagement/orbital-crescent-" + suffix)
	viewport.queue_free()
	await process_frame


func run() -> void:
	crescent_geometry()
	await crescent_pixels()
	var motion := Preferences.ui_motion()
	var skip := Preferences.skip_cinematics()
	for intentional in [true, false]:
		Preferences.set_ui_motion(1 if intentional else 0)
		Preferences.set_skip_cinematics(not intentional)
		await contact(intentional)
	Preferences.set_skip_cinematics(true)
	Preferences.set_ui_motion(1)
	for modifier in [1, 2, 0]: await arena(modifier)
	Preferences.set_ui_motion(motion)
	Preferences.set_skip_cinematics(skip)
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Starfront assessment: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func check_dossier_bounds(panel: Control, description: String) -> void:
	var frame: Rect2 = panel.dossier_frame.get_global_rect()
	var miniature: Rect2 = panel.dossier_miniature.get_global_rect()
	var title: Control = panel.title_band.get_child(1)
	var readouts: Rect2 = panel.ship_columns.get_global_rect()
	check(frame.position.y >= title.get_global_rect().end.y - 1.0,
		description + " dossier below hazard control")
	if not is_instance_valid(panel.intelligence) or not is_instance_valid(panel.comparison_shade):
		check(false, description + " must use the shared split dossier and comparison")
		return
	var intel: Rect2 = panel.intelligence.get_global_rect()
	check(frame.grow(1.0).encloses(intel) and not miniature.intersects(intel)
		and intel.grow(1.0).encloses(panel.panels[1].get_global_rect()),
		description + " enemy intelligence fits beside the portrait: " + str([frame, intel, panel.panels[1].get_global_rect()]))
	if panel.comparison_shade.visible:
		check(panel.comparison_shade.get_node("ComparisonWindow").get_global_rect().grow(1.0).encloses(readouts),
			description + " comparison readouts stay inside their modal window")
	else:
		check(not panel.panels[0].is_visible_in_tree() and panel.panels[1].is_visible_in_tree(),
			description + " only enemy telemetry appears until comparison opens")
	check(frame.size.y > 0.0 and frame.grow(1.0).encloses(miniature),
		description + " miniature remains inside nonempty dossier")
	var identity: Control = panel.dossier_frame.find_child("HostileIdentity", true, false)
	check(panel.dossier_frame.clip_contents and frame.grow(1.0).encloses(identity.get_global_rect()),
		description + " clipped art and identity remain in the measured space")
	if not panel.options.is_empty():
		check(frame.end.y <= panel.lower.get_global_rect().position.y + 1.0
			and panel.lower.get_global_rect().encloses(panel.compare_button.get_global_rect()),
			description + " preparation and comparison controls stay outside the portrait")



# Independently calculate the effect of this selected authored tradeoff from
# the unmodified opening preview. Do not compare two calls to the same builder:
# preserve production, capacity, skill/Arsenal bonuses and enemy unchanged.
func check_generated_preparation(state: Resource, base: RefCounted, projected: RefCounted, option: Dictionary) -> void:
	var expected: Dictionary = base.player_state.snapshot()
	for key in ["materials", "energy", "crew", "shields"]:
		var unmodified: int = int(state.ship().get(key))
		var saved_penalty: int = absi(int(state.pending_penalties.get(key, 0)))
		var delta: int = int(option.modifiers.get(key, 0))
		var new_penalty: int = saved_penalty + maxi(0, -delta)
		if key != "shields":
			var limit: int = floori(unmodified * 0.5)
			saved_penalty = mini(saved_penalty, limit)
			new_penalty = mini(new_penalty, limit)
		var bonus: int = int(state.pending_bonuses.get(key, 0))
		expected[key] += maxi(0, unmodified + bonus + maxi(0, delta) - new_penalty) - maxi(0, unmodified + bonus - saved_penalty)
	expected.hull = maxi(1, int(expected.hull) + int(option.hull))
	check(projected.player_state.snapshot() == expected, "%s projects exactly its resource and Hull adjustments, with remaining player stats unchanged" % option.title)
	check(projected.enemy_state.snapshot() == base.enemy_state.snapshot(), "%s leaves enemy telemetry unchanged" % option.title)
	check(projected.emp_charge == base.emp_charge + int(option.modifiers.get("emp_pulse_charge", 0))
		and projected.chasedown_charge_cap == option.modifiers.has("emp_pulse_charge"),
		"%s applies the real EMP bonus and caps by option identity" % option.title)


func check_preparation_readouts(panel: Control, projected: RefCounted) -> void:
	var readout: Dictionary = panel.readouts[0]
	check(readout.hull.text == "%d/%d" % [projected.player_state.hull, projected.player_state.hull_capacity]
		and readout.shields.text == str(projected.player_state.shields),
		"Comparison immediately reflects selected preparation's actual durability")
	for i in range(3):
		var key: String = ["materials", "energy", "crew"][i]
		check(readout.values[i].text == str(projected.player_state.get(key)),
			"Comparison immediately reflects selected preparation's actual " + key)
	var target: int = projected.player_profile.ftl_turns + projected.emp_requirement_bonus
	var charge: int = clampi(projected.emp_charge, 0, target)
	if projected.chasedown_charge_cap: charge = mini(charge, maxi(0, target - 2))
	check(readout.emp.text == "EMP %d/%d" % [charge, target], "Comparison shows actual capped EMP preview")


func contact(intentional: bool) -> void:
	root.size = (Vector2i(1280, 720) if OS.has_environment("ARCOSPACE_DOSSIER_DESKTOP") else Vector2i(686, 384)) if intentional else Vector2i(800, 450)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	if not intentional: host.selected_ship = 1 # Actual Thunderbolt progression fixture.
	host.rules.log_rolls = false
	root.add_child(host)
	for frame in 8: await process_frame
	var map = host.star_map
	var state = host.state
	if not intentional:
		state.grant_skill_points(4)
		for skill in ["thunderbolt/energy", "thunderbolt/shields", "thunderbolt/hull_capacity", "thunderbolt/materials"]:
			check(state.purchase_skill(skill), "Real skill-grid progression: " + skill)
	var contact_index: int = 0 if intentional else preload("res://tests/starfront_pursuit_fixture.gd").launch(state.defense)
	check(contact_index >= 0, "Dedicated pursuit fixture launches a real post-opening fighter")
	if contact_index < 0:
		host.queue_free()
		await process_frame
		return
	map.sync_defense(state.defense_map_view())
	var unit: Dictionary = state.defense.unit_for(contact_index)
	var enemy: Vector3 = unit.position
	var start := enemy + Vector3(1.0, 0, 0)
	state.navigation.checkpoint_position([start.x, start.y, start.z])
	map.apply_navigation_position(start)
	state.add_modifiers({"energy": 2, "shields": 2})
	if intentional: map.travel(0)
	else: map.travel_to_position(start + Vector3(4, 0, 1))
	if intentional and DisplayServer.get_name() != "headless":
		if await until(func(): return host.engagement.active() and host.engagement.board == null): await capture("contact-acquired")
		if await until(func(): return is_instance_valid(host.engagement.board) and host.engagement.cover == null): await capture("establishing")
	var reached := await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel))
	check(reached and state.defense.contact == contact_index, "Swept travel opens battle-quality contact assessment")
	if not reached:
		host.queue_free()
		await process_frame
		return
	var panel = host.engagement.panel
	var board: Node = host.engagement.board
	check(not board.get_node("BattleView").visible
		and board.get_node("BattleView/Viewport").render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"Prepared battlefield remains parked behind the dossier")
	check(is_instance_valid(panel.dossier_miniature) and panel.dossier_miniature.model != null
		and panel.dossier_frame.is_visible_in_tree() and panel.dossier_backdrop.is_visible_in_tree(),
		"Frozen map and independent hostile miniature are visible")
	check(panel.dossier_frame.get_node_or_null("HolographicScreenReveal") == null
		and is_equal_approx(panel.dossier_frame.modulate.a, 1.0),
		"Hostile dossier settles through a uniform fade, without a swipe")
	var before: Dictionary = Save.encode(state)
	var snapshot: Dictionary = state.defense.snapshot()
	check(is_instance_valid(panel.intelligence) and is_instance_valid(panel.compare_button) and is_instance_valid(panel.comparison_shade), "Both contact types start with the shared split dossier")
	if not is_instance_valid(panel.intelligence) or not is_instance_valid(panel.compare_button) or not is_instance_valid(panel.comparison_shade):
		host.queue_free()
		await process_frame
		return
	if intentional:
		check(is_instance_valid(panel.compare_button) and not panel.comparison_shade.visible
			and panel.panels[1].get_parent() == panel.intelligence,
			"Voluntary briefing starts with enemy intelligence and an optional ship comparison")
		var original_size := root.size
		for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(2560, 1080)]:
			root.size = dimensions
			for tick in 8: await process_frame
			var original_art: Rect2 = panel.dossier_miniature.get_global_rect()
			check(root.get_visible_rect().encloses(panel.compare_button.get_global_rect())
				and root.get_visible_rect().encloses(panel.enter.get_global_rect())
				and panel.dossier_frame.get_global_rect().grow(1.0).encloses(panel.intelligence.get_global_rect())
				and not panel.dossier_miniature.get_global_rect().intersects(panel.intelligence.get_global_rect()),
				"Split briefing and its actions fit at " + str(dimensions))
			var intel: Rect2 = panel.intelligence.get_global_rect().grow(1.0)
			check(intel.encloses(panel.panels[1].get_global_rect()) and intel.encloses(panel.timer.get_global_rect())
				and intel.encloses(panel.cancel.get_global_rect()) and intel.encloses(panel.enter.get_global_rect())
				and intel.encloses(panel.compare_button.get_global_rect()),
				"Enemy telemetry, arrival and actions stay inside the split dossier at " + str(dimensions))
			await capture("split-briefing-%dx%d" % [dimensions.x, dimensions.y])
			panel.compare_button.button_pressed = true
			for tick in 8: await process_frame
			check(panel.comparison_shade.visible and panel.panels[1].get_parent() == panel.intelligence
				and panel.panels[2].get_parent() == panel.ship_columns
				and panel.dossier_miniature.get_global_rect() == original_art
				and panel.comparison_shade.get_node("ComparisonWindow").get_global_rect().grow(1.0).encloses(panel.ship_columns.get_global_rect())
				and root.get_visible_rect().encloses(panel.comparison_close.get_global_rect()),
				"Dimmed comparison and Close fit without moving the briefing at " + str(dimensions))
			var comparison_metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(panel)
			check(panel.compare_button.size.y * comparison_metrics.scale >= 39.0
				and panel.comparison_close.size.y * comparison_metrics.scale >= 39.0,
				"Comparison controls are touch-sized at " + str(dimensions))
			await capture("comparison-%dx%d" % [dimensions.x, dimensions.y])
			panel.comparison_close.pressed.emit()
			for tick in 4: await process_frame
			check(not panel.comparison_shade.visible and Save.encode(state) == before,
				"Closing comparison preserves the briefing and expedition")
		root.size = original_size
		for tick in 8: await process_frame
		panel.compare_button.button_pressed = true
		for tick in 8: await process_frame
		check(panel.comparison_shade.visible and panel.panels[1].get_parent() == panel.intelligence
			and panel.panels[0].is_visible_in_tree() and panel.panels[2].is_visible_in_tree(),
			"Comparison toggle exposes both ships side by side")
		check(panel.readouts[2].hull.text == panel.readouts[1].hull.text
			and panel.readouts[2].shields.text == panel.readouts[1].shields.text
			and panel.readouts[2].values[0].text == panel.readouts[1].values[0].text,
			"Comparison enemy telemetry matches the actual dossier")
		var back := InputEventAction.new()
		back.action = "ui_cancel"
		back.pressed = true
		panel._unhandled_input(back)
		for tick in 8: await process_frame
		check(not panel.comparison_shade.visible and panel.panels[1].get_parent() == panel.intelligence
			and Save.encode(state) == before, "Back closes comparison without changing the expedition")
		panel.compare_button.button_pressed = true
		for tick in 8: await process_frame
	check(state.defense.contact_voluntary == intentional and panel.context.text.contains("HOSTILE CONTACT" if intentional else "FORCED INTERCEPTION"), "Contact preserves actual travel intent")
	check(not state.navigation.leg_active and state.active_battle < 0 and host.battle == null and board.engagement_preview, "Preview owns no authorized combat")
	check(board.hand.cards.is_empty() and board.enemy_hand.cards.is_empty() and board.hud == null, "Preview has no opening hand or active combat HUD")
	check(not map.visible and map.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Strategic renderer parked during assessment")
	check((panel.cancel != null) == intentional and panel.options.size() == (0 if intentional else 4), "Voluntary cancellation and forced countermeasures remain exclusive")
	check(panel.enter.is_visible_in_tree() and root.get_visible_rect().encloses(panel.enter.get_global_rect()), "Authorization visible at landscape size")
	var screen_rect := root.get_visible_rect()
	var readouts: Rect2 = panel.ship_columns.get_global_rect()
	# The mobile first-impression pass replaces the old system/time subtitle
	# with the existing hazard button, and exposes only actual player EMP.
	var title_row: HBoxContainer = panel.title_band.get_child(1)
	check(title_row.get_child_count() == 1 and title_row.get_child(0) == panel.modifier_button,
		"Contact subtitle contains only the hazard, without verbose system or pause text")
	check(panel.readouts[0].emp != null and panel.readouts[1].emp == null
		and panel.readouts[1].column.find_child("EmpGlyph", true, false) == null,
		"EMP charge belongs to player only, not enemy")
	for index in range(2):
		var readout: Dictionary = panel.readouts[index]
		var data = panel._setup.player_state if index == 0 else panel._setup.enemy_state
		check(readout.hull.text == "%d/%d" % [data.hull, data.hull_capacity] and readout.shields.text == str(data.shields),
			"Hull and Shields remain exact, with dedicated glyphs and values")
		check(readout.column.find_child("HullGlyph", true, false) != null
			and readout.column.find_child("ShieldsGlyph", true, false) != null,
			"Durability uses the chart's readable hull and shield symbols")
		check(readout.values.size() == 3 and readout.production.size() == 3
			and readout.production[0].text.contains("/t"),
			"Reserves and separately styled income remain visible")
	check(not panel.urgency.text.contains("integrity") and not panel.urgency.text.contains("%"),
		"Urgency displays arrival rather than an unrelated Homeworld integrity percentage")
	var identity: VBoxContainer = panel.dossier_frame.find_child("HostileIdentity", true, false)
	check(identity.get_child(0).text == panel._setup.enemy_profile.ship_name.to_upper(),
		"Dossier identifies the actual hostile ship")
	check(panel.readouts[0].shields.get_parent().get_parent() == panel.readouts[0].emp.get_parent().get_parent()
		and panel.readouts[0].values[0].get_parent().get_parent() == panel.readouts[0].values[1].get_parent().get_parent()
		and panel.readouts[1].values[0].get_parent().get_parent() == panel.readouts[1].values[1].get_parent().get_parent(),
		"Player defenses and each ship's reserves share aligned rows")
	check(panel.settings.text.is_empty() and not panel.settings.owns_menu
		and panel.settings.get_global_rect().end.x <= screen_rect.end.x
		and panel.settings.get_global_rect().position.x > screen_rect.get_center().x
		and panel.settings.get_global_rect().position.y >= panel.enter.get_global_rect().position.y - 2,
		"Shared settings cog sits bottom-right without a second menu")
	check(panel.enter.size.x <= screen_rect.size.x * 0.35
		and (not intentional or panel.cancel.size.x <= screen_rect.size.x * 0.35),
		"Engage and cancellation remain compact while retaining touch height")
	check_dossier_bounds(panel, "Initial contact")
	if not intentional:
		check(panel.readouts[0].bonus.text.contains("+3 Maximum Hull")
			and not panel.readouts[0].bonus.text.contains("hull_capacity"),
			"Purchased hull capacity bonus uses player-facing Maximum Hull wording: " + panel.readouts[0].bonus.text)
		var original_size := root.size
		for dimensions in [Vector2i(804, 360), Vector2i(1280, 720), Vector2i(2048, 917), Vector2i(2560, 1080)]:
			root.size = dimensions
			for frame in 8: await process_frame
			check_dossier_bounds(panel, "Forced interception %dx%d" % [dimensions.x, dimensions.y])
			check(root.get_visible_rect().encloses(panel.enter.get_global_rect()),
				"Forced authorization reachable at %dx%d" % [dimensions.x, dimensions.y])
			var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(panel)
			for button in panel.options:
				check(root.get_visible_rect().encloses(button.get_global_rect()) and button.size.y * metrics.scale >= 39.0,
					"Countermeasure remains touch-sized and reachable at %dx%d" % [dimensions.x, dimensions.y])
			check(root.get_visible_rect().encloses(panel.compare_button.get_global_rect())
				and panel.compare_button.size.y * metrics.scale >= 39.0,
				"Forced comparison remains reachable at " + str(dimensions))
			await capture("forced-%dx%d" % [dimensions.x, dimensions.y])
			panel.compare_button.button_pressed = true
			for frame in 8: await process_frame
			check_dossier_bounds(panel, "Forced comparison " + str(dimensions))
			check(panel.panels[0].is_visible_in_tree() and panel.panels[2].is_visible_in_tree()
				and root.get_visible_rect().encloses(panel.comparison_close.get_global_rect()),
				"Forced comparison exposes both projected ships and reachable Close")
			await capture("forced-comparison-%dx%d" % [dimensions.x, dimensions.y])
			panel.comparison_close.pressed.emit()
			for frame in 4: await process_frame
			check(not panel.comparison_shade.visible and Save.encode(state) == before,
				"Closing forced comparison preserves the uncommitted contact")
		root.size = original_size
		for frame in 8: await process_frame
		panel.compare_button.button_pressed = true
		for frame in 8: await process_frame
	# Comparison was opened after the forced resize loop; measure its live rect.
	readouts = panel.ship_columns.get_global_rect()
	var a_panel: Rect2 = panel.panels[0].get_global_rect()
	var b_panel: Rect2 = panel.panels[2].get_global_rect()
	check(panel.panels.size() == 3 and screen_rect.encloses(readouts) and readouts.size.x <= screen_rect.size.x * 0.90,
		"Two compact vessel panels take less than the full screen width")
	check(absf(a_panel.size.x - b_panel.size.x) < 2.0 and absf(a_panel.size.y - b_panel.size.y) < 2.0,
		"Both vessel panels have equal dimensions")
	if not intentional:
		panel.comparison_close.pressed.emit()
		for frame in 4: await process_frame
	check(screen_rect.encloses(panel.modifier_button.get_global_rect()) and not panel.modifier_details.visible,
		"Modifier starts as a single button at compact landscape size")
	panel.modifier_button.button_pressed = true
	await process_frame
	await process_frame
	check(panel.modifier_details.visible and screen_rect.encloses(panel.modifier_details.get_global_rect())
		and not panel.modifier_details.get_global_rect().intersects(readouts),
		"Modifier details fit above the compact readouts")
	panel.modifier_button.button_pressed = false
	check(not panel.modifier_details.visible and Save.encode(state) == before,
		"Closing modifier details changes no expedition state")
	var camera: Camera3D = board.battle_camera
	var viewport: Rect2 = camera.get_viewport().get_visible_rect()
	check(viewport.has_point(camera.unproject_position(board.cinematic_director.player.global_position)) and viewport.has_point(camera.unproject_position(board.cinematic_director.enemy.global_position)), "Both battle-quality ships fit the viewport")
	var decoded: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(before)), state.rules)
	check(decoded != null and decoded.defense.contact_voluntary == intentional, "Contact provenance persists")
	for frame in 8: await process_frame
	check(Save.encode(state) == before and state.defense.snapshot() == snapshot, "Reading intelligence advances neither simulation nor resources")
	panel.settings.pressed.emit()
	check(host.settings_button.menu.shade.visible, "Assessment retains normal settings access")
	host.settings_button.menu.dismiss()
	check(Save.encode(state) == before, "Settings access cannot advance the paused contact")
	await capture(("voluntary-desktop" if OS.has_environment("ARCOSPACE_DOSSIER_DESKTOP") else "voluntary") if intentional else "forced")
	if DisplayServer.get_name() != "headless":
		# Expose the real portrait rather than photographing the comparison
		# modal. Freeze automatic rotation for exact capture angles.
		var comparison_was_open: bool = panel.comparison_shade.visible
		if comparison_was_open:
			panel.compare_button.button_pressed = false
			for frame in 4: await process_frame
		var portrait = panel.dossier_miniature
		check(not panel.comparison_shade.visible and portrait.is_visible_in_tree()
			and portrait.contact_portrait, "Rotation capture exposes the actual contact portrait")
		var previous: float = portrait.model.rotation.y
		var previous_spin: bool = portrait.contact_spin
		portrait.contact_spin = false
		portrait._sync_render()
		for pose in [0.0, PI * 0.5]:
			portrait._set_contact_angle(pose)
			portrait.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			for frame in 2: await process_frame
			await capture("%s-rotation-%d" % ["contact" if intentional else "forced", roundi(rad_to_deg(pose))])
		portrait._set_contact_angle(previous)
		portrait.contact_spin = previous_spin
		portrait._sync_render()
		if comparison_was_open:
			panel.compare_button.button_pressed = true
			for frame in 4: await process_frame
		check(panel.comparison_shade.visible == comparison_was_open
			and Save.encode(state) == before, "Rotation captures restore the comparison and expedition")
	if intentional:
		if DisplayServer.get_name() != "headless":
			var original_size := root.size
			for dimensions in [Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(2560, 1080)]:
				root.size = dimensions
				for frame in 8: await process_frame
				await capture("contact-%dx%d" % [dimensions.x, dimensions.y])
			root.size = original_size
			for frame in 4: await process_frame
		# OnePlus-style ultrawide after the same live contact: verify reflow,
		# no interaction-state changes, and leave an actual CI renderer capture.
		root.size = Vector2i(804, 360)
		for frame in 4: await process_frame
		var wide := root.get_visible_rect()
		var wide_readouts: Rect2 = panel.ship_columns.get_global_rect()
		check(wide.encloses(wide_readouts) and wide_readouts.size.x >= wide.size.x * 0.78,
			"Ultrawide readouts use the extra horizontal space without clipping")
		check(wide.encloses(panel.settings.get_global_rect()) and wide.encloses(panel.enter.get_global_rect())
			and panel.settings.get_global_rect().position.x > wide.get_center().x,
			"Settings and engagement remain fully reachable after ultrawide reflow")
		var metrics = preload("res://scripts/ui/responsive_metrics.gd").from_control(panel)
		check(panel.enter.size.y * metrics.scale >= 39.0 and panel.cancel.size.y * metrics.scale >= 39.0,
			"Engage and Cancel remain touch-sized after physical resize")
		check(Save.encode(state) == before and not panel.locked, "Live assessment reflow is presentation-only")
		await capture("voluntary-ultrawide")
		root.size = Vector2i(686, 384)
		for frame in 4: await process_frame
		panel.cancel.pressed.emit()
		check(await until(func(): return host.phase == host.Phase.OVERVIEW and not host.engagement.active()), "Withdrawal returns to the live map")
		check(host.star_map == map and map.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "Same strategic scene resumes")
		check(state.defense.contact < 0 and state.defense.withdrawn_contact == 0 and state.active_battle < 0 and not state.encounters[0].completed, "Contact released without resolving battle")
		check(state.navigation.position == before.navigation.position and state.pending_bonuses == before.bonuses, "Withdrawal preserves contact location and pending preparation")
		var restored: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
		check(restored != null and restored.defense.withdrawn_contact == 0, "Withdrawal overlap protection survives save and load")
		# Deliberately approach again from the same contact location.
		map.travel(0)
		check(await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel)), "A later deliberate approach opens a new assessment")
	else:
		host.engagement.withdraw(host)
		check(host.engagement.board == board and state.defense.contact == contact_index, "Forced interception cannot be cancelled")
		var base: RefCounted = state.preview_battle_setup(contact_index)
		var choices: Array[Dictionary] = state.contact_countermeasures(contact_index)
		check(choices.size() == 4 and choices[3].id == "hold_course", "Actual pursuit presents the generated hand and Hold Course")
		var seen := {}
		var longest: int = 0
		var longest_length: int = 0
		for i in range(choices.size()):
			var option: Dictionary = choices[i]
			seen[option.id] = true
			check(panel.options[i].text.begins_with(option.title + "\n"), "Displayed choice matches the saved launch hand")
			var length: int = String(option.title).length() + (40 if option.modifiers.has("emp_pulse_charge") else 0)
			if length > longest_length:
				longest = i
				longest_length = length
		check(seen.size() == 4, "Generated preparations offer distinct choices")
		panel.options[0].pressed.emit()
		var projected: RefCounted = panel._setup
		check(panel.selected == 0 and panel.countermeasure_caption.text.contains(choices[0].title), "First selection identifies the actual generated preparation")
		check_generated_preparation(state, base, projected, choices[0])
		check(Save.encode(state) == before, "Countermeasure choice changes only projected values")
		panel.compare_button.button_pressed = true
		for frame in 8: await process_frame
		check_preparation_readouts(panel, projected)
		panel.comparison_close.pressed.emit()
		for frame in 4: await process_frame
		check_dossier_bounds(panel, "Forced interception after selection")
		root.size = Vector2i(804, 360)
		for frame in 8: await process_frame
		panel.options[longest].pressed.emit()
		for frame in 8: await process_frame
		check_generated_preparation(state, base, panel._setup, choices[longest])
		check(panel.countermeasure_caption.text.contains(choices[longest].title)
			and panel.countermeasure_caption.text.contains("capped") == choices[longest].modifiers.has("emp_pulse_charge"),
			"Compact caption reflects the actual longest choice, including the EMP-cap explanation when relevant")
		check_dossier_bounds(panel, "Compact forced contact with long selected countermeasure caption")
		check(Save.encode(state) == before, "Compact countermeasure reflow remains presentation-only")
		await capture("forced-selected-804x360")
		root.size = Vector2i(800, 450)
		for frame in 8: await process_frame
		# An uncommitted selection never enters the expedition checkpoint.
		var restored_state: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(Save.encode(state))), state.rules)
		host.queue_free()
		await process_frame
		host = preload("res://scenes/expedition.tscn").instantiate()
		host.persistence_enabled = false
		host.play_system_intro = false
		host.resume_data = {"state": restored_state}
		root.add_child(host)
		if not await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel)):
			check(false, "Continue reopens the uncommitted interception assessment")
			host.queue_free()
			await process_frame
			return
		state = host.state
		panel = host.engagement.panel
		board = host.engagement.board
		check(panel.selected == -1 and state.defense.contact_response == -1 and state.active_battle < 0 and not state.can_withdraw_contact(contact_index), "Continue preserves forced contact without applying or stacking an uncommitted choice")
		check(state.contact_countermeasures(contact_index) == choices, "Continue regenerates the same three preparations in the exact saved launch order")
		check(panel._setup.player_state.snapshot() == base.player_state.snapshot()
			and panel._setup.emp_charge == base.emp_charge and panel._setup.chasedown_charge_cap == base.chasedown_charge_cap,
			"Resumed preview reconstructs all original opening statistics")
		panel.options[2].pressed.emit()
		projected = panel._setup
		check(panel.selected == 2 and panel.countermeasure_caption.text.contains(choices[2].title), "Exclusive third preparation replaces the projected choice")
		check_generated_preparation(state, base, projected, choices[2])
		await capture("countermeasure")
		var field: Node = board.get_node("BattleView/Viewport/Battlefield")
		panel.enter.pressed.emit()
		panel.enter.pressed.emit()
		check(await until(func(): return is_instance_valid(host.battle) and host.battle._ui_turn_ready), "Authorization starts exactly one active turn")
		check(host.battle == board and board.get_node("BattleView/Viewport/Battlefield") == field and not board.engagement_preview, "Same deployed arena is promoted into combat")
		check(state.defense.contact_response == 2 and board.starting_player_hull == projected.player_state.hull
			and board.battle_setup.player_state.snapshot() == projected.player_state.snapshot()
			and board.battle_setup.enemy_state.snapshot() == projected.enemy_state.snapshot()
			and board.battle_setup.emp_charge == projected.emp_charge
			and board.battle_setup.chasedown_charge_cap == projected.chasedown_charge_cap,
			"Committed setup matches every selected preview statistic and the EMP cap exactly")
		check(state.pending_bonuses.is_empty() and board.hand.cards.size() == board.card_slots.size(), "Initialization consumes bonuses and deals one opening hand")
		await capture("combat")
	host.queue_free()
	await process_frame



func arena(kind: int) -> void:
	root.size = Vector2i(1280, 720)
	var host = preload("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 1042
	root.add_child(host)
	for frame in 6: await process_frame
	var state: Resource = host.state
	var map = host.star_map
	# Fixture positions both actual vessels beside an existing rocky/terrestrial
	# planet. The production resolver still selects and owns the arena.
	var candidate: Dictionary = {}
	for planet in map.visual_data.planets:
		if planet.type != "gas_giant":
			candidate = planet
			break
	if not candidate.is_empty():
		var at: Vector3 = map.planet_nodes[candidate.index].position + Vector3.RIGHT * (candidate.radius + 1.8)
		state.defense.unit_for(0).position = at + Vector3.RIGHT
		state.navigation.checkpoint_position(state.Defense.wire(at))
		map.apply_navigation_position(at)
		map.sync_defense(state.defense_map_view())
	if kind == 0:
		var station_node: Node3D = map.objects.get(state.SERVICE_INDEX)
		check(is_instance_valid(station_node) and not state.service.is_empty(), "Seeded chart has a real trade station")
		if is_instance_valid(station_node) and not state.service.is_empty():
			var original: Array = state.navigation.position.duplicate()
			state.navigation.checkpoint_position(state.Defense.wire(station_node.global_position))
			check(host.engagement._contact_context(map, state).near_trade_station, "Real trade station proximity enables landmark eligibility")
			state.navigation.checkpoint_position(state.Defense.wire(station_node.global_position + Vector3.RIGHT * 12.0))
			check(not host.engagement._contact_context(map, state).near_trade_station, "Distant chart contact cannot claim station scenery")
			state.navigation.checkpoint_position(original)
	state.environmental_instances.clear()
	state.encounters[0].modifier = kind
	state.defense.contact = 0
	state.defense.contact_voluntary = true
	host.show_battle_preview(0)
	var ready := await until(func(): return host.phase == host.Phase.DESTINATION and is_instance_valid(host.engagement.panel))
	check(ready, "Production assessment opens for environment %d" % kind)
	if ready:
		var board: Node = host.engagement.board
		var field: Node = board.get_node("BattleView/Viewport/Battlefield")
		var setup: RefCounted = host.engagement.panel._setup
		check(setup.modifier == kind and state.EnvironmentData.valid_snapshot(setup.environment), "Environment and cosmetic context form a valid frozen snapshot")
		var cloud_id: int = map.background.painted_bank_id
		var art := preload("res://resources/presentation/starfront_art_profile.tres")
		var sky: ShaderMaterial = board.backdrop.material_override
		check(cloud_id >= 0 and setup.environment.get("starfront_cloud", -1) == cloud_id
			and state.battle_environment(0).get("starfront_cloud", -1) == cloud_id,
			"Preview and direct snapshot preserve the exact seeded map cloud")
		check(sky.get_shader_parameter("system_cloud_texture") == art.painted_bank_texture(cloud_id)
			and is_equal_approx(sky.get_shader_parameter("system_cloud_gain"), 0.16),
			"The normal or modified battlefield receives one subtle matching texture")
		var invalid: Dictionary = setup.environment.duplicate(true)
		invalid.starfront_cloud = 9
		check(not state.EnvironmentData.valid_snapshot(invalid), "Reject out-of-registry cloud ID")
		invalid.starfront_cloud = "res://arbitrary.webp"
		check(not state.EnvironmentData.valid_snapshot(invalid), "Reject a path supplied as cloud ID")
		invalid.erase("starfront_cloud")
		check(state.EnvironmentData.valid_snapshot(invalid), "Existing checkpoints without a cloud ID remain valid")

		if kind == 0:
			check(setup.environment.local_presentation.orbit and field.scene_file_path == board.PLANETARY_BATTLEFIELD.resource_path, "Nearby planet selects the authored orbital arena")
			check(field.has_node("BackgroundObjects/Planet/ContactPlanetAppearance"), "Nearby planet retains its material, clouds and atmosphere at battle scale")
			var contact_planet: Node3D = field.get_node("BackgroundObjects/Planet")
			var local: Dictionary = setup.environment.local_presentation
			var station: Node3D = map.objects.get(state.SERVICE_INDEX)
			var near_station: bool = not state.service.is_empty() and is_instance_valid(station) and state.Defense.point(state.navigation.position).distance_to(station.global_position) < 6.0
			check(local.near_trade_station == near_station and field.has_node("BackgroundObjects/AurelineOrbitalStation") == near_station, "Only a nearby real trade station mounts the orbital station landmark")
			var invalid_location: Dictionary = setup.environment.duplicate(true)
			invalid_location.local_presentation.near_trade_station = "true"
			check(not state.EnvironmentData.valid_snapshot(invalid_location), "Reject a malformed station proximity in a saved contact")
			var surface_material: ShaderMaterial = contact_planet.get_node("ContactPlanetAppearance/Surface").material_override
			check(surface_material.get_shader_parameter("orbital_crescent") and is_equal_approx(surface_material.get_shader_parameter("stellar_dark_fill"), ContactLook.ORBITAL_NIGHT_FILL),
				"Actual orbit opts into low night-side surface and emission response")
			var skin: String = setup.environment.local_presentation.planet.get("licensed_skin", "")
			if not skin.is_empty():
				var appearance := contact_planet.get_node("ContactPlanetAppearance")
				var surface: MeshInstance3D = appearance.get_node("Surface")
				check(appearance.get_meta("licensed_skin","") == skin and surface.mesh.radial_segments >= 96, "Private orbital environment uses the frozen chart skin and high-detail mesh")
				check(surface.material_override.get_shader_parameter("detail"), "Private orbital planet uses the detailed texture tier")
				check(is_equal_approx(surface.scale.y, float(setup.environment.local_presentation.planet.get("licensed_flatten", 1.0))), "Private orbital planet retains the exact chart flattening")
			var scene_art := preload("res://scripts/presentation/environments/contact_look.gd").orbital_composition(setup.environment.local_presentation.planet)
			var pose: Transform3D = board._authored_pose
			var distance: float = scene_art.distance
			var expected := pose.origin + pose.basis * Vector3(scene_art.side * distance * scene_art.edge * 0.37, scene_art.height * distance, -distance)
			check(contact_planet.global_position.is_equal_approx(expected), "Actual orbital arena uses the frozen seeded composition")
			var body_mesh: MeshInstance3D = contact_planet.get_node("ContactPlanetAppearance/Surface")
			var world_radius: float = body_mesh.mesh.radius * body_mesh.global_basis.get_scale().x
			var sun := field.get_node("Sun") as DirectionalLight3D
			var star_position: Vector3 = surface_material.get_shader_parameter("stellar_position")
			var direction := (star_position - contact_planet.global_position).normalized()
			check(sun.global_basis.z.is_equal_approx(direction)
				and direction.dot((pose.origin-contact_planet.global_position).normalized()) < -0.38,
				"Actual key and planet terminator share a fixed back-quarter source")
			for aspect in [1.50, 16.0/9.0, 2.24]:
				var normals := ContactLook.visible_surface_normals(pose, contact_planet.global_position, world_radius, board.baseline_fov, aspect)
				check(ContactLook.illuminated_fraction(normals, direction) <= 0.50,
					"Actual authored cropped combat planet retains a predominantly dark side")

			for mesh in contact_planet.get_node("ContactPlanetAppearance").find_children("*", "MeshInstance3D", true, false):
				if mesh.material_override is ShaderMaterial:
					check(mesh.material_override.get_shader_parameter("orbital_crescent")
						and mesh.material_override.get_shader_parameter("stellar_position") == star_position,
						"Surface, clouds and atmosphere share the same orbital source")
			var camera: Camera3D = board.battle_camera
			var center := camera.unproject_position(contact_planet.global_position)
			var edge := camera.unproject_position(contact_planet.global_position + camera.global_basis.x * 47.0)
			var radius := absf(edge.x - center.x)
			var viewport: Rect2 = camera.get_viewport().get_visible_rect()
			check(not camera.is_position_behind(contact_planet.global_position) and viewport.intersects(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)), "Seeded orbital limb remains visible in actual battle camera")
		else:
			check(field.scene_file_path == board.BATTLEFIELDS[kind].resource_path, "Hazard selects its original production arena")
		var rig = board.lighting_rig
		# The newly positioned orbital key uses less energy to preserve
		# visible-front hull detail, not less directional contrast.
		var key_ok: bool = rig != null and (rig.key.light_energy >= 2.3 and rig.key.light_energy <= 2.5 if kind == 0 else rig.key.light_energy >= 3.0)
		check(key_ok and rig.fill.light_energy < rig.key.light_energy * 0.30
			and rig.world.environment.ambient_light_energy <= 0.12,
			"Actual Starfront contact preserves directional lighting contrast")
		for light in board._visibility_lights:
			var fill_ok: bool = (light.light_energy >= 0.50 and light.light_energy <= 0.60) if kind == 0 else (light.light_energy >= 0.18 and light.light_energy <= 0.22)
			check(fill_ok and not light.shadow_enabled,
				"Contact hull fills keep dark surfaces readable without flattening their highlights")
		check(board.modifier.kind == 0 and board.hand.cards.is_empty(), "Preview does not initialize environmental scheduler")
		var panel = host.engagement.panel
		check(panel.modifier_button.text == ("No hazard" if kind == 0 else preload("res://scripts/combat_modifier.gd").NAMES[kind]),
			"Modifier button uses the actual preview hazard name")
		panel.modifier_button.button_pressed = true
		var text: String = panel.modifier_details.get_child(0).text
		check(panel.modifier_details.visible and (kind == 0 or text.contains("First event R")),
			"Scheduled hazards keep their round guidance in the disclosure")
		panel.modifier_button.button_pressed = false
		await capture(["planetary-orbit", "asteroid-belt", "ion-storm"][kind])
		host.engagement.panel.enter.pressed.emit()
		if await until(func(): return is_instance_valid(host.battle) and host.battle._ui_turn_ready):
			check(host.battle == board and board.modifier.kind == kind and not board.modifier.active, "Authorization initializes actual hazard once")
			check(board.battle_setup.environment == setup.environment and state.EnvironmentData.valid_snapshot(host._battle_marker.environment), "Entry checkpoint preserves frozen environmental intelligence")
			if kind == 0: await capture("planetary-orbit-engaged-crescent")
		else: check(false, "Environment battle becomes interactive")
	host.queue_free()
	await process_frame
