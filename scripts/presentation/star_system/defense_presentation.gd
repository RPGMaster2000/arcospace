extends Node3D

const StarfrontArt = preload("res://resources/presentation/starfront_art_profile.tres")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Line = preload("res://scripts/ui/holographic/callout_line.gd")
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Meter = preload("res://scripts/ui/holographic/segmented_meter.gd")
# Presentation-only adapter: snapshots and actual rendered displacement, no rules.
var map: Control
var home_panel: PanelContainer
var home_leader: Node2D
var home_slot := -1
var home_candidates: Array[Vector2] = []
var home_exclusions: Array[Rect2] = []
var integrity_bar: ProgressBar
var integrity_meter: Control
var integrity_text: Label
var home_title: Label
var construction: Node3D
var home_label: Label3D
var display_override := -1.0
var hit_remaining: float = 0.0
var histories: Dictionary = {}
var ribbons: Dictionary = {}
var plumes: Dictionary = {}
var ages: Dictionary = {}
var cinematic_previous: Vector3
var cinematic_tracking: bool = false
const LIMIT = 96
const SPACING = 0.16
const VisualSystem = preload("res://scripts/presentation/star_system/visual_system.gd")
const Layout = preload("res://scripts/expedition/system_layout.gd")
const Clearance = preload("res://scripts/expedition/environment_clearance.gd")
const ChartPlacement = preload("res://scripts/presentation/star_system/chart_placement.gd")
# Cap includes Homeworld. Never discard an authoritative service or occupied world.
const STARFRONT_PLANET_CAP := 6
const STARFRONT_SCENERY_CLEARANCE := 1.10

static func point(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
static func layout(data: Dictionary, snapshot: Dictionary, planetary: Array = [], expansion: float = 0.0,
		clearance: float = 0.0, planet_sizes: Dictionary = {}, solar_clearance: float = 0.0, geometry: Dictionary = {}, environments: Array = [], planet_types: Dictionary = {}) -> void:
	# The gameplay layout supplies every navigable anchor. Cosmetic RNG only
	# controls the planet surface, star and atmosphere; it cannot move the base.
	var generated_planets: Array = data.planets.duplicate(true)
	data.assignments.clear()
	data.poi_orbits.clear()
	data.anchors.clear()
	data.placement.clear()
	var planetary_radii: Array[Vector2] = []
	for key in snapshot.anchors:
		var index: int = int(key)
		data.anchors[index] = point(snapshot.anchors[key])
		data.placement[index] = {"radius": 1.2}
	if expansion > 0.0:
		for index in planetary:
			if not data.anchors.has(index): continue
			var orbit := VisualSystem.circular_orbit(data.anchors[index])
			data.poi_orbits[index] = orbit
			planetary_radii.append(Vector2(orbit.distance, float(planet_sizes.get(index, 1.2))))
	for unit in snapshot.units:
		var index: int = int(unit.encounter)
		data.anchors[index] = point(unit.position)
		data.placement[index] = {"radius": 1.2}
	var home: Dictionary = data.planets.back().duplicate(true)
	home.index = 0
	home.name = "HOMEWORLD"
	home.type = "terrestrial"
	home.radius = 1.8
	home.distance = point(snapshot.home).length()
	home.position = point(snapshot.home)
	home.encounter = -1
	home.eccentricity = 0.0
	home.inclination = 0.0
	home.orientation = 0.0
	home.phase = atan2(home.position.z, home.position.x)
	data.planets = [home]
	if geometry.get("version") == 2 or snapshot.has("invasion"):
		for index in planetary:
			if not data.anchors.has(index): continue
			var orbit: Dictionary = data.poi_orbits.get(index, VisualSystem.circular_orbit(data.anchors[index]))
			var body: Dictionary = generated_planets[index % generated_planets.size()].duplicate(true)
			body.merge(orbit, true)
			body.index = data.planets.size()
			body.name = snapshot.get("invasion", {}).get("planets", {}).get(str(index), {}).get("name", "%s %d" % [data.name, body.index])
			body.encounter = index
			body.position = data.anchors[index]
			body.radius = float(planet_sizes[index]) / (1.5 * 1.035)
			body.type = geometry.get("planet_types", {}).get(str(index), "rocky")
			if snapshot.get("planet_layout_version", 0) > 0:
				body.type = planet_types.get(index, body.type)
			var post: Dictionary = snapshot.get("invasion", {}).get("planets", {}).get(str(index), {})
			if not post.is_empty():
				var theme: int = clampi(int(post.environment), 0, 5)
				body.type = ["frozen", "desert", "volcanic", "terrestrial", "barren", "terrestrial"][theme]
				body.alien = theme == 5
			data.planets.append(body)
			data.assignments[index] = body.index
			data.poi_orbits.erase(index)
	if clearance > 0.0: planetary_radii.append(Vector2(home.distance, VisualSystem.planet_extent(home)))
	# Keep procedural planet appearances while choosing clear cosmetic positions
	# around the already-authoritative fleet and PoIs.
	var obstacles: Array = [point(snapshot.home)]
	for anchor in snapshot.anchors.values(): obstacles.append(point(anchor))
	for unit in snapshot.units:
		if expansion > 0.0:
			if not unit.reinforcement: obstacles.append(point(unit.route_origin))
		elif unit.status != "reserve":
			obstacles.append(point(unit.position))
	var factor := Layout.scale_factor(expansion)
	var later: bool = geometry.get("version") == 2
	var stellar := Layout.stellar_clearance(geometry)
	if snapshot.get("planet_layout_version", 0) > 0:
		_varied_scenery(data, generated_planets, planetary_radii, obstacles, factor, clearance, stellar, solar_clearance, environments, int(snapshot.get("planet_layout_version", 0)), snapshot.get("invasion", {}))
		return
	var distances := [5.0, 6.0, 7.0, 8.0, 9.0, 11.0, 12.0] if expansion > 0.0 else [5.0, 7.0, 9.0, 12.0]
	if later:
		match geometry.archetype:
			"scattered": distances = [6.5, 10.0, 14.0, 18.0]
			"crowded": distances = [5.5, 6.2, 7.1, 8.6, 11.0, 14.0]
			"asymmetric", "chaotic": distances = [5.3, 6.9, 9.1, 12.4, 15.2, 18.7]
	for original in generated_planets.slice(0, mini(3, generated_planets.size() - 1)):
		var planet: Dictionary = original.duplicate(true)
		planet.index = data.planets.size()
		planet.encounter = -1
		planet.radius = minf(float(planet.radius), 0.75)
		planet.eccentricity = 0.0
		planet.inclination = 0.0
		planet.orientation = 0.0
		var best: Vector3 = Vector3.ZERO
		var best_gap: float = -INF
		for base_distance in distances:
			var distance: float = base_distance * factor
			if later and distance - VisualSystem.planet_extent(planet) < stellar: continue
			if planet.type == "gas_giant" and distance-VisualSystem.planet_extent(planet) < solar_clearance: continue
			if planetary_radii.any(func(other):
				var gap: float = other.y + VisualSystem.planet_extent(planet) + clearance if clearance > 0.0 else 1.05
				return absf(other.x - distance) < gap): continue
			for attempt in range(72):
				var phase: float = float(original.phase) + TAU * float(attempt) / 72.0
				var candidate: Vector3 = Vector3(cos(phase), 0, sin(phase)) * float(distance)
				var gap: float = INF
				for other in obstacles: gap = minf(gap, candidate.distance_to(other))
				if gap > best_gap:
					best_gap = gap
					best = candidate
		if best_gap < 4.0 and planet.type == "gas_giant" and solar_clearance > 0.0: data.solar_clear = false
		if best_gap >= 4.0:
			planet.position = best
			planet.distance = best.length()
			planet.phase = atan2(best.z, best.x)
			planet.name = data.name + " " + str(planet.index)
			data.planets.append(planet)
			obstacles.append(best)
			if expansion > 0.0: planetary_radii.append(Vector2(planet.distance, VisualSystem.planet_extent(planet)))


static func _varied_scenery(data: Dictionary, generated: Array, bands: Array[Vector2], obstacles: Array,
		factor: float, clearance: float, stellar: float, solar_clearance: float, environments: Array, layout_version := 1, invasion := {}) -> void:
	var prefer_space := layout_version >= 2
	var spacious := layout_version >= 3
	var varied_layout := layout_version >= 4
	var chart: RefCounted = ChartPlacement.new(data.name) if layout_version >= 5 else null
	var chart_entries: Array = []
	if chart != null:
		for body in data.planets: chart_entries.append(chart.for_planet(body,invasion))
	var layout_rng := VisualSystem.random_for(generated[0].material_seed, 0, "starfront-orbital-composition-v4")
	var layout_style := layout_rng.randi_range(0, 2)
	var layout_axis := layout_rng.randf_range(0.0, TAU)
	# Versions 1 through 4 reconstruct their previously committed scenery unchanged.
	var scenery_gap := maxf(clearance, STARFRONT_SCENERY_CLEARANCE) if spacious else clearance
	var used := {}
	for body in data.planets:
		body.starfront_variant = int(used.get(body.type, 0))
		used[body.type] = body.starfront_variant + 1
		body.material_seed = hash("%s:%d:world-look-v1" % [body.material_seed, body.encounter])
	var asteroids := environments.filter(func(item): return item.type == "ASTEROID_FIELD")
	for original in generated.slice(0, mini(3, generated.size() - 1)):
		if spacious and data.planets.size() >= STARFRONT_PLANET_CAP: break
		var rng := VisualSystem.random_for(original.material_seed, 0, "starfront-scenery-v1")
		var choices := VisualSystem.TYPES.filter(func(kind): return not used.has(kind))
		if choices.is_empty(): choices = VisualSystem.TYPES.duplicate()
		var kind: String = choices[rng.randi_range(0, choices.size() - 1)]
		var planet: Dictionary = original.duplicate(true)
		planet.index = data.planets.size()
		planet.encounter = -1
		planet.eccentricity = 0.0
		planet.inclination = 0.0
		planet.orientation = 0.0
		var placed := false
		for fallback in 2:
			if fallback > 0 and kind == "gas_giant":
				var rocky_choices := choices.filter(func(candidate): return candidate != "gas_giant")
				kind = rocky_choices[0] if not rocky_choices.is_empty() else "rocky"
			planet.type = kind
			planet.radius = rng.randf_range(1.05, 1.34) if kind == "gas_giant" else rng.randf_range(0.57, 1.02)
			if fallback > 0: planet.radius = 0.52
			var extent := VisualSystem.planet_extent(planet)
			var low := stellar + extent + (1.3 if spacious else 0.8)
			var high: float = data.planets[0].distance - VisualSystem.planet_extent(data.planets[0]) - extent - scenery_gap
			if varied_layout:
				# Compact interior / distant outer worlds / asymmetric system.
				# All three retain full orbital shell, stellar and static clearance.
				if layout_style == 1 or (layout_style == 0 and kind == "gas_giant"):
					high = maxf(high, 28.0 * factor - extent - 0.25)
			if kind == "gas_giant": low = maxf(low + 2.5, maxf(11.0 * factor, solar_clearance + extent))
			if high <= low: continue
			# Sample the available radial space, rather than snapping every world
			# to the same few orbital radii. All full rings retain surface clearance.
			var best_gap := -INF
			var best_position := Vector3.ZERO
			var best_distance := 0.0
			var best_phase := 0.0
			var best_conflict := INF
			for attempt in (192 if chart != null else 96):
				var distance := rng.randf_range(low, high)
				if bands.any(func(other): return absf(other.x - distance) < other.y + extent + scenery_gap): continue
				var phase := rng.randf_range(0, TAU)
				var at := Vector3(cos(phase), 0.0, sin(phase)) * distance
				var gap := distance - extent - stellar
				for other in obstacles: gap = minf(gap, at.distance_to(other))
				if obstacles.any(func(other): return at.distance_to(other) < maxf(4.8 if spacious else 4.0, extent + 1.7)): continue
				if asteroids.any(func(item): return Clearance.intersects_sphere(item, at, extent + 0.35)): continue
				if varied_layout:
					if layout_style == 0:
						gap += (distance if kind == "gas_giant" else -distance) * 0.08
					elif layout_style == 1:
						gap += distance * 0.10
					else:
						gap += cos(phase - layout_axis) * 1.4
				# Clearance of static world-space names takes precedence over
				# merely maximizing Euclidean spacing. Retain the best legal
				# candidate and use the original archetype score as tie break.
				var conflict: float = chart.conflict(chart.footprint(at,float(planet.radius)*1.5),chart_entries,stellar) if chart != null else 0.0
				if conflict < best_conflict - 0.00001 or (absf(conflict-best_conflict) <= 0.00001 and gap > best_gap):
					best_conflict = conflict
					best_gap = gap
					best_position = at
					best_distance = distance
					best_phase = phase
				# Preserve the original first-valid draw sequence for already saved systems.
				if not prefer_space: break
			# Optional scenery may fall back to a smaller body, or be omitted
			# if even that has no clear name corridor. Never sacrifice an
			# authoritative service/occupied world merely to declutter labels.
			if chart != null and best_conflict > 0.001: continue
			if best_gap > -INF:
				planet.position = best_position
				planet.distance = best_distance
				planet.phase = best_phase
				planet.name = data.name + " " + str(planet.index)
				planet.starfront_variant = int(used.get(kind, 0))
				used[kind] = planet.starfront_variant + 1
				data.planets.append(planet)
				obstacles.append(best_position)
				bands.append(Vector2(planet.distance, extent))
				if chart != null: chart_entries.append(chart.for_planet(planet,invasion))
				placed = true
			if placed: break

func configure(source: Control) -> void:
	map = source
	home_candidates.resize(6)
	home_label = map.planet_nodes[0].get_node("OverviewName")
	home_label.modulate.a = 0.0
	home_panel = PanelContainer.new()
	home_panel.name = "HomeworldIntegrity"
	home_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	home_panel.custom_minimum_size = Vector2(152, 38)
	var backing := Holo.instrument_frame(Holo.DEFAULT.friendly, 0.56, 16.0)
	backing.bg_color.a = StarfrontArt.homeworld_plate_opacity
	backing.content_margin_top = 3.0
	backing.content_margin_bottom = 3.0
	backing.content_margin_right = 10.0
	home_leader = Line.new()
	map.add_child(home_leader)
	home_panel.add_theme_stylebox_override("panel", backing)
	var column := VBoxContainer.new()
	home_panel.add_child(column)
	column.add_theme_constant_override("separation", 1)
	home_title = Label.new()
	home_title.text = "HOMEWORLD"
	home_title.add_theme_font_override("font", preload("res://assets/fonts/ui/Rajdhani-SemiBold.ttf"))
	home_title.add_theme_font_size_override("font_size", 22)
	home_title.add_theme_color_override("font_color", Color("9cdfff"))
	column.add_child(home_title)
	integrity_text = Label.new()
	integrity_text.add_theme_font_override("font", Type.face(Type.Body))
	integrity_text.add_theme_font_size_override("font_size", 16)
	integrity_text.add_theme_color_override("font_color", Color("ddfaff"))
	column.add_child(integrity_text)
	integrity_bar = ProgressBar.new()
	integrity_bar.custom_minimum_size = Vector2(132, 5)
	integrity_bar.show_percentage = false
	integrity_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	integrity_bar.accessibility_name = "Homeworld integrity"
	integrity_meter = Meter.attach(integrity_bar, Holo.DEFAULT.crew)
	column.add_child(integrity_bar)
	map.add_child(home_panel)
	construction = preload("res://scripts/presentation/star_system/turret_presentation.gd").new()
	add_child(construction)
	var identities: Array = [-999]
	for unit in map.defense_view.units: identities.append(int(unit.encounter))
	for index in identities:
		_add_trail(index)


func _add_trail(index: int) -> void:
	var tint := Color("58dcff") if index == -999 else Color("ff7943")
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = material
	add_child(ribbon)
	ribbons[index] = ribbon
	histories[index] = []
	ages[index] = 0.0
	var plume := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.12
	shape.height = 0.6
	shape.radial_segments = 8
	shape.rings = 4
	plume.mesh = shape
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = tint
	glow.emission_enabled = true
	glow.emission = tint
	glow.emission_energy_multiplier = 2.0
	plume.material_override = glow
	plume.visible = false
	add_child(plume)
	plumes[index] = plume

func refresh(snapshot: Dictionary) -> void:
	integrity_bar.max_value = float(snapshot.get("maximum_integrity", 100))
	integrity_bar.value = snapshot.integrity if display_override < 0 else display_override
	integrity_text.text = "INTEGRITY  %d / %d" % [roundi(integrity_bar.value), integrity_bar.max_value]
	integrity_meter.set_tint(_integrity_tint())
	if is_instance_valid(construction): construction.refresh(snapshot)
	for unit in snapshot.units:
		var index: int = int(unit.encounter)
		if not map.objects.has(index): continue
		if unit.status in ["neutralized", "arrived", "secured"]:
			_release(index)
			continue
		if unit.status == "reserve": continue
		if not histories.has(index): _add_trail(index)
		_sample(index, map.objects[index].position, map.objects[index].visible)
		if (not unit.mothership or snapshot.get("mothership_advancing", false)) and map.objects[index].visible:
			var direction: Vector3 = point(unit.get("target", snapshot.home)) - map.objects[index].position
			if direction.length_squared() > 0.001:
				var model: Node3D = map.objects[index]
				var original_scale: Vector3 = model.scale
				model.basis = map._facing_basis(direction) * Basis.from_scale(original_scale)

func set_display_integrity(value: float) -> void:
	display_override = value
	integrity_bar.value = value
	integrity_text.add_theme_color_override("font_color",Color("ff9a88"))
	integrity_text.text = "INTEGRITY  %d / %d" % [roundi(value),integrity_bar.max_value]
	integrity_meter.set_tint(_integrity_tint())

func clear_display_integrity() -> void:
	display_override = -1
	hit_remaining = 0.0
	integrity_text.add_theme_color_override("font_color",Color("ddfaff"))
	if is_instance_valid(map): refresh(map.defense_view)

func _process(delta: float) -> void:
	if not is_instance_valid(map) or not is_instance_valid(map.ship): return
	_place_homeworld()
	var planning: bool = map.visible and map.is_processing() and map.interactive and not map.focused and map.input_allowed.is_valid() and map.input_allowed.call()
	var eligible: bool = planning and map.traveling
	if planning:
		if hit_remaining > 0:
			hit_remaining = maxf(0.0, hit_remaining - delta)
			if hit_remaining == 0:
				integrity_text.add_theme_color_override("font_color", Color("ddfaff"))
		for index in ages:
			ages[index] += delta
			var fade := clampf((30.0 - ages[index]) / 8.0, 0, 1)
			var material: StandardMaterial3D = ribbons[index].material_override
			if material.albedo_color.a != fade: material.albedo_color.a = fade
	if eligible:
		cinematic_tracking = false
		_sample(-999, map.ship.position, true)
	elif map.visible and map.traveling and not map.interactive and map.camera.viewing == &"ftl":
		var direction: Vector3 = map.ship.position - cinematic_previous
		plumes[-999].visible = cinematic_tracking and direction.length_squared() > 0.000001
		if plumes[-999].visible:
			plumes[-999].position = map.ship.position - direction.normalized() * 0.7
			plumes[-999].quaternion = Quaternion(Vector3.UP, direction.normalized())
		cinematic_previous = map.ship.position
		cinematic_tracking = true
	else:
		cinematic_tracking = false
		for plume in plumes.values(): plume.visible = false

func _integrity_tint() -> Color:
	return Holo.integrity_color(integrity_bar.ratio)


func _place_homeworld() -> void:
	var planet: Node3D = map.planet_nodes[0]
	var destination := Rect2(Vector2.ZERO, map.size)
	var center := Spatial.project_world(map.camera, planet.global_position, destination)
	var pole: Vector3 = planet.global_position + map.camera.global_basis.y * float(planet.get_meta("radius", 1.0))
	var anchor := Spatial.project_world(map.camera, pole, destination)
	# Modern chart mode keeps one map-plane identity. Never substitute a
	# screen-facing box while panning or zooming; preserve legacy/minimal
	# mode and the explicit construction controls when applicable.
	var chart_active: bool = is_instance_valid(map.chart_labels) and map.settings.starfront_label_mode != 2 \
		and map.camera.viewing == &"overview" \
		and map.chart_labels._homeworld_plane_available(map)
	chart_active = chart_active or (is_instance_valid(map.sector_summary) and map.sector_summary.shows_integrity())
	# Keep the fallback attached to the planet even while the chart hides it.
	# Otherwise the more frequently visible diegetic label leaves this panel
	# at a stale position until it is needed again during zoom or resize.
	var extent := home_panel.size
	if anchor.is_finite():
		home_panel.position = anchor - Vector2(extent.x * 0.5, extent.y + 12.0)
	home_panel.visible = map.visible and not map.focused and not map.introducing and center.is_finite() and anchor.is_finite() and not chart_active
	if not home_panel.visible:
		home_leader.hide()
		return
	# This is a fixed world-space north-pole anchor, with a constant small
	# optical gap. Panning never changes it to a side or viewport-edge slot.
	var label := Rect2(home_panel.position, extent)
	var safe := destination.grow(-4.0)
	home_exclusions.clear()
	for reserved in map.hud_regions:
		home_exclusions.append(Rect2(reserved.position - map.global_position, reserved.size))
	if map.inspection_active and map.inspection_area.is_valid():
		var inspection: Rect2 = map.inspection_area.call()
		home_exclusions.append(Rect2(inspection.position - map.global_position, inspection.size))
	# A world-anchored label may disappear behind a nearby installation,
	# but must never migrate to a screen slot or cover the model.
	# Preserve clearance from deployed installations, independently of purchase UI.
	if is_instance_valid(construction):
		for ring in construction.rings.values():
			_reserve_installation(ring.global_position + Vector3.UP * 0.45, destination)
	home_panel.visible = safe.encloses(label) and not home_exclusions.any(func(area: Rect2): return area.intersects(label))
	if not home_panel.visible:
		home_leader.hide()
		return
	home_leader.trace(anchor, label, _integrity_tint(), 0.72, false, true, false)


func _reserve_installation(world: Vector3, destination: Rect2) -> void:
	var projected := Spatial.project_world(map.camera, world, destination)
	if projected.is_finite(): home_exclusions.append(Rect2(projected - Vector2.ONE * 12.0, Vector2.ONE * 24.0))


func _sample(index: int, at: Vector3, active: bool) -> void:
	var history: Array = histories[index]
	if history.is_empty():
		history.append(at)
		return
	var previous: Vector3 = history.back()
	var moved: bool = active and previous.distance_to(at) >= SPACING
	plumes[index].visible = moved
	if not moved: return
	if ages[index] > 22.0: ribbons[index].material_override.albedo_color.a = 1.0
	ages[index] = 0.0
	var direction: Vector3 = (at - previous).normalized()
	plumes[index].position = at - direction * 0.7
	plumes[index].quaternion = Quaternion(Vector3.UP, direction)
	history.append(at)
	if history.size() > LIMIT: history.pop_front()
	var mesh: ImmediateMesh = ribbons[index].mesh
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var tint := Color("58dcff") if index == -999 else Color("ff7943")
	for i in history.size():
		var alpha: float = float(i + 1) / history.size()
		mesh.surface_set_color(Color(tint, alpha * 0.65))
		mesh.surface_add_vertex(history[i] + Vector3(0, 0.045, 0.07 * alpha))
		mesh.surface_add_vertex(history[i] + Vector3(0, 0.045, -0.07 * alpha))
	mesh.surface_end()

# Recycle terminal units immediately; no hidden exhaust or trail geometry remains.
func _release(index: int) -> void:
	if ribbons.has(index):
		ribbons[index].queue_free()
		ribbons.erase(index)
	if plumes.has(index):
		plumes[index].queue_free()
		plumes.erase(index)
	histories.erase(index)
	ages.erase(index)

func _exit_tree() -> void:
	if is_instance_valid(home_leader): home_leader.queue_free()
	if is_instance_valid(home_panel): home_panel.queue_free()
