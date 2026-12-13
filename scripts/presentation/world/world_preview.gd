extends Node3D
## An audition in the Lab's existing SubViewport. It accepts scene inputs
## without constructing an expedition or writing preferences.

const Menu := preload("res://scenes/main_menu_3d.tscn")
const Models := preload("res://scripts/presentation/star_system/destination_models.gd")
const Planets := preload("res://scripts/presentation/star_system/planet_models.gd")
const Settings := preload("res://scripts/presentation/star_system/map_settings.gd")
const Station := preload("res://scripts/presentation/world/station_presentation.gd")
const Backdrop := preload("res://scripts/presentation/surfaces/backdrop_binding.gd")
const Rig := preload("res://scripts/presentation/lighting/light_rig.gd")
const Propulsion := preload("res://scripts/presentation/spacecraft_propulsion.gd")
const Views := ["Hangar", "Trade outpost", "Research station", "Extraction facility", "Defense platform", "Orbital ring"]
const KINDS := ["", "trading_outpost", "research_station", "mining_operation", "distress_signal", ""]
const BACKDROPS := [
	preload("res://resources/presentation/backdrops/aureline_playable.tres"),
	preload("res://resources/presentation/backdrops/iris_playable.tres"),
	preload("res://resources/presentation/backdrops/umber_playable.tres"),
	preload("res://resources/presentation/backdrops/kenney_dust_band.tres"),
]
const LIGHT := preload("res://resources/presentation/lighting/aureline.tres")
const PLANET := preload("res://resources/presentation/environments/aureline_giant.tres")

var ship_profile: Resource
var camera: Camera3D
var content: Node3D
var station: Station
var planet: Node3D
var hangar: Node3D
var craft: Node3D
var compact := false
var animate := true
var _elapsed := 0.0
var _playback: Tween


static func sky_names() -> Array:
	return BACKDROPS.map(func(look): return look.title)


func show_case(view: int, options: Dictionary) -> void:
	_clear()
	animate = bool(options.get("motion", true))
	compact = bool(options.get("compact", OS.has_feature("android")))
	var revised := bool(options.get("revised", true))
	content = Node3D.new()
	add_child(content)
	if view == 0:
		_show_hangar(revised)
		return
	var decoration := Node3D.new()
	content.add_child(decoration)
	if view == 5:
		station = Station.new()
		station.profile = Station.preset(Station.Profile.Form.ORBITAL_RING)
		station.compact = compact
		station.rotation = Vector3(1.05, -0.31, 0.23)
		decoration.add_child(station)
	else:
		var random := RandomNumberGenerator.new()
		random.seed = 4702
		var model := Models.build({"model_kind": KINDS[view]}, random, null, revised, compact)
		decoration.add_child(model)
		station = model.get_node_or_null("StationPresentation") as Station
	camera = Camera3D.new()
	camera.fov = 43.0
	camera.far = 750.0
	content.add_child(camera)
	camera.make_current()
	_look(int(options.get("angle", 0)))
	_build_light()
	var sky := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 600.0
	sphere.height = 1200.0
	sphere.radial_segments = 12
	sphere.rings = 6
	sky.mesh = sphere
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/battle_space_sky.gdshader")
	sky.material_override = sky_material
	content.add_child(sky)
	var sky_index := clampi(int(options.get("sky", 0)), 0, BACKDROPS.size() - 1)
	var binding := Backdrop.new(sky)
	binding.apply(BACKDROPS[sky_index], compact)
	binding.set_treatment(0.8)
	if options.get("planet", true):
		var tuning := Settings.new()
		tuning.refined_world = revised
		tuning.atmospheres_enabled = false
		planet = Planets.build({"index": 0, "rotation": 1.4, "radius": 4.0, "type": "gas_giant", "material_seed": 4702}, tuning)
		planet.get_node("Surface").material_override = PLANET
		planet.position = Vector3(3.5, -6.5 + float(options.get("planet_height", 0.0)), -14.0)
		content.add_child(planet)


func _show_hangar(revised: bool) -> void:
	var menu := Menu.instantiate()
	menu.prepare_hangar_preview()
	content.add_child(menu)
	menu.hangar.revised = revised
	menu.hangar.compact = compact
	menu.populate([ship_profile])
	menu.select_ship(0, true)
	menu.set_process(false)
	camera = menu.camera
	camera.make_current()
	hangar = menu.hangar
	craft = menu.selected_model.get_child(0)


func _build_light() -> void:
	var key := DirectionalLight3D.new()
	var fill := DirectionalLight3D.new()
	content.add_child(key)
	content.add_child(fill)
	var preview_world := WorldEnvironment.new()
	var rig := Rig.new(preview_world, key, fill)
	rig.apply(LIGHT)
	key.shadow_enabled = false
	fill.shadow_enabled = false
	camera.environment = preview_world.environment
	preview_world.free()


func _look(index: int) -> void:
	var positions := [Vector3(4.05, 2.45, 5.3), Vector3(-4.7, 0.47, 5.85), Vector3(3.4, 5.95, 4.4)]
	camera.position = positions[clampi(index, 0, positions.size() - 1)]
	camera.look_at(Vector3(0, 0.06, 0))


func play_travel(audible: bool) -> void:
	if not is_instance_valid(content) or not animate: return
	if _playback != null and _playback.is_valid(): _playback.kill()
	if is_instance_valid(hangar):
		_playback = create_tween().set_trans(Tween.TRANS_SINE)
		_playback.tween_method(hangar.launch_open, 0.0, 1.0, 1.5)
		craft.set_propulsion(Propulsion.Mode.ACCELERATE, 0.66, 0.55 if audible else 0.0)
		_playback.tween_callback(func(): craft.set_propulsion(Propulsion.Mode.STANDBY, 0.08, 0.0))
		return
	if not is_instance_valid(craft):
		craft = Models.ship(ship_profile, true)
		craft.scale = Vector3.ONE * 0.31
		content.add_child(craft)
	var port := station.get_node_or_null("DockingPort") as Marker3D if is_instance_valid(station) else null
	var stop := content.to_local(port.global_position) if port != null else Vector3(0, -0.3, 1.62)
	var start := stop + Vector3(1.62, 0.9, 3.8)
	craft.position = start
	craft.basis = Basis(Quaternion(Vector3.RIGHT, start.direction_to(stop))).scaled_local(Vector3.ONE * 0.31)
	var model := craft.get_child(0)
	model.set_propulsion(Propulsion.Mode.ACCELERATE, 0.52, 0.55 if audible else 0.0, true)
	_playback = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_playback.tween_property(craft, "position", stop, 1.45)
	_playback.parallel().tween_method(func(t: float):
		model.set_propulsion(Propulsion.Mode.DECELERATE, lerpf(0.52, 0.08, t),
			(1.0 - t) * 0.48 if audible else 0.0), 0.0, 1.0, 1.45)
	_playback.tween_callback(func(): model.set_propulsion(Propulsion.Mode.STANDBY, 0.06, 0.0))


func _process(delta: float) -> void:
	if not animate: return
	_elapsed += delta
	if is_instance_valid(station): station.pose_activity(_elapsed)
	if is_instance_valid(hangar) and (_playback == null or not _playback.is_running()): hangar.idle(delta)


func _clear() -> void:
	if _playback != null and _playback.is_valid(): _playback.kill()
	_playback = null
	# Retire the camera override before its content and viewport are destroyed.
	# A replacement camera should never inherit a retiring preview environment.
	if is_instance_valid(camera):
		if camera.is_current(): camera.clear_current(false)
		camera.environment = null
	camera = null
	if is_instance_valid(content):
		content.hide()
		content.process_mode = Node.PROCESS_MODE_DISABLED
		content.queue_free()
	content = null
	station = null
	planet = null
	hangar = null
	craft = null
	_elapsed = 0.0


func _exit_tree() -> void:
	if _playback != null and _playback.is_valid(): _playback.kill()
	_playback = null
