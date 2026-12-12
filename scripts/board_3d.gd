extends "res://scripts/board.gd"

# RESPONSIBILITY: Connect the optional 3D presentation to the existing board.
# DOES NOT: Redefine card rules, input or turn handling; these are inherited from board.gd.
const LightingRig = preload("res://scripts/presentation/lighting/light_rig.gd")
const BackdropBinding = preload("res://scripts/presentation/surfaces/backdrop_binding.gd")
const EnvironmentCatalog = preload("res://scripts/presentation/environments/environment_catalog.gd")
const EnvironmentBinding = preload("res://scripts/presentation/environments/environment_binding.gd")
const DEEP_SPACE_LIGHTING = preload("res://resources/presentation/lighting/stellar_foundry.tres")
var lighting_rig: LightingRig
var backdrop_binding: BackdropBinding
var environment_look: EnvironmentBinding
var _lighting_profile: LightingRig.Profile
var _visibility_lights: Dictionary[OmniLight3D, float] = {}
var _hull_accent_lights: Array[SpotLight3D] = []
var destruction_started: bool = false
var destruction_pending: bool = false
@export var cinematic_settings: Resource = preload("res://resources/presentation/battle_cinematics.tres")
var cinematic_director: Node
const CombatForecast = preload("res://scripts/combat/combat_forecast.gd")
const DisplayPolicy = preload("res://scripts/presentation/display_profile.gd")
var _beam_choreographed := false
var _skip_destruction_camera := false
var _camera_attack: Dictionary = {}
# Presentation latches only; rewards remain committed by Board._record_result.
var victory_started := false
var victory_pending := false
var emp_presented := false
var emp_pending := false
var victory_ready := false
var victory_transition: CanvasLayer
var lethal_cue_started := false
var lethal_music_pending := false
var lethal_delay_elapsed := false
var aftermath_destroyed := false
var aftermath_before := -1
var aftermath_after := -1
var aftermath_index := -1
var aftermath_profile: Resource
var aftermath_owner: Resource
var _impact_flash: CanvasLayer
const LETHAL_PAUSE := 0.075
const VICTORY_MUSIC_DELAY := 1.45



func refresh_display() -> void:
	if (
		not winner.is_empty() and result_cause == "hull" and not escaped_by_ftl
		and (player_hull <= 0 or enemy_hull <= 0) and not destruction_started
		and not resolving_card and not battle_effects.busy
	):
		destruction_started = true
		if battle_effects.enabled:
			_destroy_ships()
		elif not _presentation_locked() and not _skip_destruction_camera:
			var victim = $BattleView/Viewport/Battlefield.get_node("EnemyShip" if enemy_hull <= 0 else "PlayerShip")
			cinematic_director.attack(null,victim,true,false)
	if (
		_victory_eligible()
		and not victory_started
		and not destruction_pending
		and not resolving_card
		and not battle_effects.busy
		and not _presentation_locked()
	):
		victory_started = true
		victory_pending = true
		_present_victory.call_deferred()
	super.refresh_display()
	if is_instance_valid(cinematic_director): cinematic_director.mask_ui()
	if not is_instance_valid(cinematic_director) or not cinematic_director.active or cinematic_director.kind != "departure":
		$BattleView/Viewport/Battlefield/PlayerShip.engine_boost = false
	$BattleView/Viewport/Battlefield/PlayerShip.set_hull_strength(
		mini(player_hull, player_hull_capacity)
	)
	$BattleView/Viewport/Battlefield/EnemyShip.set_hull_strength(
		mini(enemy_hull, enemy_hull_capacity)
	)
	$BattleView/Viewport/Battlefield/PlayerShip.set_shield_strength(
		0 if modifier.shields_disabled() or (destruction_started and player_hull <= 0) else _visible_shields("player")
	)
	$BattleView/Viewport/Battlefield/EnemyShip.set_shield_strength(
		0 if modifier.shields_disabled() or (destruction_started and enemy_hull <= 0) or (
			is_instance_valid(cinematic_director) and is_instance_valid(cinematic_director.emp_effect)
			and cinematic_director.emp_effect._disabled
		) else _visible_shields("enemy")
	)
	if _preview_applied and not winner.is_empty() and not cinematic_director.active:
		_restore_classic_camera()
	_update_camera_button()


func _visible_shields(side: String) -> int:
	return _trap_shield_preview.value if _trap_shield_preview.get("side") == side else get(side + "_shields")


func _display_snapshot() -> Dictionary:
	var data: Dictionary = super._display_snapshot()
	data.emp_cinematic = emp_presented
	data.emp_pending = emp_pending
	var camera_busy: bool = (
		(is_instance_valid(cinematic_director) and cinematic_director.active)
		or (victory_pending and not victory_ready) or emp_pending
	)
	data.effects_busy = data.effects_busy or destruction_pending or camera_busy
	data.resolving_card = data.resolving_card or camera_busy
	data.destruction_presenting = (
		destruction_pending
		or (
			is_instance_valid(cinematic_director)
			and cinematic_director.kind == "destruction"
			and (cinematic_director.active or victory_pending)
		)
	)
	return data


func _destroy_ships() -> void:
	destruction_pending = true
	_ensure_destruction_camera()
	var animation := create_tween()
	# Only terminal destruction presentation follows the cinematic playback speed.
	if cinematic_director.active and cinematic_director.kind == "destruction":
		animation.set_speed_scale(maxf(0.1, cinematic_settings.playback_speed))
	for pair in [["PlayerShip", player_hull], ["EnemyShip", enemy_hull]]:
		if pair[1] <= 0:
			$BattleView/Viewport/Battlefield.get_node(pair[0]).animate_destruction(animation)
	await animation.finished
	destruction_pending = false
	if is_instance_valid(cinematic_director): cinematic_director.release_destruction()
	refresh_display()


# EDIT: Each scene is an independent battlefield layout for this setup selection.
# Keep Camera3D, MeshInstance3D, PlayerShip and EnemyShip node names for board wiring.
const BATTLEFIELDS = [
	preload("res://scenes/battlefield_3d.tscn"),
	preload("res://scenes/battlefield_asteroid_belt.tscn"),
	preload("res://scenes/battlefield_ion_storm.tscn"),
	preload("res://scenes/battlefield_solar_flare.tscn"),
	preload("res://scenes/battlefield_nebula.tscn"),
	preload("res://scenes/battlefield_temporal_rift.tscn"),
	preload("res://scenes/battlefield_metal_storm.tscn"),
	preload("res://scenes/battlefield_psionic_storm.tscn")
]
const PLANETARY_BATTLEFIELD = preload("res://scenes/battlefield_planetary_orbit.tscn")
const PLAYER_HULL_LIGHT_LAYER := 1 << 18
const ENEMY_HULL_LIGHT_LAYER := 1 << 19

## TUNE: Optional normal-only override; empty randomizes Deep Space / Planetary Orbit.
## Drag battlefield_planetary_orbit.tscn here to use that normal variant. No gameplay RNG or modifier changes.
@export var normal_battlefield: PackedScene


# Install the selected battlefield/model before child _ready callbacks cache presentation nodes.
func _enter_tree() -> void:
	super._enter_tree()
	# Replace before child _ready callbacks cache the ships for visual effects.
	var selection: int = clampi(int(setup_settings.get("modifier", 0)), 0, BATTLEFIELDS.size() - 1)

	var viewport = $BattleView/Viewport
	var previous = viewport.get_node("Battlefield")
	viewport.remove_child(previous)
	previous.free()
	var scene: PackedScene = (
		normal_battlefield
		if selection == 0 and normal_battlefield != null
		else BATTLEFIELDS[selection]
	)
	if selection == 0 and normal_battlefield == null:
		var visual_rng := RandomNumberGenerator.new()
		visual_rng.randomize()
		if visual_rng.randi_range(0, 1) == 1:
			scene = PLANETARY_BATTLEFIELD
	var battlefield = scene.instantiate()
	battlefield.name = "Battlefield"
	for pair in [["PlayerShip", player_ship_data], ["EnemyShip", enemy_ship_data]]:
		var data = pair[1]
		if data != null and data.model_scene != null:
			var old = battlefield.get_node(pair[0])
			var location = old.transform
			battlefield.remove_child(old)
			old.free()
			var model = data.model_scene.instantiate()
			model.name = pair[0]
			# Arena instances supply pose; the model supplies its authored size.
			# Strip fallback scaling so it is not multiplied into a custom model.
			location.basis = location.basis.orthonormalized()
			model.transform = location * model.transform
			battlefield.add_child(model)
	viewport.add_child(battlefield)
	$BattleView.set_environment(selection)


var backdrop_scale: Vector3
var backdrop: MeshInstance3D
var battle_camera: Camera3D
var baseline_fov: float
var _defense_offset := 0.0

# Temporary, battle-local shot selection. The cinematic director still owns
# every scripted shot and receives the original authored resting camera.
const CAMERA_NAMES := ["Classic", "Elevated", "Telephoto", "Rear quarter"]
var camera_preview_index := 0
var _camera_button: Button
var _classic_pose: Transform3D
var _classic_backdrop: Transform3D
var _classic_backdrop_scale: Vector3
var _classic_fov: float
var _preview_applied := false


func _ready() -> void:
	preload("res://scripts/presentation/permanent_rim.gd").apply_tree($BattleView/Viewport/Battlefield)
	var camera: Camera3D = $BattleView/Viewport/Battlefield/Camera3D
	var field := camera.get_parent()
	var environment_profile := EnvironmentCatalog.for_scene(field.scene_file_path)
	# Keep the existing 16:9 framing, then reveal more horizontally on wider screens.
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov) * 0.5) / (1280.0 / 395.0)))
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
	battle_camera = camera
	baseline_fov = camera.fov
	backdrop = $BattleView/Viewport/Battlefield/MeshInstance3D
	if environment_profile != null:
		lighting_rig = LightingRig.new(field.get_node("WorldEnvironment"),
			field.get_node("Sun"), field.get_node("RimLight"))
		backdrop_binding = BackdropBinding.new(backdrop)
		environment_look = EnvironmentBinding.new(field, backdrop_binding)
		set_environment_profile(environment_profile)
	backdrop_scale = backdrop.scale
	_classic_pose = camera.global_transform
	_classic_backdrop = backdrop.transform
	_classic_backdrop_scale = backdrop.scale
	_classic_fov = camera.fov
	resized.connect(_fit_backdrop)
	_fit_backdrop()
	# Create the curtain first so the director cancels before it exits the tree.
	victory_transition = preload("res://scripts/presentation/star_system/white_transition.gd").new()
	add_child(victory_transition)
	victory_transition.layer = 301
	victory_transition.curtain.color = Color(1,1,1,0)
	cinematic_director = preload("res://scripts/presentation/battle_cinematic_director.gd").new()
	cinematic_director.settings = cinematic_settings
	add_child(cinematic_director)
	cinematic_director.configure(self,camera,backdrop,$BattleView)
	# Concentrate the visible shell at the rim while retaining the authored
	# geometry that covers hull details and recoil.
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.shield_material.set_shader_parameter("rim_power", 4.6)
	cinematic_director.stage_changed.connect(func(stage: String):
		if stage == "emp_discharge":
			$FTLPanel.discharge()
			hud.emp_interference())
	cinematic_director.intro_hud_ready.connect(func():
		if InterfaceMotion.allowed():
			cinematic_director.release_intro_hud(hud.boot_targets() + [interface_motion])
			interface_motion.input_skip_enabled = false
			_start_hud_boot())
	cinematic_director.started.connect(func():
		if _preview_applied: _restore_classic_camera()
		if is_instance_valid(_camera_button): _camera_button.hide()
		if environment_look != null and cinematic_director.kind in ["introduction", "destruction", "departure"]:
			if CardPreferences.battle_vfx() and CardPreferences.ui_motion() > 0:
				environment_look.transition(self, true, true)
		if hud != null:
			hud.set_panels_locked(true, true))
	battle_effects.weapon_presented.connect(func(_side, weapon):
		if weapon == "beam" and _beam_choreographed: cinematic_director.beam_launched())
	cinematic_director.settled.connect(func():
		if environment_look != null and not cinematic_director.active:
			environment_look.transition(self, false, CardPreferences.ui_motion() > 0)
		if is_inside_tree() and hud != null and not cinematic_director.exiting:
			if not cinematic_director.active and winner.is_empty() and camera_preview_index != 0:
				_apply_preview_camera()
			refresh_display())
	engine_light = get_node_or_null("BattleView/Viewport/Battlefield/PlayerShip/Body/OmniLight3D")
	if engine_light:
		engine_base_energy = engine_light.light_energy
	super._ready()
	# Modifier scenery opts into the same isolated, shadowless hull fills.
	if (
		camera.get_parent().scene_file_path in [BATTLEFIELDS[0].resource_path, PLANETARY_BATTLEFIELD.resource_path]
		or camera.get_parent().has_node("EnvironmentGeometry")
	):
		for light: OmniLight3D in [
			cinematic_director.player.add_visibility_light(PLAYER_HULL_LIGHT_LAYER),
			cinematic_director.enemy.add_visibility_light(ENEMY_HULL_LIGHT_LAYER),
		]:
			if lighting_rig != null:
				_visibility_lights[light] = light.light_energy
		_update_visibility_lights()
	for pair in [["PlayerShip", player_ship_data], ["EnemyShip", enemy_ship_data]]:
		if pair[1] != null:
			$BattleView/Viewport/Battlefield.get_node(pair[0]).set_hull_color(pair[1].hull_color)
	if lighting_rig != null:
		set_revised_materials(true)
	if _lighting_profile == DEEP_SPACE_LIGHTING:
		_hull_accent_lights = cinematic_director.player.add_hull_accent_lights(PLAYER_HULL_LIGHT_LAYER)
		_update_visibility_lights()
	_install_camera_button()
	_fit_ftl()


# Environment changes stay inside the presentation owners.
func set_environment_profile(profile: EnvironmentBinding.Profile) -> bool:
	if environment_look == null or not set_lighting_profile(profile.lighting if profile != null else null):
		return false
	environment_look.apply(profile, OS.has_feature("android"))
	return true


func set_lighting_profile(profile: LightingRig.Profile) -> bool:
	if lighting_rig == null or (is_instance_valid(cinematic_director) and cinematic_director.active):
		return false
	_lighting_profile = profile
	lighting_rig.apply(profile)
	_update_visibility_lights()
	return true


func _update_visibility_lights() -> void:
	for light: OmniLight3D in _visibility_lights:
		light.light_energy = _lighting_profile.local_fill_energy if _lighting_profile != null else _visibility_lights[light]
	for light in _hull_accent_lights:
		light.visible = _lighting_profile == DEEP_SPACE_LIGHTING and cinematic_director.player.body.visible


func set_revised_materials(enabled: bool) -> void:
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.apply_surface_set(ship.authored_surface_set() if enabled else null)


func _fit_backdrop() -> void:
	# Android reduces 3D supersampling without changing viewport/UI dimensions.
	# Other platforms retain the existing display density policy.
	var viewport: SubViewport = $BattleView/Viewport
	var render_scale := DisplayPolicy.battle_render_scale(get_window(), OS.has_feature("android"))
	if not is_equal_approx(viewport.scaling_3d_scale, render_scale):
		viewport.scaling_3d_scale = render_scale
	# The flat starfield must cover the extra camera view as well as the viewport.
	var height_scale: float = maxf(1.0, (size.y - 325.0) / 395.0)
	var fitted_fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(baseline_fov) * 0.5) * height_scale))
	if DisplayPolicy.active(get_window()):
		fitted_fov = DisplayPolicy.desktop_battle_fov(baseline_fov, size)
	var fitted_scale := backdrop_scale
	if not backdrop.get_meta("infinite_panorama", false):
		fitted_scale *= maxf(height_scale, size.x / 1280.0)
	if is_instance_valid(cinematic_director) and cinematic_director.active:
		cinematic_director.default_fov = fitted_fov
		cinematic_director.default_backdrop_scale = fitted_scale
	else:
		battle_camera.fov = fitted_fov
		backdrop.scale = fitted_scale
	_classic_fov = fitted_fov
	_classic_backdrop_scale = fitted_scale
	if _preview_applied and not cinematic_director.active:
		_restore_classic_camera()
		_apply_preview_camera()
	_fit_ftl()


func _install_camera_button() -> void:
	_camera_button = Button.new()
	_camera_button.name = "PreviewCamera"
	_camera_button.focus_mode = Control.FOCUS_NONE
	_camera_button.custom_minimum_size = Vector2(108, 48)
	preload("res://scripts/ui/encounter_presentation.gd").action(_camera_button)
	add_child(_camera_button)
	_camera_button.pressed.connect(func(): set_preview_camera((camera_preview_index + 1) % CAMERA_NAMES.size()))
	_fit_camera_button()
	_update_camera_button()


func _fit_camera_button() -> void:
	if not is_instance_valid(_camera_button): return
	var bounds := _battle_bounds()
	_camera_button.size = _camera_button.custom_minimum_size
	_camera_button.position = Vector2(bounds.get_center().x - _camera_button.size.x * 0.5, bounds.position.y + 76.0)


func _camera_switch_allowed() -> bool:
	return is_instance_valid(cinematic_director) and not cinematic_director.exiting and winner.is_empty() \
		and not resolving_card and not battle_effects.busy and not _presentation_locked() and not checkpoint_exit


func _update_camera_button() -> void:
	if not is_instance_valid(_camera_button): return
	_camera_button.text = "CAM %d/%d" % [camera_preview_index + 1, CAMERA_NAMES.size()]
	_camera_button.tooltip_text = "Camera: " + CAMERA_NAMES[camera_preview_index] + " — tap to cycle"
	_camera_button.visible = winner.is_empty() and not cinematic_director.active and not cinematic_director.exiting
	_camera_button.disabled = not _camera_switch_allowed()


func set_preview_camera(index: int) -> bool:
	if not _camera_switch_allowed() or index < 0 or index >= CAMERA_NAMES.size(): return false
	_restore_classic_camera()
	# Cache the classic ship spacing for the HUD before the angle changes.
	_defense_flank_offset()
	camera_preview_index = index
	if index != 0: _apply_preview_camera()
	_update_camera_button()
	return true


func _restore_classic_camera() -> void:
	battle_camera.global_transform = _classic_pose
	battle_camera.fov = _classic_fov
	backdrop.transform = _classic_backdrop
	backdrop.scale = _classic_backdrop_scale
	_preview_applied = false


func _apply_preview_camera() -> void:
	if camera_preview_index == 0 or cinematic_director.active or not winner.is_empty(): return
	var player: Node3D = cinematic_director.player
	var enemy: Node3D = cinematic_director.enemy
	var axis := enemy.global_position - player.global_position
	axis.y = 0.0
	if axis.length_squared() < 0.001: return
	axis = axis.normalized()
	var side := axis.cross(Vector3.UP)
	# Keep both ships in the same left/right order as the classic camera.
	if side.dot(_classic_pose.basis.z) < 0.0: side = -side
	# Fit actual individual hull bounds instead of one large world-axis box
	# around both shields. These are detail shots, so shield edges and some
	# extremities may leave the frame; both ship centers must stay visible.
	var points: Array[Vector3] = []
	var centers: Array[Vector3] = []
	var bounds: AABB = player.global_transform * player.measure_hull()
	for ship in [player, enemy]:
		var hull: AABB = ship.measure_hull()
		bounds = bounds.merge(ship.global_transform * hull)
		centers.append(ship.to_global(hull.get_center()))
		for i in range(8):
			points.append(ship.to_global(hull.get_endpoint(i)))
	var center := bounds.get_center()
	# Elevated port-side detail, low opposite three-quarter telephoto,
	# and a more intimate player-rear confrontation shot.
	var direction := (-axis * 0.12 + side + Vector3.UP * 0.70).normalized()
	var fov := maxf(_classic_fov, 23.0)
	match camera_preview_index:
		2:
			direction = (axis * 0.68 + side - Vector3.UP * 0.27).normalized()
			fov = maxf(7.0, _classic_fov * 0.62)
		3:
			direction = (-axis * 1.45 + side * 0.65 + Vector3.UP * 0.28).normalized()
			fov = maxf(_classic_fov, 26.0)
			center = center.lerp(centers[0], 0.12)
	var basis := Transform3D(Basis.IDENTITY, center + direction).looking_at(center, Vector3.UP).basis
	var view_size: Vector2 = $BattleView/Viewport.get_visible_rect().size
	var tan_v := tan(deg_to_rad(fov * 0.5))
	var tan_h := tan_v * view_size.x / maxf(1.0, view_size.y)
	var fit_distance := 0.0
	var nearest_safe := 0.0
	for world_point in points:
		var point := world_point - center
		var required := maxf(absf(point.dot(basis.x)) / maxf(0.001, tan_h),
			absf(point.dot(basis.y)) / maxf(0.001, tan_v))
		fit_distance = maxf(fit_distance, point.dot(basis.z) + required)
		nearest_safe = maxf(nearest_safe, point.dot(basis.z) + 1.0)
	# Intentionally tighter than the full-hull fit. Keep the camera outside
	# the hulls and reserve the inner 84% of the frame for both hull centers.
	var distance := maxf(nearest_safe, fit_distance * 0.80)
	for world_center in centers:
		var point := world_center - center
		var required := maxf(absf(point.dot(basis.x)) / maxf(0.001, tan_h * 0.84),
			absf(point.dot(basis.y)) / maxf(0.001, tan_v * 0.84))
		distance = maxf(distance, point.dot(basis.z) + maxf(1.0, required))
	cinematic_director._set_camera(Transform3D(basis, center + direction * distance), fov)
	_preview_applied = true


func _defense_flank_offset() -> float:
	# Measure the authored ship regions in the resting camera. Keep the HUD
	# steady while a cinematic temporarily moves that camera or either ship.
	if _preview_applied or (is_instance_valid(cinematic_director) and cinematic_director.active):
		return _defense_offset if _defense_offset > 0.0 else super._defense_flank_offset()
	var viewport_size := battle_camera.get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0: return super._defense_flank_offset()
	var battlefield := battle_camera.get_parent()
	var player_x := battle_camera.unproject_position(battlefield.get_node("PlayerShip").global_position).x
	var enemy_x := battle_camera.unproject_position(battlefield.get_node("EnemyShip").global_position).x
	_defense_offset = absf(enemy_x - player_x) * 0.5 * $BattleView.size.x / viewport_size.x
	return _defense_offset


## TUNE: Engine light factors relative to its scene-authored brightness.
@export var engine_offline_factor: float = 0.3
@export var engine_ready_factor: float = 1.4
@export var engine_pulse_depth: float = 0.10
@export var engine_pulse_speed: float = 2.0
var engine_light: OmniLight3D
var engine_base_energy: float = 0.0
var engine_phase: float = 0.0


func _process(delta: float) -> void:
	if not engine_light:
		return
	engine_phase += delta * engine_pulse_speed
	var factor: float = engine_offline_factor if ftl.disabled_turns > 0 else 1.0
	if ftl.can_warp():
		factor = engine_ready_factor * (1.0 + engine_pulse_depth * sin(engine_phase))
	engine_light.light_energy = engine_base_energy * factor


func _fit_ftl() -> void:
	# Shared HUD placement is independent of camera and idle motion.
	_fit_allocation_button()
	_fit_camera_button()

func _begin_battle_presentation() -> void:
	await cinematic_director.introduction(
		enemy_ship_data.ship_name if enemy_ship_data != null else "Enemy Ship",
		enemy_ship_data.subtitle if enemy_ship_data != null else "Unknown Vessel"
	)
	if is_inside_tree() and not is_queued_for_deletion() and not checkpoint_exit and not cinematic_director.exiting:
		interface_motion.input_skip_enabled = true
		if cinematic_director.skipped:
			interface_motion.boot_started = true
			interface_motion.finish_boot()
		await super._begin_battle_presentation()

func _begin_emp_presentation() -> void:
	if not is_instance_valid(cinematic_director) or not cinematic_director.allowed():
		super._begin_emp_presentation()
		return
	emp_presented = true
	# The director cancels any old presentation before acquiring the camera.
	# Keep the committed result masked through that handoff as well.
	emp_pending = true
	await cinematic_director.emp_victory(ftl.rng.seed)
	emp_pending = false
	if is_inside_tree() and not is_queued_for_deletion() and not checkpoint_exit and not cinematic_director.exiting:
		refresh_display()


func _presentation_locked() -> bool:
	return super._presentation_locked() or victory_pending or emp_pending or (is_instance_valid(cinematic_director) and cinematic_director.active)

func _prepare_beam_presentation(side: String, card: Resource) -> float:
	if not cinematic_director.allowed(): return 0.0
	var other := "enemy" if side == "player" else "player"
	var forecast := CombatForecast.predict(card, ship_snapshot(side), ship_snapshot(other), modifier.forecast_context())
	var cinematic: bool = forecast.outcomes.any(func(outcome):
		var damage: int = outcome.damage.get("direct_damage", 0)
		return damage >= cinematic_settings.heavy_beam_threshold or (damage > 0 and outcome.target.hull <= 0))
	if not cinematic: return 0.0
	_beam_choreographed = true
	var actor: Node3D = cinematic_director.player if side == "player" else cinematic_director.enemy
	var victim: Node3D = cinematic_director.enemy if side == "player" else cinematic_director.player
	await cinematic_director.beam_charge(actor, victim)
	return cinematic_settings.duration(cinematic_settings.beam_turn_seconds) if cinematic_director.active and not cinematic_director.skipped else 0.0

func _beam_reached_target() -> void:
	if _beam_choreographed: cinematic_director.beam_impact()

func _card_resolution_presented(side: String, _damage: int, _discard: bool) -> void:
	_camera_attack = {"actor": side, "presented": false}
	_try_attack_camera()

func _committed_damage_presented() -> void:
	_try_attack_camera()

func _try_attack_camera() -> void:
	if not is_instance_valid(cinematic_director) or cinematic_director.exiting: return
	if _camera_attack.is_empty() or _camera_attack.presented or not damage_timeline.pending.is_empty(): return
	var destroyed: bool = not winner.is_empty() and result_cause == "hull" and not escaped_by_ftl
	if not destroyed: return
	_camera_attack.presented = true
	if _beam_choreographed:
		_skip_destruction_camera = true
		if battle_effects.enabled: cinematic_director.finish_beam(true)
		return
	var actor: Node3D = $BattleView/Viewport/Battlefield.get_node("PlayerShip" if _camera_attack.actor == "player" else "EnemyShip")
	var victim: Node3D = $BattleView/Viewport/Battlefield.get_node("EnemyShip" if _camera_attack.actor == "player" else "PlayerShip")
	if destroyed: victim = $BattleView/Viewport/Battlefield.get_node("EnemyShip" if enemy_hull <= 0 else "PlayerShip")
	cinematic_director.attack(actor,victim,destroyed,destroyed and battle_effects.enabled)

func _ensure_destruction_camera() -> void:
	if _skip_destruction_camera or not is_instance_valid(cinematic_director) or cinematic_director.exiting or cinematic_director.active: return
	var victim: Node3D = $BattleView/Viewport/Battlefield.get_node("EnemyShip" if enemy_hull <= 0 else "PlayerShip")
	cinematic_director.attack(null,victim,true,true)

func _wait_action_presentation() -> void:
	if _beam_choreographed:
		if cinematic_director.active and cinematic_director.kind == "heavy_beam":
			await cinematic_director.finish_beam(false)
		_beam_choreographed = false
	while _presentation_locked() and cinematic_director.kind != "destruction":
		await cinematic_director.settled
	_camera_attack = {}

func play_victory_departure(transition: CanvasLayer) -> bool:
	return await cinematic_director.departure(transition)


func _victory_eligible() -> bool:
	return (
		is_instance_valid(cinematic_director)
		and cinematic_director.enabled()
		and result_recorded
		and winner == "player"
		and player_hull > 0
		and not escaped_by_ftl
	)


func _present_victory() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or checkpoint_exit:
		return
	# Rewards are revealed over the surviving ship. Departure is owned by the
	# continuation path, never by the result reveal.
	victory_ready = true
	victory_pending = false
	_play_lethal_music_if_ready()
	refresh_display()


func _record_result() -> void:
	var new_win := not result_recorded and not checkpoint_exit and winner == "player"
	var lethal := new_win and result_cause == "hull" and enemy_hull <= 0
	if lethal:
		_start_lethal_cue()
	if new_win and expedition != null:
		aftermath_owner = expedition
		aftermath_index = expedition.active_battle
		aftermath_profile = enemy_ship_data
		aftermath_before = _strategic_enemy_total()
		aftermath_destroyed = lethal
	super._record_result()
	if new_win and expedition != null:
		aftermath_after = _strategic_enemy_total()


func _strategic_enemy_total() -> int:
	if expedition.is_defense() and expedition.defense != null:
		var count := 0
		for unit in expedition.defense.units:
			if unit.status in ["active", "reserve"]:
				count += 1
		return count
	if expedition.is_warzone() and expedition.warzone != null:
		var count := 0
		for fleet in expedition.warzone.fleets:
			if fleet.side != "allied" and expedition.warzone.active(fleet):
				count += 1
		return count
	return -1


func _start_lethal_cue() -> void:
	if lethal_cue_started:
		return
	lethal_cue_started = true
	# Stop combat music synchronously at the authoritative hull-zero boundary.
	var music := get_node_or_null("/root/Music")
	if not is_instance_valid(music): return
	music.play_result(false)
	if not is_instance_valid(cinematic_director) or not cinematic_director.allowed():
		return
	lethal_music_pending = true
	# Scene-owned delay; freeing the board cancels this callback. Never interrupt
	# another screen's music if the player leaves or changes scene meanwhile.
	var cue := create_tween().set_ignore_time_scale(true)
	cue.tween_interval(VICTORY_MUSIC_DELAY)
	cue.tween_callback(func():
		lethal_delay_elapsed = true
		_play_lethal_music_if_ready())
	if cinematic_director.Preferences.ui_motion() == 0:
		return
	# Freeze the last rendered 3D frame for a few frames, without touching
	# global Engine.time_scale, combat timers, physics or save state.
	var viewport: SubViewport = $BattleView/Viewport
	var previous_mode := viewport.render_target_update_mode
	var previous_process := viewport.process_mode
	viewport.process_mode = Node.PROCESS_MODE_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_impact_flash = CanvasLayer.new()
	_impact_flash.layer = 350
	add_child(_impact_flash)
	var flash := ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 1, 1, 0.28)
	_impact_flash.add_child(flash)
	var pulse := create_tween().set_ignore_time_scale(true)
	pulse.tween_interval(LETHAL_PAUSE)
	pulse.tween_callback(func():
		viewport.process_mode = previous_process
		viewport.render_target_update_mode = previous_mode)
	pulse.tween_property(flash, "color:a", 0.0, 0.09)
	pulse.tween_callback(_impact_flash.queue_free)


func _play_lethal_music_if_ready() -> void:
	# Leave the impact and destruction audible. Cue the victory theme at the
	# first result beat, never earlier than the authored silence interval.
	if not lethal_music_pending or not lethal_delay_elapsed or not victory_ready:
		return
	lethal_music_pending = false
	if checkpoint_exit or is_queued_for_deletion() or result_music_started:
		return
	var music := get_node_or_null("/root/Music")
	if is_instance_valid(music) and music.current_track.is_empty():
		result_music_started = true
		music.play_result(true, enemy_ship_data.enemy_rank if enemy_ship_data != null else 0)


func _result_music_allowed() -> bool:
	return not lethal_music_pending
