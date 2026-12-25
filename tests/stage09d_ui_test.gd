extends SceneTree

const Host = preload("res://scenes/expedition.tscn")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Tutorials = preload("res://scripts/tutorial/tutorial_profile.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)


func run() -> void:
	Preferences.set_skip_cinematics(true)
	Preferences.set_ui_motion(0)
	Tutorials.skip(true)
	root.content_scale_size = Vector2i(1280, 720)
	root.size = Vector2i(1280, 720)
	var host := Host.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	host.rules = host.rules.duplicate(true)
	host.rules.debug_seed = 19
	host.rules.log_rolls = false
	root.add_child(host)
	await create_timer(0.75).timeout
	if not is_instance_valid(host.star_map):
		check(false, "Starfront must mount its production map")
		quit(1)
		return
	var map = host.star_map
	var hud = host.screen.overview_hud
	var before := Save.encode(host.state)
	check(hud.tactical and hud.identifier.get_theme_font("font") == Type.face(Type.Identity),
		"Starfront uses the tactical identity font")
	check(not hud.title.visible and not hud.subtitle.visible and hud.metagame.text == "Neutralize the mothership" and not hud.pressure_bar.visible,
		"The resting UI leaves the central title area clear")
	for row in [["materials", "synthesizer"], ["energy", "reactor"], ["crew", "quarters"]]:
		var entry: Button = host.screen.resource_bar.entries[row[0]]
		check(entry.get_node("Values/Glyph").ink == Holo.family(row[0]), "Correct family colour for " + row[0])
		check(entry.get_node("Values/Base").text == str(host.state.ship().get(row[0])), "Reserve agrees with the ship")
		var income: int = host.state.production(row[1]) + host.state.poi_effects.bonus(row[1])
		check(entry.get_node("Values/Bonus").text.ends_with("+%d/t" % income), "Production agrees with the state")

	check(map.feedback.defense_contrast, "Starfront enables the vivid player locator")
	var hostile_count := 0
	var poi_count := 0
	for control in map.markers.values():
		if not control.tactical: continue
		if control.combat_contact:
			hostile_count += 1
			check(control.accent.s > 0.50 and control.accent.r > 0.85 and control.accent.r > control.accent.g * 1.5 and control.accent.r > control.accent.b * 1.5,
				"Hostile markers retain clearly red danger ink")
		else:
			poi_count += 1
			check(control.accent.v < 0.92, "Ordinary destination markers are visually subordinate")
	check(hostile_count > 0 and poi_count > 0, "Production Starfront exposes both marker roles")
	var marker: Button
	for control in map.markers.values():
		if control.visible and control.tactical and not control.urgent and not control.completed:
			marker = control
			break
	check(is_instance_valid(marker), "An ordinary map marker is reachable")
	if is_instance_valid(marker):
		check(marker.text.is_empty(), "A resting marker retains its compact glyph independently of name visibility")
		marker.grab_focus()
		check(marker.planet_name.visible or marker.secondary, "Controller focus reveals the marker identity")
		marker.release_focus()
		marker.set_state(false, false, true)
		check(marker.planet_name.visible or marker.secondary, "Selection reveals the marker identity")
		marker.set_state(false, false, false)
		check(marker.hit_distance(marker.icon_center) == 0.0, "Compact artwork retains its full input target")

	for dimensions in [Vector2i(1280, 720), Vector2i(1536, 717), Vector2i(960, 540), Vector2i(800, 450), Vector2i(686, 384)]:
		root.size = dimensions
		await process_frame
		await process_frame
		await process_frame
		var safe := root.get_visible_rect()
		for panel: Control in hud.panels:
			if not panel.is_visible_in_tree(): continue
			check(safe.encloses(panel.get_global_rect()), "Persistent panel fits at %s" % dimensions)
			for other: Control in hud.panels:
				if panel.get_index() < other.get_index() and other.is_visible_in_tree():
					check(not panel.get_global_rect().intersects(other.get_global_rect()), "Edge groups stay separate at %s" % dimensions)
		for key in ["materials", "energy", "crew", "salvage"]:
			var counter: Button = host.screen.resource_bar.entries[key]
			for value: Control in counter.get_node("Values").get_children():
				if value.visible: check(counter.get_global_rect().encloses(value.get_global_rect()),
					"%s telemetry has room for %s at %s" % [key, value.name, dimensions])
		var home = map.defense_effects
		var planet: Node3D = map.planet_nodes[0]
		var pole: Vector3 = planet.global_position + map.camera.global_basis.y * float(planet.get_meta("radius", 1.0))
		var anchor: Vector2 = preload("res://scripts/ui/holographic/spatial_anchor.gd").project_world(map.camera, pole, Rect2(Vector2.ZERO, map.size))
		var expected := anchor - Vector2(home.home_panel.size.x * 0.5, home.home_panel.size.y + 12.0)
		check(not anchor.is_finite() or home.home_panel.position.is_equal_approx(expected),
			"Homeworld telemetry is attached to the planet upper rim rather than a screen slot at %s" % dimensions)
		check(not home.home_panel.visible or safe.encloses(home.home_panel.get_global_rect()), "Visible Homeworld telemetry fits at %s" % dimensions)
		for index in map.markers:
			var tag: Control = map.markers[index]
			if not tag.visible: continue
			var body: Node3D = map.objects[index]
			var point: Vector3 = body.position + Vector3.UP * float(body.get_meta("radius", 0.65))
			# Modern planet-backed services have a geographic site distinct
			# from the celestial body. The site, not the north pole, is the
			# source of the hologram's projection at every aspect ratio.
			var localized: bool = is_instance_valid(map.chart_labels) and not tag.get_meta("chart_occupied", false) \
				and map.visual_data.assignments.has(index) and body.has_meta("chart_planet_site")
			if localized:
				var site: Dictionary = body.get_meta("chart_planet_site")
				point = body.global_position + Vector3(site.direction) * float(body.get_meta("radius")) * float(site.radius_factor)
				check(Vector3(tag.get_meta("chart_site_world", Vector3.INF)).is_equal_approx(point),
					"Starfront service %d keeps the independently seeded world point" % index)
			var projected: Vector2 = map.camera.unproject_position(point)
			var lift: Vector2 = Vector2.ZERO if tag.lattice_tag else Vector2(map.settings.label_offset.x, -absf(map.settings.label_offset.y))
			var intended := projected + lift - Vector2(tag.size.x * 0.5, tag.size.y)
			var modern_service: bool = is_instance_valid(map.chart_labels) and not tag.combat_contact and not tag.get_meta("chart_occupied", false) and index != preload("res://scripts/expedition/evacuation_convoy.gd").MARKER
			if modern_service:
				# The new compact name occupies real screen space and may use
				# a bounded alternate local anchor to avoid celestial text.
				# Test actual endpoints independently of the placement solver.
				var anchor_world: Vector3 = point if localized else body.global_position
				var endpoint: Vector2 = map.camera.unproject_position(anchor_world)
				check((tag.position + tag.anchor_point).distance_to(endpoint) < 0.05, "Starfront service %d leader points to its actual world site/model" % index)
				var half: Vector2 = tag.size * 0.5
				var name_half: float = tag.planet_name.get_minimum_size().x * 0.5
				var max_offset: float = maxf(half.x + 12.0, name_half + 14.0)
				var relative: Vector2 = tag.position + half - endpoint
				check(tag.position.is_equal_approx(intended) or (absf(relative.x) <= max_offset + 0.05 and absf(relative.y) <= maxf(44.0, half.y+12.0) + 0.05),
					"Starfront service %d only uses a bounded world-relative anchor, never a floating screen slot" % index)
				if map.settings.starfront_label_mode != 2:
					check(tag.planet_name.is_visible_in_tree() and safe.encloses(tag.planet_name.get_global_rect()),
						"Visible Starfront service %d keeps a complete readable name within the safe screen" % index)
			else:
				check(tag.position.is_equal_approx(intended), "Starfront marker %d never slides from its world projection" % index)
		check(home.integrity_bar.value == host.state.defense.integrity, "Integrity matches the Homeworld")
		check(not is_instance_valid(home.home_panel.find_child("DefensiveConstruction", true, false)), "Homeworld telemetry has no purchase control")
		check(hud._jump_button.disabled == not host.state.can_jump() and not hud._jump_button.is_visible_in_tree(), "Locked FTL action is absent until liberation")
	check(Save.encode(host.state) == before, "Presentation, selection feedback and resizing preserve expedition state")
	host.state.defense.complete = true
	host.show_system()
	for frame in range(6): await process_frame
	check(host.state.can_jump() and not hud._jump_button.disabled and hud._jump_button.is_visible_in_tree()
		and hud._jump_button.text == "FTL JUMP" and hud.metagame.text == "System liberated",
		"Completing the objective reveals the original FTL action")
	check(absf(hud.panels[3].get_global_rect().get_center().x - root.get_visible_rect().get_center().x) < 1.0,
		"Contextual FTL action is centered")
	check(map.point_is_reserved(hud._jump_button.get_global_rect().get_center()), "Liberated FTL is a reserved touch target")
	host.queue_free()
	await process_frame
	print("Strategic UI convergence: %d failures" % failures)
	quit(1 if failures else 0)
