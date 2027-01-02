extends Control
## A presentation-only copy of the map destination. The map retains its own world.
const MissileVisual = preload("res://scripts/presentation/star_system/missile_visual.gd")
const SiteArt = preload("res://scripts/presentation/star_system/poi_site_models.gd")
const Catalogue = preload("res://scripts/presentation/star_system/poi_catalog.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Foreground = preload("res://scripts/presentation/star_system/encounter_foreground.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")

var viewport: SubViewport
var model: Node3D
var animated := false
var contact_portrait := false
var liberation_portrait := false
var _kind := ""
var _quality: RefCounted
var _clock := 0.0
var _elapsed := 0.0
var _interval := 0.10
var _contact_center := Vector3.ZERO
var contact_spin := true
var _contact_dragging := false
const CONTACT_SPIN_RATE := 0.075 # Same rate as the Command Center DiagnosticBay.


func present(kind: String, seed_value: int, ship_profile: Resource = null, planet_surface: MeshInstance3D = null) -> void:
	_kind = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	visibility_changed.connect(_sync_render)
	viewport = SubViewport.new()
	Foreground.configure(viewport)
	if liberation_portrait: viewport.size = Vector2i(480, 480)
	add_child(viewport)
	var display := get_node_or_null("/root/DisplayProfile")
	if display != null:
		_quality = display.quality
		_quality.changed.connect(_sync_quality)
		_sync_quality()
	var world := Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("b0c5d8")
	settings.ambient_light_energy = 0.84
	if kind == "hostile_ship": settings.ambient_light_energy = 2.0
	environment.environment = settings
	world.add_child(environment)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	# Use an actual higher-detail site, not a scaled copy of the map marker.
	if kind == "occupied_planet" and is_instance_valid(planet_surface):
		model = Node3D.new()
		var surface := planet_surface.duplicate() as MeshInstance3D
		surface.position = Vector3.ZERO
		var diameter := maxf(0.001, surface.mesh.get_aabb().size.length())
		surface.scale = Vector3.ONE * (2.4 / diameter)
		model.add_child(surface)
	elif kind == "occupied_planet" and liberation_portrait:
		# When there is no chart surface (e.g. legacy/headless entry), use
		# a neutral schematic rather than invent a distinct planet type.
		model = Node3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.69
		sphere.height = 1.38
		var surface := MeshInstance3D.new()
		surface.mesh = sphere
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("426776")
		material.roughness = 0.9
		surface.material_override = material
		model.add_child(surface)
	elif kind == "hostile_ship" and ship_profile != null:
		model = Models.ship(ship_profile, false, not contact_portrait)
		model.rotation_degrees.y = 25.0
		if contact_portrait:
			mouse_filter = Control.MOUSE_FILTER_STOP
			focus_mode = Control.FOCUS_ALL
			tooltip_text = "Drag or use Left and Right to rotate the ship"
	elif kind == "incoming_missile":
		model = MissileVisual.build(true)
		model.rotation_degrees.y = 65.0
	else:
		model = Catalogue.optional_model(kind, true)
		if model == null:
			model = SiteArt.build(kind,seed_value,true) if kind in SiteArt.HERO_KINDS else Models.build({"model_kind":kind},random,null,true,false)
	world.add_child(model)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38,-40,-12)
	light.light_color = Color("c4e6ff")
	light.light_energy = 1.60
	world.add_child(light)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-16,142,8)
	rim.light_color = Color("ffc79d")
	rim.light_energy = 0.75
	world.add_child(rim)
	if kind == "hostile_ship":
		light.light_color = Color("d4e4f5") if contact_portrait else Color("ffd2ad")
		light.light_energy = 2.8
		rim.light_color = Color("77bfff") if contact_portrait else Color("ffc0a5")
		rim.light_energy = 1.25
		var fill := DirectionalLight3D.new()
		fill.rotation_degrees = Vector3(-12, 35, 0)
		fill.light_color = Color("d4e7ff")
		fill.light_energy = 0.8
		world.add_child(fill)
	var camera := Camera3D.new()
	camera.position = Vector3(3.2,2.4,5.8)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	# Orthographic presentation keeps the chosen subject reliably large and
	# removes the old empty long-lens framing. Phenomena use the full height.
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = Catalogue.frame(kind)
	if kind == "hostile_ship":
		# Measure the real body after it has entered the private world.
		var hull: Node3D = model.get_child(0)
		# The ship factory duplicates this paint per instance. A small, local
		# self-fill lifts the dark hull without changing its battle material.
		var paint: BaseMaterial3D = hull.get("hull_material")
		if paint != null:
			paint.emission_enabled = true
			paint.emission = paint.albedo_color
			paint.emission_energy_multiplier = 0.30
		var bounds: AABB = hull.transform * hull.measure_hull()
		var center: Vector3 = model.transform * bounds.get_center()
		var camera_distance := maxf(5.0, bounds.size.length() * 1.6)
		if contact_portrait:
			# The real model stays fully shaded, as in the Command Center's
			# DiagnosticBay. Rotate about the measured hull center, not its origin.
			_contact_center = bounds.get_center()
			_set_contact_angle(-0.37)
			center = Vector3.ZERO
			camera.position = Vector3(3.5, 5.2, 7.0).normalized() * camera_distance
		else:
			camera.position = center + Vector3(3.2, 2.0, 5.8).normalized() * camera_distance
		camera.look_at(center)
		# Fit the actual projected hull rather than assuming every enemy has the
		# same proportions. Keep room for the identity readout and the frame.
		var extent := Vector2.ZERO
		for corner in 8:
			var point: Vector3 = model.transform * bounds.get_endpoint(corner)
			var local: Vector3 = camera.basis.inverse() * (point - center)
			extent = extent.max(Vector2(absf(local.x), absf(local.y)))
		if contact_portrait:
			# Exact envelope of the local AABB under any yaw: every corner
			# stays inside its horizontal radius and vertical half-height.
			# No camera pumping or clipping when a long hull turns end-on.
			var radius := Vector2(bounds.size.x, bounds.size.z).length() * 0.5
			var up: Vector3 = camera.basis.y
			extent = Vector2(radius, radius * Vector2(up.x, up.z).length() + bounds.size.y * 0.5 * absf(up.y))
		var aspect := float(viewport.size.x) / float(viewport.size.y)
		var width_fill := 0.86 if contact_portrait else 0.78
		camera.size = maxf(0.1, maxf(2.0 * extent.y / 0.87, 2.0 * extent.x / (aspect * width_fill)))
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.texture = viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	Foreground.configure_picture(picture)
	add_child(picture)
	picture.z_index = 2
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if kind == "occupied_planet" and liberation_portrait:
		camera.size = 1.75
	elif kind == "occupied_planet" and is_instance_valid(planet_surface):
		camera.size = 1.65
		var overlay := preload("res://scripts/presentation/star_system/assault_corridors.gd").new()
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.z_index = 3
		add_child(overlay)
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Preferences.events.ui_motion_changed.connect(_motion_changed)
	_motion_changed(Preferences.ui_motion())
	if animated:
		preload("res://scripts/ui/holographic/motion.gd").reveal(self, 0.18)
	queue_redraw()


func _sync_quality() -> void:
	if not is_instance_valid(viewport) or _quality == null: return
	if liberation_portrait:
		viewport.size = Vector2i(320, 320) if _quality.mobile() else Vector2i(480, 480)
	elif _kind == "hostile_ship" and contact_portrait:
		viewport.size = Vector2i(480, 360) if _quality.mobile() else Vector2i(576, 432)
	else:
		viewport.size = (Vector2i(640, 224) if _quality.mobile() else Vector2i(768, 270)) if _kind == "hostile_ship" else (Vector2i(640, 360) if _quality.mobile() else Foreground.SIZE)
	_interval = 0.25 if _quality.mobile() and _quality.frame_limit() <= 30 else (1.0/8.0 if _quality.mobile() else 0.10)
	if _kind == "hostile_ship" and contact_portrait and _interval < 0.25:
		_interval = 1.0 / (12.0 if _quality.mobile() else 24.0)
	_sync_render()


func _motion_changed(profile: int) -> void:
	animated = profile > 0 and not Preferences.skip_cinematics()
	if not animated and is_instance_valid(model):
		SiteArt.pose(model,0.0)
		Catalogue.pose(model,0.0)
	_sync_render()


func _sync_render() -> void:
	if not is_instance_valid(viewport): return
	var shown := is_visible_in_tree()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if shown else SubViewport.UPDATE_DISABLED
	# The occupied world remains fixed beneath its surface-bound schematic.
	var rotating_contact := _kind == "hostile_ship" and contact_portrait
	set_process(shown and animated and (not rotating_contact or contact_spin)
		and (_kind != "occupied_planet" or liberation_portrait))
	if not shown: _contact_dragging = false


func _draw() -> void:
	var marker = preload("res://scripts/presentation/star_system/poi_marker.gd")
	var category: String = marker.CATEGORY.get(_kind, marker.TACTICAL_CATEGORIES.get(_kind, "utility"))
	var ink: Color = Color("ff987d") if _kind == "incoming_missile" else marker.CATEGORY_INK.get(category, Color("81caff"))
	ink.a = 0.6
	var r := Rect2(Vector2(14, 14), size - Vector2(28, 28))
	if r.size.x < 80 or r.size.y < 80: return
	var length := minf(26.0, minf(r.size.x, r.size.y) * 0.1)
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		draw_line(corner + Vector2(length * sx, 0), corner, ink, 1.0, true)
		draw_line(corner, corner + Vector2(0, length * sy), ink, 1.0, true)


func _process(delta: float) -> void:
	# Bounded viewport cadence; no continuously redrawn secondary viewport
	# competing with the map. The map receives no animation state.
	if not is_instance_valid(model) or not is_instance_valid(viewport): return
	_clock += delta
	_elapsed += delta
	if _elapsed < _interval: return
	if _kind == "hostile_ship" and contact_portrait:
		if animated and contact_spin: _set_contact_angle(model.rotation.y + _elapsed * CONTACT_SPIN_RATE)
	elif liberation_portrait:
		model.rotate_y(_elapsed * 0.16)
	elif _kind not in ["spatial_anomaly", "radiation_nebula", "unstable_wormhole", "hostile_ship", "occupied_planet"]:
		model.rotate_y(_elapsed*0.055)
	_elapsed = 0.0
	SiteArt.pose(model,_clock)
	Catalogue.pose(model,_clock)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _set_contact_angle(angle: float) -> void:
	model.rotation.y = fposmod(angle, TAU)
	model.position = -(model.basis * _contact_center)


func rotate_contact(angle: float) -> void:
	if _kind != "hostile_ship" or not contact_portrait or not is_instance_valid(model) or not is_visible_in_tree(): return
	contact_spin = false
	_set_contact_angle(model.rotation.y + angle)
	_sync_render()


func _gui_input(event: InputEvent) -> void:
	if _kind != "hostile_ship" or not contact_portrait: return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_contact_dragging = event.pressed
		if _contact_dragging: grab_focus()
	elif event is InputEventMouseMotion and _contact_dragging:
		rotate_contact(event.relative.x * 0.009)
	elif event is InputEventScreenDrag:
		rotate_contact(event.relative.x * 0.009)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		rotate_contact(-0.15 if event.is_action_pressed("ui_left") else 0.15)
	else: return
	accept_event()


func _exit_tree() -> void:
	if _quality != null and _quality.changed.is_connected(_sync_quality):
		_quality.changed.disconnect(_sync_quality)
	if Preferences.events.ui_motion_changed.is_connected(_motion_changed):
		Preferences.events.ui_motion_changed.disconnect(_motion_changed)
	if is_instance_valid(viewport): viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
