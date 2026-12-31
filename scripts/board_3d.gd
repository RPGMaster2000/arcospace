extends "res://scripts/board.gd"

const CombatForecast = preload("res://scripts/combat/combat_forecast.gd")

# RESPONSIBILITY: Connect the optional 3D presentation to the existing board.
# DOES NOT: Redefine card rules, input or turn handling; these are inherited from board.gd.
const LightingRig = preload("res://scripts/presentation/lighting/light_rig.gd")
const CameraFraming = preload("res://scripts/presentation/cameras/camera_framing.gd")
const Drift = preload("res://scripts/presentation/cameras/cinematic_drift.gd")
const InterfaceDesign = preload("res://scripts/ui/battle_interface_profile.gd")
const DEFAULT_INTERFACE = preload("res://resources/presentation/battle_interface.tres")
const DEFAULT_DRIFT = preload("res://resources/presentation/cameras/cinematic_drift.tres")
const DockLayout = preload("res://scripts/ui/battle_layout.gd")
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const CameraShots = preload("res://resources/presentation/cameras/spacecraft_shots.tres")
const TopDownShot = preload("res://resources/presentation/cameras/top_down.tres")
const CameraTypography = preload("res://scripts/ui/holographic/typography.gd")
const BackdropBinding = preload("res://scripts/presentation/surfaces/backdrop_binding.gd")
const ShipEventReadouts = preload("res://scripts/ui/ship_event_readouts.gd")
const EnvironmentCatalog = preload("res://scripts/presentation/environments/environment_catalog.gd")
const EnvironmentBinding = preload("res://scripts/presentation/environments/environment_binding.gd")
const BattleStardust = preload("res://scripts/presentation/battle_stardust.gd")
const StarfrontSkyArt = preload("res://resources/presentation/starfront_art_profile.tres")
const ContactLook = preload("res://scripts/presentation/environments/contact_look.gd")
const DEEP_SPACE_LIGHTING = preload("res://resources/presentation/lighting/stellar_foundry.tres")
var lighting_rig: LightingRig
var ship_events: ShipEventReadouts
var _highlight_glow_audition: Variant = null
var backdrop_binding: BackdropBinding
var environment_look: EnvironmentBinding
var _lighting_profile: LightingRig.Profile
var _fill_sweep_phase := 0.0
var _fill_sweep_active := false
var _visibility_lights: Dictionary[OmniLight3D, float] = {}
var _hull_accent_lights: Array[SpotLight3D] = []
var destruction_started: bool = false
var destruction_pending: bool = false
@export var cinematic_settings: Resource = preload("res://resources/presentation/battle_cinematics.tres")
var cinematic_director: Node
var _battle_stardust: BattleStardust
const Graphics = preload("res://scripts/presentation/graphics_quality.gd")
var _quality: Graphics
var _resolution: Graphics.Resolution
const DisplayPolicy = preload("res://scripts/presentation/display_profile.gd")
var _beam_choreographed := false
var _skip_destruction_camera := false
var _camera_attack: Dictionary = {}
var scripted_heavy_camera := true
# Presentation latches only; rewards remain committed by Board._record_result.
var victory_started := false
var victory_pending := false
var emp_presented := false
var emp_pending := false
var victory_ready := false
var starfront_handoff := false
# A parked, battle-quality deployment can be promoted without rebuilding its World3D.
var engagement_preview := false
const EngagementChoreography = preload("res://scripts/presentation/star_system/engagement_choreography.gd")
const RearPropulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
var _rear_assessment_fov := 48.0
var engagement_orbit := 0.0
var engagement_bearing: Variant = null
var engagement_pursuit_bearing: Variant = null
var engagement_profile: Dictionary = {}
var engagement_progress := 0.0
var engagement_opening_active := false
var _engagement_sound_cut := -1.0
var _engagement_controls: Dictionary = {}
var _engagement_ship_rest: Dictionary = {}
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
	if engagement_preview: return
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
	var shields_available: bool = not modifier.shields_disabled()
	$BattleView/Viewport/Battlefield/PlayerShip.set_shield_enabled(shields_available)
	$BattleView/Viewport/Battlefield/EnemyShip.set_shield_enabled(shields_available)
	$BattleView/Viewport/Battlefield/PlayerShip.set_shield_strength(
		0 if not shields_available or (destruction_started and player_hull <= 0) else _visible_shields("player")
	)
	$BattleView/Viewport/Battlefield/EnemyShip.set_shield_strength(
		0 if not shields_available or (destruction_started and enemy_hull <= 0) or (
			is_instance_valid(cinematic_director) and is_instance_valid(cinematic_director.emp_effect)
			and cinematic_director.emp_effect._disabled
		) else _visible_shields("enemy")
	)
	if (_preview_applied or _default_shot_index != 0 or not _default_shot_blend.is_empty()) and not winner.is_empty() and not cinematic_director.active:
		_restore_classic_camera()
	_update_camera_button()
	_update_lighting_button()
	_update_hand_face()
	var boons: Dictionary = expedition.boons.owned if expedition != null else {}
	hud.update_boons(boons, is_instance_valid(overdrive_button) and not overdrive_button.disabled,
		not winner.is_empty() or _presentation_locked())
	# These late presentation refreshes can show controls after the first mask.
	if is_instance_valid(cinematic_director): cinematic_director.mask_ui()


func _visible_shields(side: String) -> int:
	if _trap_shield_preview.get("side") == side: return _trap_shield_preview.value
	var normal: int = get(side + "_shields")
	return command_director.visible_stat(side, "shields", normal) if command_director != null else normal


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
	var contact_look: Dictionary = battle_environment.get("local_presentation", {})
	if selection == 0 and normal_battlefield == null and not contact_look.is_empty():
		scene = PLANETARY_BATTLEFIELD if contact_look.orbit else BATTLEFIELDS[0]
	elif selection == 0 and normal_battlefield == null:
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

# Player selection is battle-local. Scripted sequences acquire the authored resting view.
var camera_preview_index := 0
var _camera_button: MenuButton
var _camera_menu_developer := false
var lighting_preview_index := 0
var _lighting_button: MenuButton
var _lighting_reference: Dictionary = {}
var _classic_pose: Transform3D
var _classic_backdrop: Transform3D
var _classic_backdrop_scale: Vector3
var _classic_fov: float
var _preview_applied := false
var _authored_pose: Transform3D
var _gameplay_pose: Transform3D
# Four settled card plays per resting composition. This is purely visual:
# manual presets, attack choreography and the live combat RNG are untouched.
const DEFAULT_SHOT_INTERVAL := 4
const DEFAULT_SHOT_SECONDS := 0.65
# yaw, pitch, camera distance and lens multipliers relative to the authored fit
const DEFAULT_SHOTS := [
	Vector4(0.0, 0.0, 1.0, 1.0),
	Vector4(10.0, -3.0, 0.94, 1.06),
	Vector4(-13.0, 4.0, 1.06, 0.97),
	Vector4(17.0, 2.0, 0.92, 1.10),
	Vector4(-7.0, -5.0, 1.04, 1.04),
]
var _default_shot_moves := 0
var _default_shot_requested := 0
var _default_shot_index := 0
var _default_shot_blend: Dictionary = {}
var _ship_bounds: Dictionary = {}
var _hud_mounts: Dictionary = {}
var _callout_slots: Dictionary = {}
var _spatial_positions: Dictionary = {}
var _spatial_active := false
var _drift_elapsed := 0.0
var _drift_weight := 0.0
var _drift_enabled := false
var _motion_allowed := true
var _layout_pending := false
var _hand_backing: TextureRect
var _discard_toggle: Button
var _discard_glyph: BattleHUD.Glyph
var discard_mode := false
@export var interface_design: InterfaceDesign = DEFAULT_INTERFACE
@export var drift_profile: Drift = DEFAULT_DRIFT


func profile_section() -> String:
	return "victory" if not winner.is_empty() else "battle"


func profile_target() -> Dictionary:
	return {"viewport": $BattleView/Viewport, "seed": battle_setup.battle_seed if battle_setup != null else null}


func _ready() -> void:
	# Entrance boards own the ships before the full combat controls are authorized.
	set_meta(&"space_audio_board", true)
	interface_design = (interface_design if interface_design != null else DEFAULT_INTERFACE).duplicate()
	drift_profile = (drift_profile if drift_profile != null else DEFAULT_DRIFT).duplicate()
	_motion_allowed = CardPreferences.ui_motion() > 0
	_drift_enabled = CardPreferences.cinematic_drift()
	CardPreferences.events.highlight_glow_changed.connect(_apply_highlight_glow)
	CardPreferences.events.cinematic_drift_changed.connect(func(enabled: bool): _drift_enabled = enabled)
	CardPreferences.events.ui_motion_changed.connect(func(profile: int):
		_motion_allowed = profile > 0
		if not _motion_allowed: _stop_drift()
		if _ship_bounds.size() == 2:
			_configure_shield_identity()
			_update_hand_face()
			if interface_design.command_console and is_instance_valid(hud): _fit_combat_controls())
	CardPreferences.events.battle_vfx_changed.connect(func(_value: bool):
		_configure_shield_identity())
	CardPreferences.events.shield_fields_changed.connect(func(_value: bool): _configure_shield_identity())
	$BattleView.offset_bottom = 0.0 if interface_design.full_battlefield else -325.0
	_install_hand_backing()
	preload("res://scripts/presentation/permanent_rim.gd").apply_tree($BattleView/Viewport/Battlefield)
	var camera: Camera3D = $BattleView/Viewport/Battlefield/Camera3D
	var field := camera.get_parent()
	var environment_profile := EnvironmentCatalog.for_battle(field.scene_file_path, battle_environment)
	# Keep the existing 16:9 framing, then reveal more horizontally on wider screens.
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(camera.fov) * 0.5) / (1280.0 / 395.0)))
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
	battle_camera = camera
	baseline_fov = camera.fov
	backdrop = $BattleView/Viewport/Battlefield/MeshInstance3D
	# Every arena, including Solar Flare, uses its existing scene-owned
	# directional pair and an authored cinematic profile.
	if field.has_node("Sun") and field.has_node("RimLight"):
		lighting_rig = LightingRig.new(field.get_node("WorldEnvironment"),
			field.get_node("Sun"), field.get_node("RimLight"))
		_lighting_reference = lighting_rig.capture_audition()
	if environment_profile != null and lighting_rig != null:
		backdrop_binding = BackdropBinding.new(backdrop)
		environment_look = EnvironmentBinding.new(field, backdrop_binding)
		set_environment_profile(environment_profile)
	elif lighting_rig != null:
		var modifier_light := EnvironmentCatalog.modifier_lighting(field.scene_file_path) as LightingRig.Profile
		if modifier_light != null: set_lighting_profile(modifier_light)
	_apply_system_cloud()
	backdrop_scale = backdrop.scale
	_classic_pose = camera.global_transform
	_authored_pose = _classic_pose
	_gameplay_pose = _classic_pose
	_classic_backdrop = backdrop.transform
	_classic_backdrop_scale = backdrop.scale
	_classic_fov = camera.fov
	_quality = get_node("/root/DisplayProfile").quality
	# True finite-depth motes are fixed in the arena through every camera shot.
	# Reuse the map's dust shader without its strategic wrapping or gameplay RNG.
	var dust := BattleStardust.new()
	_battle_stardust = dust
	dust.name = "BattleStardust"
	field.add_child(dust)
	dust.configure(camera.transform, EnvironmentCatalog.cosmetic_seed(battle_environment), _quality)
	_quality.changed.connect(_reset_density)
	_reset_density()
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
	cinematic_director.started.connect(dust.set_cinematic.bind(true))
	cinematic_director.settled.connect(dust.set_cinematic.bind(false))
	# Concentrate the visible shell at the rim while retaining the authored
	# geometry that covers hull details and recoil.
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.shield_material.set_shader_parameter("rim_power", 4.6)
	cinematic_director.stage_changed.connect(func(stage: String):
		if stage == "emp_discharge":
			$FTLPanel.discharge()
			hud.emp_interference()
			present_ship_event(cinematic_director.enemy, 0, "EMP", BattleHUD.Holo.DEFAULT.emp_bright))
	cinematic_director.intro_hud_ready.connect(func():
		if InterfaceMotion.allowed():
			cinematic_director.release_intro_hud(hud.boot_targets() + [interface_motion])
			interface_motion.input_skip_enabled = false
			_start_hud_boot())
	cinematic_director.started.connect(func():
		_set_discard_mode(false)
		# The director saves the pose immediately after this signal. For ordinary
		# scripted combat, hand over the visible composition including its drift.
		# Its saved rest pose and the frozen drift phase then agree at settlement.
		if cinematic_director.kind not in ["heavy_beam", "reaction_emphasis"]:
			_stop_drift()
			if _preview_applied: _restore_classic_camera()
		if is_instance_valid(_camera_button):
			_camera_button.get_popup().hide()
			_camera_button.hide()
		if is_instance_valid(_lighting_button):
			_lighting_button.get_popup().hide()
			_lighting_button.hide()
		var kind: String = cinematic_director.kind
		if environment_look != null and kind in ["introduction", "destruction", "departure"]:
			var scenic := kind != "destruction" or CameraShots.terminal_reaction.scenic
			if scenic and CardPreferences.battle_vfx() and CardPreferences.ui_motion() > 0:
				environment_look.transition(self, true, true)
		if hud != null:
			hud.set_panels_locked(true, true))
	battle_effects.weapon_presented.connect(func(_side, _weapon):
		if _beam_choreographed: cinematic_director.beam_launched())
	cinematic_director.settled.connect(func():
		if environment_look != null and not cinematic_director.active:
			environment_look.transition(self, false, CardPreferences.ui_motion() > 0)
		if is_inside_tree() and hud != null and not cinematic_director.exiting:
			if _layout_pending and not cinematic_director.active and winner.is_empty():
				_layout_pending = false
				_fit_backdrop()
			if not cinematic_director.active and winner.is_empty() and camera_preview_index != 0 and not _preview_applied:
				_apply_preview_camera()
			refresh_display())
	engine_light = get_node_or_null("BattleView/Viewport/Battlefield/PlayerShip/Body/OmniLight3D")
	if engine_light:
		engine_base_energy = engine_light.light_energy
	if engagement_preview:
		_prepare_engagement_ship_visuals()
		for ship in [cinematic_director.player, cinematic_director.enemy]:
			_engagement_ship_rest[ship] = ship.transform
			ship.engagement_pose_owned = true
		engagement_profile = EngagementChoreography.select(engagement_bearing, engagement_pursuit_bearing)
		for child in get_children():
			if child == $BattleView or not child is CanvasItem: continue
			_engagement_controls[child] = [child.visible, child.process_mode]
			child.hide()
			child.process_mode = Node.PROCESS_MODE_DISABLED
		return
	_initialize_combat_board()
	_prepare_engagement_ship_visuals()
	_install_active_controls()


func _initialize_combat_board() -> void:
	super._ready()
	action_finished.connect(_count_default_shot_move)
	ship_events = ShipEventReadouts.new()
	ship_events.camera = battle_camera
	ship_events.flight_area = _flight_frame
	ship_events.hulls = _ship_bounds
	add_child(ship_events)


func _prepare_engagement_ship_visuals() -> void:
	var camera := battle_camera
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
	if environment_look != null:
		set_revised_materials(true)
	ContactLook.apply(self, battle_environment.get("local_presentation", {}))
	if _lighting_profile == DEEP_SPACE_LIGHTING:
		_hull_accent_lights = cinematic_director.player.add_hull_accent_lights(PLAYER_HULL_LIGHT_LAYER)
		_update_visibility_lights()
	_apply_ship_detail_quality()
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		_ship_bounds[ship] = ship.measure_hull()
		_hud_mounts[ship] = _mount_ship_readout(ship, _ship_bounds[ship], "HUDHullAnchor", Vector3(0.0, 0.07, 0.12))
	_hud_mounts["emp"] = _mount_ship_readout(cinematic_director.player, _ship_bounds[cinematic_director.player],
		"HUDEMPAnchor", Vector3(0.12, -0.09, 0.18))
	_configure_shield_identity()


func _install_active_controls() -> void:
	_install_camera_button()
	_install_lighting_button()
	_install_discard_button()
	_fit_ftl()
	_update_hand_face()


func authorize_engagement() -> void:
	if not engagement_preview: return
	engagement_preview = false
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null: sfx.stop_space(self)
	for child in _engagement_controls:
		if is_instance_valid(child):
			child.visible = _engagement_controls[child][0]
			child.process_mode = _engagement_controls[child][1]
	_engagement_controls.clear()
	for ship in _engagement_ship_rest:
		ship.transform = _engagement_ship_rest[ship]
		ship.rest_position = ship.position
		ship.engagement_pose_owned = false
	_engagement_ship_rest.clear()
	_restore_classic_camera()
	_initialize_combat_board()
	_install_active_controls()


func project_engagement(setup: RefCounted) -> void:
	if not engagement_preview: return
	for pair in [[cinematic_director.player, setup.player_state], [cinematic_director.enemy, setup.enemy_state]]:
		pair[0].set_hull_strength(pair[1].hull)
		pair[0].set_shield_strength(pair[1].shields)


func present_engagement_shields(setup: RefCounted) -> void:
	if not CardPreferences.battle_vfx(): return
	for pair in [[cinematic_director.player, setup.player_state], [cinematic_director.enemy, setup.enemy_state]]:
		if pair[1].shields > 0: pair[0].animate_shield(create_tween(), 0.44, true)


# Single entry point for presentation-only staging. Future profiles can choose
# independent starting poses while the authoritative rest transforms stay intact.
func initialize_engagement_entrance(orbit := 0.0) -> void:
	engagement_opening_active = true
	_engagement_sound_cut = -1.0
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null and sfx.space_preview_active() and CardPreferences.ui_motion() > 0 and not CardPreferences.skip_cinematics():
		var shots: Array = EngagementChoreography.SHOTS.get(engagement_profile.get("name", ""), [])
		_engagement_sound_cut = shots[0].until if not shots.is_empty() else 0.5
	if is_instance_valid(_battle_stardust): _battle_stardust.set_cinematic(not CardPreferences.skip_cinematics())
	engagement_orbit = orbit
	engagement_progress = 0.0
	_sample_engagement(0.0, orbit)


func frame_engagement(orbit: float) -> void:
	engagement_opening_active = false
	if is_instance_valid(_battle_stardust): _battle_stardust.set_cinematic(false)
	engagement_orbit = orbit
	engagement_progress = 0.0
	_sample_engagement(0.0, orbit)


func settle_engagement(progress: float, start_orbit: float) -> void:
	if engagement_opening_active and _engagement_sound_cut > 0.0:
		if progress >= 1.0:
			_engagement_sound_cut = -1.0
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null: sfx.stop_space(self)
		elif progress > 0.0:
			if engagement_progress == 0.0: BattleSound.space(&"engine", self)
			if engagement_progress < _engagement_sound_cut and progress >= _engagement_sound_cut:
				BattleSound.space(&"maneuver", self)
	engagement_progress = clampf(progress, 0.0, 1.0)
	if engagement_progress >= 1.0 and is_instance_valid(_battle_stardust): _battle_stardust.set_cinematic(false)
	_sample_engagement(engagement_progress, start_orbit * (1.0 - engagement_progress))


func _sample_engagement(progress: float, orbit: float) -> void:
	if _engagement_ship_rest.size() != 2 or engagement_profile.is_empty(): return
	var player: Node3D = cinematic_director.player
	var enemy: Node3D = cinematic_director.enemy
	var p: Transform3D = _engagement_ship_rest[player]
	var e: Transform3D = _engagement_ship_rest[enemy]
	if progress >= 1.0:
		player.transform = p
		enemy.transform = e
		battle_camera.global_transform = _classic_pose
		battle_camera.fov = _classic_fov
		if engagement_profile.name in ["rear", "player_rear"]:
			for ship in [player, enemy]:
				ship.engine_boost = false
				ship.set_propulsion(RearPropulsion.Mode.IDLE, -1.0, 0.0, true)
		return
	if engagement_profile.name in ["rear", "player_rear"]:
		_sample_rear_engagement(player, enemy, p, e, progress, orbit)
		return
	var separation := p.origin.distance_to(e.origin)
	var axis := (e.origin - p.origin).normalized()
	var across := axis.cross(Vector3.UP).normalized()
	var motion := EngagementChoreography.sample(engagement_profile, progress)
	for pair in [[player, p, motion.player], [enemy, e, motion.enemy]]:
		var rest: Transform3D = pair[1]
		var key: Vector4 = pair[2]
		var yaw := Basis(Vector3.UP, deg_to_rad(key.z))
		var bank := Basis(Vector3.RIGHT, deg_to_rad(key.w))
		pair[0].transform = Transform3D(yaw * rest.basis * bank, rest.origin + (axis * key.x + across * key.y) * separation)
	# Keep hulls apart even when a large model approaches the crossing point.
	# The authored combat distance is the upper bound on this clearance guard.
	var minimum := minf(separation, (_ship_bounds[player].size.length() * player.scale.abs().length() / sqrt(3.0) + _ship_bounds[enemy].size.length() * enemy.scale.abs().length() / sqrt(3.0)) * 0.5 + 0.25)
	var difference: Vector3 = enemy.position - player.position
	if difference.length() < minimum:
		var direction: Vector3 = difference.normalized() if not difference.is_zero_approx() else across * engagement_profile.mirror
		var clearance := direction * (minimum - difference.length()) * 0.5
		player.position -= clearance
		enemy.position += clearance
	var center := player.global_position.lerp(enemy.global_position, 0.5)
	var rest_center: Vector3 = player.get_parent().to_global(p.origin.lerp(e.origin, 0.5))
	var camera_key: Vector3 = motion.camera
	var turn := Basis(Vector3.UP, deg_to_rad(camera_key.x + orbit * 4.0))
	var orientation := turn * _classic_pose.basis
	var rest_local := _classic_pose.affine_inverse() * rest_center
	# Center the pair horizontally during the approach, then bring back the
	# authored HUD composition. The action occupies the middle of the screen
	# while intelligence is retracted.
	var horizontal := -rest_local.x * smoothstep(0.65, 1.0, progress)
	var vertical := -rest_local.y * (1.0 - sin(PI * progress))
	var offset := orientation * Vector3(horizontal, vertical, -rest_local.z) * camera_key.y
	battle_camera.global_transform = Transform3D(orientation, center + offset + orientation.x * separation * camera_key.z)
	battle_camera.fov = _classic_fov * lerpf(0.90, 1.0, progress)
	_fit_engagement_hulls()
	if engagement_opening_active and engagement_profile.name in EngagementChoreography.SHOTS:
		var combat_pose := battle_camera.global_transform
		var combat_fov := battle_camera.fov
		var shots: Array = EngagementChoreography.SHOTS[engagement_profile.name]
		var shot: Dictionary = shots[0] if progress < shots[0].until else shots[1]
		var field := player.get_parent() as Node3D
		var world_axis := (field.global_basis * axis).normalized()
		var world_across: Vector3 = (field.global_basis * across).normalized() * float(engagement_profile.mirror)
		var hull_size: float = _ship_bounds[player].size.length() * p.basis.get_scale().abs().length() / sqrt(3.0)
		var key: Vector3 = shot.offset
		var camera_at: Vector3 = player.global_position + (world_axis * key.x + Vector3.UP * key.y + world_across * key.z) * hull_size
		var target: Vector3 = player.global_position.lerp(enemy.global_position, float(shot.look))
		battle_camera.global_transform = Transform3D(Basis.looking_at(target - camera_at, Vector3.UP), camera_at)
		battle_camera.fov = float(shot.fov)
		_fit_engagement_hulls([player])
		var settle := smoothstep(0.70, 1.0, progress)
		battle_camera.global_transform = battle_camera.global_transform.interpolate_with(combat_pose, settle)
		battle_camera.fov = lerpf(battle_camera.fov, combat_fov, settle)
		_fit_engagement_hulls([player])


func _rear_vector(value: Vector3, axis: Vector3, across: Vector3) -> Vector3:
	return axis * value.x + Vector3.UP * value.y + across * value.z


func _rear_attitude(rest: Transform3D, heading: Vector3, axis: Vector3, across: Vector3, bank: float) -> Basis:
	var forward := _rear_vector(heading, axis, across).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var attitude := Basis(forward, side.cross(forward), side) * Basis(Vector3.RIGHT, bank)
	return attitude * Basis.from_scale(rest.basis.get_scale())


func _sample_rear_engagement(player: Node3D, enemy: Node3D, p: Transform3D, e: Transform3D, progress: float, orbit: float) -> void:
	var separation := p.origin.distance_to(e.origin)
	var axis := (e.origin - p.origin).normalized()
	var across := axis.cross(Vector3.UP).normalized()
	var player_size: float = _ship_bounds[player].size.length() * p.basis.get_scale().abs().length() / sqrt(3.0)
	var enemy_size: float = _ship_bounds[enemy].size.length() * e.basis.get_scale().abs().length() / sqrt(3.0)
	var clearance := minf(1.0, ((player_size + enemy_size) * 0.5 + 0.25) / separation)
	var player_led: bool = engagement_profile.name == "player_rear"
	var duration := EngagementChoreography.Rear.PLAYER_SECONDS if player_led else EngagementChoreography.Rear.SECONDS
	var buildup := EngagementChoreography.Rear.PLAYER_BUILDUP if player_led else EngagementChoreography.Rear.BUILDUP
	var turn_start := EngagementChoreography.Rear.PLAYER_TURN_START if player_led else EngagementChoreography.Rear.TURN_START
	var reveal_start := EngagementChoreography.Rear.PLAYER_REVEAL_START if player_led else EngagementChoreography.Rear.REVEAL_START
	var time := progress * duration
	var shot := EngagementChoreography.Rear.sample_player(time, engagement_profile.mirror, clearance) if player_led else EngagementChoreography.Rear.sample(time, engagement_profile.mirror, clearance)
	player.transform = Transform3D(_rear_attitude(p, shot.heading, axis, across, shot.bank),
		p.origin + _rear_vector(shot.player, axis, across) * separation)
	enemy.transform = Transform3D(_rear_attitude(e, shot.enemy_heading, axis, across, float(shot.get("enemy_bank", 0.0))),
		e.origin + _rear_vector(shot.enemy - Vector3.RIGHT, axis, across) * separation)
	# The camera rides the player in world space, independently of bank. The
	# pursuer may leave the frame during the player-only arc.
	var field := player.get_parent() as Node3D
	var world_axis := (field.global_basis * axis).normalized()
	var world_across := (field.global_basis * across).normalized()
	var angle := deg_to_rad(float(shot.camera_angle) + orbit * 4.0)
	var distance := maxf(0.68, player_size / separation * 1.40) * float(shot.camera_distance) * separation
	var assessment_shift := Vector3.DOWN * (0.15 * separation * float(shot.focus) / 0.22)
	var camera_at := player.global_position + (world_axis * cos(angle) + world_across * sin(angle)) * distance + Vector3.UP * float(shot.elevation) * separation + assessment_shift
	var lead: float = 0.10 * smoothstep(buildup, turn_start, time) * (1.0 - shot.settlement)
	var travel_direction := (field.global_basis * _rear_vector(shot.heading, axis, across)).normalized()
	var showcase: float = smoothstep(turn_start - 0.20, turn_start + 0.40, time) * (1.0 - shot.settlement)
	var target := player.global_position.lerp(enemy.global_position, float(shot.focus)) - Vector3.UP * (0.10 * separation * float(shot.focus) / 0.22) + assessment_shift + travel_direction * (separation * lead) + Vector3.UP * (0.09 * separation * showcase)
	var tracking := Transform3D(Basis.looking_at(target - camera_at, Vector3.UP), camera_at)
	battle_camera.global_transform = tracking.interpolate_with(_classic_pose, shot.settlement)
	battle_camera.fov = lerpf(float(shot.fov), _classic_fov, float(shot.settlement))
	if progress == 0.0:
		_fit_engagement_hulls()
		_rear_assessment_fov = battle_camera.fov
	else:
		if time < buildup:
			battle_camera.fov = lerpf(_rear_assessment_fov, float(shot.fov), smoothstep(0.0, buildup, time))
		_fit_engagement_hulls([player, enemy] if player_led else [player])
	var boosting: bool = time >= buildup and time < turn_start
	player.engine_boost = boosting and shot.thrust > 0.78
	enemy.engine_boost = false
	var mode := RearPropulsion.Mode.ACCELERATE if time < turn_start else RearPropulsion.Mode.SUSTAINED
	if time >= reveal_start: mode = RearPropulsion.Mode.DECELERATE
	if progress == 0.0: mode = RearPropulsion.Mode.IDLE
	player.set_propulsion(mode, shot.thrust, 0.85 * smoothstep(0.14, 0.65, shot.thrust))
	enemy.set_propulsion(RearPropulsion.Mode.IDLE if progress == 0.0 else RearPropulsion.Mode.SUSTAINED,
		0.19 if progress == 0.0 else shot.enemy_thrust, 0.0 if progress == 0.0 else 0.12 * smoothstep(0.14, 0.39, shot.enemy_thrust))


func _fit_engagement_hulls(ships: Array = []) -> void:
	var extent := battle_camera.get_viewport().get_visible_rect().size
	if extent.x <= 0.0 or extent.y <= 0.0: return
	var tangent := tan(deg_to_rad(battle_camera.fov * 0.5))
	for ship in (_ship_bounds.keys() if ships.is_empty() else ships):
		var bounds: AABB = _ship_bounds[ship]
		for corner in 8:
			var point := battle_camera.to_local(ship.to_global(bounds.get_endpoint(corner)))
			if point.z < -0.05:
				tangent = maxf(tangent, absf(point.x) / (-point.z * extent.aspect() * 0.88))
				tangent = maxf(tangent, absf(point.y) / (-point.z * 0.88))
	battle_camera.fov = rad_to_deg(2.0 * atan(tangent))


# Environment changes stay inside the presentation owners.
func set_environment_profile(profile: EnvironmentBinding.Profile) -> bool:
	if environment_look == null or not set_lighting_profile(profile.lighting if profile != null else null):
		return false
	var include_scenery := true
	# The orbital profile supplies lighting and backdrop for any planet, but its
	# trade station must only appear at a contact beside the real chart station.
	if profile != null and profile.scenery != null and profile.scenery.resource_path == "res://scenes/presentation/aureline_orbital_station.tscn":
		include_scenery = bool(battle_environment.get("local_presentation", {}).get("near_trade_station", false))
	environment_look.apply(profile, OS.has_feature("android") or interface_design.compact, EnvironmentCatalog.cosmetic_seed(battle_environment), include_scenery)
	_apply_system_cloud()
	return true


# The shared arena shader samples the exact map bank behind all arena geometry.
# Materials are scene-local, and backdrop profiles may replace the active material.
func _apply_system_cloud() -> void:
	if not is_instance_valid(backdrop) or not battle_environment.has("starfront_cloud"): return
	var material := backdrop.material_override as ShaderMaterial
	if material == null or material.shader == null or material.shader.resource_path != "res://shaders/battle_space_sky.gdshader": return
	var texture: Texture2D = StarfrontSkyArt.painted_bank_texture(int(battle_environment.starfront_cloud))
	if texture == null: return
	material.set_shader_parameter("system_cloud_texture", texture)
	# A quiet, authored landmark remains behind every arena. Only the standard
	# deep-space vista gives the actual system's cloud more visual weight.
	var deep: bool = battle_camera.get_parent().scene_file_path == BATTLEFIELDS[0].resource_path
	var art := ContactLook.sky_composition(battle_environment, deep)
	var gain: float = art.gain
	if environment_look != null and environment_look.profile != null and environment_look.profile.resource_path == EnvironmentCatalog.VIRIDIAN_SEA:
		gain *= 0.45
	material.set_shader_parameter("system_cloud_gain", gain)
	material.set_shader_parameter("system_cloud_layout", art.layout)
	var span: float = art.span
	material.set_shader_parameter("system_cloud_half_span", Vector2(span, span * float(texture.get_height()) / float(texture.get_width())))


func set_lighting_profile(profile: LightingRig.Profile) -> bool:
	if lighting_rig == null or (is_instance_valid(cinematic_director) and cinematic_director.active):
		return false
	_lighting_profile = profile
	_fill_sweep_phase = 0.0
	_fill_sweep_active = false
	lighting_rig.apply(profile)
	_lighting_reference = lighting_rig.capture_audition()
	lighting_preview_index = 0
	_update_lighting_button()
	_apply_highlight_glow(CardPreferences.highlight_glow())
	_update_visibility_lights()
	return true


func _apply_highlight_glow(enabled: bool) -> void:
	# Only the already isolated, profile-driven battlefield environment is edited.
	if lighting_rig == null: return
	var active: bool = enabled if _highlight_glow_audition == null else bool(_highlight_glow_audition)
	LightingRig.apply_highlight_glow(lighting_rig.world.environment, active,
		OS.has_feature("android") or interface_design.compact)


func audition_highlight_glow(enabled: Variant = null) -> void:
	_highlight_glow_audition = enabled
	_apply_highlight_glow(CardPreferences.highlight_glow())


func _update_visibility_lights() -> void:
	for light: OmniLight3D in _visibility_lights:
		light.light_energy = _lighting_profile.local_fill_energy if _lighting_profile != null else _visibility_lights[light]
		if battle_environment.has("local_presentation"): light.light_energy = maxf(ContactLook.MIN_CONTACT_LOCAL_FILL, light.light_energy)
	for light in _hull_accent_lights:
		light.visible = _lighting_profile == DEEP_SPACE_LIGHTING and cinematic_director.player.body.visible


func set_revised_materials(enabled: bool) -> void:
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.apply_surface_set(ship.authored_surface_set() if enabled else null)


func _reset_density() -> void:
	_resolution = Graphics.Resolution.new() if _quality.adaptive else null
	_apply_density()


func _apply_density() -> void:
	# Leave the combat camera, viewport coordinates and HUD completely alone.
	var viewport: SubViewport = $BattleView/Viewport
	var scale_3d := DisplayPolicy.battle_render_scale(get_window(), OS.has_feature("android"))
	if interface_design.compact and interface_design.full_battlefield and not OS.has_feature("android"):
		scale_3d = maxf(1.0, scale_3d * sqrt(maxf(1.0, size.y - 325.0) / maxf(1.0, size.y)))
	if _quality != null: scale_3d = _quality.density(scale_3d)
	if _resolution != null: scale_3d = Graphics.Resolution.SCALES[_resolution.level]
	if _quality != null:
		_quality.apply_viewport_density(viewport, scale_3d)
	elif not is_equal_approx(viewport.scaling_3d_scale, scale_3d):
		viewport.scaling_3d_scale = scale_3d


func _fit_backdrop() -> void:
	# Fit the final gameplay camera against the authored poses, then restore the
	# current deployment sample below (including a resize mid-maneuver).
	if engagement_preview:
		for ship in _engagement_ship_rest: ship.transform = _engagement_ship_rest[ship]
	if is_instance_valid(cinematic_director): cinematic_director.command_camera.release()
	_apply_density()
	# The flat starfield must cover the extra camera view as well as the viewport.
	var height_scale: float = maxf(1.0, (size.y - 325.0) / 395.0)
	var fitted_fov := rad_to_deg(2.0 * atan(tan(deg_to_rad(baseline_fov) * 0.5) * height_scale))
	if DisplayPolicy.active(get_window()):
		fitted_fov = DisplayPolicy.desktop_battle_fov(baseline_fov, size)
	_classic_pose = _authored_pose
	if interface_design.full_battlefield:
		var reference_height := maxf(1.0, size.y - 325.0)
		var camera_tangent := tan(deg_to_rad(fitted_fov) * 0.5) * size.y / reference_height
		if interface_design.aerospace:
			camera_tangent = _classic_tangent(camera_tangent)
			if interface_design.tactical_polish: camera_tangent *= 1.08
		fitted_fov = rad_to_deg(2.0 * atan(camera_tangent))
		var field := battle_camera.get_parent()
		var focus: Vector3 = field.get_node("PlayerShip").global_position.lerp(field.get_node("EnemyShip").global_position, 0.5)
		# A small orbit around the encounter centre reveals a little more of
		# the dorsal silhouette without zooming or changing the authored shot.
		if interface_design.aerospace and interface_design.tactical_polish:
			var orbit := Basis(_authored_pose.basis.x.normalized(), deg_to_rad(-4.0))
			_classic_pose.origin = focus + orbit * (_authored_pose.origin - focus)
			_classic_pose.basis = orbit * _authored_pose.basis
		var at := _classic_pose.affine_inverse() * focus
		var center := _flight_frame().get_center().y / maxf(1.0, size.y)
		_classic_pose.origin += _classic_pose.basis.y * (at.y + at.z * (1.0 - 2.0 * center) * camera_tangent)
		height_scale = maxf(height_scale, size.y / 395.0)
	var fitted_scale := backdrop_scale
	if not backdrop.get_meta("infinite_panorama", false):
		fitted_scale *= maxf(height_scale, size.x / 1280.0)
	if is_instance_valid(cinematic_director) and cinematic_director.active:
		_layout_pending = true
		cinematic_director.default_fov = fitted_fov
		cinematic_director.default_backdrop_scale = fitted_scale
	else:
		_default_shot_index = 0
		_default_shot_blend.clear()
		_gameplay_pose = _classic_pose
		battle_camera.global_transform = _classic_pose
		battle_camera.fov = fitted_fov
		backdrop.scale = fitted_scale
	_classic_fov = fitted_fov
	_classic_backdrop_scale = fitted_scale
	if _preview_applied and not cinematic_director.active:
		_restore_classic_camera()
		_apply_preview_camera()
	_fit_ftl()
	if engagement_preview and is_instance_valid(cinematic_director):
		_sample_engagement(engagement_progress, engagement_orbit * (1.0 - engagement_progress))


func _install_camera_button() -> void:
	_camera_button = MenuButton.new()
	_camera_button.name = "PreviewCamera"
	_camera_button.accessibility_name = "Battle camera"
	_camera_button.focus_mode = Control.FOCUS_NONE
	_camera_button.custom_minimum_size = Vector2(108, 48)
	preload("res://scripts/ui/encounter_presentation.gd").action(_camera_button, true)
	BattleHUD.Holo.action(_camera_button, Color("#55bdff"), true)
	_camera_button.add_theme_font_override("font", CameraTypography.face(CameraTypography.Heading))
	_camera_button.add_theme_font_size_override("font_size", 13)
	_camera_button.flat = false
	_camera_button.clip_text = true
	add_child(_camera_button)
	var menu := _camera_button.get_popup()
	menu.add_theme_constant_override("v_separation", 20)
	_load_camera_choices()
	menu.id_pressed.connect(set_preview_camera)
	settings_button.menu.developer_settings_changed.connect(_update_camera_button)
	_fit_camera_button()
	_update_camera_button()


func _install_lighting_button() -> void:
	if lighting_rig == null: return
	_lighting_button = MenuButton.new()
	_lighting_button.name = "PreviewLighting"
	_lighting_button.accessibility_name = "Battle lighting audition"
	_lighting_button.focus_mode = Control.FOCUS_NONE
	_lighting_button.custom_minimum_size = Vector2(72, 48)
	preload("res://scripts/ui/encounter_presentation.gd").action(_lighting_button)
	_lighting_button.flat = true
	_lighting_button.add_theme_font_size_override("font_size", 13)
	var padding := StyleBoxEmpty.new()
	padding.set_content_margin_all(4.0)
	_lighting_button.add_theme_stylebox_override("normal", padding)
	add_child(_lighting_button)
	var menu := _lighting_button.get_popup()
	menu.add_theme_constant_override("v_separation", 20)
	for title in LightingRig.AUDITION_NAMES: menu.add_radio_check_item(title)
	menu.id_pressed.connect(set_preview_lighting)
	settings_button.menu.developer_settings_changed.connect(_update_lighting_button)
	_update_lighting_button()


func _update_lighting_button() -> void:
	if not is_instance_valid(_lighting_button): return
	_lighting_button.text = "LGT %d" % (lighting_preview_index + 1)
	_lighting_button.tooltip_text = LightingRig.AUDITION_NAMES[lighting_preview_index]
	_lighting_button.get_popup().set_item_checked(lighting_preview_index, true)
	_lighting_button.visible = BuildProfile.developer_tools() and winner.is_empty() \
		and is_instance_valid(cinematic_director) and not cinematic_director.active and not cinematic_director.exiting
	_lighting_button.disabled = not _camera_switch_allowed()
	if not _lighting_button.visible or _lighting_button.disabled: _lighting_button.get_popup().hide()
	if _lighting_button.visible: _fit_lighting_button()


func set_preview_lighting(index: int) -> bool:
	if not BuildProfile.developer_tools() or not _camera_switch_allowed() or lighting_rig == null \
		or _lighting_reference.is_empty() or index < 0 or index >= LightingRig.AUDITION_NAMES.size():
		return false
	lighting_rig.apply_audition(_lighting_reference, index)
	_fill_sweep_phase = 0.0
	_fill_sweep_active = false
	lighting_preview_index = index
	_update_lighting_button()
	return true


func _fit_lighting_button() -> void:
	if not is_instance_valid(_lighting_button) or not is_instance_valid(_camera_button): return
	var bounds := _battle_bounds()
	var extent := Vector2(72, 48)
	_lighting_button.size = extent
	# Prefer the same corner as CAM. On cramped layouts use the open central
	# flight area rather than overlapping the hand, discard or status rail.
	var cam := _camera_button.get_rect()
	var candidates: Array[Vector2] = [
		Vector2(cam.position.x - extent.x - 4.0, cam.position.y),
		Vector2(cam.end.x - extent.x, cam.position.y - extent.y - 4.0),
		Vector2(cam.end.x - extent.x, cam.position.y - 2.0 * (extent.y + 4.0)),
		Vector2(bounds.get_center().x - extent.x * 0.5, bounds.position.y + 76.0),
	]
	var obstacles: Array[Rect2] = [cam]
	if is_instance_valid(_discard_toggle) and _discard_toggle.visible: obstacles.append(_discard_toggle.get_rect())
	if is_instance_valid(hud):
		if interface_design.command_console:
			obstacles.append(hud.console.get_rect())
		for card in hud.cards:
			obstacles.append(card.get_rect())
		for panel in [hud.player_panel, hud.enemy_panel]:
			if is_instance_valid(panel): obstacles.append(panel.flight_bounds())
	for at in candidates:
		var region := Rect2(at, extent)
		if bounds.encloses(region) and not obstacles.any(func(obstacle: Rect2): return obstacle.intersects(region)):
			_lighting_button.position = at
			return
	# No safe separate target: do not cover a game action.
	_lighting_button.hide()


func _fit_camera_button() -> void:
	if not is_instance_valid(_camera_button): return
	var bounds := _battle_bounds()
	if interface_design.command_console:
		var edge: float = hud.console.get_rect().end.x + 8.0
		var room := bounds.end.x - edge - 10.0
		var width := clampf(room - 2.0, 76.0, 110.0)
		_camera_button.custom_minimum_size = Vector2(width, 48.0)
		_camera_button.size = _camera_button.custom_minimum_size
		_camera_button.position = Vector2(bounds.end.x - width - 8.0, bounds.end.y - 48.0)
		if _discard_available():
			_discard_toggle.size = Vector2(clampf(room - 2.0, 65.0, 110.0), 70.0)
			_discard_toggle.position = Vector2(edge, bounds.end.y - 81.0)
			if _discard_toggle.get_rect().intersects(_camera_button.get_rect()):
				_camera_button.position.y = _discard_toggle.position.y - _camera_button.size.y - 2.0
		return
	if interface_design.aerospace and bounds.size.x >= 650.0:
		_fit_corner_commands(bounds)
		return
	_camera_button.custom_minimum_size = Vector2(108, 48)
	_camera_button.size = _camera_button.custom_minimum_size
	_camera_button.position = Vector2(bounds.get_center().x - _camera_button.size.x * 0.5, bounds.position.y + 76.0)
	if _discard_available():
		_camera_button.position.x -= 62.0
		_discard_toggle.position = _camera_button.position + Vector2(_camera_button.size.x + 8.0, 0.0)
		_discard_toggle.size = Vector2(116.0, 48.0)


func _fit_corner_commands(bounds: Rect2) -> void:
	var right := bounds.end.x - 22.0
	var y := bounds.end.y - 59.0
	var hand: Control = hud.cards.back()
	var room := right - hand.position.x - hand.size.x * hand.scale.x
	var width := clampf(room, 68.0, 104.0)
	_camera_button.custom_minimum_size = Vector2(width, 48.0)
	_camera_button.size = _camera_button.custom_minimum_size
	_camera_button.position = Vector2(right - width, y)
	var typography := preload("res://scripts/ui/holographic/typography.gd")
	if interface_design.tactical_polish: _camera_button.add_theme_font_override("font", typography.face(typography.Heading))
	else: _camera_button.remove_theme_font_override("font")
	if _discard_available():
		var recovery_width := clampf(room, 68.0, 138.0)
		_discard_toggle.clip_text = true
		_discard_toggle.size = Vector2(recovery_width, 48.0)
		if interface_design.tactical_polish: _discard_toggle.add_theme_font_override("font", typography.face(typography.Heading))
		else: _discard_toggle.remove_theme_font_override("font")
		var paired := room >= width + recovery_width + 10.0
		_discard_toggle.position = Vector2(right - width - recovery_width - 10.0, y) if paired else Vector2(right - recovery_width, y - 53.0)
		_fit_discard_caption()


func gameplay_shots() -> Array:
	var shots := CameraShots.gameplay.duplicate()
	if interface_design.aerospace: shots.append(CameraShots.confrontation)
	if interface_design.command_console: shots.append(CameraShots.close_pursuit)
	shots.append(TopDownShot)
	return shots


func _public_camera_ids() -> Array[int]:
	# Existing authored indices stay stable for developer replay and auditions.
	return [0, gameplay_shots().size() - 1, 3]


func _camera_name(index: int) -> String:
	if index == 0: return "Default"
	if index == 3: return "Over the Shoulder"
	if index == gameplay_shots().size() - 1: return "Top Down"
	return gameplay_shots()[index].title


func _load_camera_choices() -> void:
	var popup := _camera_button.get_popup()
	popup.hide()
	popup.clear()
	_camera_menu_developer = BuildProfile.developer_tools()
	var indices: Array = range(gameplay_shots().size()) if _camera_menu_developer else _public_camera_ids()
	for index: int in indices:
		popup.add_radio_check_item(_camera_name(index), index)


func _camera_switch_allowed() -> bool:
	return is_instance_valid(cinematic_director) and not cinematic_director.exiting and winner.is_empty() \
		and not cinematic_director.command_camera.active and not resolving_card and not battle_effects.busy and not _presentation_locked() and not checkpoint_exit


func _update_camera_button() -> void:
	if not is_instance_valid(_camera_button): return
	if _camera_menu_developer != BuildProfile.developer_tools():
		_load_camera_choices()
	if not _camera_menu_developer and not _public_camera_ids().has(camera_preview_index):
		camera_preview_index = 0
		if _preview_applied and not cinematic_director.active: _restore_classic_camera()
		_callout_slots.clear()
	var caption := _camera_name(camera_preview_index)
	_camera_button.text = caption.to_upper()
	if caption == "Over the Shoulder": _camera_button.text = "OVER THE\nSHOULDER"
	elif caption == "Cinematic Confrontation": _camera_button.text = "CINEMATIC\nCONFRONTATION"
	elif caption == "Elevated close-up": _camera_button.text = "ELEVATED\nCLOSE-UP"
	_camera_button.tooltip_text = "Camera: " + caption
	var popup := _camera_button.get_popup()
	for option in popup.item_count:
		popup.set_item_checked(option, popup.get_item_id(option) == camera_preview_index)
	_camera_button.visible = winner.is_empty() and not cinematic_director.active and not cinematic_director.exiting
	_camera_button.disabled = not _camera_switch_allowed()
	if _camera_button.disabled or not _camera_button.visible: popup.hide()


func set_preview_camera(index: int) -> bool:
	if not _camera_switch_allowed() or index < 0 or index >= gameplay_shots().size(): return false
	if not BuildProfile.developer_tools() and not _public_camera_ids().has(index): return false
	_restore_classic_camera()
	# Cache the classic ship spacing for the HUD before the angle changes.
	_defense_flank_offset()
	camera_preview_index = index
	_default_shot_moves = 0
	_default_shot_requested = 0
	_callout_slots.clear()
	if index != 0: _apply_preview_camera()
	_update_camera_button()
	return true


func _restore_classic_camera() -> void:
	_default_shot_index = 0
	_default_shot_blend.clear()
	battle_camera.global_transform = _classic_pose
	battle_camera.fov = _classic_fov
	backdrop.transform = _classic_backdrop
	backdrop.scale = _classic_backdrop_scale
	_preview_applied = false
	_gameplay_pose = _classic_pose
	_drift_weight = 0.0


func _apply_preview_camera() -> void:
	if camera_preview_index == 0 or cinematic_director.active or not winner.is_empty(): return
	var player = cinematic_director.player
	var enemy = cinematic_director.enemy
	var shot = gameplay_shots()[camera_preview_index]
	var frame := Rect2(Vector2.ZERO, Vector2.ONE)
	if interface_design.full_battlefield:
		var available := _flight_frame()
		frame = Rect2(available.position / size, available.size / size)
	var pose: Transform3D
	var lens: float = shot.fov
	if shot.framing == CameraFraming.Shot.Framing.PURSUIT:
		pose = CameraFraming.solve(shot, _classic_pose, battle_camera,
			player.global_transform, player.measure_hull(), enemy.global_transform, enemy.measure_hull(), frame)
	elif interface_design.aerospace:
		var recipe = shot.duplicate()
		if recipe.preferred_widths.is_zero_approx():
			recipe.preferred_widths = [Vector2.ZERO, Vector2(0.33, 0.31), Vector2(0.32, 0.30), Vector2(0.36, 0.26)][camera_preview_index]
			recipe.center_limit = Vector2(0.88, 0.90)
			recipe.hull_limit.x = 1.02
			recipe.edge_crop = 0.04
		var shot_pose := CameraFraming.compose_encounter(recipe, _classic_pose, battle_camera,
			player.global_transform, player.measure_hull(), enemy.global_transform, enemy.measure_hull(), frame, interface_design.focal_scale)
		pose = shot_pose.pose
		lens = shot_pose.fov
		if interface_design.tactical_polish and shot.title != "Over the shoulder":
			var widened := CameraFraming.widen_encounter(pose, lens, player, enemy, 1.08)
			pose = widened.pose
			lens = widened.fov
	else:
		pose = CameraFraming.solve(shot, _classic_pose, battle_camera,
			player.global_transform, player.measure_hull(), enemy.global_transform, enemy.measure_hull(), frame)
	cinematic_director._set_camera(pose, lens)
	_gameplay_pose = pose
	_preview_applied = true


func _count_default_shot_move(_side: String, discarded: bool) -> void:
	if discarded or camera_preview_index != 0 or not winner.is_empty() or not _motion_allowed: return
	_default_shot_moves += 1
	if _default_shot_moves % DEFAULT_SHOT_INTERVAL != 0: return
	if CardPreferences.skip_cinematics(): return
	_default_shot_requested = int(_default_shot_moves / float(DEFAULT_SHOT_INTERVAL)) % DEFAULT_SHOTS.size()


func _default_shot_envelope(ship: Node3D, aspect: float) -> Rect2:
	var area: Rect2 = _flight_frame() if interface_design.full_battlefield else $BattleView.get_rect()
	var frame := Rect2(area.position / $BattleView.size, area.size / $BattleView.size)
	# Retain the original framing allowance on all hull sizes and aspect ratios.
	var authored := CameraFraming.screen_bounds(_classic_pose, _classic_fov, aspect, ship.global_transform, _ship_bounds[ship])
	return frame.merge(authored).grow(0.006)


func _default_shot_fits(pose: Transform3D, lens: float, aspect: float) -> bool:
	var projected: Array[Rect2] = []
	for ship: Node3D in [cinematic_director.player, cinematic_director.enemy]:
		var bounds := CameraFraming.screen_bounds(pose, lens, aspect, ship.global_transform, _ship_bounds[ship], battle_camera.near)
		if not bounds.has_area() or not _default_shot_envelope(ship, aspect).encloses(bounds): return false
		projected.append(bounds)
	return projected[0].get_center().x < projected[1].get_center().x


func _compose_default_shot(index: int, from: Transform3D, from_lens: float) -> Dictionary:
	if index == 0: return {"pose": _classic_pose, "fov": _classic_fov}
	var recipe: Vector4 = DEFAULT_SHOTS[index]
	var aspect: float = $BattleView.size.x / maxf(1.0, $BattleView.size.y)
	var focus: Vector3 = cinematic_director.player.global_position.lerp(cinematic_director.enemy.global_position, 0.5)
	# Choose a bounded framing once, at a completed move boundary. Repeated
	# frames advance the blend only; they never search the hulls again.
	for weight: float in [1.0, 0.75, 0.5, 0.25]:
		var orbit := Basis(Vector3.UP, deg_to_rad(recipe.x * weight)) * Basis(_classic_pose.basis.x, deg_to_rad(recipe.y * weight))
		var pose := Transform3D(orbit * _classic_pose.basis, focus + orbit * (_classic_pose.origin - focus) * lerpf(1.0, recipe.z, weight))
		for spread: float in [1.0, 1.06, 1.12]:
			var lens := clampf(_classic_fov * lerpf(1.0, recipe.w, weight) * spread, 5.0, 90.0)
			var fits := true
			# Check intermediate poses as well as the destination, not merely
			# whether a single screenshot happens to contain both hulls.
			for fraction: float in [0.25, 0.5, 0.75, 1.0]:
				if not _default_shot_fits(from.interpolate_with(pose, fraction), lerpf(from_lens, lens, fraction), aspect):
					fits = false
					break
			if fits: return {"pose": pose, "fov": lens}
	return {"pose": _classic_pose, "fov": _classic_fov}


func _update_default_shot(delta: float) -> void:
	if camera_preview_index != 0 or not is_instance_valid(_camera_button): return
	if _default_shot_requested == _default_shot_index and _default_shot_blend.is_empty() \
		and (_motion_allowed or _default_shot_index == 0): return
	if not _camera_switch_allowed() or get_tree().paused or _camera_button.get_popup().visible: return
	if is_instance_valid(card_focus) and card_focus.focus.active: return
	if not _motion_allowed:
		_default_shot_requested = 0
		_default_shot_moves = 0
		_restore_classic_camera()
		return
	if _default_shot_blend.is_empty():
		if CardPreferences.skip_cinematics():
			_default_shot_requested = 0
			_default_shot_moves = 0
			_restore_classic_camera()
			return
		_stop_drift()
		_defense_flank_offset()
		var target := _compose_default_shot(_default_shot_requested, _gameplay_pose, battle_camera.fov)
		_default_shot_blend = {"from": _gameplay_pose, "from_lens": battle_camera.fov,
			"to": target.pose, "to_lens": target.fov, "index": _default_shot_requested, "elapsed": 0.0}
	var blend := _default_shot_blend
	blend.elapsed = minf(DEFAULT_SHOT_SECONDS, float(blend.elapsed) + maxf(delta, 0.0))
	var fraction := smoothstep(0.0, DEFAULT_SHOT_SECONDS, float(blend.elapsed))
	_gameplay_pose = (blend.from as Transform3D).interpolate_with(blend.to, fraction)
	var lens := lerpf(blend.from_lens, blend.to_lens, fraction)
	CameraFraming.apply(battle_camera, backdrop, _gameplay_pose, lens, $BattleView.size)
	if float(blend.elapsed) >= DEFAULT_SHOT_SECONDS:
		_default_shot_index = blend.index
		_default_shot_blend.clear()
		if _default_shot_index == 0: _restore_classic_camera()


func _defense_flank_offset() -> float:
	# Measure the authored ship regions in the resting camera. Keep the HUD
	# steady while a cinematic temporarily moves that camera or either ship.
	if _preview_applied or _default_shot_index != 0 or not _default_shot_blend.is_empty() or (is_instance_valid(cinematic_director) and cinematic_director.active):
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


func _update_environment_fill(delta: float) -> void:
	if lighting_rig == null or _lighting_profile == null or _lighting_reference.is_empty(): return
	if _lighting_profile.fill_sweep_yaw <= 0.0: return
	# The LGT audition is a static comparison; never overwrite its pose.
	if lighting_preview_index != 0: return
	var enabled := _motion_allowed and winner.is_empty() and not checkpoint_exit
	if _lighting_profile.resource_path == "res://resources/presentation/lighting/viridian.tres":
		enabled = enabled and CardPreferences.battle_vfx()
	if not enabled:
		if _fill_sweep_active:
			lighting_rig.sample_fill_sweep(_lighting_reference, _lighting_profile, 0.0, 0.0)
			_fill_sweep_phase = 0.0
			_fill_sweep_active = false
		return
	_fill_sweep_active = true
	_fill_sweep_phase = fposmod(_fill_sweep_phase + delta * TAU / maxf(8.0, _lighting_profile.fill_sweep_period), TAU)
	lighting_rig.sample_fill_sweep(_lighting_reference, _lighting_profile, _fill_sweep_phase)


func _process(delta: float) -> void:
	if _resolution != null:
		if engagement_preview or not is_visible_in_tree() or $BattleView/Viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
			_resolution.last = 0
		elif _resolution.sample(Time.get_ticks_usec(), _quality.frame_limit()):
			_apply_density()
	_update_environment_fill(delta)
	if engagement_preview: return
	_update_default_shot(delta)
	if _default_shot_blend.is_empty() or cinematic_director.command_camera.active: _update_cinematic_drift(delta)
	_update_spatial_defense(delta)
	if is_instance_valid(cinematic_director) and cinematic_director.active and cinematic_director.kind == "introduction":
		cinematic_director.mask_ui()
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
	_fit_lighting_button()
	_fit_hand_backing()


func _flight_frame() -> Rect2:
	return DockLayout.flight_frame(_battle_bounds(), interface_design.streamlined_hand, interface_design)


func _hide_combat_callouts() -> bool:
	return true


func present_ship_event(ship: Node3D, amount: int, caption: String, tint: Color, anchor := Vector3.INF) -> bool:
	if not interface_design.command_console or not is_instance_valid(ship_events) or not CardPreferences.battle_vfx():
		return false
	var text := "%+d  %s" % [amount, caption] if amount != 0 else caption
	ship_events.present(ship, _ship_bounds.get(ship, AABB()), anchor, text, tint)
	return true


func _classic_tangent(original: float) -> float:
	var aspect := maxf(0.2, size.x / maxf(1.0, size.y))
	var desired := original * 0.85 * minf(1.0, (16.0 / 9.0) / maxf(0.2, aspect))
	var field := battle_camera.get_parent()
	var inverse := _authored_pose.affine_inverse()
	var room := maxf(0.2, (_flight_frame().size.x / maxf(1.0, size.x)) * 0.94)
	var focus := Vector3.ZERO
	for anchor in ["PlayerShip", "EnemyShip"]:
		focus += inverse * field.get_node(anchor).global_position * 0.5
	var center := 1.0 - 2.0 * _flight_frame().get_center().y / maxf(1.0, size.y)
	for anchor in ["PlayerShip", "EnemyShip"]:
		var ship: Node3D = field.get_node(anchor)
		var bounds: AABB = ship.measure_hull()
		var relative := inverse * ship.global_transform
		for i in 8:
			var point := relative * bounds.get_endpoint(i)
			if point.z < -0.05:
				desired = maxf(desired, absf(point.x) / (-point.z * aspect * room))
		# Classic also keeps the fitted shield contact envelope on screen.
		var shield: Node3D = ship.get_node("Shield")
		var volume := inverse * shield.global_transform
		var rows := volume.basis.transposed()
		for sign: float in [-1.0, 1.0]:
			var horizontal := CameraFraming.ellipsoid_tangent(sign * volume.origin.x, volume.origin.z,
				sign * rows.x, rows.z)
			var vertical := CameraFraming.ellipsoid_tangent(sign * (volume.origin.y - focus.y),
				volume.origin.z - sign * focus.z * center, sign * rows.y, rows.z)
			desired = maxf(desired, maxf(horizontal / aspect, vertical) * 1.012)
	return desired


func _install_hand_backing() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	var ink: Color = BattleHUD.Holo.DEFAULT.surface_depth
	gradient.colors = PackedColorArray([Color(ink, 0.0), Color(ink, 0.50), Color(ink, 0.96)])
	var texture := GradientTexture2D.new()
	texture.width = 4
	texture.height = 96
	texture.fill_to = Vector2(0.0, 1.0)
	texture.gradient = gradient
	_hand_backing = TextureRect.new()
	_hand_backing.name = "HandBacking"
	_hand_backing.texture = texture
	_hand_backing.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hand_backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hand_backing)
	move_child(_hand_backing, $BattleView.get_index() + 1)


func _fit_hand_backing() -> void:
	if not is_instance_valid(_hand_backing) or not is_instance_valid(hud): return
	var top: float = hud.cards[0].position.y - 44.0
	_hand_backing.position = Vector2(0.0, top)
	_hand_backing.size = Vector2(size.x, size.y - top)
	_hand_backing.self_modulate.a = interface_design.backing_opacity
	if not cinematic_director.active: _hand_backing.visible = interface_design.full_battlefield
	$HandRule.default_color.a = interface_design.accent * 0.52 if interface_design.full_battlefield else 0.58


func _install_discard_button() -> void:
	_discard_toggle = Button.new()
	_discard_toggle.name = "DiscardMode"
	_discard_toggle.toggle_mode = true
	_discard_toggle.tooltip_text = "Choose a card to recover its listed resources. Press Escape or the Cancel control to return."
	preload("res://scripts/ui/encounter_presentation.gd").action(_discard_toggle)
	_discard_toggle.pressed.connect(func(): _set_discard_mode(not discard_mode))
	add_child(_discard_toggle)
	_discard_glyph = BattleHUD.Glyph.new()
	_discard_glyph.kind = "discard"
	_discard_glyph.size = Vector2(27.0, 27.0)
	_discard_toggle.add_child(_discard_glyph)


func _discard_available() -> bool:
	return (is_instance_valid(_discard_toggle) and interface_design.streamlined_hand
		and (battle_setup == null or not battle_setup.guided
			or CardPreferences.card_interaction() == CardPreferences.CardInteraction.DIRECT_PLAY))


func _set_discard_mode(enabled: bool) -> void:
	if discard_mode == enabled or (enabled and (not _discard_available() or not card_input_ready())): return
	discard_mode = enabled
	if is_instance_valid(card_focus): card_focus.focus.dismiss(false)
	if is_instance_valid(hud):
		hud.tactical.dismiss(true)
		if not cinematic_director.active: refresh_display()
		else: _update_hand_face()


func _update_hand_face() -> void:
	if not is_instance_valid(_discard_toggle) or not is_instance_valid(hud): return
	var supported := _discard_available()
	var ready := supported and card_input_ready()
	if not ready: discard_mode = false
	_discard_toggle.visible = supported and winner.is_empty() and not cinematic_director.active
	_discard_toggle.disabled = not ready
	_fit_discard_caption()
	for slot in hud.cards.size():
		var card: Control = hud.cards[slot]
		var definition: Resource = hand.cards[slot]
		var refund := ""
		if discard_mode and definition != null:
			refund = "Disarm\nNo refund" if card.armed else "+%d\n%s" % [
				floori(definition.cost / 3.0), definition.family.capitalize()]
		card.set_battle_hand_face(interface_design, supported, discard_mode, refund, _motion_allowed)
		if discard_mode and definition != null:
			card.disabled = false
			card.tooltip_text = card.get_node("DiscardButton").tooltip_text


func _fit_discard_caption() -> void:
	var caption := ("Cancel" if interface_design.aerospace else "Cancel discard") if discard_mode else "Discard"
	if _discard_toggle.text != caption:
		_discard_toggle.text = caption
		_discard_toggle.accessibility_name = "Cancel discard" if discard_mode else "Discard mode"
	var mounted: bool = interface_design.command_console
	BattleHUD.CommandConsole.style_key(_discard_toggle, Color("#f09389"), mounted)
	_discard_glyph.visible = mounted
	if mounted:
		_discard_glyph.position = Vector2((_discard_toggle.size.x - _discard_glyph.size.x) * 0.5, 9.0)
		_discard_glyph.ink = Color("#f09389") if not _discard_toggle.disabled else Color("#768193")
		if _discard_toggle.get_theme_font_size("font_size") != 16:
			_discard_toggle.add_theme_font_size_override("font_size", 16)
		_discard_toggle.set_pressed_no_signal(discard_mode)
		for state in BattleHUD.CommandConsole.KEY_STYLES:
			var box := _discard_toggle.get_theme_stylebox(state)
			if box.content_margin_top != 30.0: box.content_margin_top = 30.0


func _hand_pressed(slot: int, discard: bool) -> void:
	if discard_mode and card_input_ready():
		_set_discard_mode(false)
		_discard_card(slot)
	elif discard and _discard_available() and card_input_ready():
		card_focus.choose(slot)
	else:
		super._hand_pressed(slot, discard)


func _unhandled_input(event: InputEvent) -> void:
	if discard_mode and event.is_action_pressed("ui_cancel"):
		_set_discard_mode(false)
		get_viewport().set_input_as_handled()


func _stop_drift() -> void:
	if _drift_weight <= 0.0: return
	_drift_weight = 0.0
	CameraFraming.apply(battle_camera, backdrop, _gameplay_pose, battle_camera.fov, $BattleView.size)


func _update_cinematic_drift(delta: float) -> void:
	if is_instance_valid(cinematic_director) and cinematic_director.command_camera.active:
		if not _motion_allowed or not _command_live(): cinematic_director.command_camera.release()
		else: return
	if not is_instance_valid(cinematic_director) or cinematic_director.active or cinematic_director.exiting:
		return
	var enabled := _drift_enabled and _motion_allowed and winner.is_empty() and not checkpoint_exit
	if not enabled and _drift_weight <= 0.0: return
	_drift_weight = move_toward(_drift_weight, float(enabled), delta * 0.60)
	if enabled: _drift_elapsed += delta
	var player := cinematic_director.player as Node3D
	var enemy := cinematic_director.enemy as Node3D
	var focus := player.global_position.lerp(enemy.global_position, 0.5)
	var framing: Rect2 = _flight_frame().grow(8.0) if interface_design.full_battlefield else $BattleView.get_rect()
	if interface_design.aerospace:
		framing = framing.grow_individual(size.x * 0.025, 0.0, size.x * 0.025, 0.0)
		# A deliberately composed shot may already use its authored edge margin.
		# Give the orbit that same envelope instead of snapping back at the edge.
		for ship: Node3D in [player, enemy]:
			var aspect: float = $BattleView.size.x / $BattleView.size.y
			var projected := CameraFraming.screen_bounds(_gameplay_pose, battle_camera.fov, aspect,
				ship.global_transform, _ship_bounds[ship])
			if projected.has_area():
				framing = framing.merge(Rect2(projected.position * $BattleView.size,
					projected.size * $BattleView.size).grow(8.0))
	var pose := drift_profile.pose(_gameplay_pose, focus, _drift_elapsed, _drift_weight)
	if not _drift_fits(pose, framing, player, enemy):
		var low := 0.0
		var high := _drift_weight
		pose = _gameplay_pose
		for iteration in 5:
			var margin := (low + high) * 0.5
			var trial := drift_profile.pose(_gameplay_pose, focus, _drift_elapsed, margin)
			if _drift_fits(trial, framing, player, enemy):
				pose = trial
				low = margin
			else:
				high = margin
	CameraFraming.apply(battle_camera, backdrop, pose, battle_camera.fov, $BattleView.size)


func _drift_fits(pose: Transform3D, framing: Rect2, player: Node3D, enemy: Node3D) -> bool:
	var tangent := tan(deg_to_rad(battle_camera.fov * 0.5))
	var height: float = $BattleView.size.y
	var inverse := pose.affine_inverse()
	for ship: Node3D in [player, enemy]:
		var bounds: AABB = _ship_bounds.get(ship, AABB())
		for i in 8:
			var at := inverse * ship.to_global(bounds.get_endpoint(i))
			if at.z >= -battle_camera.near: return false
			var screen: Vector2 = $BattleView.size * 0.5 + Vector2(at.x, -at.y) * height / (-2.0 * at.z * tangent)
			if not framing.has_point(screen): return false
	return true


func _update_spatial_defense(delta: float) -> void:
	if interface_design.command_console: return
	if not is_instance_valid(hud) or hud.defense_origins.size() != 2 or _ship_bounds.size() != 2: return
	# Terminal and scripted shots retain the last HUD composition through settlement.
	if cinematic_director.active or not winner.is_empty():
		for line: Node2D in hud.callout_lines.values(): line.hide()
		hud.emp_leader.hide()
		return
	if interface_design.aerospace and hud._callout_style:
		_update_callouts(delta)
		return
	var enabled: bool = (interface_design.spatial
		and not hud.player_panel.open and not hud.enemy_panel.open and not allocation_popup.panel.visible
		and size.x >= 820.0)
	if not enabled and not _spatial_active: return
	_spatial_active = enabled
	var available := _battle_bounds()
	available.position.y += 136.0
	available.end.y = hud.cards[0].position.y - 10.0
	var occupied: Array[Rect2] = []
	var projected_frame: Rect2 = $BattleView.get_rect()
	for side in ["player", "enemy"]:
		var home: Rect2 = hud.defense_origins[side]
		var ship: Node3D = cinematic_director.get(side)
		var hull: AABB = _ship_bounds[ship]
		var anchor := Spatial.project(battle_camera, ship,
			hull.get_center() + Vector3.UP * hull.size.y * 0.42, projected_frame)
		var other_side := "enemy" if side == "player" else "player"
		var other: Node3D = cinematic_director.get(other_side)
		var companion: Rect2 = hud.defense_origins[other_side]
		var exclusions: Array[Rect2] = occupied.duplicate()
		exclusions.append(companion.grow(5.0))
		var behind: bool = not ship.is_visible_in_tree() or not ship.get_node("Body").visible
		if enabled and not behind and anchor.is_finite():
			var eye := battle_camera.global_position
			if eye.distance_squared_to(other.global_position) < eye.distance_squared_to(ship.global_position):
				var other_bounds: AABB = _ship_bounds[other]
				behind = Spatial.projected_bounds(battle_camera, other, other_bounds, projected_frame).has_point(anchor)
		var offset := Vector2(-home.size.x * 0.5, -home.size.y - 17.0)
		var position := home.position
		if enabled and projected_frame.has_point(anchor) and available.size.y >= home.size.y:
			# Close shots can put the far hull beside the header. Slide its group
			# inward along that edge so a small orbit doesn't swap HUD regions.
			var top_weight := 1.0 - smoothstep(available.position.y + 14.0, available.position.y + 78.0, anchor.y)
			offset.x += (home.size.x * 0.55 + 18.0) * top_weight * (1.0 if side == "player" else -1.0)
			var label_point := anchor.clamp(available.position + Vector2.ONE, available.end - Vector2.ONE)
			offset += anchor - label_point
			position = Spatial.resolve(label_point, home.size, offset, available, home.position, exclusions,
				_spatial_positions.get(side, Vector2.INF), delta if _motion_allowed else 0.0, behind)
		_spatial_positions[side] = position
		occupied.append(Rect2(position, home.size).grow(5.0))
		hud.place_defense(side, position, anchor if enabled and position != home.position else Vector2.INF)


func _mount_ship_readout(ship: Node3D, bounds: AABB, title: String, bias: Vector3) -> Node3D:
	var authored := ship.find_child(title, true, false) as Node3D
	if authored != null: return authored
	var body := ship.get_node("Body") as Node3D
	var anchor := Marker3D.new()
	anchor.name = title
	anchor.position = body.to_local(ship.to_global(bounds.get_center() + bounds.size * bias))
	body.add_child(anchor)
	return anchor


func _update_callouts(delta: float) -> void:
	var rect := _battle_bounds()
	rect.position.y += 134.0
	rect.end.y = hud.cards[0].position.y - 10.0
	var canvas: Rect2 = $BattleView.get_rect()
	var reserved: Array[Rect2] = []
	for panel: Control in [hud.player_panel.drawer, hud.enemy_panel.drawer, allocation_popup.panel]:
		# Reserve the allocation flyout before it opens: moving EMP must not
		# cover an existing control target or cause a jump on opening.
		if panel.visible or panel == allocation_popup.panel: reserved.append(panel.get_rect().grow(8.0))
	if allocation_popup.vertical and allocation_popup.detail.visible:
		reserved.append(allocation_popup.detail.get_global_rect().grow(6.0))
	var emp: Control = $FTLPanel
	var joined_emp: bool = interface_design.tactical_polish and interface_design.round_emp
	if not joined_emp: reserved.append(emp.get_rect().grow(7.0))
	var hull_areas: Dictionary[Node3D, Rect2] = {}
	for ship: Node3D in [cinematic_director.player, cinematic_director.enemy]:
		hull_areas[ship] = Spatial.projected_bounds(battle_camera, ship, _ship_bounds[ship], canvas)
		if interface_design.tactical_polish:
			# Rank stable screen slots against the resting camera, not the
			# oscillating camera. Leave a small margin for ambient motion.
			var aspect: float = canvas.size.x / maxf(1.0, canvas.size.y)
			var rest := CameraFraming.screen_bounds(_gameplay_pose, battle_camera.fov, aspect, ship.global_transform, _ship_bounds[ship])
			if rest.has_area():
				hull_areas[ship] = Rect2(canvas.position + rest.position * canvas.size, rest.size * canvas.size).grow(18.0)
	for side in ["player", "enemy"]:
		var home: Rect2 = hud.defense_origins[side]
		var x := 0.36 if side == "player" else 0.64
		var y := rect.position.y + (18.0 if side == "player" else 5.0)
		var joined: bool = joined_emp and side == "player"
		var pad := emp.size.x + 16.0 if joined else 0.0
		var extent := Vector2(home.size.x + pad, maxf(home.size.y, emp.size.y) if joined else home.size.y)
		var inset := Vector2(pad, (extent.y - home.size.y) * 0.5)
		var slots: Array[Vector2] = []
		if joined:
			# Fixed lower lanes keep the readout below the hull when space permits.
			# Reserve EMP and defense as one unit so neither can collide with the hand.
			for lane: float in [0.34, 0.42, 0.24, 0.50]:
				for rise: float in [0.0, 35.0]:
					var left := rect.position.x + rect.size.x * lane - home.size.x * 0.5 - pad
					slots.append(Vector2(clampf(left, rect.position.x, maxf(rect.position.x, rect.end.x - extent.x)), rect.end.y - extent.y - 5.0 - rise))
		else:
			for lane: float in [x, 0.50]:
				for drop: float in [0.0, 48.0]:
					slots.append(Vector2(rect.position.x + rect.size.x * lane - home.size.x * 0.5, y + drop))
		var ship: Node3D = cinematic_director.get(side)
		var mount: Node3D = _hud_mounts.get(ship)
		var point := Spatial.project(battle_camera, mount, Vector3.ZERO, canvas)
		var on_ship: bool = point.is_finite() and canvas.has_point(point) and ship.get_node("Body").visible
		if on_ship:
			var other: Node3D = cinematic_director.enemy if side == "player" else cinematic_director.player
			var eye := battle_camera.global_position
			if eye.distance_squared_to(other.global_position) < eye.distance_squared_to(mount.global_position):
				on_ship = not hull_areas[other].has_point(point)
		var hull_exclusions: Array[Rect2] = []
		for envelope: Rect2 in hull_areas.values():
			if envelope.has_area(): hull_exclusions.append(envelope.grow(5.0))
		var preference := point if on_ship else Vector2.INF
		if joined and on_ship: preference = Vector2(point.x - pad * 0.5, rect.end.y - extent.y * 0.5)
		if interface_design.tactical_polish:
			var subject: Rect2 = hull_areas[ship]
			# Preserve the original home as a deterministic first candidate, then
			# search the entire available negative space around both ships.
			slots = Spatial.negative_slots(rect, extent, home.position - inset)
			preference = subject.get_center() if subject.has_area() else point
			if joined and subject.has_area(): preference = Vector2(subject.get_center().x - pad * 0.35, subject.end.y + extent.y * 0.5 + 12.0)
		var selection := Spatial.negative_slot(preference, extent, rect, slots, reserved, hull_exclusions,
			_callout_slots.get(side, -1), interface_design.callout_dead_zone, joined, hull_areas[ship]) if interface_design.tactical_polish else Spatial.stable_slot(preference, extent, rect, slots, reserved,
			_callout_slots.get(side, -1), interface_design.callout_dead_zone, hull_exclusions)
		var destination := (home.position - inset).clamp(rect.position, (rect.end - extent).max(rect.position)) + inset
		if interface_design.spatial and selection >= 0:
			_callout_slots[side] = selection
			destination = slots[selection] + inset
		var previous: Vector2 = _spatial_positions.get(side, Vector2.INF)
		if _motion_allowed and not interface_design.tactical_polish and previous.is_finite() and destination.distance_to(previous) > 0.4:
			var intermediate := previous.lerp(destination, 1.0 - exp(-13.0 * delta))
			var moving := Rect2(intermediate - inset, extent)
			var clear_hull: bool = not interface_design.tactical_polish or not hull_exclusions.any(func(exclusion): return moving.intersects(exclusion))
			if rect.encloses(moving) and clear_hull and not reserved.any(func(exclusion): return moving.intersects(exclusion)):
				destination = intermediate
		_spatial_positions[side] = destination
		reserved.append(Rect2(destination - inset, extent).grow(10.0))
		hud.place_defense(side, destination, point if on_ship and interface_design.spatial else Vector2.INF)
		if joined:
			emp.position = destination + Vector2(-pad, (home.size.y - emp.size.y) * 0.5)
			var emp_mount: Node3D = _hud_mounts.get("emp")
			var emp_anchor := Spatial.project(battle_camera, emp_mount, Vector3.ZERO, canvas)
			var emp_visible := on_ship and emp_anchor.is_finite() and canvas.has_point(emp_anchor)
			hud.emp_leader.trace(emp_anchor if interface_design.spatial and emp_visible else Vector2.INF, emp.get_rect(),
				BattleHUD.Holo.DEFAULT.emp_bright, interface_design.callout_ink, true, true, _motion_allowed)
	if joined_emp: return
	var emp_point := Spatial.project(battle_camera, _hud_mounts.get("emp"), Vector3.ZERO, canvas)
	var emp_rect: Rect2 = $FTLPanel.get_rect()
	var draw_emp := (interface_design.round_emp and interface_design.spatial and canvas.has_point(emp_point)
		and emp_rect.get_center().distance_to(emp_point) < 280.0)
	hud.emp_leader.trace(emp_point if draw_emp else Vector2.INF, emp_rect, BattleHUD.Holo.DEFAULT.emp_bright,
		interface_design.callout_ink * 0.7, true, interface_design.tactical_polish, _motion_allowed)


func audition_interface(design: InterfaceDesign, ambient: bool, motion: bool) -> bool:
	if cinematic_director.active or not winner.is_empty(): return false
	var was_top_down := camera_preview_index == gameplay_shots().size() - 1
	interface_design = design.duplicate()
	_apply_ship_detail_quality()
	if environment_look != null:
		environment_look.set_compact(OS.has_feature("android") or interface_design.compact)
	_apply_highlight_glow(CardPreferences.highlight_glow())
	hud.design = interface_design
	camera_preview_index = gameplay_shots().size() - 1 if was_top_down else mini(camera_preview_index, gameplay_shots().size() - 2)
	_load_camera_choices()
	_callout_slots.clear()
	_drift_enabled = ambient
	_motion_allowed = motion
	_configure_shield_identity()
	_set_discard_mode(false)
	$BattleView.offset_bottom = 0.0 if design.full_battlefield else -325.0
	_restore_classic_camera()
	_fit_backdrop()
	if camera_preview_index != 0: _apply_preview_camera()
	_fit_combat_controls()
	_fit_ftl()
	refresh_display()
	return true


func _apply_ship_detail_quality() -> void:
	var compact := OS.has_feature("android") or interface_design.compact
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.set_compact_details(compact)


func _configure_shield_identity() -> void:
	if not is_instance_valid(cinematic_director) or _ship_bounds.size() != 2: return
	var enable := interface_design.shield_identity and CardPreferences.battle_vfx()
	var gain := interface_design.sweep_intensity * (0.72 if interface_design.compact or OS.has_feature("android") else 1.0)
	cinematic_director.player.configure_shield_identity(enable, _motion_allowed, interface_design.sweep_interval, gain, 2.7)
	cinematic_director.enemy.configure_shield_identity(enable, _motion_allowed, interface_design.sweep_interval, gain, 6.1)
	var faint: bool = interface_design.command_console and CardPreferences.battle_vfx() and CardPreferences.shield_fields()
	for ship in [cinematic_director.player, cinematic_director.enemy]:
		ship.configure_idle_shield_field(faint)


func _begin_battle_presentation() -> void:
	if starfront_handoff:
		if CardPreferences.skip_cinematics(): interface_motion.boot_started = true
		await super._begin_battle_presentation()
		return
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


func _compact_combat_effects() -> bool:
	return super._compact_combat_effects() or interface_design.compact


func _allows_ordered_card(_card: Resource) -> bool:
	return true


func _ordered_contact_available(exchange: Dictionary, side: String, card: Resource = null) -> bool:
	if not super._ordered_contact_available(exchange, side, card): return false
	if not _allows_heavy_camera() or exchange.resolution.direct_damage < cinematic_settings.heavy_beam_threshold:
		return true
	# Bespoke cards use ordinary delivery if their authored camera is unavailable.
	return command_director.authored_sequence(card) != ""


func acquire_command_camera(profile: int, events: Array[Dictionary]) -> RefCounted:
	var extent: Vector2 = $BattleView.size
	if not _motion_allowed or extent.x <= 0 or extent.y <= 0 or not winner.is_empty(): return null
	var region := Rect2(Vector2.ZERO, Vector2.ONE)
	if interface_design.full_battlefield:
		var frame := _flight_frame()
		region = Rect2(frame.position / extent, frame.size / extent)
	var rig = cinematic_director.command_camera
	return rig if rig.acquire(cinematic_director, region, _ship_bounds, profile, events) else null


func command_reaction_camera(side: String, seconds: float, clock: Node) -> void:
	var view_size: Vector2 = $BattleView.size
	if view_size.x <= 0.0 or view_size.y <= 0.0: return
	var flight := _flight_frame()
	await cinematic_director.reaction_emphasis(side, Rect2(flight.position / view_size, flight.size / view_size),
		seconds, clock)


func _allows_heavy_camera() -> bool:
	return scripted_heavy_camera and _motion_allowed and cinematic_director.allowed()


func _prepare_beam_presentation(side: String, card: Resource, exchange: Dictionary = {}) -> float:
	if not _allows_heavy_camera() or command_director.authored_sequence(card) != "": return 0.0
	var cinematic := false
	if exchange.is_empty():
		var other := "enemy" if side == "player" else "player"
		var forecast := CombatForecast.predict(card, ship_snapshot(side), ship_snapshot(other), modifier.forecast_context())
		cinematic = forecast.outcomes.any(func(outcome):
			var damage: int = outcome.damage.get("direct_damage", 0)
			return damage >= cinematic_settings.heavy_beam_threshold or (damage > 0 and outcome.target.hull <= 0))
	else:
		var damage: int = exchange.resolution.direct_damage
		cinematic = damage >= cinematic_settings.heavy_beam_threshold or (damage > 0 and exchange.target.hull <= 0)
	if not cinematic: return 0.0
	_beam_choreographed = true
	var actor: Node3D = cinematic_director.player if side == "player" else cinematic_director.enemy
	var victim: Node3D = cinematic_director.enemy if side == "player" else cinematic_director.player
	await cinematic_director.beam_charge(actor, victim, camera_preview_index != 0 or _default_shot_index != 0 or not _default_shot_blend.is_empty() or _drift_weight > 0.001)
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
