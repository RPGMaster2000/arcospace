extends Control
const FrameTiming = preload("res://scripts/ui/frame_capture.gd")
const HoloFrame = preload("res://scripts/ui/holographic/frame.gd")

const WarzoneVictoryBanner = preload("res://scripts/ui/warzone_victory_banner.gd")
const DevBuild = preload("res://scripts/build_profile.gd")
const StrategicActivity = preload("res://scripts/expedition/strategic_activity.gd")
const StrategicOverview = preload("res://scripts/presentation/star_system/strategic_time_overview.gd")
const MenuPreferences = preload("res://scripts/ui/menu_preferences.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const WarzoneIcons = preload("res://scripts/ui/warzone_indicators.gd")
# RESPONSIBILITY: Route exploration screens and connect their choices to ExpeditionState.
# DOES NOT: Calculate rewards, generate encounters or implement combat rules.
# EXTEND: Route choices to State; _clear resets UI only, never the expedition ledger.
const Save = preload("res://scripts/persistence/expedition_save.gd")
const AssaultBiomes = preload("res://scripts/prototypes/planetary_valley_themes.gd")
const Persistence = preload("res://scripts/expedition/expedition_persistence.gd")
const BattleSession = preload("res://scripts/expedition/expedition_battle.gd")
const Tutorial = preload("res://scripts/tutorial/expedition_tutorial.gd")
const GuidedBattle = preload("res://scripts/tutorial/guided_battle.gd")
const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const TutorialProfile = preload("res://scripts/tutorial/tutorial_profile.gd")
var tutorial: Tutorial
var persistence = Persistence.new()
var battle_session = BattleSession.new()
var ground_assault: Control
var _preparing_ground: Control
var ground_marker := {}
# Compatibility properties forward to the component's single owner.
var save_store:
	get: return persistence.store
	set(value): persistence.store = value
var persistence_enabled: bool:
	get: return persistence.enabled
	set(value): persistence.enabled = value
var resume_data: Dictionary = {}
var strategic_overview: StrategicOverview
var playtest_milestone: CanvasLayer
var warzone_victory_banner: WarzoneVictoryBanner
var _poi_card_receipt_key := ""
var _warzone_victory_seen := 0
var _strategic_shutdown := false
const StarfrontHandoff = preload("res://scripts/presentation/star_system/combat_handoff.gd")
const OpticalIris = preload("res://scripts/presentation/opening/optical_iris.gd")
var _starfront_handoff: StarfrontHandoff
const EngagementFlow = preload("res://scripts/presentation/star_system/engagement_flow.gd")
const LoadingCover = preload("res://scripts/presentation/opening/loading_cover.gd")
var engagement := EngagementFlow.new()
var _starfront_return: Dictionary = {}
var _return_board: Node
var _return_owner: Resource
var _return_develop := false
var _aftermath_running := false
var _aftermath_wreck: Node3D
var _aftermath_label: CanvasLayer
const AftermathModels = preload("res://scripts/presentation/star_system/destination_models.gd")
const VictoryTiming = preload("res://scripts/presentation/battle_cinematic_settings.gd")
var _application_suspended := false
var capture_hud = preload("res://scripts/ui/warzone_capture_hud.gd").new()
var _capture_hold := -1
var _capture_clock_usec := 0
var _wait_hold_active := false
var _wait_hold_clock_usec := 0
var _wait_hold_elapsed := 0.0
var developer_test: Dictionary = {}
var _developer_one_hit_kill := false
var save_error: AcceptDialog
var _battle_checkpoint: Dictionary:
	get: return persistence.battle_checkpoint
	set(value): persistence.battle_checkpoint = value
var _battle_marker: Dictionary:
	get: return persistence.battle_marker
	set(value): persistence.battle_marker = value
var _previous_auto_quit: bool = true
var _previous_back_quit: bool = true
const State = preload("res://scripts/expedition_state.gd")
const BOARD = preload("res://scenes/board_3d.tscn")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
@export var visual_settings: Resource = preload("res://resources/visual/alpha_visual_settings.tres")
const OutpostScreen = preload("res://scripts/ui/outpost_screen.gd")
const ExpeditionScreen = preload("res://scripts/ui/expedition_screen.gd")
const ExpeditionText = preload("res://scripts/ui/expedition_text.gd")
const CardManagement = preload("res://scripts/ui/card_management_screen.gd")
const SkillGrid = preload("res://scripts/ui/skill_grid_screen.gd")
const FieldRepairControls = preload("res://scripts/ui/field_repair_controls.gd")
var outpost_screen: OutpostScreen
var screen: ExpeditionScreen
var card_management: CardManagement
const CommandCenter = preload("res://scripts/ui/command_center.gd")
var command_center: CommandCenter
var skill_grid: SkillGrid
var status_shortcut: Button
var _arsenal_mode := ""
var _card_owner: Resource
var _card_revision: int = -1
var _equipment_prompt := false
# Presentation aliases for existing expedition callers.
var replacement_key: String:
	get: return card_management.selected_card.identity_key() if is_instance_valid(card_management) and card_management.selected_card != null else ""
var replacement_selection: Label:
	get: return card_management.selection if is_instance_valid(card_management) else null
var replace_button: Button:
	get: return card_management.confirm_button if is_instance_valid(card_management) else null
var incoming_portrait: Button:
	get: return card_management.incoming_portrait if is_instance_valid(card_management) else null
var card_gallery: VBoxContainer:
	get: return card_management.gallery if is_instance_valid(card_management) and card_management.shade.visible else null
# TUNE: Disable to restore the original grid; both presentations use the same encounter state.
@export var use_star_map: bool = true
## Disable for the temporary 2D map fallback.
@export var use_3d_star_map: bool = true
@export var star_system_settings: Resource = preload("res://resources/presentation/star_system_settings.tres")
# TUNE: Seconds before a selected map destination opens; no travel cost or rules change.
@export_range(0.1, 2.0, 0.1) var star_map_travel_duration: float = 1.4
@export_group("Hull warning")
## TUNE: Seconds per soft double heartbeat, maximum draw scale, and red tint strength.
@export_range(1.0, 3.0, 0.05) var hull_pulse_period: float = 1.45
@export_range(1.0, 1.04, 0.005) var hull_pulse_scale: float = 1.03
@export_range(0.0, 0.5, 0.01) var hull_pulse_intensity: float = 0.22
@export_group("")
var settings_button: Button:
	get: return screen.settings_button if is_instance_valid(screen) else null
var field_repairs: VBoxContainer
var station_preview: VBoxContainer:
	get: return outpost_screen.preview if is_instance_valid(outpost_screen) else null
var star_map: Control
var transition: CanvasLayer
var loading_cover: CanvasLayer
# Ephemeral presentation only; authoritative travel/rewards remain in State/Deck.
enum Phase { OVERVIEW, TRAVELING, CHASEDOWN, DESTINATION, RESOLVING, REWARD, BATTLE_ENTRY, BATTLE, FTL, INTRO, EXITED }
var phase: Phase = Phase.OVERVIEW
var _deck_trim_previous_phase := -1
var _shop_slot := -1
var _shop_revision := -1
var _presentation_revision: int = 0
var transitioning: bool:
	get: return phase in [Phase.BATTLE_ENTRY, Phase.FTL, Phase.INTRO]
var inspecting: bool = false
var inspection_backing_color: Color
var map_system: int = -1
var map_destination: int = -1

@export var rules: Resource = preload("res://encounters/expedition_rules.tres")
## Optional accessibility preference; bundled emoji render by default on Android.
@export var text_icons_on_android: bool = false
var approach_note: Label:
	get: return outpost_screen.note if is_instance_valid(outpost_screen) else screen.approach_note
var repair_selector: HSlider:
	get: return outpost_screen.selector if is_instance_valid(outpost_screen) else null
var service_confirmation_revision: int:
	get:
		return outpost_screen.revision if is_instance_valid(outpost_screen) else -1
var return_to_outpost: bool = false
var play_system_intro := false
var opening_arrival_duration := 0.0
var opening_launch := false
var selected_ship: int = 0
var state: Resource
var battle: Node:
	get: return battle_session.current if is_instance_valid(battle_session.current) else null
	set(value): battle_session.current = value
var view: VBoxContainer:
	get: return screen.view if is_instance_valid(screen) else null
var resource_bar: HFlowContainer:
	get: return screen.resource_bar if is_instance_valid(screen) else null
var legend: Button:
	get: return screen.legend if is_instance_valid(screen) else null
var deck_button: Button:
	get: return screen.deck_button if is_instance_valid(screen) else null
var current_deck_viewer: CanvasLayer
var outcome_flash: CanvasLayer
var presenting_outcome: bool:
	get: return phase == Phase.RESOLVING
var mission_header: Label:
	get: return screen.mission_header if is_instance_valid(screen) else null
var heading_row: HBoxContainer:
	get: return screen.heading_row if is_instance_valid(screen) else null
var jump_button: Button:
	get: return screen.jump_button if is_instance_valid(screen) else null
var return_button: Button:
	get: return screen.return_button if is_instance_valid(screen) else null
var confirmation: CanvasLayer:
	get: return outpost_screen.confirmation if is_instance_valid(outpost_screen) else screen.confirmation
var confirm_button: Button:
	get: return outpost_screen.confirm_button if is_instance_valid(outpost_screen) else screen.confirm_button
var title: Label:
	get: return screen.title if is_instance_valid(screen) else null
var ui: MarginContainer:
	get: return screen.ui if is_instance_valid(screen) else null
var scroll: ScrollContainer:
	get: return screen.scroll if is_instance_valid(screen) else null
var header: PanelContainer:
	get: return screen.header if is_instance_valid(screen) else null
var footer: HBoxContainer:
	get: return outpost_screen.footer if is_instance_valid(outpost_screen) else screen.footer
var more_hint: Control:
	get: return screen.more_hint if is_instance_valid(screen) else null
var grid: GridContainer:
	get: return outpost_screen.options if is_instance_valid(outpost_screen) else screen.grid
var selected_approach: int:
	get: return outpost_screen.selected_slot if is_instance_valid(outpost_screen) else screen.selected_approach
var approach_buttons: Array[Button]:
	get: return outpost_screen.buttons if is_instance_valid(outpost_screen) else screen.approach_buttons
var view_kind: String:
	get:
		if (is_instance_valid(card_management) and card_management.shade.visible
			and not card_management.closing and card_management.mode not in ["purchase", "equip"]):
			return "replacement" if card_management.mode == "replace" else "outcome"
		return screen.kind if is_instance_valid(screen) else ""
var selected_encounter: int = -1

#region Screen initialization


var homeworld_sequence = preload("res://scripts/presentation/star_system/homeworld_sequence.gd").new()
var homeworld_previous_phase: Phase = Phase.OVERVIEW

func profile_section() -> String:
	if state == null or _application_suspended: return ""
	if is_instance_valid(loading_cover): return "loading"
	if is_instance_valid(ground_assault): return "planetary"
	if is_instance_valid(command_center) and command_center.shade.visible: return "command_center"
	if phase == Phase.FTL: return "ftl"
	if phase == Phase.BATTLE_ENTRY: return "approach"
	if is_instance_valid(battle): return "victory" if not battle.winner.is_empty() else "battle"
	if is_instance_valid(engagement.panel): return "assessment"
	if transitioning: return "transition"
	match phase:
		Phase.OVERVIEW: return "map"
		Phase.TRAVELING: return "travel"
		Phase.DESTINATION: return "point_of_interest"
	return "expedition"


func profile_target() -> Dictionary:
	if state == null: return {}
	if is_instance_valid(ground_assault): return ground_assault.profile_target()
	if is_instance_valid(command_center) and command_center.shade.visible:
		return {"viewport": command_center.status.bay.viewport, "seed": state.seed_used}
	var board := battle if is_instance_valid(battle) else engagement.board
	if is_instance_valid(board) and board.has_method("profile_target"): return board.profile_target()
	var target := {"viewport": star_map.viewport if is_instance_valid(star_map) else null, "seed": state.seed_used}
	if is_instance_valid(star_map) and is_instance_valid(star_map.camera):
		target.map_zoom_ratio = star_map.camera.zoom_scale / maxf(0.001, star_map.camera.chart_fitted_overview_zoom(star_map.settings))
		target.map_pinching = star_map.pinching
		target.map_traveling = star_map.traveling
	return target


const BuildBudget = preload("res://scripts/presentation/opening/build_budget.gd")
var staged := false

func _ready() -> void:
	if resume_data.has("state"):
		developer_test = resume_data.state.developer_test
	if not developer_test.is_empty():
		persistence_enabled = false
	add_child(homeworld_sequence)
	homeworld_sequence.finished.connect(func():
		if state != null and not state.run_ended and phase == Phase.INTRO:
			phase = homeworld_previous_phase
			state.navigation.rebase_movement(state.navigation.position))
	_build_ui()
	tutorial = Tutorial.new()
	tutorial.host = self
	add_child(tutorial)
	playtest_milestone = preload("res://scripts/ui/playtest_milestone.gd").new()
	add_child(playtest_milestone)
	playtest_milestone.acknowledged.connect(_acknowledge_milestone)
	playtest_milestone.save_quit_requested.connect(_save_and_quit)
	strategic_overview = StrategicOverview.new()
	add_child(strategic_overview)
	strategic_overview.impact_active = func(): return homeworld_sequence.active
	strategic_overview.slice_presented.connect(_present_homeworld_damage_during_activity)
	if not developer_test.is_empty() and DevBuild.developer_tools(): strategic_overview.enable_developer_controls()
	add_child(capture_hud)
	capture_hud.cancel_requested.connect(_stop_capture_hold.bind("Hold cancelled"))
	warzone_victory_banner = WarzoneVictoryBanner.new()
	add_child(warzone_victory_banner)
	warzone_victory_banner.dismissed.connect(_finish_warzone_aftermath)
	screen.overview_hud.system_details_requested.connect(_show_system_details)
	screen.overview_hud.warzone_wait_requested.connect(_wait_in_warzone)
	screen.overview_hud.warzone_wait_held.connect(func(pressed: bool):
		if pressed: _start_hold_wait()
		else: _end_hold_wait())
	screen.overview_hud.lattice_overlay_changed.connect(func(enabled: bool):
		if is_instance_valid(star_map) and state.is_warzone(): star_map.set_lattice_overlay(enabled))
	_setup_decoy_controls()
	card_management = CardManagement.new()
	add_child(card_management)
	card_management.confirmed.connect(_management_confirmed)
	card_management.declined.connect(_management_declined)
	card_management.save_quit_button.visible = persistence_enabled or not developer_test.is_empty()
	if not developer_test.is_empty():
		card_management.save_quit_button.text = "Exit Test"
	card_management.save_quit_requested.connect(func():
		if (phase == Phase.REWARD or card_management.mode in ["purchase", "equip"]) and not card_management.closing: _save_and_quit())
	card_management.closed.connect(func():
		if _equipment_prompt:
			_equipment_prompt = false
			command_center.process_mode = Node.PROCESS_MODE_INHERIT
			skill_grid.process_mode = Node.PROCESS_MODE_INHERIT
			current_deck_viewer.process_mode = Node.PROCESS_MODE_INHERIT
		screen.process_mode = Node.PROCESS_MODE_DISABLED if command_center.shade.visible else Node.PROCESS_MODE_INHERIT
		_card_owner = null
		_card_revision = -1
		_shop_slot = -1
		_shop_revision = -1
		if _deck_trim_previous_phase >= 0:
			if phase == Phase.REWARD:
				phase = _deck_trim_previous_phase as Phase
			_deck_trim_previous_phase = -1)
	current_deck_viewer = preload("res://scripts/ui/deck_viewer.gd").new()
	add_child(current_deck_viewer)
	command_center.archive = current_deck_viewer
	card_management.view_deck_requested.connect(_show_deck_from_offer)
	current_deck_viewer.closed.connect(func():
		if current_deck_viewer.embedded: command_center.request_close()
		else: card_management.set_deck_open(false))
	outcome_flash = preload("res://scripts/ui/outcome_flash.gd").new()
	outcome_flash.visual_settings = visual_settings
	add_child(outcome_flash)
	_setup_field_repairs()
	if persistence_enabled or not developer_test.is_empty():
		_previous_auto_quit = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false
		_previous_back_quit = get_tree().quit_on_go_back
		get_tree().quit_on_go_back = false
		_configure_settings_exit(settings_button.menu)
	if not staged: _enter_expedition(null)


# Only the title handoff opts in. Direct scene users still initialize inline.
func prepare_covered() -> void:
	var budget := BuildBudget.new(self)
	await _enter_expedition(budget)
	if budget.current(): staged = false


func _enter_expedition(budget: BuildBudget) -> void:
	if resume_data.is_empty():
		start_expedition()
	else:
		state = resume_data.state
		if state.is_warzone() and state.warzone.complete: _warzone_victory_seen = state.warzone.get_instance_id()
		selected_ship = state.player_ship
		_bind_progress()
		var marker: Dictionary = resume_data.get("battle", {})
		if marker.is_empty():
			await show_system(false, budget)
			if budget and not budget.current(): return
			_offer_playtest_milestone.call_deferred()
		elif budget and not state.planetary_post(int(marker.index)).is_empty():
			await _start_planetary(int(marker.index), true)
		else:
			start_battle(int(marker.index), int(marker.seed), marker.get("environment", {}), marker.get("combat", {}), true)

	if not resume_data.is_empty() and view_kind == "system" and _uses_3d_map() and not (_starfront_slice() and state.starfront_playtest_complete):
		if opening_arrival_duration > 0.0:
			_introduce_system(false, opening_arrival_duration)
		elif play_system_intro:
			_introduce_system()
		elif opening_launch:
			star_map.apply_opening_zoom()

# Construct exploration controls at runtime; many of these nodes do not exist in expedition.tscn.
func _build_ui() -> void:
	transition = preload("res://scripts/presentation/star_system/white_transition.gd").new()
	add_child(transition)
	screen = ExpeditionScreen.new()
	screen.hull_pulse_period = hull_pulse_period
	screen.hull_pulse_scale = hull_pulse_scale
	screen.hull_pulse_intensity = hull_pulse_intensity
	add_child(screen)
	screen.deck_requested.connect(_show_current_deck)
	skill_grid = SkillGrid.new()
	add_child(skill_grid)
	skill_grid.closed.connect(func():
		if skill_grid.embedded:
			command_center.request_close()
			return
		screen.process_mode = Node.PROCESS_MODE_INHERIT
		screen.skill_button.grab_focus())
	screen.skill_button.pressed.connect(_open_command_center)
	command_center = CommandCenter.new()
	add_child(command_center)
	# Capture the backdrop before parking the already covered map texture.
	screen.command_overlay = command_center.shade
	command_center.shade.visibility_changed.connect(screen._sync_report_render)
	command_center.grid = skill_grid
	command_center.closed.connect(func():
		screen.process_mode = Node.PROCESS_MODE_INHERIT
		if _return_develop:
			_return_develop = false
			show_system.call_deferred())
	skill_grid.archive_requested.connect(_inspect_unlocked_card)
	skill_grid.card_acquired.connect(_offer_acquired_equipment)
	screen.main_menu_requested.connect(_exit)
	screen.hull_requested.connect(_show_hull_info)
	screen.return_requested.connect(func():
		if inspecting: _dismiss_inspection()
		elif view_kind == "poi": _leave_poi()
		else: show_system())
	screen.cancel_requested.connect(_cancel_approach)
	screen.confirm_requested.connect(_confirm_approach)
	screen.jump_requested.connect(_jump)


func _label(text: String, font_size: int = 20) -> Label:
	return screen._label(text, font_size)


func _button(
	text: String, callback: Callable, disabled: bool = false, height: float = 64
) -> Button:
	return screen.add_action(text, callback, disabled, height)


func _grid(columns: int) -> GridContainer:
	return screen.add_grid(columns)


func _tile(
	parent: Node,
	heading: String,
	details: String,
	color: Color,
	callback: Callable,
	disabled: bool = false,
	centered: bool = false
) -> Button:
	return screen.add_tile(parent, heading, details, color, callback, disabled, centered)


func _icon(key: String) -> String:
	return Presentation.icon(
		key, get_theme_default_font(), text_icons_on_android and OS.has_feature("android")
	)


# Rebuild only the current exploration view while keeping ExpeditionState and map destination alive.
func _clear(kind: String, preserve_transition: bool = false, skip_map_focus: bool = false) -> void:
	var reward_receipt := kind == "outcome" and _uses_poi_receipt()
	var keep_port: bool = is_instance_valid(screen.port_visit) and not inspecting and (
		(kind == "poi" and selected_encounter == state.SERVICE_INDEX) or (kind == "outcome" and return_to_outpost))
	var departing_port: bool = is_instance_valid(screen.port_visit) and kind == "system"
	if not keep_port: screen.end_port_visit(departing_port)
	_end_hold_wait(false, false)
	_stop_capture_hold("", false)
	_cancel_decoy()
	if not preserve_transition:
		_cancel_presentation()
	command_center.dismiss()
	current_deck_viewer.dismiss()
	skill_grid.dismiss()
	field_repairs.clear()
	if is_instance_valid(outpost_screen):
		outpost_screen.clear()
	outpost_screen = null
	card_management.dismiss()
	state.field_repairs_open = kind == "system" and state.hull > 0
	if not _uses_3d_map():
		if is_instance_valid(star_map) and star_map.get_parent() == screen:
			screen.remove_child(star_map)
			star_map.queue_free()
			screen.map_layer = null
		star_map = null
	screen.reset_view(kind, state, use_star_map or state.is_defense() or state.is_warzone(), _icon, reward_receipt)
	_refresh_progression_buttons()
	if _uses_3d_map() and kind == "outcome" and not is_instance_valid(star_map) and state.navigation_origin != -1:
		_show_star_map(false)
	if _uses_3d_map() and is_instance_valid(star_map) and not star_map.visual_data.is_empty():
		_set_system_name(star_map.visual_data.name)
		screen.set_faction(_faction_profile())
	if not preserve_transition:
		phase = {"system": Phase.OVERVIEW, "chasedown": Phase.CHASEDOWN,
			"poi": Phase.DESTINATION, "preview": Phase.DESTINATION}.get(kind, Phase.REWARD)
	if reward_receipt:
		# Do not route a resolved visit back through the old split PoI focus.
		# Keep the presentation parked at the exact pre-receipt pose.
		screen.map_layout(false, false)
		if is_instance_valid(star_map):
			star_map.camera.cancel()
			star_map.interactive = false
			star_map.focus_orbit_enabled = false
			star_map.set_active(false)
		return
	if _uses_3d_map():
		var split: bool = kind in ["poi", "preview", "chasedown"] or (
			kind == "outcome" and map_destination != -1
		)
		var show_map: bool = kind == "system" or split
		screen.map_layout(show_map and state.hull > 0, split, inspecting, map_destination)
		# Reapply progression after focus reparents the dock and hides the old heading.
		_refresh_progression_buttons()
		if is_instance_valid(star_map):
			star_map.set_active(state.hull > 0 and show_map and not keep_port)
			if keep_port:
				screen.set_port_visit_visible(true)
			if kind == "system":
				star_map.overview()
				if departing_port and star_map.visible and star_map.objects.has(state.SERVICE_INDEX) \
					and MenuPreferences.ui_motion() > 0 and not MenuPreferences.skip_cinematics():
					var dock: Node3D = star_map.objects[state.SERVICE_INDEX]
					star_map.feedback.acknowledge(dock.position, float(dock.get_meta("radius", 0.65)), Color("ffc586"))
			else:
				star_map.interactive = inspecting
				var optical_dossier: bool = kind == "poi" and state.is_defense()
				if optical_dossier:
					# The dossier uses its own hero view. Keep the chart at its current
					# scale and pose (including a manual zoom), never orbit a map object.
					star_map.camera.cancel()
					star_map.camera.zoom_target = star_map.camera.zoom_scale
					star_map.focus_orbit_enabled = false
					star_map.orbit_velocity = Vector2.ZERO
				if split and not inspecting and not skip_map_focus and not keep_port and not optical_dossier:
					star_map.focus(map_destination)
					if kind == "outcome":
						var context: Dictionary = state.encounter_at(map_destination)
						if context.kind in ["poi","service"]:
							header.configure(context.poi,"Trading Outpost" if context.kind == "service" else "")
							header.show()
	else:
		screen.map_layout(false, false)


func _begin_presentation(next: Phase) -> int:
	if state != null: state.navigation.rebase_movement()
	card_management.dismiss(true)
	_presentation_revision += 1
	phase = next
	return _presentation_revision


func _presentation_current(revision: int, owner: Resource) -> bool:
	return revision == _presentation_revision and state == owner and is_inside_tree() and not is_queued_for_deletion() and phase != Phase.EXITED


func _show_loading(title: String, stage: String) -> CanvasLayer:
	if is_instance_valid(loading_cover): loading_cover.dismiss()
	loading_cover = LoadingCover.mount(self, title, stage)
	return loading_cover


func _release_loading() -> void:
	if is_instance_valid(loading_cover): loading_cover.release()


func prime_map_frame(first_frame := false) -> void:
	if is_instance_valid(star_map) and star_map.visible:
		star_map.prime_projection(first_frame)


# Let deferred layout and the generated viewport settle under the already
# opaque cover. Freeze only presentation tweens, not the authoritative state;
# a skipped arrival gets the same prepared scene with no imposed timer.
func prepare_map_reveal() -> void:
	if not is_instance_valid(star_map) or not star_map.visible: return
	var prepared_map: Node = star_map
	var tweens: Array[Tween] = []
	if star_map.introducing:
		for tween in [star_map.camera.motion, star_map.opening_motion, screen.overview_hud.motion]:
			if tween != null and tween.is_valid() and tween.is_running():
				tweens.append(tween)
				tween.pause()
	var rendered := DisplayServer.get_name() != "headless"
	if rendered:
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(prepared_map) or star_map != prepared_map: return
	prime_map_frame(true)
	if rendered:
		# One render opportunity after priming is sufficient. The camera and
		# introduction are still parked, so repeating the same projection on
		# another covered render frame only adds cold software-renderer work.
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(prepared_map) or star_map != prepared_map: return
		prime_map_frame()
	for tween in tweens:
		if tween.is_valid(): tween.play()


func _cancel_presentation() -> void:
	if is_instance_valid(_preparing_ground):
		_preparing_ground.queue_free()
		_preparing_ground = null
	if is_instance_valid(loading_cover): loading_cover.dismiss()
	loading_cover = null
	if is_instance_valid(warzone_victory_banner): warzone_victory_banner.finish()
	homeworld_sequence.cancel()
	if state != null: state.navigation.rebase_movement()
	# Invalidate first: cancellation wakes waiters synchronously.
	_presentation_revision += 1
	if _aftermath_running: _discard_return_board()
	_clear_starfront_handoff()
	engagement.dispose()
	if is_instance_valid(screen):
		screen.cancel_pending()
	if is_instance_valid(outcome_flash):
		outcome_flash.cancel()
	if is_instance_valid(transition):
		transition.cancel()
	if is_instance_valid(star_map) and star_map.has_method("cancel_presentation"):
		if star_map.traveling or transitioning:
			star_map.cancel_presentation()


# Both scene handoffs reveal only after the new presentation has initialized.
func _reveal_presentation(revision: int, owner: Resource, next: Phase) -> void:
	await get_tree().process_frame
	if not _presentation_current(revision, owner):
		return
	if await transition.fade(0.0, star_system_settings.white_fade_duration):
		if _presentation_current(revision, owner):
			phase = next
	else:
		_abort_presentation(revision, owner, next)


func _abort_presentation(revision: int, owner: Resource, next: Phase) -> void:
	if _presentation_current(revision, owner):
		_cancel_presentation()
		phase = next
		if is_instance_valid(star_map) and _uses_3d_map():
			star_map.overview()


func _travel_started() -> void:
	if phase == Phase.OVERVIEW:
		phase = Phase.TRAVELING
		if state.is_warzone(): screen.set_warzone_status(state)


#endregion

#region System navigation


func start_expedition(progression_version := State.SkillProgress.GRID) -> bool:
	var candidate = State.new()
	var tracked: bool = state != null and not state.guided.is_empty() and developer_test.is_empty()
	var guided: bool = tracked and not Tutorial.Profile.skipped() and not Tutorial.Profile.opening_complete()
	candidate.start(selected_ship, rules, 88115 if guided else 0, developer_test, progression_version)
	if tracked: candidate.guided = TutorialProgress.create(guided and candidate.is_defense())
	if not persistence.save_candidate(candidate):
		_show_save_error()
		return false
	_discard_return_board()
	_starfront_return = {}
	_cancel_presentation()
	phase = Phase.OVERVIEW
	if is_instance_valid(star_map) and star_map.get_parent() == screen:
		screen.remove_child(star_map)
		star_map.queue_free()
		star_map = null
		screen.map_layer = null
	map_system = -1
	map_destination = -1
	if state != null and state.progress_committed.is_connected(_progress_committed):
		state.progress_committed.disconnect(_progress_committed)
	state = candidate
	_developer_one_hit_kill = false
	persistence.reset_battle()
	_bind_progress()
	show_system()
	if play_system_intro and _uses_3d_map(): _introduce_system()
	return true


func _bind_progress() -> void:
	if not state.defense_advanced.is_connected(_defense_span_committed): state.defense_advanced.connect(_defense_span_committed)
	if not state.defense_activity_updated.is_connected(_defense_updated): state.defense_activity_updated.connect(_defense_updated)
	if not state.warzone_advanced.is_connected(_warzone_updated): state.warzone_advanced.connect(_warzone_updated)
	if not state.progress_committed.is_connected(_progress_committed):
		state.progress_committed.connect(_progress_committed)


func _progress_committed() -> void:
	command_center.committed()
	_refresh_progression_buttons()
	if state.is_defense(): _refresh_defense_hud()
	if state.is_warzone(): screen.set_warzone_status(state)
	if is_instance_valid(battle) and battle.result_recorded:
		battle.settings_button.menu.battle_restart_notice = false
	if persistence_enabled and strategic_overview.activity == null and not _save_progress():
		_show_save_error()


func _refresh_progression_buttons() -> void:
	var enabled: bool = state != null and state.uses_skill_grid()
	screen.skill_button.visible = enabled
	screen.deck_button.visible = not enabled
	if not enabled:
		screen.deck_button.text = "Deck"
		return
	screen.overview_hud.set_progression_counters(state.skills.unspent, state.skills.upgrades)
	screen.skill_button.tooltip_text = "Equipped · %d/%d\nOwned · %d cards" % [state.player_pool().size(), state.deck_limit(), state.owned_cards().size()]


func _show_skill_grid() -> void:
	_open_command_center(CommandCenter.Tab.ENGINEERING)


func _inspect_unlocked_card(id: String) -> void:
	command_center.select_tab(CommandCenter.Tab.ARCHIVE)
	current_deck_viewer.inspect_owned(id)


func _open_ship_status() -> void:
	resource_bar.overlay.dismiss()
	_open_command_center(CommandCenter.Tab.STATUS, resource_bar.entries.get("hull"))


func _open_command_center(tab := -1, focus_owner: Control = null) -> void:
	if not state.can_manage_progression() or not state.can_navigate() or homeworld_sequence.active or presenting_outcome or not _map_input_allowed(false, true):
		return
	if phase not in [Phase.OVERVIEW, Phase.DESTINATION, Phase.REWARD]: return
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	command_center.open(state, tab, focus_owner if focus_owner != null else screen.skill_button)


func _save_progress() -> bool:
	var started := FrameTiming.begin_work()
	var result := _perform_save_progress()
	FrameTiming.end_work("checkpoint_save", started)
	return result


func _perform_save_progress() -> bool:
	if strategic_overview.activity != null: _finish_strategic_action()
	_checkpoint_navigation_position()
	if is_instance_valid(ground_assault) or is_instance_valid(_preparing_ground):
		return not persistence.enabled or persistence.store.save_data(persistence.battle_checkpoint, ground_marker)
	return persistence.save_progress(state, battle)


func _show_save_error() -> void:
	if not is_instance_valid(save_error):
		save_error = Presentation.storage_notice()
		add_child(save_error)
	save_error.dialog_text = save_store.error
	save_error.popup_centered(Vector2i(520, 180))


func _configure_settings_exit(menu: CanvasLayer, in_battle: bool = false) -> void:
	menu.configure_feedback(func():
		if state == null: return ""
		return "%s · System %d · %s\nExpedition seed %d" % [state.ship().ship_name, state.system_number,
			state.system_name, state.seed_used])
	if not developer_test.is_empty():
		menu.configure_test_exit(_save_and_quit)
		if not in_battle and DevBuild.developer_tools(): _developer_map_actions(menu)
	elif persistence_enabled:
		menu.configure_save_quit(_save_and_quit, in_battle)


func _developer_map_actions(menu: CanvasLayer) -> void:
	var entries := HFlowContainer.new()
	menu.extra_settings.add_child(entries)
	for spec in [["Step map · 5s", _developer_advance.bind(false)],
			["Release due reserve", _developer_advance.bind(true)],
			["Grant 10 SP + 50 Salvage", _developer_grant],
			["Replay FTL", _developer_ftl_preview], ["Restart seeded run", _developer_restart],
			["Planetary prototype · exit test run", _developer_planetary_assault]]:
		var button := Button.new()
		button.text = spec[0]
		button.custom_minimum_size.y = 42
		button.pressed.connect(func():
			if not DevBuild.developer_tools() or persistence_enabled: return
			menu.dismiss()
			spec[1].call())
		entries.add_child(button)


func _developer_map_ready() -> bool:
	return DevBuild.developer_tools() and not persistence_enabled and not developer_test.is_empty() 		and state != null and phase == Phase.OVERVIEW and _map_input_allowed() 		and not state.navigation.leg_active and state.can_navigate()


func _developer_planetary_assault() -> void:
	if not _developer_map_ready(): return
	preload("res://scripts/prototypes/planetary_assault.gd").launch(self, state.ship(), state.player_pool())


func _developer_advance(deploy_reserve: bool) -> void:
	if not _developer_map_ready() or not (state.is_defense() or state.is_warzone()): return
	if deploy_reserve:
		if not state.is_defense() or state.defense.complete: return
		state.defense.reinforcement_remaining = 0.0
	_run_strategic_action(func(present: Callable) -> bool:
		state._spend_activity_time(0.5 if deploy_reserve else 5.0, state.progress_committed.emit, present)
		return true)


func _developer_grant() -> void:
	if not _developer_map_ready(): return
	state.grant_skill_points(10)
	state.salvage += 50
	state.progress_committed.emit()
	show_system()


func _developer_restart() -> void:
	if not _developer_map_ready(): return
	developer_test.seed = str(state.seed_used)
	start_expedition(state.skills.version)


func _developer_ftl_preview() -> void:
	if not _developer_map_ready() or not is_instance_valid(star_map): return
	var owner: Resource = state
	var map: Control = star_map
	var pose: Transform3D = map.ship.transform
	var orbit: int = map.orbit_index
	var revision := _begin_presentation(Phase.FTL)
	var completed: bool = await map.ftl_departure(transition)
	if not _presentation_current(revision, owner): return
	map.overview()
	map.ship.transform = pose
	map.orbit_index = orbit
	map.travel_direction = Vector3.ZERO
	if completed:
		await _reveal_presentation(revision, owner, Phase.OVERVIEW)
	else:
		_abort_presentation(revision, owner, Phase.OVERVIEW)


func _run_strategic_action(action: Callable) -> bool:
	if strategic_overview.active or _capture_hold >= 0 or _wait_hold_active:
		return false
	var previous_phase := phase
	var owner: Resource = state
	var present := Callable()
	if is_instance_valid(star_map) and (star_map.visible or is_instance_valid(screen.port_visit)) \
		and not is_instance_valid(battle) and MenuPreferences.strategic_time_overview():
		present = func(activity, settle):
			_begin_presentation(Phase.RESOLVING)
			if is_instance_valid(screen.port_visit):
				screen.set_port_visit_visible(false)
				star_map.set_active(true)
			strategic_overview.begin(activity, settle, star_map, screen)
			if state.is_warzone(): _warzone_updated(false)
	if not action.call(present):
		return false
	if strategic_overview.active:
		await strategic_overview.finished
		if owner != state or phase == Phase.EXITED or not is_inside_tree():
			return false
		phase = previous_phase
		if is_instance_valid(screen.port_visit):
			star_map.set_active(false)
			screen.set_port_visit_visible(true)
	return not _strategic_shutdown


func _finish_strategic_action() -> void:
	if is_instance_valid(strategic_overview) and strategic_overview.active:
		homeworld_sequence.cancel()
		strategic_overview.finish_immediately()
		homeworld_sequence.pending.clear()


func _save_and_quit() -> bool:
	if phase == Phase.EXITED:
		return true
	_end_hold_wait()
	_stop_capture_hold("", false)
	_strategic_shutdown = true
	_finish_strategic_action()
	_strategic_shutdown = false
	if developer_test.is_empty() and not _save_progress():
		_show_save_error()
		return false
	_go_to_menu()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_application_suspended = true
		_end_hold_wait(false, false)
		_stop_capture_hold("Hold paused")
		_finish_strategic_action()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_application_suspended = false
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_end_hold_wait()
		_stop_capture_hold("", false)
		_strategic_shutdown = true
		_finish_strategic_action()
		_strategic_shutdown = false
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED] and _wait_hold_active:
		_end_hold_wait(false, false)
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED] and _capture_hold >= 0:
		_capture_clock_usec = Time.get_ticks_usec()
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED] and is_instance_valid(strategic_overview):
		strategic_overview.rebase_clock()
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_UNPAUSED, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_RESUMED]:
		_navigation_clock = Time.get_ticks_msec()
		if state != null: state.navigation.rebase_movement()
	if (not persistence_enabled and developer_test.is_empty()) or state == null: return
	if phase == Phase.INTRO and what == NOTIFICATION_APPLICATION_PAUSED:
		opening_arrival_duration = 0.0
		_cancel_presentation()
		phase = Phase.OVERVIEW
	if what == NOTIFICATION_APPLICATION_PAUSED:
		if persistence_enabled and not _save_progress(): _show_save_error()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not persistence_enabled or _save_progress():
			_prepare_departure()
			get_tree().quit()
		else: _show_save_error()


func _exit_tree() -> void:
	_discard_return_board()
	_strategic_shutdown = true
	if is_instance_valid(card_management): card_management.dismiss(true)
	_cancel_presentation()
	phase = Phase.EXITED
	if persistence_enabled or not developer_test.is_empty():
		get_tree().auto_accept_quit = _previous_auto_quit
		get_tree().quit_on_go_back = _previous_back_quit


func _set_system_name(value: String) -> void:
	var headline: String = state.system_name if state.is_warzone() or (state.is_defense() and not state.defense.military.is_empty()) else value
	screen.set_system_name(headline if developer_test.is_empty() else "Test · " + headline)


func show_system(preserve_transition: bool = false, budget: BuildBudget = null) -> void:
	if engagement.active() and not preserve_transition: return
	if phase == Phase.EXITED or presenting_outcome or (transitioning and not preserve_transition):
		return
	if _aftermath_running and not preserve_transition: return
	if is_instance_valid(_return_board) and not _return_develop and not preserve_transition and state.pending_choice.is_empty():
		_return_from_victory()
		return
	if not state.run_ended and state.hull > 0 and state.pending_choice.is_empty() and not state.boons.pending.is_empty() and not (_starfront_slice() and state.can_jump()):
		_show_major_boon()
		return
	if state.hull > 0 and state.chasedown_unresolved():
		if state.active_battle < 0:
			if state.encounters[state.chasedown_index].response < 0:
				_show_chasedown()
			else:
				start_battle(state.chasedown_index)
		return
	if not (state.is_defense() and state.run_ended) and not state.pending_choice.is_empty():
		show_outcome()
		return
	if not is_instance_valid(_return_board): get_node("/root/Music").crossfade_to("starsystem", 0.46)
	return_to_outpost = false
	_clear("system", preserve_transition)
	if state.hull <= 0 or state.run_ended:
		if state.is_defense() and state.defense.failed() and _uses_3d_map():
			_show_star_map(false)
			screen.map_layout(true,false)
			star_map.set_active(true)
			phase = Phase.INTRO
			homeworld_sequence.begin(star_map,state,true,_exit)
			return
		var defeat_message: String = "Expedition ended — your ship was lost."
		if _uses_3d_map():
			screen.map_layout(false, false)
			if is_instance_valid(star_map): star_map.set_active(false)
		view.add_child(_label(defeat_message, 26))
		_button("Main Menu", _exit)
		return
	if state.is_defense() and state.defense.contact >= 0:
		_show_star_map(false)
		show_battle_preview(state.defense.contact)
		return
	if state.is_defense() and state.defense.missiles.pending >= 0:
		_show_star_map(false)
		_show_missile(state.defense.missiles.pending)
		return
	if use_star_map or state.is_defense() or state.is_warzone():
		await _show_star_map(true, budget)
		if budget and not budget.current(): return
		_present_starfront_return()
		# A docked purchase must be deployable as soon as the live map reopens.
		_update_decoy_controls()
		return
	screen.present_system_grid(state, _icon, _grid_travel)
	if not developer_test.is_empty(): _set_system_name(state.system_name)

	var destination: int = state.travel_destination
	if destination != -1:
		_resume_navigation.call_deferred(destination, _presentation_revision, state)


func _show_major_boon() -> void:
	_clear("major_boon")
	var id: String = state.boons.pending.front()
	var definition: Dictionary = State.MajorBoons.DEFINITIONS[id]
	view.add_child(_label("MAJOR BOON ACQUIRED", 20))
	view.add_child(_label(definition.name, 32))
	view.add_child(_label("Link one production system for the rest of this expedition. Its production continues normally."))
	view.add_child(_label("Pay %d linked resources to charge. Discharge on your next turn, then recharge for %d turns." % [definition.cost, definition.cooldown]))
	view.add_child(_label("Devastating Attack  ·  %d damage        Shield Surge  ·  +%d Shields" % [definition.damage, definition.shields]))
	var choices := _grid(3)
	var selection := {"family": ""}
	var confirm := _button("Confirm Permanent Link", func():
		if state.assign_boon_resource(id, selection.family): show_system(), true, 44)
	var group := ButtonGroup.new()
	for i in State.RESOURCES.size():
		var family: String = State.RESOURCES[i]
		var production: String = State.PRODUCTION[i]
		var skill_bonus: int = state.skill_bonuses().get(production, 0)
		var details := "%s · +%d/turn" % [family.capitalize(), state.production(production)]
		if skill_bonus > 0: details += "\nIncludes +%d from skills" % skill_bonus
		var tile := _tile(choices, State.MajorBoons.PRODUCTION[family], details, Presentation.Holo.DEFAULT.get(family), func():
			selection.family = family
			confirm.disabled = false
			confirm.text = "Permanently Link " + State.MajorBoons.PRODUCTION[family])
		tile.toggle_mode = true
		tile.button_group = group
	Presentation.HoloMotion.reveal(view)


# Adapt generated encounters to presentation entries; arrival uses visit, exactly like grid selection.
func _map_input_allowed(during_capture: bool = false, during_inspection: bool = false) -> bool:
	return (
		phase != Phase.EXITED and not _wait_hold_active and (during_capture or _capture_hold < 0) and not _application_suspended and not warzone_victory_banner.active and not strategic_overview.active and not transitioning and (during_inspection or not screen.focus_transition) and not screen.confirmation.shade.visible and not resource_bar.overlay.shade.visible
		and (not is_instance_valid(decoy_confirmation) or not decoy_confirmation.shade.visible)
		and not current_deck_viewer.shade.visible
		and not card_management.shade.visible
		and not skill_grid.shade.visible and not command_center.shade.visible
		and not settings_button.menu.shade.visible
		and not screen.system_details_overlay.shade.visible
		and not screen.poi_reward_mode
		and not playtest_milestone.shade.visible
		and (not is_instance_valid(outpost_screen) or not outpost_screen.confirmation.shade.visible)
	)


func _uses_3d_map() -> bool:
	return (state != null and (state.is_defense() or state.is_warzone())) or (use_star_map and use_3d_star_map)


func _show_star_map(resume_travel: bool = true, budget: BuildBudget = null) -> void:
	var new_system: bool = map_system != state.system_number
	if map_system != state.system_number:
		map_system = state.system_number
		map_destination = state.navigation_origin
	var new_map: bool = not is_instance_valid(star_map)
	# The lattice scene and the fleet markers are already maintained by
	# warzone_advanced. Only discovery completion can change on this return.
	if not new_map and not new_system and state.is_warzone() and star_map.warzone_view == state.warzone \
		and not state.navigation.leg_active:
		for key in state.encounter_positions:
			var index := int(key)
			if star_map.markers.has(index):
				star_map.markers[index].disabled = state.encounters[index].completed
				star_map.markers[index].set_state(state.encounters[index].completed, false, false)
		_set_system_name(star_map.visual_data.name)
		screen.set_warzone_status(state)
		return
	var entries: Array = screen.map_entries(state, _icon)
	if _uses_3d_map():
		if new_map:
			star_map = preload("res://scenes/star_system_3d.tscn").instantiate()
			star_map.settings = star_system_settings
			screen.mount_map(star_map)
		star_map.environment_source = state.environment_view
		star_map.modifier_source = state.preview_modifier
		star_map.run_seed = state.seed_used
		star_map.system_number = state.system_number
		star_map.layout_expansion = state.layout_expansion
		star_map.orbit_clearance = state.orbit_clearance
		star_map.system_variation = state.system_variation.duplicate(true)
		star_map.system_profile = state.system_profile
		star_map.player_profile = state.ship()
		star_map.defense_view = state.defense_map_view() if state.is_defense() else {}
		star_map.warzone_view = state.warzone
		star_map.warzone_sector_name = state.system_name if state.is_warzone() else ""
		if state.is_warzone() and state.warzone.is_lattice():
			var lattice: Button = screen.overview_hud.lattice_button
			if new_system: lattice.set_pressed_no_signal(true)
			star_map.lattice_overlay_enabled = lattice.button_pressed
		star_map.locator_exclusions = func():
			var areas: Array = []
			for panel in screen.overview_hud.panels:
				if panel.is_visible_in_tree():
					var rect: Rect2 = panel.get_global_rect()
					rect.position -= star_map.global_position
					areas.append(rect)
			return areas
		star_map.speed_profile = state.travel_speed_profile
		star_map.physical_speed = state.rules.defense_tuning.player_speed if state.is_defense() or state.is_warzone() else 0.0
		star_map.hold_threshold_msec = roundi(state.rules.defense_tuning.inspection_hold_seconds * 1000.0)
		star_map.destination_dismiss_allowed = _can_leave_poi
		# Read-only inspections can dismiss during their entrance fade. The map
		# still blocks travel while the inspection is open.
		star_map.input_allowed = func(): return _map_input_allowed(false, inspecting)
		star_map.inspection_area = func(): return screen.sidebar.get_global_rect()
		star_map.ui_gesture_region = func(point: Vector2):
			return tutorial.focus.owns_pointer(point) or (screen.compact_focus and screen.sidebar.get_global_rect().has_point(point))
	else:
		star_map = preload("res://scripts/ui/star_map.gd").new()
		star_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
		star_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		view.add_child(star_map)
		new_map = true
	var sky_seed := hash("%d:%d:sky" % [state.seed_used, state.system_number])
	if budget and _uses_3d_map():
		var chart = star_map
		var previous_mode: int = chart.process_mode
		chart.process_mode = Node.PROCESS_MODE_DISABLED
		chart.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		await chart.configure(entries, map_destination, star_map_travel_duration, sky_seed, budget)
		if not budget.current() or not is_instance_valid(chart) or chart != star_map: return
		chart.process_mode = previous_mode
		chart.viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	else:
		star_map.configure(entries, map_destination, star_map_travel_duration, sky_seed)
	if _uses_3d_map():
		_set_system_name(star_map.visual_data.name)
		screen.set_faction(_faction_profile())
	if _uses_3d_map():
		screen.overview_hud.attach_zoom(star_map)
		screen._sync_map_rect()
		if new_system: star_map.fit_overview()
	if _uses_3d_map() and state.navigation.position.size() == 3 and (state.is_defense() or state.is_warzone() or new_map or state.navigation.leg_active or state.navigation_origin == state.FREE_DESTINATION or not state.intercepted_position().is_empty()):
		var at: Array = state.navigation.position
		star_map.apply_navigation_position(Vector3(at[0], at[1], at[2]))
	var stopped: Array = state.intercepted_position()
	if stopped.size() == 3 and _uses_3d_map():
		star_map.orbit_index = -1
		star_map.ship.position = Vector3(stopped[0],stopped[1],stopped[2])
	elif stopped.size() == 2 and not _uses_3d_map():
		star_map.ship_position = Vector2(stopped[0],stopped[1])
	if _uses_3d_map():
		star_map.destination_for = state.navigation_destination
		star_map.route_for = state.defense.player_path if state.is_defense() and state.defense.invasion != null else Callable()
	star_map.before_travel = _authorize_map_destination
	star_map.intercept_travel = _begin_map_travel
	if _uses_3d_map():
		star_map.before_free_travel = func(_point: Vector3): return not ion_targeting and state.can_navigate() and tutorial.permits_travel(-3)
		star_map.intercept_free_travel = _begin_free_travel
	if new_map:
		var source_map: Control = star_map
		if _uses_3d_map():
			star_map.inspect_requested.connect(_inspect_marker)
			star_map.inspection_dismissed.connect(_dismiss_inspection)
			star_map.destination_dismissed.connect(_leave_poi)
			star_map.free_move_requested.connect(func(point: Vector3):
				if star_map == source_map: source_map.travel_to_position(point))
			star_map.route_blocked.connect(func():
				if star_map == source_map:
					state.cancel_travel()
					phase = Phase.OVERVIEW)
			star_map.travel_boundary.connect(func():
				if star_map == source_map: _sample_navigation_position())
			star_map.free_arrived.connect(func():
				if star_map == source_map: _free_arrived())
		star_map.travel_started.connect(func():
			if star_map == source_map: _travel_started())
		star_map.interrupted.connect(func():
			if star_map == source_map and phase == Phase.TRAVELING: _show_chasedown())
		star_map.arrived.connect(func(index: int):
			if star_map == source_map and phase == Phase.TRAVELING: visit(index))
	if state.is_defense():
		_set_system_name(star_map.visual_data.name)
		screen.set_faction(_faction_profile())
		_refresh_defense_hud()
		if new_system and state.defense.convoy != null and state.defense.convoy.traveling():
			capture_hud.dismiss("Evacuation underway · %d hostile pursuers" % state.defense.convoy.pursuers.size())
		# A covered return owns the presentation until the iris finishes.
		# Queue the reveal from its completion instead of dropping it in BATTLE_ENTRY.
		if state.defense.reveal_pending and not transition.iris_covered(): _reveal_mothership.call_deferred()
		if phase == Phase.OVERVIEW and state.defense.invasion != null and state.defense.invasion.warning_pending:
			state.defense.invasion.warning_pending = false
			capture_hud.dismiss("Mothership advancing on Homeworld", "warning")
			if persistence_enabled: _save_progress()
	elif state.is_warzone():
		_set_system_name(state.system_name)
		screen.set_warzone_status(state)
	var destination: int = state.travel_destination
	if resume_travel and destination != -1:
		_resume_navigation.call_deferred(destination, _presentation_revision, state, weakref(star_map))


func visit(index: int) -> void:
	if phase == Phase.EXITED or transitioning:
		return
	if index >= State.Defense.Missiles.FIRST_ID:
		if phase == Phase.TRAVELING and state.is_defense():
			_sample_navigation_position(true)
			if phase != Phase.TRAVELING: return
			_checkpoint_navigation_position()
			if state.claim_exact_arrival_contact(index):
				star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
				phase = Phase.OVERVIEW
				_show_missile(index)
				return
		_free_arrived()
		return
	var moving_hostile: bool = state.is_defense() and not state.defense.unit_for(index).is_empty()
	if not moving_hostile and not state.can_visit(index) and not state.objective_locked(index): return
	_sample_navigation_position(true)
	if state.is_warzone() and (phase != Phase.TRAVELING or not state.can_visit(index)):
		return
	if phase != Phase.TRAVELING and state.is_defense(): return
	_checkpoint_navigation_position()
	if state.is_warzone() and not state.warzone_fleet(index).is_empty() and not state.can_engage(index):
		if state.warzone.complete:
			state.cancel_travel()
			show_system()
		else:
			star_map.travel(index)
		return
	if moving_hostile:
		# A zero-distance route can end at an already overlapping enemy
		# without a positive movement sample for the swept clock.
		if state.claim_exact_arrival_contact(index):
			star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
			map_destination = index
			phase = Phase.OVERVIEW
			show_battle_preview(index, "Contact you selected")
			return
		# Otherwise the target has moved or arrived; only a swept contact opens combat.
		state.arrive_destination(index)
		map_destination = -1
		phase = Phase.OVERVIEW
		_clear("system")
		return
	map_destination = index
	state.arrive_destination(index)
	state.identify_objective(index)
	if state.encounter_at(index).kind == "battle":
		show_battle_preview(index)
	elif index == state.SERVICE_INDEX:
		show_outpost(true)
	else:
		show_poi(index)


func _starfront_slice() -> bool:
	return state != null and developer_test.is_empty() and not DevBuild.developer_tools() \
		and state.system_number == 1 and state.is_defense()


func _present_starfront_ending() -> void:
	TutorialProfile.unlock_fleet()
	playtest_milestone.present_starfront(state)


func _finish_starfront_slice(revision: int, owner: Resource) -> void:
	if not _presentation_current(revision, owner): return
	# Persist the ending without generating Warzone or consuming the next-system boon.
	state.starfront_playtest_complete = true
	if persistence_enabled and not _save_progress():
		state.starfront_playtest_complete = false
		_abort_presentation(revision, owner, Phase.OVERVIEW)
		_show_save_error()
		return
	_present_starfront_ending()
	if is_instance_valid(star_map): star_map.set_active(false)
	await _reveal_presentation(revision, owner, Phase.OVERVIEW)


func _offer_playtest_milestone() -> bool:
	if _starfront_slice() and state.starfront_playtest_complete:
		_present_starfront_ending()
		if is_instance_valid(star_map): star_map.set_active(false)
		return true
	if not developer_test.is_empty() or not state.is_warzone() or not state.can_jump() \
		or state.system_number != State.CampaignSupport.WARZONE_SYSTEM or state.playtest_milestone_acknowledged:
		return false
	playtest_milestone.present(persistence_enabled)
	return true


func _acknowledge_milestone() -> void:
	if playtest_milestone.starfront_ending or not playtest_milestone.shade.visible or state.playtest_milestone_acknowledged or not state.can_jump():
		return
	state.playtest_milestone_acknowledged = true
	if persistence_enabled and not _save_progress():
		state.playtest_milestone_acknowledged = false
		_show_save_error()
		return
	playtest_milestone.dismiss()
	_jump()


func _jump() -> void:
	if not decoy_camera.is_empty(): return
	if transitioning or presenting_outcome or warzone_victory_banner.active or not state.can_jump() or playtest_milestone.shade.visible:
		return
	state._award_system_completion()
	if _starfront_slice():
		if state.starfront_playtest_complete:
			_present_starfront_ending()
			return
		var ending_revision := _begin_presentation(Phase.FTL)
		var ending_owner: Resource = state
		if is_instance_valid(star_map) and not MenuPreferences.skip_cinematics() and MenuPreferences.ui_motion() != 0:
			if not await star_map.ftl_departure(transition):
				_abort_presentation(ending_revision, ending_owner, Phase.OVERVIEW)
				return
		await _finish_starfront_slice(ending_revision, ending_owner)
		return
	if not state.boons.pending.is_empty():
		_show_major_boon()
		return
	if _offer_playtest_milestone(): return
	if not _uses_3d_map() or not is_instance_valid(star_map):
		if state.generate_system():
			show_system()
		return
	var revision: int = _begin_presentation(Phase.FTL)
	var departing_state: Resource = state
	if not await star_map.ftl_departure(transition):
		_abort_presentation(revision, departing_state, Phase.OVERVIEW)
		return
	if not _presentation_current(revision, departing_state):
		return
	# Sole progression call, after reaching white. Rebuild without unlocking input.
	var cover := _show_loading("FTL TRANSIT", "Charting the next star system")
	await cover.painted()
	if not _presentation_current(revision, departing_state): return
	if state.generate_system():
		var budget := BuildBudget.new(self) if DisplayServer.get_name() != "headless" else null
		await show_system(true, budget)
		if not _presentation_current(revision, departing_state): return
		await _introduce_system(true, 0.0, true)
		return
	else:
		star_map.overview()
	_release_loading()
	await _reveal_presentation(revision, departing_state, Phase.OVERVIEW)


func _introduce_system(reveal_white: bool = false, opening_seconds := 0.0, covered := false) -> void:
	var revision: int = _begin_presentation(Phase.INTRO)
	var owner: Resource = state
	var hud: Control = screen.overview_hud
	var geography := State.SystemVariation.system_title(state.system_variation) if state.system_variation.get("version") == 2 else ""
	hud.prepare_introduction(state.system_name if state.is_warzone() else star_map.visual_data.name, state.system_number, geography)
	star_map.begin_introduction(opening_seconds)
	if covered:
		await prepare_map_reveal()
		if not _presentation_current(revision, owner): return
		_release_loading()
	if reveal_white: transition.fade(0.0,star_system_settings.white_fade_duration)
	var finished: bool
	if opening_seconds > 0.0:
		finished = await hud.introduce_opening(opening_seconds)
	else:
		finished = await hud.introduce(star_system_settings.introduction_duration)
	if not finished: return
	if not _presentation_current(revision,owner): return
	star_map.finish_introduction()
	opening_arrival_duration = 0.0
	phase = Phase.OVERVIEW


# Deferred resume is scoped to its overview and model, not merely a still-live node.
func _resume_navigation(destination: int, revision: int, owner: Resource, source_ref: WeakRef = null) -> void:
	if not _presentation_current(revision, owner) or phase != Phase.OVERVIEW or view_kind != "system":
		return
	var source: Control = source_ref.get_ref() if source_ref != null else null
	if source != null:
		if source == star_map and source.is_inside_tree():
			if destination == state.FREE_DESTINATION and _uses_3d_map():
				var point: Array = state.navigation.target
				if point.size() == 3: source.travel_to_position(Vector3(point[0],point[1],point[2]), false)
			else: source.travel(destination)
	else:
		_grid_travel(destination)


func _request_travel(index: int) -> bool:
	if not state.can_visit(index):
		return false
	if state.begin_travel(index):
		_show_chasedown()
		return false
	return true


func _grid_travel(index: int) -> void:
	if _request_travel(index):
		visit(index)


func _show_chasedown() -> void:
	if transitioning or phase == Phase.EXITED:
		return
	if _uses_3d_map() and not is_instance_valid(star_map):
		_show_star_map(false)
	if is_instance_valid(star_map):
		var stopped: Array = [star_map.ship.position.x,star_map.ship.position.y,star_map.ship.position.z] if _uses_3d_map() else [star_map.ship_position.x,star_map.ship_position.y]
		state.stop_intercepted_travel(stopped)
		star_map.cancel_presentation()
		if _uses_3d_map():
			star_map.orbit_index = -1
			star_map._select_destination(-1)
	else:
		state.stop_intercepted_travel()
	_clear("chasedown")
	if screen.compact_focus:
		return_button.disabled = true
		return_button.tooltip_text = "Resolve the interception first"
	jump_button.hide()
	title.text = "Sublight Chasedown"
	var encounter: Dictionary = state.encounters[state.chasedown_index]
	if _uses_3d_map(): star_map.tactical_focus(state.chasedown_index,true,state.enemy_profile(encounter))
	_add_tactical_briefing(encounter,state.enemy_profile(encounter),true,state.chasedown_index)
	var choices = _grid(2)
	if screen.compact_focus: choices.add_theme_constant_override("v_separation",4)
	for index in range(state.rules.chasedown_responses.size()):
		var response: Dictionary = state.rules.chasedown_responses[index]
		var details: String = state.describe_modifiers(response.get("modifiers", {}))
		if int(response.get("hull", 0)) != 0:
			details += " · %+d Hull (minimum 1)" % int(response.hull)
		if details.is_empty():
			details = "No starting modifiers"
		var response_button = _tile(
			choices,
			str(response.title),
			details,
			Presentation.COLORS.battle,
			_chasedown_response.bind(index)
		)
		if screen.compact_focus:
			response_button.minimum_height = 52
			response_button.heading.add_theme_font_size_override("font_size",18)
			response_button.details.add_theme_font_size_override("font_size",16)
			response_button.set_rich_details(highlight_outcome(ExpeditionText.effect_indicators(details)))
			response_button.details.add_theme_font_size_override("normal_font_size",16)
			response_button.details.add_theme_font_size_override("bold_font_size",16)


func _chasedown_response(index: int) -> void:
	if not transitioning and state.choose_chasedown_response(index):
		_enter_battle(state.chasedown_index)


#endregion

#region Approaches and outposts


func show_battle_preview(index: int, contact_reason := "") -> void:
	if transitioning or phase == Phase.EXITED:
		return
	if not (state.can_visit(index) if inspecting else state.can_engage(index)):
		return
	if _is_starfront_contact(index) and not inspecting and _uses_3d_map() and is_instance_valid(star_map):
		engagement.open(self, index)
		return
	var assessment: bool = state.is_defense() and not inspecting and state.defense.contact == index
	_clear("preview", false, assessment)
	if state.is_defense(): return_button.hide()
	var encounter: Dictionary = state.encounters[index]
	var enemy: Resource = state.enemy_profile(encounter)
	if _uses_3d_map() and not inspecting: star_map.tactical_focus(index)
	if assessment:
		var reason := contact_reason
		if reason.is_empty():
			reason = "Contact locked"
		var threat := screen.SystemDetails.contact_details(state, state.defense.unit_for(index)).get_slice("\n", 0)
		screen.present_contact_assessment(enemy, reason, threat, _enter_battle.bind(index))
	_add_tactical_briefing(encounter, enemy, false, index)
	if state.is_warzone():
		var fleet: Dictionary = state.warzone_fleet(index)
		var operation = state.warzone
		_add_fleet_readout(fleet, operation)
		if operation.is_lattice() and not operation.player_preparation.is_empty():
			view.add_child(_label("Your preparation · " + State.CombatPreparation.summary(operation.player_preparation), 15))
		var ally: Dictionary = operation.allied_support(fleet.id)
		if not ally.is_empty(): _add_fleet_readout(operation.fleet_at(ally.id), operation)
		if inspecting:
			view.add_child(_label("In range to intervene" if state.can_engage(index) else "Travel to engage", 15))
	var support: Dictionary = state.battle_support(index)
	if state.is_defense() and state.defense.invasion != null and state.defense.unit_for(index).get("mothership", false) and state.defense.invasion.all_liberated():
		view.add_child(_label("Orbital Superiority · +%d%% attack damage" % roundi(state.defense.invasion.rules.superiority_damage * 100.0), 16))
	if not support.is_empty():
		if state.is_warzone():
			view.add_child(_label("Support · %d damage / %d rounds · Half rewards" % [support.damage, support.interval], 15))
		else:
			view.add_child(_label("Friendly Turret Support · %d damage every %d rounds" % [support.damage, support.interval], 15))
	if assessment:
		screen.attach_contact_intel()
		return
	# Inspection only shows enemy information; entering combat requires arrival.
	if not inspecting:
		var enter = _button("Enter Combat", _enter_battle.bind(index))
		enter.name = "CombatEntry"
		if screen.compact_focus:
			enter.reparent(screen.sidebar)
		_style_combat_entry(enter)
	if not _uses_3d_map(): _button("Return", show_system)


func _add_fleet_readout(fleet: Dictionary, operation: RefCounted) -> void:
	var tint := WarzoneIcons.tint(fleet.side)
	_add_warzone_inspection_row(WarzoneIcons.icon("combat" if fleet.engaged >= 0 else "fleet", tint),
		"%s %s · %s" % [fleet.side.capitalize(), fleet.role, operation.fleet_status(fleet)], 16)
	var gauge := WarzoneIcons.bar(tint)
	gauge.name = "%sFleetStrength" % fleet.side.capitalize()
	gauge.max_value = fleet.get("strength_limit", operation.tuning.hostile_strength if fleet.side == "hostile"
		else operation.initial_allied_strength / operation.ALLIED_GROUPS)
	gauge.value = fleet.strength
	gauge.accessibility_name = "%s fleet strength %d of %d" % [fleet.side.capitalize(), fleet.strength, gauge.max_value]
	view.add_child(gauge)
	if operation.is_lattice() and operation.economy != null:
		var pending: Dictionary = operation.fleet_preparations.get(str(fleet.id), {})
		view.add_child(_label("Integrity %d/%d · Effective strength %.1f" %
			[fleet.strength, gauge.max_value, operation.effective_strength(fleet)], 15))
		if not pending.is_empty():
			view.add_child(_label("Next engagement · " + State.CombatPreparation.summary(pending), 15))
		var frozen: Dictionary = operation.engagement_preparation.records.get(str(fleet.id), {})
		if not frozen.is_empty() and frozen.offense + frozen.shield + frozen.penalty > 0.001:
			view.add_child(_label("Engaged · +%.1f attack · %.1f defense · −%.2f disruption" %
				[frozen.offense, frozen.shield, frozen.penalty], 15))
	var order: String = operation.fleet_order_text(fleet) if operation.is_lattice() else operation.objective_name(fleet.destination)
	if operation.is_lattice() and fleet.engaged < 0:
		var distance: float = (fleet.position as Vector3).distance_to(operation.fleet_target_position(fleet))
		if distance > 0.1 and (not fleet.get("arriving", false) or operation.supplied[fleet.side].size() >= 2):
			order += " · ~%ds" % ceili(distance / operation.fleet_speed(fleet))
	view.add_child(_label("→ " + order, 15))


func _add_warzone_inspection_row(icon: Control, title: String, font_size: int) -> void:
	var row := HBoxContainer.new()
	row.add_child(icon)
	var label := _label(title, font_size)
	# Wrapped Labels report a zero minimum width. Give the text the space
	# left after the badge so a rebuild cannot collapse it to a narrow column.
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	view.add_child(row)


func _style_combat_entry(button: Button) -> void:
	screen.style_combat_entry(button)


func _add_tactical_briefing(encounter: Dictionary, enemy: Resource, pursuit: bool, index: int = -1) -> void:
	screen.add_tactical_briefing(state, encounter, enemy, pursuit, index)


# Keep balance/state descriptions intact; compact only the exploration presentation.
func compact_text(value: String) -> String:
	return ExpeditionText.compact_text(value)


func compact_outcome(outcome: Resource) -> String:
	return ExpeditionText.compact_outcome(state, outcome)


func highlight_outcome(value: String) -> String:
	return ExpeditionText.highlight_outcome(value)


func approach_text(approach: Resource) -> String:
	return ExpeditionText.approach_text(state, approach, _uses_3d_map(), selected_encounter)


func show_poi(index: int) -> void:
	if transitioning or phase in [Phase.EXITED, Phase.BATTLE]:
		return
	# Ordinary site replacement cancels an older suspense reveal via _clear.
	if state.planet_occupied(index):
		if presenting_outcome: return
		_show_planetary(index)
		return
	if index == state.SERVICE_INDEX:
		show_outpost()
		return
	selected_encounter = index
	var encounter: Dictionary = state.encounter_at(index)
	var poi: Resource = encounter.get("poi")
	var derelict_arrival: bool = not inspecting and state.is_defense() and state.navigation_origin == index \
		and poi != null and poi.resource_path == "res://encounters/derelict_starship.tres" \
		and is_instance_valid(star_map) and is_instance_valid(star_map.viewport)
	var marker_origin := Vector2(0.35, 0.5)
	if derelict_arrival and star_map.markers.has(index):
		var marker: Control = star_map.markers[index]
		if marker.visible:
			var center := marker.get_global_rect().get_center() - screen.global_position
			marker_origin = (center / screen.size).clamp(Vector2.ZERO, Vector2.ONE)
	_clear("poi", false, derelict_arrival)
	if derelict_arrival:
		screen.present_derelict_arrival(star_map, "%d:%d" % [state.system_number, index], marker_origin)
	if state.is_warzone() and not state.warzone_objective(index).is_empty():
		_show_warzone_objective(index)
		return
	screen.present_poi(state, index, _uses_3d_map(), inspecting, _icon, _select_approach)
	if state.is_defense(): Sound.starfront(&"poi_open", self, &"", 0.7)


func _show_warzone_objective(index: int) -> void:
	var objective: Dictionary = state.warzone_objective(index)
	if objective.is_empty(): return
	header.hide()
	var presentation := preload("res://scripts/presentation/star_system/warzone_presentation.gd")
	var operation = state.warzone
	var offset := index - State.Warzone.HOSTILE_GROUPS
	var tint := presentation.objective_color(objective)
	var badge := _label(operation.objective_glyph(offset) if operation.is_lattice() else "◇", 25)
	badge.autowrap_mode = TextServer.AUTOWRAP_OFF
	badge.add_theme_color_override("font_color", tint)
	_add_warzone_inspection_row(badge, state.encounters[index].title, 25)
	var status: String = presentation.objective_status(objective)
	if operation.is_lattice():
		status += " · Disrupted" if operation.disrupted.has(offset) else (
			" · Supplied" if operation.is_supplied(offset) else " · Isolated")
	view.add_child(_label("Territorial Control", 17))
	view.add_child(_label(status, 15))
	if operation.is_lattice() and not operation.complete and objective.owner != "allied":
		var capture_status := "Clear the garrison and hold position."
		if not operation._capture_connected(offset, "allied"):
			capture_status = "Capture requires a supplied allied link."
		elif operation.capture_cutoffs.has(offset) and operation.capture_cutoffs[offset].side == "allied":
			capture_status = "Capture interrupted. Leave and return to retry."
		view.add_child(_label(capture_status, 14))
	var can_hold: bool = not inspecting and operation.is_lattice() and _capture_hold_block(index).is_empty()
	if objective.progress > 0 or can_hold:
		var capture := WarzoneIcons.bar(WarzoneIcons.tint(objective.capturing if objective.progress > 0 else "allied"))
		capture.max_value = operation.tuning.capture_seconds
		capture.value = objective.progress
		capture.accessibility_name = "%s capture progress %d of %d" % [objective.capturing, objective.progress, capture.max_value]
		view.add_child(capture)
	if operation.complete: return
	if not inspecting:
		if not operation.is_lattice():
			_button("Hold position · %ds" % operation.tuning.wait_seconds, _wait_in_warzone)
		elif can_hold:
			_button("Hold Until Captured", _start_capture_hold.bind(index))
	if operation.is_lattice():
		var choices: Array[Dictionary] = operation.operations(offset, state.salvage)
		if choices.is_empty(): return
		var action: Dictionary = choices.front()
		view.add_child(HSeparator.new())
		view.add_child(_label("Facility Operation", 17))
		_add_warzone_inspection_row(WarzoneIcons.icon(action.id, tint), action.title, 19)
		view.add_child(_label(action.details, 14))
		var quote := "%ds" % action.seconds
		if action.cost > 0: quote += " · %d Salvage" % action.cost
		if not action.reason.is_empty(): quote += " · " + action.reason
		view.add_child(_label(quote, 15))
		if action.remaining > 0:
			var recharge := WarzoneIcons.bar(tint)
			recharge.max_value = action.cooldown
			recharge.value = action.cooldown - action.remaining
			recharge.accessibility_name = "Facility recharges in %ds" % action.remaining
			view.add_child(recharge)
		if not inspecting:
			var activate := _button("Activate Operation", _warzone_operation.bind(index, action.id))
			activate.disabled = not action.enabled
		_show_warzone_services(index, tint)
	elif not inspecting:
		view.add_child(_label("Clear enemy fleets, then hold position to secure this objective.", 17))


func _show_warzone_services(index: int, tint: Color) -> void:
	var offers: Array[Dictionary] = state.warzone_station_services(index)
	if offers.is_empty(): return
	view.add_child(HSeparator.new())
	_add_warzone_inspection_row(WarzoneIcons.icon("fleet", tint), offers[0].title, 19)
	var personal_repair: bool = offers[0].attribute == "hull"
	view.add_child(_label("Repair your ship" if personal_repair else "Next engagement preparation", 15))
	for offer in offers:
		var text := "%s · %d Salvage · %ds" % [offer.details, offer.cost, offer.seconds]
		if not offer.enabled: text += " · " + offer.reason
		if inspecting:
			view.add_child(_label(text, 15))
		else:
			var service := _button(text, _warzone_operation.bind(index, offer.id), not offer.enabled, 54)
			service.name = "WarzoneService_" + str(offer.attribute).replace(".", "_")


func _warzone_operation(index: int, id: String) -> void:
	if phase == Phase.DESTINATION and await _run_strategic_action(func(present): return state.warzone_operate(index, id, present)):
		if state.warzone.complete: show_system()
		else: show_poi(index)


# Holding the button spends actual elapsed time, without invoking the
# fixed-duration cinematic strategic action. Release rounds UP to 0.5 s.
func _start_hold_wait() -> void:
	if _wait_hold_active or state == null or not state.is_warzone() or state.warzone.complete \
			or phase != Phase.OVERVIEW or state.navigation.leg_active or not state.can_navigate() \
			or not _map_input_allowed() or get_tree().paused:
		return
	_wait_hold_active = true
	_wait_hold_elapsed = 0.0
	_wait_hold_clock_usec = Time.get_ticks_usec()
	if is_instance_valid(star_map):
		# The Wait button is already a reserved map hit region. Consuming the
		# gesture here would swallow the matching touch-up before it can
		# finalize and round the hold.
		star_map.strategic_time_active = true
	screen.overview_hud.set_wait_held(true)


func _advance_hold_wait(seconds: float) -> void:
	if not _wait_hold_active or seconds <= 0.0 or state == null or state.warzone.complete: return
	var at: Vector3 = State.Defense.point(state.navigation.position)
	state.advance_warzone_map(seconds, at, at)
	_wait_hold_elapsed += seconds
	screen.overview_hud.set_wait_held(true, _wait_hold_elapsed)


func _end_hold_wait(round_forward: bool = true, sample_now: bool = true) -> void:
	if not _wait_hold_active: return
	# Include the last partial frame before rounding, even for a fast tap.
	if sample_now and round_forward and not get_tree().paused and not _application_suspended:
		var now := Time.get_ticks_usec()
		_advance_hold_wait(maxf(0.0, (now - _wait_hold_clock_usec) / 1000000.0) * StrategicActivity.PLAYBACK_SPEED)
	if round_forward and state != null and not state.warzone.complete:
		var rounded: float = maxf(0.5, float(ceili(_wait_hold_elapsed * 2.0 - 0.0000001)) * 0.5)
		_advance_hold_wait(maxf(0.0, rounded - _wait_hold_elapsed))
	_wait_hold_active = false
	_wait_hold_elapsed = 0.0
	_wait_hold_clock_usec = 0
	if is_instance_valid(star_map):
		star_map.strategic_time_active = false
		star_map.consume_gesture()
	if is_instance_valid(screen):
		screen.overview_hud.set_wait_held(false)
		screen.overview_hud.wait_touch_index = -1
	if state != null and not _application_suspended: state.progress_committed.emit()


func _wait_in_warzone() -> void:
	if state == null or phase not in [Phase.OVERVIEW, Phase.DESTINATION] or not _map_input_allowed():
		return
	if await _run_strategic_action(state.wait_in_warzone):
		show_system()


func _capture_hold_block(index: int) -> String:
	if phase != Phase.DESTINATION or not state.is_warzone() or not state.warzone.is_lattice() \
		or not state.can_navigate() or state.navigation.leg_active or is_instance_valid(battle):
		return "Objective unavailable"
	return state.warzone.capture_hold_block(index - State.Warzone.HOSTILE_GROUPS,
		State.Defense.point(state.navigation.position))


func _start_capture_hold(index: int) -> void:
	if not _map_input_allowed() or inspecting or not _capture_hold_block(index).is_empty(): return
	var offset := index - State.Warzone.HOSTILE_GROUPS
	var objective: Dictionary = state.warzone.objectives[offset]
	_capture_hold = index
	_capture_clock_usec = Time.get_ticks_usec()
	state.warzone.note_player_position(State.Defense.point(state.navigation.position))
	star_map.consume_gesture()
	star_map.overview()
	star_map.strategic_time_active = true
	screen.map_layout(true, false)
	screen.overview_hud.set_mode(screen.EdgeHUD.Mode.OVERVIEW)
	screen._sync_map_rect()
	screen.ui.hide()
	screen.focus_backing.hide()
	screen.return_button.hide()
	capture_hud.present(state.warzone.objective_name(offset), objective.progress if objective.capturing == "allied" else 0,
		state.warzone.player_capture_requirement(offset, State.Defense.point(state.navigation.position)))


func _advance_capture_hold(seconds: float) -> void:
	while _capture_hold >= 0:
		var reason := _capture_hold_block(_capture_hold)
		var can_present := _map_input_allowed(true)
		if not reason.is_empty() or not can_present:
			var message := reason if reason == "Objective secured" else "Capture interrupted · " \
				+ (reason if not reason.is_empty() else "Action interrupted")
			_stop_capture_hold(message, can_present or not reason.is_empty())
			if not can_present and reason.is_empty():
				phase = Phase.OVERVIEW
				state.progress_committed.emit()
			return
		if seconds <= 0.00000001: return
		var operation = state.warzone
		var point := State.Defense.point(state.navigation.position)
		# Stop on the first authoritative movement boundary which changes
		# eligibility, even when a slow frame covers multiple fixed steps.
		var step_ms: int = operation.motion_step_ms()
		var boundary: float = (step_ms - posmod(operation.clock_ms, step_ms) - operation.travel_ms_remainder) / 1000.0
		var slice := minf(seconds, boundary)
		state.advance_warzone_map(slice, point, point)
		seconds -= slice
		if _capture_hold < 0: return
		var offset := _capture_hold - State.Warzone.HOSTILE_GROUPS
		var objective: Dictionary = operation.objectives[offset]
		capture_hud.update_progress(operation.objective_name(offset), objective.progress if objective.capturing == "allied" else 0,
			operation.player_capture_requirement(offset, point))


func _stop_capture_hold(message: String, restore_overview: bool = true) -> void:
	if _capture_hold < 0: return
	_capture_hold = -1
	capture_hud.dismiss(message)
	if is_instance_valid(star_map):
		star_map.strategic_time_active = false
		star_map.consume_gesture()
	if restore_overview:
		show_system()
		if not _application_suspended: state.progress_committed.emit()


func show_outpost(arrived_by_map := false) -> void:
	if transitioning or phase == Phase.EXITED:
		return
	if not state.can_visit(state.SERVICE_INDEX):
		if not state.pending_choice.is_empty():
			show_outcome()
		else:
			show_system()
		return
	var previous_section: int = outpost_screen.active_section if is_instance_valid(outpost_screen) else 0
	return_to_outpost = false
	selected_encounter = state.SERVICE_INDEX
	var port_arrival: bool = arrived_by_map and not inspecting and state.is_defense() \
		and state.navigation_origin == state.SERVICE_INDEX and is_instance_valid(star_map)
	var marker_origin := Vector2(0.35, 0.53)
	if port_arrival and star_map.markers.has(state.SERVICE_INDEX):
		var marker: Control = star_map.markers[state.SERVICE_INDEX]
		if marker.visible:
			var center := marker.get_global_rect().get_center() - screen.global_position
			marker_origin = (center / screen.size).clamp(Vector2.ZERO, Vector2.ONE)
	_clear("poi", false, port_arrival)
	if port_arrival:
		screen.present_port_visit(star_map, "%d:%d" % [state.get_instance_id(), state.system_number], marker_origin)
		Sound.starfront(&"station_dock", self, &"", 0.8)
	return_button.show()
	return_button.disabled = false
	if not (state.is_defense() and screen.compact_focus): return_button.text = "Leave Station"
	else: return_button.tooltip_text = "Leave Station"
	header.configure(state.service.poi,"Trading Outpost")
	if state.is_defense() and _uses_3d_map() and not is_instance_valid(screen.port_visit):
		screen.present_dossier_model("trading_outpost", hash("%d:%d" % [state.system_number, state.SERVICE_INDEX]), Color("6be2c0"))
	if is_instance_valid(screen.port_visit):
		screen.style_encounter_panel("DOCKED AT STATION")
	if _uses_3d_map() and not state.uses_skill_grid() and not is_instance_valid(screen.port_visit):
		view.add_child(_label(state.service.poi.description, 18))
	jump_button.hide()
	outpost_screen = OutpostScreen.new()
	outpost_screen.compact = _uses_3d_map()
	outpost_screen.cinematic = is_instance_valid(screen.port_visit) or (state.is_defense() and is_instance_valid(screen.poi_miniature))
	outpost_screen.active_section = previous_section
	view.add_child(outpost_screen)
	outpost_screen.configure(state, screen.allows_activation)
	if state.is_defense() and _uses_3d_map() and not inspecting:
		outpost_screen.confirmation.set_dossier_anchor(screen.sidebar)
	outpost_screen.card_purchase_requested.connect(_present_shop_cards.bind(outpost_screen))
	outpost_screen.purchase_requested.connect(_purchase_outpost_service.bind(outpost_screen))
	outpost_screen.turret_purchase_requested.connect(_purchase_station_turret.bind(outpost_screen))
	outpost_screen.pulse_purchase_requested.connect(_purchase_station_pulse.bind(outpost_screen))
	if state.uses_skill_grid():
		outpost_screen.progression_service_requested.connect(_progression_station_service)
	if inspecting:
		for button in outpost_screen.buttons: button.disabled = true
		if is_instance_valid(outpost_screen.turret_offer): outpost_screen.turret_offer.disabled = true
		for offer in outpost_screen.pulse_offers.values(): offer.disabled = true
		if outpost_screen.selector != null: outpost_screen.selector.editable = false
	# Preserve existing control accessors while the component owns their lifecycle.
	if _uses_3d_map():
		outpost_screen.options.columns = 1
	if not is_instance_valid(screen.port_visit): ui.set_deferred("size", size)


func _progression_station_service(service_id: String, revision: int) -> void:
	if inspecting or phase != Phase.DESTINATION or not state.can_visit(state.SERVICE_INDEX):
		return
	if service_id == "merchant":
		_show_arsenal("merchant")
	elif service_id == "random" and not state.arsenal.random_offers.is_empty():
		_show_arsenal("random")
	elif state.purchase_progression_service(service_id, revision):
		if state.is_defense(): Sound.starfront(&"purchase", self, &"upgrade_acquired")
		else: Sound.play(&"upgrade_acquired", self)
		if service_id == "random":
			_show_arsenal("random")
		else:
			show_outpost()


func _show_arsenal(mode: String) -> void:
	var cards: Array[Resource] = []
	var prices := {}
	var ids: Array = state.arsenal.inventory if mode == "merchant" else state.arsenal.random_offers
	for id in ids:
		cards.append(State.SkillGraph.cards()[id])
		if mode == "merchant":
			prices[id] = -1 if state.owns_card(id) else state.merchant_price(id)
	_arsenal_mode = mode
	_shop_revision = state.service_revision
	_card_owner = state
	_card_revision = _presentation_revision
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	var prepaid: int = maxi(0, state.rules.random_arsenal_price) if mode == "random" else -1
	card_management.present("purchase", cards, 0, null, state.deck_limit(), "", prices, state.salvage, prepaid)
	if mode == "merchant":
		card_management.heading.text = "Black Market"
	if mode == "merchant" and cards.is_empty():
		card_management.context.text = "No eligible Black Market cards remain."


func _purchase_finished() -> void:
	if state.is_defense() and state.run_ended:
		show_system()
	elif not state.pending_choice.is_empty():
		show_outcome()
	elif return_to_outpost:
		show_outpost()
		outpost_screen.show_purchase_complete()
	else:
		show_outcome()


func _select_approach(slot: int) -> void:
	if inspecting: return
	if presenting_outcome:
		return
	if view_kind != "poi" or state.planet_occupied(selected_encounter) or not state.can_visit(selected_encounter):
		return
	if selected_encounter == state.SERVICE_INDEX:
		if is_instance_valid(outpost_screen):
			outpost_screen.select_service(slot)
		return
	if slot == -2:
		if not state.can_survey(selected_encounter):
			return
	else:
		var approaches: Array = state.poi_approaches(selected_encounter)
		if (
			slot < 0
			or slot >= approaches.size()
			or not state.locked_reason(approaches[slot]).is_empty()
		):
			return
	var selected_title: String = (
		"Navigation survey"
		if slot == -2
		else state.poi_approaches(selected_encounter)[slot].title
	)
	screen.select_approach(slot, selected_title)


func _cancel_approach() -> void:
	if is_instance_valid(outpost_screen):
		outpost_screen.cancel_selection()
		return
	screen.cancel_approach()


func _confirm_approach() -> void:
	if inspecting: return
	if is_instance_valid(outpost_screen):
		outpost_screen.confirm_purchase()
		return
	if (
		presenting_outcome
		or view_kind != "poi"
		or not confirmation.shade.visible
		or confirm_button.disabled
	):
		return
	confirm_button.disabled = true
	confirmation.dismiss()
	if selected_approach == -2:
		_survey(selected_encounter)
	elif selected_approach >= 0:
		_approach(selected_encounter, selected_approach, _uses_3d_map())


func _present_shop_cards(slot: int, revision: int, source: OutpostScreen) -> void:
	if (inspecting or transitioning or presenting_outcome or phase == Phase.EXITED
		or source != outpost_screen or revision != state.service_revision
		or card_management.shade.visible or not state.service_locked_reason(slot).is_empty()):
		return
	var offers: Array[Resource] = state.service_card_offers(slot)
	if offers.is_empty():
		return
	_shop_slot = slot
	_arsenal_mode = ""
	_shop_revision = revision
	_card_owner = state
	_card_revision = _presentation_revision
	source.cancel_selection()
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	var prices := {}
	for card in offers:
		prices[card.identity_key()] = state.service_card_cost(slot, card)
	var price_range := "%d Salvage" % int(prices.values().min())
	if prices.values().min() != prices.values().max():
		price_range = "%d–%d Salvage" % [prices.values().min(), prices.values().max()]
	card_management.present("purchase", offers, 0, null, state.deck_limit(),
		price_range, prices, state.salvage)


func _shop_choice_current(revision: int) -> bool:
	return (card_management.mode == "purchase" and revision == card_management.revision
		and _presentation_current(_card_revision, _card_owner) and view_kind == "poi"
		and is_instance_valid(outpost_screen) and (_shop_slot >= 0 or not _arsenal_mode.is_empty()))


func _purchase_outpost_service(
	slot: int, amount: int, revision: int, card_index: int, source: OutpostScreen, card_feedback: Array = []
) -> void:
	if (
		inspecting
		or (presenting_outcome or transitioning or phase == Phase.EXITED)
		or view_kind != "poi"
		or not is_instance_valid(source)
		or source != outpost_screen
	):
		return
	var before_hull: int = state.hull
	if await _run_strategic_action(func(present): return state.purchase_service(slot, revision, amount, card_index, present)):
		return_to_outpost = true
		if not card_feedback.is_empty() and state.pending_choice != "replace":
			card_management.accepted("purchase", card_feedback)
			if not state.is_defense(): Sound.play(&"upgrade_acquired", self)
		if state.is_defense():
			Sound.starfront(&"repair" if state.hull > before_hull else &"purchase", self, &"upgrade_acquired" if not card_feedback.is_empty() and state.pending_choice != "replace" else &"")
		_purchase_finished()


func _survey(index: int, suspense: bool = false) -> void:
	if presenting_outcome or transitioning:
		return
	if await _run_strategic_action(func(present): return state.survey(index, present)):
		await _present_resolved_outcome(suspense, false)


# One presentation-only insertion point; the outcome was already committed/autosaved.
func _present_resolved_outcome(suspense: bool, flash: bool) -> void:
	var revision: int = _begin_presentation(Phase.RESOLVING)
	var resolved_state: Resource = state
	if suspense and not await screen.result_suspense(star_system_settings.result_suspense_duration):
		return
	if not _presentation_current(revision, resolved_state):
		return
	if flash and not _uses_poi_receipt():
		await outcome_flash.play(state.last_poi_success == 1)
	if _presentation_current(revision, resolved_state):
		phase = Phase.DESTINATION
		show_outcome()
		if state.is_defense() and not state.run_ended and state.last_poi_success >= 0:
			Sound.starfront(&"reward" if state.last_poi_success == 1 else &"result_negative", self)


func _approach(index: int, slot: int, suspense: bool = false) -> void:
	if presenting_outcome or transitioning:
		return
	if index == state.SERVICE_INDEX:
		if is_instance_valid(outpost_screen):
			_purchase_outpost_service(slot, int(repair_selector.value), service_confirmation_revision, -1, outpost_screen)
		return
	if await _run_strategic_action(func(present): return state.resolve_approach(index, slot, -1.0, present)):
		var guaranteed: bool = state.is_defense() and state.defense_poi_version == 1
		await _present_resolved_outcome(suspense and not guaranteed, not guaranteed)


#endregion

#region Rewards and decks


func _uses_poi_receipt() -> bool:
	if not state.is_defense() or state.defense_poi_version != 1 or return_to_outpost or state.last_poi_success < 0:
		return false
	var index: int = state.navigation_origin
	if state.pending_choice in ["card", "card_batch", "upgrade", "replace"]:
		if _poi_card_receipt_key == "%d:%d:%d" % [state.get_instance_id(), state.system_number, index]: return false
	elif state.pending_choice not in ["", "resource", "production"]:
		return false
	return (index >= 0 and index < state.encounters.size()
		and state.encounters[index].kind == "poi" and state.encounters[index].completed)


func show_outcome() -> void:
	if state.is_defense() and state.run_ended:
		show_system()
		return
	if transitioning or phase == Phase.EXITED:
		return
	if state.pending_choice == "battle_reward":
		_clear("outcome")
		view.add_child(_label("Victory reward", 28))
		_button("Upgrade Ship · Upgrade %d cards" % state.upgrades_remaining, _select_battle_reward.bind(false), state.upgrade_candidates().is_empty())
		_button("Acquire a Card · Choose 1 of %d" % state.card_offers.size(), _select_battle_reward.bind(true))
		return
	if state.pending_choice in ["card", "card_batch", "upgrade", "replace"] and _uses_poi_receipt():
		_clear("outcome")
		screen.present_rewards(state, visual_settings, _uses_3d_map(), _attribute, _continue_poi_card_receipt)
		return
	if state.pending_choice == "upgrade" and (state.upgrades_remaining <= 0 or state.upgrade_candidates().is_empty()):
		state.finish_upgrades()
	if state.pending_choice in ["card", "card_batch", "replace"] and state.player_pool().size() > state.deck_limit():
		_clear("outcome")
		view.add_child(_label("Deck exceeds the current limit. Keep your existing cards."))
		_button("Decline Reward", _decline_over_limit_reward)
		return
	if state.pending_choice in ["card", "card_batch", "upgrade", "replace"]:
		_present_card_management()
		return
	_clear("outcome")
	screen.present_rewards(state, visual_settings, _uses_3d_map(), _attribute, show_system)


func _continue_poi_card_receipt() -> void:
	_poi_card_receipt_key = "%d:%d:%d" % [state.get_instance_id(), state.system_number, state.navigation_origin]
	screen._dismiss_poi_receipt()
	show_outcome()


func _decline_over_limit_reward() -> void:
	if state.decline_over_limit_reward():
		_purchase_finished()


func _select_battle_reward(acquire: bool) -> void:
	if state.choose_battle_reward(acquire):
		show_outcome()


func _choose_card(index: int) -> void:
	var visual: Array = card_management.confirmation_snapshot("card")
	var chosen: Resource = state.card_offers[index] if index >= 0 and index < state.card_offers.size() else null
	if state.choose_card(index):
		if state.pending_choice != "replace": card_management.accepted("card", visual)
		Sound.play(&"upgrade_acquired", self)
		_purchase_finished()
		if state.uses_skill_grid() and chosen != null:
			_offer_acquired_equipment(chosen.identity_key())


func _present_card_management() -> void:
	# Keep the underlying view intact. The modal alone owns gallery/details/input.
	if not card_management.shade.visible or card_management.closing:
		_cancel_presentation()
	phase = Phase.REWARD
	_card_owner = state
	_card_revision = _presentation_revision
	command_center.dismiss()
	current_deck_viewer.dismiss()
	screen.resource_bar.overlay.dismiss()
	screen.confirmation.dismiss()
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	var cards: Array = state.card_offers if state.pending_choice in ["card","card_batch"] else (
		state.replacement_pool() if state.pending_choice == "replace" else state.upgrade_candidates())
	var result_context: String = ""
	if state.last_poi_success >= 0:
		result_context = "Action succeeded" if state.last_poi_success == 1 else "Action failed"
	card_management.present(state.pending_choice, cards, state.upgrades_remaining, state.pending_card, state.deck_limit(), result_context)
	if state.card_batch_active():
		card_management.decline_button.hide()
		if state.pending_choice == "replace":
			card_management.heading.text = "Replace Card — Deck full: %d/%d cards" % [state.player_pool().size(),state.deck_limit()]
			card_management.instruction.text = "Choose an owned card to replace. Both rewards are included."
			card_management.context.hide()


func _management_current(revision: int) -> bool:
	return (
		_presentation_current(_card_revision, _card_owner) and phase == Phase.REWARD
		and revision == card_management.revision
		and (state.pending_choice == card_management.mode
			or (card_management.mode == "trim" and state.pending_choice.is_empty()))
	)


# Acquisition is already committed and saved. This optional modal only changes equipment.
func _offer_acquired_equipment(id: String) -> void:
	if not state.can_manage_progression() or state.card_equipped(id) or not state.owns_card(id):
		return
	if state.player_pool().size() < state.deck_limit():
		return
	var incoming: Resource = null
	for card in state.owned_cards():
		if card.identity_key() == id: incoming = card
	var candidates: Array[Resource] = state.equipment_swap_candidates()
	if incoming == null or candidates.is_empty(): return
	_card_owner = state
	_card_revision = _presentation_revision
	_equipment_prompt = true
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	command_center.process_mode = Node.PROCESS_MODE_DISABLED
	skill_grid.process_mode = Node.PROCESS_MODE_DISABLED
	current_deck_viewer.process_mode = Node.PROCESS_MODE_DISABLED
	card_management.present("equip", candidates, 0, incoming, state.deck_limit())


func _equipment_current(revision: int) -> bool:
	return (_equipment_prompt and card_management.mode == "equip"
		and revision == card_management.revision and _presentation_current(_card_revision, _card_owner)
		and card_management.incoming != null)


func _management_confirmed(mode: String, card: Resource, revision: int) -> void:
	if mode == "equip":
		if _equipment_current(revision):
			if card != null and state.set_card_equipped(card_management.incoming.identity_key(), true, card.identity_key()):
				Sound.play(&"upgrade_acquired", self)
			card_management.dismiss()
		return
	if mode == "purchase":
		if _shop_choice_current(revision):
			if not _arsenal_mode.is_empty():
				var id: String = card.identity_key()
				var accepted: bool = state.purchase_merchant_card(id, _shop_revision) if _arsenal_mode == "merchant" else state.choose_arsenal_card(id, _shop_revision)
				if accepted:
					Sound.play(&"upgrade_acquired", self)
					card_management.dismiss(true)
					show_outpost()
					_offer_acquired_equipment(id)
				else:
					show_outpost()
				return
			var slot := _shop_slot
			var shop_revision := _shop_revision
			var offers: Array[Resource] = state.service_card_offers(slot)
			var visual: Array = card_management.confirmation_snapshot("purchase")
			card_management.dismiss(true)
			_purchase_outpost_service(slot, 0, shop_revision, offers.find(card), outpost_screen, visual)
		return
	if not _management_current(revision):
		return
	match mode:
		"card": _choose_card(state.card_offers.find(card))
		"card_batch":
			var visual: Array = card_management.confirmation_snapshot(mode)
			if state.confirm_card_batch():
				if state.pending_choice != "replace": card_management.accepted(mode, visual)
				_purchase_finished()
		"upgrade": _upgrade(card.identity_key())
		"replace": _replace_card()
		"trim":
			var visual: Array = card_management.confirmation_snapshot(mode)
			if state.trim_deck(card.identity_key()):
				card_management.accepted(mode, visual)
				if state.player_pool().size() > state.deck_limit():
					_present_legacy_deck_trim()
				else:
					card_management.dismiss()


func _management_declined(revision: int) -> void:
	if _equipment_current(revision):
		card_management.dismiss()
		return
	if _shop_choice_current(revision):
		card_management.dismiss()
		return
	if _management_current(revision):
		if card_management.mode == "trim":
			card_management.dismiss()
		else:
			_decline_card()


func _preview_card(card: Resource) -> void:
	card_management.select_card(card)


func _present_legacy_deck_trim() -> void:
	if _deck_trim_previous_phase < 0:
		_deck_trim_previous_phase = phase
	phase = Phase.REWARD
	_card_owner = state
	_card_revision = _presentation_revision
	screen.process_mode = Node.PROCESS_MODE_DISABLED
	card_management.present("trim", state.player_pool(), 0, null, state.deck_limit())


func _show_current_deck() -> void:
	if transitioning or presenting_outcome or card_management.shade.visible:
		return
	resource_bar.overlay.dismiss()
	if state.pending_choice.is_empty() and state.player_pool().size() > state.deck_limit():
		_present_legacy_deck_trim()
		return
	_show_deck_archive(false)


func _show_deck_from_offer() -> void:
	if card_management.consumed or card_management.closing or card_management.deck_open: return
	if not card_management.mode in ["card", "card_batch", "purchase"]: return
	card_management.set_deck_open(true)
	_show_deck_archive(true)


func _show_deck_archive(over_offer: bool) -> void:
	if state.uses_skill_grid() and not over_offer and state.can_manage_progression():
		_open_command_center(CommandCenter.Tab.ARCHIVE)
	elif state.uses_skill_grid():
		current_deck_viewer.show_expedition(state, over_offer)
	else:
		current_deck_viewer.show_cards(state.player_pool(), state.ship().ship_name + " · Tactical Archive",
			state.deck_limit(), over_offer)


func _upgrade(key: String) -> void:
	var visual: Array = card_management.confirmation_snapshot("upgrade")
	if state.choose_upgrade(key):
		card_management.accepted("upgrade", visual)
		Sound.play(&"upgrade_acquired", self)
		show_outcome()


func _attribute(key: String) -> void:
	if state.choose_attribute(key):
		Sound.play(&"upgrade_acquired", self)
		_purchase_finished()


func _select_replacement(card: Resource) -> void:
	if state.pending_choice == "replace":
		card_management.select_card(card)


func _replace_card() -> void:
	var visual: Array = card_management.confirmation_snapshot("replace")
	var received: Resource = state.pending_card
	if state.replace_card(replacement_key):
		card_management.accepted("replace", visual, received)
		_purchase_finished()


func _decline_card() -> void:
	if state.decline_card():
		_purchase_finished()


#endregion

#region Battle handoff


# Presentation wrapper; checkpointing and combat setup remain in start_battle.
func _enter_battle(index: int) -> void:
	if engagement.active():
		if engagement.index == index: engagement.authorize(self)
		return
	if transitioning or presenting_outcome or not state.can_engage(index):
		return
	if not state.boons.pending.is_empty():
		_show_major_boon()
		return
	var previous_phase := phase
	var revision: int = _begin_presentation(Phase.BATTLE_ENTRY)
	var entering_state: Resource = state
	var map_entry := _uses_3d_map() and is_instance_valid(star_map)
	if map_entry and not await star_map.battle_entry(transition):
		_abort_presentation(revision, entering_state, Phase.DESTINATION)
		return
	if not _presentation_current(revision, entering_state):
		return
	var cover := _show_loading("ENTERING COMBAT", "Preparing ships and battlefield")
	await cover.painted()
	if not _presentation_current(revision, entering_state): return
	start_battle(index)
	_release_loading()
	if not map_entry:
		phase = Phase.BATTLE if is_instance_valid(battle) else previous_phase
		return
	if not is_instance_valid(battle):
		star_map.overview()
	await _reveal_presentation(revision, entering_state, Phase.BATTLE if is_instance_valid(battle) else Phase.DESTINATION)


func _reopen_engagement() -> void:
	if not engagement.active() or phase == Phase.EXITED or is_instance_valid(battle): return
	_cancel_presentation()
	phase = Phase.OVERVIEW
	show_system()


func _is_starfront_contact(index: int) -> bool:
	return state.is_defense() and state.defense.contact == index


func _animate_starfront_handoff() -> bool:
	return DisplayServer.get_name() != "headless" and not MenuPreferences.skip_cinematics() and MenuPreferences.ui_motion() > 0


func _clear_starfront_handoff() -> void:
	if is_instance_valid(_starfront_handoff):
		_starfront_handoff.hide()
		_starfront_handoff.queue_free()
	_starfront_handoff = null


func _present_starfront_return() -> void:
	if _starfront_return.is_empty(): return
	var receipt := _starfront_return
	_starfront_return = {}
	if receipt.owner != state or receipt.system != state.system_number or not is_instance_valid(star_map):
		if transition.iris_covered(): transition.cancel()
		return
	var map = star_map
	var camera = map.camera
	# Keep the existing overview bearing, zoom and pan. Recenter only when the
	# player's actual return position would otherwise be off screen.
	camera.overview(map.settings, true)
	var at: Vector3 = map.ship.global_position
	var projected: Vector2 = camera.unproject_position(at)
	if camera.is_position_behind(at) or not camera.get_viewport().get_visible_rect().grow(-32).has_point(projected):
		camera.pan_offset = Vector2(at.x - map.settings.overview_target.x, at.z - map.settings.overview_target.z)
		camera.overview(map.settings, true)
	if map.markers.has(receipt.index) and state.can_visit(receipt.index):
		map._select_destination(receipt.index)
	var animated := _animate_starfront_handoff()
	var used_iris: bool = transition.iris_covered()
	if used_iris:
		# The camera and real returned ship are ready. Keep input blocked
		# until the aperture has opened on this initialized map frame.
		var revision := _presentation_revision
		var owner: Resource = state
		phase = Phase.BATTLE_ENTRY
		map.interactive = false
		for frame in 2:
			await get_tree().process_frame
			if not _presentation_current(revision, owner): return
		if animated:
			await transition.optical_iris(true, 0.60, OpticalIris.map_ship_uv.bind(map))
			if not _presentation_current(revision, owner): return
		else:
			transition.cancel()
		map.interactive = true
		phase = Phase.OVERVIEW
		_update_decoy_controls()
		if state.is_defense() and state.defense.reveal_pending: _reveal_mothership.call_deferred()
	if animated:
		map.feedback.acknowledge(at, 1.0, Color("8edbec"))
	_starfront_handoff = StarfrontHandoff.new()
	add_child(_starfront_handoff)
	_starfront_handoff.present_return(receipt.message, animated, not used_iris)


# The saved invasion environment remains the procedural fallback and the
# strategic ledger's immutable value. An actual chart surface may be a more
# specific licensed exterior; both the dossier and the assault use that theme.
func _planetary_theme(index: int, post: Dictionary) -> int:
	var fallback := int(post.environment)
	if is_instance_valid(star_map):
		return star_map.planet_assault_theme(index, fallback)
	return fallback


func _planetary_info(text: String, preferred: int) -> Label:
	var label := _label(text, preferred)
	label.set_meta("planetary_info_size", preferred)
	return label


func _planetary_plate(parent: HBoxContainer, tint: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var background := StyleBoxFlat.new()
	background.bg_color = Color(tint, 0.13)
	background.set_corner_radius_all(5)
	background.content_margin_left = 8
	background.content_margin_right = 8
	background.content_margin_top = 1
	background.content_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", background)
	parent.add_child(panel)
	return panel


func _planetary_threat(parent: HBoxContainer, kind: String, caption: String, seconds: float) -> void:
	var tint := Color("ff9098") if seconds <= 5.0 else (Color("ffcb7c") if seconds <= 15.0 else Color("8bc4d9"))
	var plate := _planetary_plate(parent, tint)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	plate.add_child(column)
	var row := HBoxContainer.new()
	column.add_child(row)
	var icon := preload("res://scripts/ui/holographic/system_glyph.gd").new()
	icon.kind = kind
	icon.ink = tint
	icon.custom_minimum_size = Vector2(22, 22)
	row.add_child(icon)
	var time := _planetary_info("%.1fs" % seconds, 30)
	time.name = kind.capitalize() + "LaunchTime"
	time.set_meta("planetary_desktop_size", 38)
	time.autowrap_mode = TextServer.AUTOWRAP_OFF
	time.add_theme_color_override("font_color", tint)
	row.add_child(time)
	column.add_child(_planetary_info(caption, 15))


func _planetary_cost(kind: String, text: String, tint: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	view.add_child(row)
	var icon := preload("res://scripts/ui/holographic/system_glyph.gd").new()
	icon.kind = kind
	icon.ink = tint
	icon.custom_minimum_size = Vector2(20, 20)
	row.add_child(icon)
	var description := _planetary_info(text, 16)
	description.name = "AssaultTime" if kind == "clock" else "AssaultHullRisk"
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(description)


func _show_planetary(index: int) -> void:
	var post: Dictionary = state.planetary_post(index)
	selected_encounter = index
	_clear("poi")
	Sound.starfront(&"liberation_briefing", self, &"", 0.75)
	title.text = star_map.planet_display_name(index, str(post.name)) if is_instance_valid(star_map) else str(post.name)
	header.title.text = title.text
	var surface: MeshInstance3D
	if is_instance_valid(star_map):
		var world: Node3D = star_map.objects.get(index)
		if is_instance_valid(world): surface = world.get_node_or_null("Surface") as MeshInstance3D
	screen.present_dossier_model("occupied_planet", int(post.seed), Color("ff817c"), surface)
	screen.style_encounter_panel("PLANET LIBERATED" if post.liberated else "ENEMY OCCUPIED")
	return_button.text = "Cancel"
	return_button.tooltip_text = "Return to system overview"
	return_button.accessibility_name = "Cancel liberation and return to chart"
	view.add_child(_planetary_info("Landfall · " + AssaultBiomes.NAMES[_planetary_theme(index, post)], 18))
	var ruleset = state.defense.invasion.rules
	if not post.liberated:
		if state.defense.mothership_destroyed():
			view.add_child(_planetary_info("Launches stopped", 18))
		else:
			var threats := HBoxContainer.new()
			threats.name = "LaunchThreats"
			threats.add_theme_constant_override("separation", 8)
			view.add_child(threats)
			_planetary_threat(threats, "missile", "Missile launch", float(post.missile))
			_planetary_threat(threats, "fighter", "Possible fighter", float(post.fighter))
	if post.liberated:
		view.add_child(_planetary_info("Planetary production stopped.", 16))
	elif post.locked or (post.attempts > 0 and not ruleset.retries_enabled):
		view.add_child(_planetary_info("Assault unavailable for this expedition.", 16))
	elif post.cooldown > 0.0 and not state.defense.complete:
		view.add_child(_planetary_info("Retry available in %d strategic seconds" % ceili(post.cooldown), 16))
	else:
		var enemy: Resource = State.DeveloperLaunch.enemy(state, State.Ships.ENEMIES[int(post.deck)], index, _faction_profile())
		var enemy_label := _planetary_info("GARRISON  ·  " + enemy.ship_name, 20)
		enemy_label.set_meta("planetary_desktop_size", 23)
		enemy_label.add_theme_color_override("font_color", Color("ffb0ac"))
		view.add_child(enemy_label)
		view.move_child(enemy_label, 1)
		var lanes = preload("res://scripts/prototypes/planetary_lanes.gd")
		var count: int = lanes.NAMES.size()
		var bonus_percent := roundi((State.FULL_CLEAR_REWARD_SCALE - 1.0) * 100.0)
		var bonus_text := "+1 card upgrade" if state.uses_skill_grid() else "+1 upgrade (or salvage)"
		var goal := "Secure %d of %d lanes for victory. All %d: +%d%% rewards and %s." % [lanes.LANES_TO_WIN, count, count, bonus_percent, bonus_text]
		if not state.defense.mothership_destroyed(): goal += " Victory stops new launches here."
		view.add_child(_planetary_info("SCHEMATIC CORRIDORS", 15))
		var corridors := HBoxContainer.new()
		corridors.name = "SchematicCorridors"
		corridors.add_theme_constant_override("separation", 4)
		view.add_child(corridors)
		for lane in lanes.NAMES:
			var lane_plate := _planetary_plate(corridors, Color("70cce1"))
			var lane_row := HBoxContainer.new()
			lane_row.add_theme_constant_override("separation", 2)
			lane_plate.add_child(lane_row)
			var flag := preload("res://scripts/ui/holographic/system_glyph.gd").new()
			flag.kind = "lane"
			flag.ink = Color("8be7f0")
			flag.custom_minimum_size = Vector2(17, 17)
			lane_row.add_child(flag)
			var lane_name := _planetary_info(str(lane).to_upper(), 15)
			lane_name.autowrap_mode = TextServer.AUTOWRAP_OFF
			lane_name.accessibility_name = str(lane) + " schematic corridor"
			lane_row.add_child(lane_name)
		var outcomes := HBoxContainer.new()
		outcomes.name = "LiberationOutcomes"
		outcomes.add_theme_constant_override("separation", 8)
		view.add_child(outcomes)
		var victory_plate := _planetary_plate(outcomes, Color("57c991"))
		var victory := VBoxContainer.new()
		victory.add_theme_constant_override("separation", 0)
		victory_plate.add_child(victory)
		var objective := _planetary_info("%d / %d  LIBERATION" % [lanes.LANES_TO_WIN, count], 22)
		objective.name = "LiberationObjective"
		objective.set_meta("planetary_desktop_size", 23)
		objective.add_theme_color_override("font_color", Color("85e1b4"))
		objective.tooltip_text = goal
		victory.add_child(objective)
		victory.add_child(_planetary_info("Stops launches" if not state.defense.mothership_destroyed() else "Victory", 15))
		var bonus_plate := _planetary_plate(outcomes, Color("e7b958"))
		var full := VBoxContainer.new()
		full.add_theme_constant_override("separation", 0)
		bonus_plate.add_child(full)
		var bonus := _planetary_info("%d / %d  FULL VICTORY" % [count, count], 22)
		bonus.name = "FullVictoryBonus"
		bonus.set_meta("planetary_desktop_size", 23)
		bonus.add_theme_color_override("font_color", Color("ffda8a"))
		bonus.tooltip_text = goal
		full.add_child(bonus)
		var full_details := _planetary_info("+%d%% rewards · %s" % [bonus_percent, bonus_text], 15)
		full_details.name = "FullVictoryDetails"
		full.add_child(full_details)
		var time_quote := "System secured · no strategic time" if state.defense.complete else "Assault time · %s strategic seconds" % str(float(ruleset.assault_seconds)).trim_suffix(".0")
		_planetary_cost("clock", time_quote, Color("8be7f0"))
		var loss: int = state.assault_hull_loss()
		_planetary_cost("hull", "Defeat or withdrawal · Lose %d ship Hull" % loss if loss > 0 else "Defeat or withdrawal · No Hull loss", Color("ff9098"))
		if not inspecting:
			var enter: Button = _button("Engage Liberation", _start_planetary.bind(index))
			enter.set_meta("planetary_action", true)
			enter.tooltip_text = goal
			enter.disabled = not state.can_assault(index)
			_style_combat_entry(enter)
	screen._request_layout()
	return_button.show()
	return_button.disabled = false

func _start_planetary(index: int, already_covered := false) -> void:
	if transitioning or not state.can_assault(index) or is_instance_valid(ground_assault) or is_instance_valid(battle): return
	var previous_phase := phase
	var owner: Resource = state
	if not already_covered:
		var ticket := _begin_presentation(Phase.BATTLE_ENTRY)
		var cover := _show_loading("PLANETARY ASSAULT", "Preparing terrain and ground forces")
		await cover.painted()
		if not _presentation_current(ticket, owner): return
	var post: Dictionary = state.planetary_post(index)
	var terrain_theme := _planetary_theme(index, post)
	# Continue may enter directly without rebuilding the parked chart. Reuse
	# the landfall selected at entry, even if the private overlay is changed.
	var marker: Dictionary = resume_data.get("battle", {})
	if already_covered and not is_instance_valid(star_map) and marker.get("planetary", false) and int(marker.get("index", -1)) == index:
		terrain_theme = int(marker.get("terrain_theme", post.environment))
		# Continue republishes the existing checkpoint exactly, including legacy
		# markers that lack this optional field; only new landfalls add it.
		ground_marker = marker.duplicate(true)
	else:
		ground_marker = {"index": index, "seed": post.seed, "planetary": true, "terrain_theme": terrain_theme}
	persistence.battle_checkpoint = persistence.Save.encode(state)
	if persistence.enabled and not persistence.store.save_data(persistence.battle_checkpoint, ground_marker):
		phase = previous_phase
		ground_marker.clear()
		_release_loading()
		_show_save_error()
		return
	homeworld_sequence.pending.clear()
	capture_hud.dismiss()
	state.active_battle = index
	state.field_repairs_open = false
	phase = Phase.BATTLE
	screen.hide_for_battle()
	if is_instance_valid(star_map): star_map.set_active(false)
	var scene = preload("res://scenes/prototypes/planetary_assault.tscn").instantiate()
	scene.expedition_mode = true
	scene.offer_assault_tutorial = developer_test.is_empty()
	scene.player_profile = state.ship()
	scene.player_pool.assign(state.player_pool())
	scene.enemy_profile = state.opening_enemy_profile(State.DeveloperLaunch.enemy(state, State.Ships.ENEMIES[int(post.deck)], index, _faction_profile()), state.command_collapse(index))
	scene.opening_relief = state.opening_relief_active()
	scene.command_collapse = state.command_collapse(index)
	scene.planet_name = star_map.planet_display_name(index, str(post.name)) if is_instance_valid(star_map) else str(post.name)
	scene.environment_index = terrain_theme
	scene.assault_seed = int(post.seed)
	scene.player_values = state.planetary_start_values()
	scene.identity_weights = state.acquired_draw_weights()
	scene.assault_finished.connect(func(won: bool, secured: int): _finish_planetary(won, index, secured))
	# Keep the checkpoint available to suspend/quit, but publish the playable
	# assault only after its model, terrain, settings and HUD are initialized.
	_preparing_ground = scene
	scene.staged = staged if already_covered else DisplayServer.get_name() != "headless"
	var revision := _presentation_revision
	if scene.staged: phase = Phase.BATTLE_ENTRY
	add_child(scene)
	if scene.staged:
		await scene.prepare_covered()
		if not _presentation_current(revision, owner) or not is_instance_valid(scene) or scene != _preparing_ground:
			if is_instance_valid(scene): scene.queue_free()
			return
		phase = Phase.BATTLE
	_preparing_ground = null
	ground_assault = scene
	scene.settings_button.main_menu_requested.disconnect(scene._exit)
	scene.settings_button.main_menu_requested.connect(_save_and_quit)
	_configure_settings_exit(scene.settings_button.menu, true)
	if not already_covered: _release_loading()

func _finish_planetary(won: bool, index: int, secured_lanes := 2) -> void:
	if phase == Phase.EXITED or not is_instance_valid(ground_assault): return
	var lane_statuses: Array[String] = []
	for lane in ground_assault.model.lanes:
		lane_statuses.append(str(lane.status))
	ground_assault.hide()
	ground_assault.queue_free()
	ground_assault = null
	ground_marker.clear()
	var result: Dictionary = {}
	if not state.record_planetary_result(index, won, secured_lanes, result):
		state.active_battle = -1
		show_system()
		return
	phase = Phase.OVERVIEW
	if state.run_ended:
		show_system()
		return
	var owner: Resource = state
	var ticket := _begin_presentation(Phase.INTRO)
	_clear("system", true)
	_show_star_map(false)
	if is_instance_valid(star_map):
		star_map.interactive = false
		if won and star_map.objects.has(index):
			var halo := star_map.objects[index].get_node_or_null("OccupationHalo") as MeshInstance3D
			if halo != null and halo.material_override is ShaderMaterial:
				halo.material_override.set_shader_parameter("ring_color", Color("44b7ff"))
	var overlay := CanvasLayer.new()
	overlay.layer = 150
	add_child(overlay)
	var post: Dictionary = state.planetary_post(index)
	var world_name: String = str(post.get("name", "PLANETARY LIBERATION"))
	var surface: MeshInstance3D
	if is_instance_valid(star_map):
		world_name = star_map.planet_display_name(index, world_name)
		var world: Node3D = star_map.objects.get(index)
		if is_instance_valid(world): surface = world.get_node_or_null("Surface") as MeshInstance3D
	result["mothership_warning"] = state.defense.invasion.warning_pending
	if state.defense.invasion.warning_pending:
		state.defense.invasion.warning_pending = false
		if persistence_enabled: _save_progress()
	var receipt := preload("res://scripts/ui/liberation_receipt.gd").new()
	overlay.add_child(receipt)
	var frozen: Texture2D = star_map.viewport.get_texture() if is_instance_valid(star_map) else null
	receipt.present_liberation(result, world_name, lane_statuses, surface, int(post.seed), frozen,
		func(): receipt.queue_free(), settings_button.menu.present)
	if won: get_node("/root/Music").play_result(true)
	await receipt.tree_exited
	overlay.queue_free()
	if not _presentation_current(ticket, owner): return
	_abort_presentation(ticket, owner, Phase.OVERVIEW)
	show_system()
	if won and phase == Phase.OVERVIEW and is_instance_valid(star_map) and star_map.visible:
		star_map.planet_liberated(index)

func start_battle(index: int, battle_seed: int = -1, environment: Dictionary = {}, combat: Dictionary = {}, restoring := false, starfront_entry := false, deployment: Node = null) -> void:
	if not state.planetary_post(index).is_empty():
		_start_planetary(index, restoring)
		return
	if is_instance_valid(battle) or presenting_outcome or phase in [Phase.FTL, Phase.EXITED]:
		return
	if not state.can_engage(index) or state.encounters[index].kind != "battle":
		return
	# Explicit programmatic entry (developer fixtures and legacy callers) still
	# authorizes directly. The player-facing Engage always supplies its own board.
	if engagement.active() and deployment == null:
		if engagement.index != index: return
		_cancel_presentation()
		phase = Phase.DESTINATION
	if not restoring and not state.boons.pending.is_empty():
		_show_major_boon()
		return
	if not restoring and GuidedBattle.applies(state, index):
		if deployment == null:
			var physical: Dictionary = state.battle_environment(index)
			environment = State.EnvironmentData.evaluate(state, physical.location, [], index)
			if physical.has("starfront_cloud"):
				environment = environment.duplicate(true)
				environment.starfront_cloud = physical.starfront_cloud
				environment = State.EnvironmentData.snapshot(environment)
		battle_seed = GuidedBattle.Seed
	var checkpoint: Dictionary = persistence.checkpoint_battle(state, index, battle_seed, environment, combat)
	battle_seed = checkpoint.seed
	if not checkpoint.saved:
		_show_save_error()
		if view_kind.is_empty():
			_clear("save_error")
			view.add_child(_label("The battle could not be resumed until its checkpoint can be saved."))
			_button("Retry Battle", start_battle.bind(index, battle_seed, checkpoint.environment, combat, restoring))
		return
	homeworld_sequence.pending.clear()
	_stop_capture_hold("Capture interrupted · Battle started", false)
	state.field_repairs_open = false
	screen.hide_for_battle()
	if not transitioning:
		phase = Phase.BATTLE
	if _uses_3d_map() and is_instance_valid(star_map):
		star_map.set_active(false)
	battle_session.create(BOARD, state, index, battle_seed,
		_battle_finished, _restart_from_battle, _exit_from_battle, checkpoint.environment, deployment)
	battle.expedition_develop.connect(_develop_after_battle.bind(battle))
	battle.resume_combat = combat
	battle.starfront_handoff = starfront_entry or (restoring and _is_starfront_contact(index))
	battle.battle_progress_committed.connect(func():
		if not _save_progress(): _show_save_error())
	if not state.developer_test.is_empty():
		battle.developer_one_hit_kill = _developer_one_hit_kill
		battle.developer_one_hit_kill_changed.connect(func(enabled: bool): _developer_one_hit_kill = enabled)
	if deployment == null:
		add_child(battle)
	else:
		battle.authorize_engagement()
	_configure_settings_exit(battle.settings_button.menu, true)


# The result transaction already committed Hull and Salvage.
func _battle_finished(source: Node = null, develop := false) -> void:
	if source == null:
		source = battle
	if not is_instance_valid(source) or source != battle or phase == Phase.EXITED or not is_inside_tree() or is_queued_for_deletion():
		return
	if source.has_meta("starfront_returning"): return
	var index: int = state.active_battle
	state.active_battle = -1
	if source.starfront_handoff and source.expedition_result_committed and not state.run_ended:
		var name: String = source.enemy_ship_data.ship_name
		var message := "EMP PULSE · %s DISABLED" % name.to_upper() if source.escaped_by_ftl else "%s NEUTRALIZED" % name.to_upper()
		_starfront_return = {"owner": state, "system": state.system_number, "index": index, "message": message}
	if (source.starfront_handoff or source.victory_ready) and source.lethal_music_pending and not source.result_music_started:
		# Continue can beat the delayed cue even when Starfront releases the board immediately.
		source.lethal_music_pending = false
		source.result_music_started = true
		get_node("/root/Music").play_result(true, source.enemy_ship_data.enemy_rank if source.enemy_ship_data != null else 0)
	# Only a direct return to the same chart gets the two-sided iris.
	# Legacy pending rewards, Develop Ship and chained contacts keep their
	# existing flows. The battle result has already committed.
	var direct_return: bool = source.starfront_handoff and source.expedition_result_committed \
		and not state.run_ended and not develop and state.hull > 0 \
		and state.pending_choice.is_empty() and state.boons.pending.is_empty() \
		and not state.chasedown_unresolved() and state.defense.contact < 0 \
		and state.defense.missiles.pending < 0 and is_instance_valid(star_map)
	if direct_return and _animate_starfront_handoff():
		var revision := _presentation_revision
		var owner: Resource = state
		source.set_meta("starfront_returning", true)
		phase = Phase.BATTLE_ENTRY
		await transition.optical_iris(false, 0.46, OpticalIris.battle_ship_uv.bind(source))
		if not _presentation_current(revision, owner) or not is_instance_valid(source) or source != battle: return
	# Keep the already-committed battle solely as a presentation backdrop while
	# mandatory upgrades or the optional Develop Ship screen are resolved.
	if not source.starfront_handoff and source.victory_ready and source.cinematic_director.allowed() and _uses_3d_map() and not state.run_ended:
		_return_board = source
		_return_owner = state
		_return_develop = develop
		battle = null
		source.hide()
		source.process_mode = Node.PROCESS_MODE_DISABLED
		source.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		_remove_battle()
	phase = Phase.OVERVIEW
	if direct_return and transition.iris_covered():
		await show_system(true)
		# A redirected result must not inherit the opaque battle curtain.
		if phase != Phase.BATTLE_ENTRY and transition.iris_covered(): transition.cancel()
	else:
		show_system()


func _discard_return_board() -> void:
	if _aftermath_running and is_instance_valid(screen) and is_instance_valid(screen.overview_hud):
		screen.overview_hud.show()
	_aftermath_running = false
	if is_instance_valid(_return_board):
		_return_board.hide()
		_return_board.queue_free()
	_return_board = null
	_return_owner = null
	_return_develop = false
	if is_instance_valid(_aftermath_wreck): _aftermath_wreck.queue_free()
	_aftermath_wreck = null
	if is_instance_valid(_aftermath_label): _aftermath_label.queue_free()
	_aftermath_label = null


func _return_from_victory() -> void:
	var source := _return_board
	var owner := _return_owner
	if not is_instance_valid(source) or state != owner:
		_discard_return_board()
		show_system()
		return
	if MenuPreferences.skip_cinematics() or MenuPreferences.ui_motion() == 0:
		_discard_return_board()
		show_system()
		return
	var before: int = source.aftermath_before
	var after: int = source.aftermath_after
	var profile: Resource = source.aftermath_profile
	var destroyed: bool = source.aftermath_destroyed
	_aftermath_running = true
	var revision := _begin_presentation(Phase.INTRO)
	screen.hide_for_battle()
	# Rewards may have reactivated the map. hide_for_battle only hides HUD
	# controls; explicitly deactivate its 2D markers and 3D world before warp.
	if is_instance_valid(star_map):
		star_map._hide_overview_labels()
		star_map.set_active(false)
	source.process_mode = Node.PROCESS_MODE_INHERIT
	source.get_node("BattleView/Viewport").render_target_update_mode = SubViewport.UPDATE_ALWAYS
	source.show()
	source.get_node("MatchResult").hide()
	source.cinematic_director.player.show()
	var director = source.cinematic_director
	var covered: bool = await source.play_victory_departure(source.victory_transition)
	# Director teardown wakes this waiter before the parent has left the tree.
	# Its HUD may already be detached. Only a live cancellation can return to it.
	if not is_instance_valid(director) or director.exiting or not _presentation_current(revision, owner):
		return
	if not covered:
		_discard_return_board()
		phase = Phase.OVERVIEW
		show_system()
		return
	# Raise the host's curtain before disposing of the battle-owned curtain.
	transition.curtain.color = Color.WHITE
	transition.block()
	_return_board = null
	_return_owner = null
	_return_develop = false
	source.hide()
	source.queue_free()
	_clear("system", true)
	_show_star_map(false)
	if not is_instance_valid(star_map) or not is_instance_valid(star_map.ship):
		transition.cancel()
		_aftermath_running = false
		phase = Phase.OVERVIEW
		show_system()
		return
	star_map.set_active(true)
	star_map.interactive = false
	star_map.focused = true
	star_map._hide_overview_labels()
	screen.overview_hud.hide()
	var map = star_map
	var camera = map.camera
	var center: Vector3 = map.ship.position
	if destroyed and profile != null and before > after and after >= 0:
		# Clone only a visual wreck. The real strategic enemy has already been
		# neutralized in the result transaction; never reinsert it in map state.
		_aftermath_wreck = AftermathModels.ship(profile, true)
		_aftermath_wreck.scale = Vector3.ONE * 0.275
		map.world.add_child(_aftermath_wreck)
		_aftermath_wreck.position = center + Vector3(-1.65, 0, 0)
		center = (center + _aftermath_wreck.position) * 0.5
	camera.frame(center + Vector3(1.5, 1.5, 3.4), center, 0.0, &"aftermath")
	await get_tree().process_frame
	if not _presentation_current(revision, owner): return
	if not await transition.fade(0.0, 0.18 / VictoryTiming.POST_VICTORY_PLAYBACK_RATE): return
	if not _presentation_current(revision, owner): return
	if is_instance_valid(_aftermath_wreck):
		var model: Node = _aftermath_wreck.get_child(0)
		if model.has_method("animate_destruction"):
			var destruction := create_tween().set_speed_scale(2.5 * VictoryTiming.POST_VICTORY_PLAYBACK_RATE)
			model.animate_destruction(destruction)
			await destruction.finished
		if not _presentation_current(revision, owner): return
		if is_instance_valid(_aftermath_wreck): _aftermath_wreck.queue_free()
		_aftermath_wreck = null
	map.overview()
	# Keep every projected label hidden until the camera settles. Overview
	# normally enables labels and input immediately; this is a cinematic return.
	map.focused = true
	map.interactive = false
	map._hide_overview_labels()
	if camera.motion and camera.motion.is_running():
		camera.motion.set_speed_scale(VictoryTiming.POST_VICTORY_PLAYBACK_RATE)
	if before > after and after >= 0:
		await _show_force_reduction(before, after)
	else:
		await get_tree().create_timer(0.75 / VictoryTiming.POST_VICTORY_PLAYBACK_RATE).timeout
	if not _presentation_current(revision, owner): return
	while camera.motion and camera.motion.is_running():
		await get_tree().process_frame
		if not _presentation_current(revision, owner): return
	map.focused = false
	screen.overview_hud.show()
	_aftermath_running = false
	phase = Phase.OVERVIEW
	show_system()


func _show_force_reduction(before: int, after: int) -> void:
	_aftermath_label = CanvasLayer.new()
	_aftermath_label.layer = 150
	add_child(_aftermath_label)
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	label.offset_left = -240
	label.offset_right = 240
	label.offset_top = 82
	label.offset_bottom = 150
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("f1bd86"))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aftermath_label.add_child(label)
	label.text = "ENEMY FORCES REMAINING   %d" % before
	var sequence := create_tween().set_speed_scale(VictoryTiming.POST_VICTORY_PLAYBACK_RATE)
	sequence.tween_interval(0.25)
	sequence.tween_method(func(value: float):
		label.text = "ENEMY FORCES REMAINING   %d" % roundi(value), float(before), float(after), 0.45)
	sequence.tween_interval(0.55)
	sequence.tween_property(label, "modulate:a", 0.0, 0.25)
	await sequence.finished
	if is_instance_valid(_aftermath_label): _aftermath_label.queue_free()
	_aftermath_label = null


func _remove_battle() -> void:
	battle_session.remove(self)


func _develop_after_battle(source: Node) -> void:
	if source != battle or phase == Phase.EXITED:
		return
	_battle_finished(source, true)
	if state != null and state.can_manage_progression():
		_show_skill_grid()
		if _return_develop and not command_center.shade.visible:
			_return_develop = false
			show_system()
	elif _return_develop:
		_return_develop = false
		show_system()


func _restart_from_battle(source: Node) -> void:
	if source == battle and phase != Phase.EXITED:
		_restart()


func _exit_from_battle(source: Node) -> void:
	if source == battle and phase != Phase.EXITED:
		_exit()


func _restart() -> void:
	if not persistence_enabled or state.run_ended or state.hull <= 0:
		if start_expedition(): _remove_battle()
		return
	var notice := ConfirmationDialog.new()
	notice.dialog_text = "Starting a new expedition will permanently abandon your current run."
	add_child(notice)
	var revision: int = _presentation_revision
	var restarting_state: Resource = state
	notice.confirmed.connect(func():
		if _presentation_current(revision, restarting_state):
			if start_expedition(): _remove_battle()
		notice.queue_free())
	notice.canceled.connect(notice.queue_free)
	notice.popup_centered(Vector2i(520, 180))


func _exit() -> void:
	_save_and_quit()


func _prepare_departure() -> void:
	_discard_return_board()
	_starfront_return = {}
	_stop_capture_hold("", false)
	_cancel_presentation()
	phase = Phase.EXITED
	if is_instance_valid(battle) and not battle.result_recorded:
		battle.checkpoint_exit = true
	if state != null and state.progress_committed.is_connected(_progress_committed):
		state.progress_committed.disconnect(_progress_committed)


func _go_to_menu() -> void:
	_prepare_departure()
	get_tree().paused = false
	var cover := _show_loading("RETURNING TO DRYDOCK", "Preparing the launch bay")
	# Save already committed; no old-scene process may advance during the wait.
	process_mode = Node.PROCESS_MODE_DISABLED
	const TITLE := "res://scenes/battle_setup.tscn"
	var budget := BuildBudget.new(self)
	if DisplayServer.get_name() != "headless": budget.prefetch([TITLE])
	await cover.painted()
	if not await budget.assets_ready(): return
	var setup = load(TITLE).instantiate()
	setup.initial_settings = {"player_ship": selected_ship}
	setup.save_store = save_store
	get_parent().add_child(setup)
	get_tree().current_scene = setup
	cover.reparent(setup, false)
	loading_cover = null
	cover.release()
	queue_free()


#endregion

#region Field repairs


# Install the UI component; state validation and spending stay in this controller.
func _setup_field_repairs() -> void:
	field_repairs = FieldRepairControls.new()
	resource_bar.overlay.extra.add_child(field_repairs)
	field_repairs.description_changed.connect(
		func(text: String): resource_bar.overlay.body.text = text
	)
	field_repairs.repair_requested.connect(_confirm_field_repair)
	status_shortcut = Button.new()
	status_shortcut.text = "Open Ship Status"
	Presentation.action(status_shortcut)
	status_shortcut.custom_minimum_size.y = 48
	resource_bar.overlay.extra.add_child(status_shortcut)
	status_shortcut.pressed.connect(_open_ship_status)


func _show_hull_info() -> void:
	var overlay: CanvasLayer = resource_bar.overlay
	overlay.show_text(resource_bar.entries.hull.get_meta("description"))
	var show_repairs: bool = view_kind == "system" and state.field_repairs_open
	var show_status: bool = state.can_manage_progression() and state.can_navigate() and phase in [Phase.OVERVIEW, Phase.DESTINATION]
	field_repairs.visible = show_repairs
	status_shortcut.visible = show_status
	overlay.extra.visible = show_repairs or show_status
	if show_repairs: field_repairs.present(state, resource_bar.heading("hull", "Hull"))
	overlay._fit()


func _confirm_field_repair(amount: int, revision: int) -> void:
	if (
		view_kind != "system"
		or not resource_bar.overlay.shade.visible
		or not resource_bar.overlay.extra.visible
		or field_repairs.confirm.disabled
	):
		return
	if not state.field_repair(amount, revision):
		return
	if state.is_defense(): Sound.starfront(&"repair", self)
	resource_bar.exploration(state)
	field_repairs.refresh_after_repair()

#endregion


# The legacy roll policy receives active gameplay time; navigation receives actual movement.
var _navigation_clock: int = 0

func _process(_delta: float) -> void:
	if staged: return
	if is_instance_valid(settings_button): settings_button.disabled = homeworld_sequence.active
	if is_instance_valid(deck_button): deck_button.disabled = homeworld_sequence.active
	_update_decoy_controls()
	var now: int = Time.get_ticks_msec()
	var elapsed: float = maxf(0, (now - _navigation_clock) / 1000.0) if _navigation_clock > 0 else 0.0
	_navigation_clock = now
	if state == null: return
	if is_instance_valid(_return_board) or _aftermath_running:
		state.navigation.rebase_movement()
		return
	if command_center.shade.visible or (is_instance_valid(decoy_confirmation) and decoy_confirmation.shade.visible) or (tutorial.reading_map() and phase != Phase.TRAVELING):
		state.navigation.rebase_movement()
		return
	if _wait_hold_active:
		var wait_usec := Time.get_ticks_usec()
		var held_seconds: float = maxf(0.0, (wait_usec - _wait_hold_clock_usec) / 1000000.0)
		_wait_hold_clock_usec = wait_usec
		if not get_tree().paused and not _application_suspended:
			_advance_hold_wait(held_seconds * StrategicActivity.PLAYBACK_SPEED)
			if state.warzone.complete or not state.can_navigate() or phase != Phase.OVERVIEW:
				_end_hold_wait(false, false)
	if _capture_hold >= 0:
		var usec := Time.get_ticks_usec()
		var active_seconds := (usec - _capture_clock_usec) / 1000000.0
		_capture_clock_usec = usec
		if not get_tree().paused and not _application_suspended: _advance_capture_hold(active_seconds * StrategicActivity.PLAYBACK_SPEED)
	if not is_instance_valid(screen) or get_tree().paused:
		state.navigation.rebase_movement()
		return
	if phase in [Phase.OVERVIEW, Phase.TRAVELING] and _map_input_allowed():
		state.advance_chasedown_cooldown(elapsed * StrategicActivity.PLAYBACK_SPEED)
	_sample_navigation_position()
	if _intercept_warzone_player(): return
	# The navigation sample already advanced the clock. Test the latest position
	# for contact so moving fleets can be intercepted before a stale waypoint.
	if state.is_warzone() and phase == Phase.TRAVELING and is_instance_valid(star_map) \
		and star_map.traveling and _map_input_allowed() and state.travel_destination >= 0 \
		and state.can_engage(state.travel_destination):
		var contact: int = state.travel_destination
		star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
		visit(contact)
	_present_homeworld_damage()
	_present_warzone_aftermath()

func _sample_navigation_position(arriving: bool = false) -> void:
	if state == null: return
	var eligible: bool = (
		state.navigation.leg_active and phase == Phase.TRAVELING and not get_tree().paused
		and _uses_3d_map() and is_instance_valid(star_map) and is_instance_valid(star_map.ship)
		and not star_map.focused and (star_map.traveling or arriving) and _map_input_allowed()
	)
	if not eligible:
		# Clear the sampling baseline, not the save position. Cosmetic tactical transforms
		# and movement hidden behind a modal must not catch up on the next active frame.
		state.navigation.rebase_movement()
		return
	var at: Vector3 = star_map.ship.position
	var started := FrameTiming.begin_work()
	state.navigation.report_movement([at.x,at.y,at.z])
	FrameTiming.end_work("navigation", started)


func _checkpoint_navigation_position() -> void:
	if state == null or not state.navigation.leg_active or phase != Phase.TRAVELING: return
	if not _uses_3d_map() or not is_instance_valid(star_map) or not is_instance_valid(star_map.ship) or star_map.focused: return
	var at: Vector3 = star_map.ship.position
	state.update_navigation_position([at.x,at.y,at.z])

func _begin_map_travel(index: int) -> bool:
	_sample_navigation_position()
	if _uses_3d_map():
		var at: Vector3 = star_map.ship.position
		state.update_navigation_position([at.x,at.y,at.z])
		if state.has_missile(index):
			return state.begin_free_travel(State.Defense.wire(state.defense.intercept_point(index, at)))
	return state.begin_travel(index)

func _begin_free_travel(point: Vector3) -> bool:
	_sample_navigation_position()
	var at: Vector3 = star_map.ship.position
	state.update_navigation_position([at.x,at.y,at.z])
	return state.begin_free_travel([point.x,point.y,point.z])

func _free_arrived() -> void:
	if phase != Phase.TRAVELING: return
	_sample_navigation_position(true)
	if phase != Phase.TRAVELING: return
	_checkpoint_navigation_position()
	state.arrive_free_destination()
	map_destination = -1
	phase = Phase.OVERVIEW
	_clear("system")

# Hostile pursuers reuse a real fleet contact and normal combat checkpoint.
# This is evaluated after committed movement and capture steps, not idle time.
func _intercept_warzone_player() -> bool:
	if not state.is_warzone() or not state.warzone.is_lattice() or state.warzone.complete \
			or phase not in [Phase.OVERVIEW, Phase.TRAVELING, Phase.DESTINATION] \
			or transitioning or presenting_outcome or _application_suspended \
			or not is_instance_valid(star_map) or not is_instance_valid(screen):
		return false
	if _capture_hold < 0 and (phase == Phase.DESTINATION or not _map_input_allowed()):
		return false
	var point: Vector3 = State.Defense.point(state.navigation.position)
	var contact: int = state.warzone.player_hunter_contact(point)
	if contact < 0 or not state.can_engage(contact): return false
	if _capture_hold >= 0:
		_stop_capture_hold("Capture interrupted · Hostile pursuit", true)
	elif phase == Phase.TRAVELING:
		star_map.apply_navigation_position(point)
		state.cancel_travel()
		map_destination = -1
	state.warzone.consume_player_hunter_contact()
	state.progress_committed.emit()
	_enter_battle(contact)
	return true


# Simulation decides events; coordinator cancels presentation and routes existing UI.
func _warzone_updated(target_lost: bool) -> void:
	if not state.is_warzone() or not is_instance_valid(star_map):
		return
	star_map.set_lattice_overlay(screen.overview_hud.lattice_button.button_pressed)
	screen.set_warzone_status(state)
	if warzone_victory_banner.active: screen.jump_button.disabled = true
	if target_lost and phase == Phase.TRAVELING:
		star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
		star_map._select_destination(-1)
		map_destination = -1
		_clear("system")


func _present_warzone_aftermath() -> void:
	if phase != Phase.OVERVIEW or not state.is_warzone() or not state.warzone.is_lattice() \
		or not state.warzone.complete or state.warzone_outcome.is_empty() or not _map_input_allowed() \
		or not is_instance_valid(star_map) or not is_instance_valid(star_map.warzone_presentation):
		return
	var operation: RefCounted = state.warzone
	var presentation: Node3D = star_map.warzone_presentation
	if presentation.aftermath_started: return
	presentation.begin_aftermath(operation, state.warzone_outcome.grade, State.SystemLayout.bounds(state.layout_expansion))
	if MenuPreferences.skip_cinematics() or _warzone_victory_seen == operation.get_instance_id():
		_finish_warzone_aftermath()
		return
	_warzone_victory_seen = operation.get_instance_id()
	warzone_victory_banner.begin(state.warzone_outcome)
	get_node("/root/Music").play_result(true, 0 if state.warzone_outcome.grade == "Pyrrhic Victory" else 1)
	screen.jump_button.disabled = true
	resource_bar.exploration(state)


func _finish_warzone_aftermath() -> void:
	if not is_instance_valid(star_map) or not is_instance_valid(star_map.warzone_presentation): return
	star_map.warzone_presentation.finish_aftermath()
	screen.set_warzone_status(state)
	resource_bar.exploration(state)


func _defense_span_committed(events: Dictionary) -> void:
	# The overview already displayed these slices, including their impacts.
	if not strategic_overview.active:
		_defense_updated(events)


func _defense_updated(events: Dictionary) -> void:
	var started := FrameTiming.begin_work()
	_present_defense_update(events)
	FrameTiming.end_work("strategic_presentation", started)


func _present_defense_update(events: Dictionary) -> void:
	var show_impact := phase not in [Phase.BATTLE_ENTRY, Phase.BATTLE, Phase.REWARD]
	show_impact = show_impact and not is_instance_valid(ground_assault) and not is_instance_valid(battle) \
		and not is_instance_valid(_return_board) and not _aftermath_running
	if show_impact: homeworld_sequence.record(state,events)
	if not _uses_3d_map() or not is_instance_valid(star_map): return
	star_map.sync_defense(state.defense_map_view())
	star_map.flash_missile_shots(events.get("missile_shots", []))
	var operations: Array = events.get("evacuation", [])
	var notice := ""
	var notice_kind := "compact"
	for operation in operations:
		notice_kind = "warning" if operation.type in ["hit", "destroyed", "punitive"] else ("reward" if operation.type == "extracted" else "compact")
		match operation.type:
			"pursuit": notice = "Hostile fleet pursuing the evacuation"
			"hit": notice = "Convoy hit · −%d integrity" % operation.damage
			"extracted": notice = "Convoy extracted · +%d Salvage" % state.defense.convoy.reward
			"destroyed": notice = "Convoy destroyed · +%.0f Pressure" % operation.pressure
			"punitive": notice = "Mandatory punitive elite has entered the system"
	if notice.is_empty():
		notice_kind = "warning"
		if events.get("escalated", false):
			notice = "Mothership advancing on Homeworld"
		elif events.get("revealed", false):
			notice = "Mothership signal detected"
		elif events.get("missile_contact", -1) >= 0:
			notice = "Missile in interception range"
		elif not events.get("spawned", []).is_empty():
			notice = "Enemy reinforcements entering the system"
	if not notice.is_empty(): capture_hud.dismiss(notice, notice_kind)
	if show_impact and star_map.visible:
		if events.get("escalated", false): Sound.starfront(&"mothership_warning", self)
		elif not events.get("spawned", []).is_empty(): Sound.starfront(&"reinforcement_warning", self, &"", 0.65)
	if events.get("convoy_reward", 0) > 0: resource_bar.exploration(state)
	# Strategic overview shows live pressure and movement. Travel alone opens
	# interception screens; action results are still routed by their caller.
	if strategic_overview.active:
		_refresh_defense_hud()
		if events.get("extraction_salvage", 0) > 0: resource_bar.exploration(state)
	if phase != Phase.TRAVELING: return
	if events.get("extraction_salvage", 0) > 0:
		resource_bar.exploration(state)
	_refresh_defense_hud()
	if events.contact >= 0 or events.get("missile_contact", -1) >= 0 or state.run_ended:
		star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
		phase = Phase.OVERVIEW
		if state.run_ended: show_system()
		elif events.get("missile_contact", -1) >= 0: _show_missile(events.missile_contact)
		else:
			map_destination = events.contact
			var reason := "Contact you selected" if events.get("requested_contact", false) else "Intercepted in transit"
			show_battle_preview(events.contact, reason)
	elif events.get("target_lost", false):
		star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
		map_destination = -1
		phase = Phase.OVERVIEW
		_clear("system")
	elif events.get("decoy_changed", false) or events.get("pulse_changed", false) or not operations.is_empty():
		var index: int = state.travel_destination
		var unit: Dictionary = state.defense.unit_for(index)
		if not unit.is_empty() and state.defense.available(unit):
			var origin := State.Defense.point(state.navigation.position)
			_retarget_decoy_pursuit.call_deferred(index, origin)

# Play the same full effect during a visible POI time span. The overview
# stops advancing and adjusting its camera until the hit has played once.
func _present_homeworld_damage_during_activity() -> void:
	if state == null or not state.is_defense() or state.run_ended: return
	if phase != Phase.RESOLVING or not homeworld_sequence.available(state): return
	if not is_instance_valid(star_map) or not star_map.visible: return
	homeworld_sequence.begin(star_map,state)


# Called only after navigation sampling/routing. Modals and other cinematics keep
# the queue pending; the existing phase gates the strategic clock and all input.
func _present_homeworld_damage() -> void:
	if state == null or not state.is_defense() or state.run_ended: return
	if not homeworld_sequence.available(state): return
	if phase not in [Phase.OVERVIEW,Phase.TRAVELING] or not _map_input_allowed(): return
	if not is_instance_valid(star_map) or not star_map.visible or star_map.focused: return
	if star_map.camera.motion and star_map.camera.motion.is_running(): return
	homeworld_previous_phase = phase
	phase = Phase.INTRO
	homeworld_sequence.begin(star_map,state)


func _retarget_decoy_pursuit(index: int, origin: Vector3) -> void:
	if phase != Phase.TRAVELING or state.travel_destination != index or not is_instance_valid(star_map): return
	star_map.retarget_pursuit(index, state.defense.intercept_point(index, origin))

func _reveal_mothership() -> void:
	if not state.is_defense() or not state.defense.reveal_pending or phase != Phase.OVERVIEW: return
	# Commit once before animation: restoration never replays the reveal or rewards.
	state.consume_defense_reveal()
	Sound.starfront(&"mothership_warning", self)
	var revision: int = _begin_presentation(Phase.INTRO)
	var owner: Resource = state
	screen.overview_hud.metagame.text = "WARNING · Mothership detected\nNeutralize it and clear remaining threats"
	if is_instance_valid(star_map):
		var model: Node3D = star_map.objects[state.defense.mothership_index()]
		var original: Vector3 = model.scale
		model.scale = original * 0.05
		star_map.create_tween().tween_property(model, "scale", original, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(1.2).timeout
	if _presentation_current(revision, owner):
		phase = Phase.OVERVIEW
		_set_system_name(star_map.visual_data.name)
		screen.set_faction(_faction_profile())
		_refresh_defense_hud()

func _purchase_station_turret(revision: int, source: OutpostScreen) -> void:
	if inspecting or presenting_outcome or transitioning or phase != Phase.DESTINATION or view_kind != "poi" \
			or selected_encounter != state.SERVICE_INDEX or not is_instance_valid(source) or source != outpost_screen:
		return
	if state.purchase_turret(revision):
		Sound.starfront(&"purchase", self, &"upgrade_acquired")
		show_outpost()

func _purchase_station_pulse(kind: String, revision: int, source: OutpostScreen) -> void:
	if inspecting or presenting_outcome or transitioning or phase != Phase.DESTINATION or view_kind != "poi" or selected_encounter != state.SERVICE_INDEX or not is_instance_valid(source) or source != outpost_screen:
		return
	if state.purchase_pulse(kind, revision):
		Sound.starfront(&"purchase", self, &"upgrade_acquired")
		show_outpost()


func _refresh_defense_hud() -> void:
	screen.set_defense_status(state)

# Read-only inspection reuses the existing encounter panels and does not focus
# or move the camera. A hold never commits a visit or encounter.
func _inspect_marker(index: int) -> void:
	if ion_targeting or not decoy_camera.is_empty(): return
	if not (state.is_defense() or state.is_warzone()) or inspecting or phase not in [Phase.OVERVIEW, Phase.TRAVELING]: return
	var evacuation: bool = state.is_defense() and index == State.Defense.Convoy.MARKER
	if evacuation and (state.defense.convoy == null or not state.defense.convoy.traveling()): return
	var fleet: Dictionary = {}
	if state.is_warzone() and star_map.markers.has(index) and star_map.markers[index].has_meta("warzone_ally"):
		fleet = state.warzone.fleet_at(star_map.markers[index].get_meta("warzone_ally"))
		if not state.warzone.active(fleet): return
	elif not evacuation and not state.can_visit(index):
		return
	if phase == Phase.TRAVELING:
		_sample_navigation_position()
		if phase != Phase.TRAVELING: return
		state.cancel_travel()
		star_map.apply_navigation_position(State.Defense.point(state.navigation.position))
	inspecting = true
	capture_hud.notice_label.hide()
	var backing: HoloFrame = screen.focus_backing.get_theme_stylebox("panel")
	inspection_backing_color = backing.bg_color
	backing.bg_color.a = 0.97
	star_map.inspection_active = true
	map_destination = index
	if evacuation:
		_clear("preview")
		view.add_child(_label(State.Defense.Convoy.LABEL, 22))
		for line in preload("res://scripts/ui/system_details.gd").evacuation_details(state):
			view.add_child(_label(line, 15))
		_button("Plot Rendezvous", _plot_convoy_rendezvous)
		return_button.show()
		return
	if not fleet.is_empty():
		_clear("preview")
		_add_fleet_readout(fleet, state.warzone)
		var hostile: Dictionary = state.warzone.fleet_at(fleet.engaged)
		if not hostile.is_empty() and state.warzone.active(hostile):
			var contact: int = state.warzone.encounter_for_fleet(hostile)
			view.add_child(_label("In range to assist" if state.can_engage(contact) else "Intercept the hostile fleet to assist", 15))
		else:
			view.add_child(_label("No hostile contact", 15))
	elif state.has_missile(index): _show_missile(index)
	elif state.encounter_at(index).kind == "battle": show_battle_preview(index)
	else: show_poi(index)
	# Read-only station/PoI visits must always have a discoverable exit.
	# Mandatory interceptions and the existing hostile-preview policy stay intact.
	return_button.visible = state.is_warzone() or (view_kind == "poi" and not state.has_missile(index))
	if return_button.visible: return_button.disabled = false
	screen._sync_map_rect()
	if not return_button.visible:
		view.add_child(_label("Click or tap outside to close.", 15))
	for option in screen.sidebar.find_children("*", "BaseButton", true, false):
		if option != return_button and not option.get_meta("inspection_action", false): option.disabled = true


func _plot_convoy_rendezvous() -> void:
	if state.defense.convoy == null or not state.defense.convoy.traveling(): return
	var origin := State.Defense.point(state.navigation.position)
	var meeting: Vector3 = state.defense.intercept_point(State.Defense.Convoy.MARKER, origin)
	_dismiss_inspection()
	if is_instance_valid(star_map): star_map.travel_to_position(meeting)

func _show_missile(index: int) -> void:
	if not state.has_missile(index): return
	map_destination = index
	selected_encounter = index
	_clear("poi")
	screen.present_missile(state, index, inspecting, _resolve_missile)
	Sound.starfront(&"contact", self, &"", 0.7)


func _resolve_missile(index: int, approach: String) -> void:
	if inspecting or strategic_overview.active or not state.has_missile(index) \
			or state.defense.missiles.pending != index: return
	var owner := state
	var map := star_map
	var missile: Dictionary = state.defense.missiles.active[index]
	# Sample the authoritative interception point before the committed action
	# removes the threat. Its map-only silhouette is not a strategic entity.
	var at: Vector3 = state.defense.missiles.position(missile, state.defense.home)
	var path: PackedVector3Array = state.defense.missiles.remaining_path(missile, state.defense.home)
	var target: Vector3 = path[1] if path.size() > 1 else state.defense.home
	var committed := await _run_strategic_action(func(present):
		if not state.resolve_missile(index, approach, present): return false
		if is_instance_valid(map):
			map.hold_missile_interception(index, at, target)
		return true)
	if not committed or not is_instance_valid(map) or owner != state or map != star_map:
		if is_instance_valid(map): map.cancel_missile_interception()
		return
	map_destination = -1
	show_system()
	# The timer (including deferred strategic time) and its continuation have
	# settled. Do not animate an impact after suspension or terminal loss.
	if not _application_suspended and not state.run_ended and view_kind == "system":
		map.finish_missile_interception()
	else:
		map.cancel_missile_interception()

var decoy_button: Button
var turret_button: Button
var disruption_button: Button
var ion_button: Button
var ion_targeting := false
var ion_range_preview: Node3D
var deployment_kind := "decoy"
var decoy_confirmation: CanvasLayer
var decoy_panel: PanelContainer
var decoy_status: Label
var decoy_place: Button
var decoy_camera := {}
var decoy_last_point := Vector3.INF

func _setup_decoy_controls() -> void:
	decoy_confirmation = preload("res://scripts/ui/strategic_inventory.gd").new()
	add_child(decoy_confirmation)
	decoy_confirmation.initiate.pressed.connect(_confirm_inventory_item)
	decoy_button = decoy_confirmation.add_item("DeployTacticalDecoy", "Tactical Decoy", Color("ff8c7b"))
	turret_button = decoy_confirmation.add_item("DeployKineticTurret", "Kinetic Turret", Color("64d7ad"))
	disruption_button = decoy_confirmation.add_item("FireDisruptionPulse", "Disruption Pulse", Color("c4a0ff"))
	ion_button = decoy_confirmation.add_item("FireIonPulse", "Ion Pulse", Color("7cd8ff"))
	decoy_button.pressed.connect(func(): _select_inventory_item("decoy"))
	turret_button.pressed.connect(func(): _select_inventory_item("turret"))
	disruption_button.pressed.connect(func(): _select_inventory_item(State.Pulses.DISRUPTION))
	ion_button.pressed.connect(func(): _select_inventory_item(State.Pulses.ION))
	screen.overview_hud.inventory_button.pressed.connect(_open_strategic_inventory)


func _open_strategic_inventory() -> void:
	if ion_targeting:
		_cancel_ion_targeting()
		_update_decoy_controls()
		return
	if state == null or not state.is_defense() or phase != Phase.OVERVIEW or view_kind != "system" \
		or inspecting or not decoy_camera.is_empty() or not _map_input_allowed(): return
	decoy_confirmation.set_item(decoy_button, state.decoys, state.can_place_decoy())
	decoy_confirmation.set_item(turret_button, state.turret_inventory, state.can_place_turret())
	decoy_confirmation.set_item(disruption_button, state.pulse_count(State.Pulses.DISRUPTION),
		state.pulse_locked_reason(State.Pulses.DISRUPTION).is_empty())
	decoy_confirmation.set_item(ion_button, state.pulse_count(State.Pulses.ION), state.pulse_available(State.Pulses.ION))
	decoy_confirmation.reset_selection()
	decoy_confirmation.present("Select an item to inspect its use.")
	star_map._end_pinch()


func _select_inventory_item(kind: String) -> void:
	if not decoy_confirmation.shade.visible: return
	deployment_kind = kind
	match kind:
		"decoy":
			decoy_confirmation.select_item(decoy_button, "Redirect nearby enemy ships toward a location of your choice.", "Deploy")
		"turret":
			decoy_confirmation.select_item(turret_button, "Deploy a defensive turret at any clear location inside the navigation bounds.", "Deploy")
		State.Pulses.DISRUPTION:
			decoy_confirmation.select_item(disruption_button, "Slow hostile ship travel by 40% for 12 strategic seconds.", "Fire Pulse")
		State.Pulses.ION:
			decoy_confirmation.select_item(ion_button, "Select a moving hostile ship within range to stop it for 10 strategic seconds.", "Select Target")


func _confirm_inventory_item() -> void:
	if not decoy_confirmation.shade.visible or decoy_confirmation.initiate.disabled: return
	_begin_decoy_placement()


func _decoy_available() -> bool:
	return state != null and phase == Phase.OVERVIEW and view_kind == "system" and not inspecting \
		and is_instance_valid(star_map) and star_map.has_method("decoy_point") \
		and state.navigation.position.size() == 3 and state.can_place_decoy() and _map_input_allowed()

func _turret_available() -> bool:
	return state != null and phase == Phase.OVERVIEW and view_kind == "system" and not inspecting \
		and is_instance_valid(star_map) and star_map.has_method("decoy_point") \
		and state.navigation.position.size() == 3 and state.can_place_turret() and _map_input_allowed()

func _pulse_map_available(kind: String) -> bool:
	return state != null and phase == Phase.OVERVIEW and view_kind == "system" and not inspecting and is_instance_valid(star_map) and state.pulse_available(kind) and _map_input_allowed()

func _begin_ion_targeting() -> void:
	if not _pulse_map_available(State.Pulses.ION): return
	ion_targeting = true
	star_map._select_destination(-1)
	ion_range_preview = star_map.DecoyVisual.new()
	ion_range_preview.tint = Color("7cd8ff")
	ion_range_preview.position = State.Defense.point(state.navigation.position)
	ion_range_preview.configure(State.Pulses.ION_RANGE, true)
	star_map.visual_root.add_child(ion_range_preview)
	capture_hud.dismiss("Select hostile ship within the Ion Pulse range", "compact")
	_update_decoy_controls()

func _cancel_ion_targeting() -> void:
	ion_targeting = false
	if is_instance_valid(ion_range_preview):
		ion_range_preview.hide()
		ion_range_preview.queue_free()
	ion_range_preview = null

func _authorize_map_destination(index: int) -> bool:
	if not ion_targeting: return state.can_visit(index) and tutorial.permits_travel(index)
	var reason: String = state.pulse_locked_reason(State.Pulses.ION, index)
	if not reason.is_empty():
		capture_hud.dismiss(reason, "warning")
		return false
	_fire_map_pulse(State.Pulses.ION, index)
	return false # Targeting never begins a navigation leg.

func _fire_map_pulse(kind: String, index: int = -1) -> void:
	if not _pulse_map_available(kind): return
	var reason: String = state.pulse_locked_reason(kind, index)
	if not reason.is_empty():
		capture_hud.dismiss(reason, "warning")
		return
	var origin := State.Defense.point(state.navigation.position)
	var target: Vector3 = origin if index < 0 else state.defense.unit_for(index).position
	if not state.fire_pulse(kind, index): return
	_cancel_ion_targeting()
	star_map.sync_defense(state.defense_map_view())
	star_map.flash_strategic_pulse(origin, target, kind == State.Pulses.ION)
	Sound.starfront(&"ion_pulse" if kind == State.Pulses.ION else &"disruption_pulse", self, &"upgrade_acquired")
	capture_hud.dismiss("Disruption active · 12s" if index < 0 else "Hostile immobilized · 10s", "compact")
	_refresh_defense_hud()
	_update_decoy_controls()


func _deployment_available() -> bool:
	return _turret_available() if deployment_kind == "turret" else _decoy_available()

func _begin_decoy_placement() -> void:
	decoy_confirmation.dismiss()
	if deployment_kind == State.Pulses.DISRUPTION:
		_fire_map_pulse(deployment_kind)
		return
	if deployment_kind == State.Pulses.ION:
		_begin_ion_targeting()
		return
	if not _deployment_available(): return
	var camera = star_map.camera
	decoy_camera = {"transform": camera.transform, "pan": camera.pan_offset,
		"zoom": camera.zoom_scale, "target": camera.zoom_target}
	camera.cancel()
	var player := State.Defense.point(state.navigation.position)
	var offset: Vector3 = camera.position - star_map.decoy_point()
	var target := player.move_toward(Vector3.ZERO, 5.0)
	camera.pan_offset = Vector2(target.x, target.z) - Vector2(star_map.settings.overview_target.x, star_map.settings.overview_target.z)
	camera.position = target + offset
	star_map._end_pinch()
	star_map._select_destination(-1)
	star_map.decoy_preview = star_map.DecoyVisual.new()
	var turret: bool = deployment_kind == "turret"
	var radius: float = state.defense.tuning.turret_radius if turret else state.defense.tuning.decoy_attraction_radius
	if turret: star_map.decoy_preview.tint = Color("64d7ad")
	star_map.decoy_preview.configure(radius, true)
	if turret:
		star_map.decoy_preview.name = "TurretPreview"
		star_map.decoy_preview.add_child(preload("res://scripts/presentation/star_system/turret_presentation.gd")._model())
	star_map.visual_root.add_child(star_map.decoy_preview)
	decoy_panel = PanelContainer.new()
	decoy_panel.z_index = 25
	star_map.add_child(decoy_panel)
	star_map.decoy_controls = decoy_panel
	var column := VBoxContainer.new()
	decoy_panel.add_child(column)
	decoy_status = _label("", 16)
	column.add_child(decoy_status)
	var actions := HBoxContainer.new()
	column.add_child(actions)
	var cancel := Button.new()
	cancel.text = "Cancel"
	decoy_place = Button.new()
	decoy_place.text = "Place Turret" if deployment_kind == "turret" else "Place Decoy"
	for button in [cancel, decoy_place]:
		button.custom_minimum_size = Vector2(110, 48)
		actions.add_child(button)
	cancel.pressed.connect(func(): _cancel_decoy())
	decoy_place.pressed.connect(_place_decoy)
	decoy_last_point = Vector3.INF
	_update_decoy_controls()

func _update_decoy_controls() -> void:
	if not is_instance_valid(decoy_button) or not is_instance_valid(turret_button): return
	if not decoy_camera.is_empty() and not _deployment_available():
		_cancel_decoy()
	if ion_targeting and not _pulse_map_available(State.Pulses.ION): _cancel_ion_targeting()
	# The persistent command dock owns the launcher whenever it is mounted.
	# Travel or read-only focus disables inventory actions rather than moving
	# the remaining dock controls. The HUD still hides its unmounted layout.
	var show_inventory: bool = state != null and state.is_defense() and not state.run_ended and phase != Phase.EXITED
	var can_open_inventory: bool = show_inventory and phase == Phase.OVERVIEW and view_kind == "system" and not inspecting
	var count := 0
	if show_inventory:
		count = state.decoys + state.turret_inventory + state.pulse_count(State.Pulses.DISRUPTION) + state.pulse_count(State.Pulses.ION)
	screen.overview_hud.set_inventory_access(show_inventory,
		ion_targeting or (can_open_inventory and decoy_camera.is_empty() and _map_input_allowed()), count, ion_targeting)
	if decoy_camera.is_empty() or not is_instance_valid(star_map.decoy_preview): return
	var bottom: float = star_map.size.y - 18.0
	for region: Rect2 in star_map.hud_regions:
		if region.get_center().y > star_map.global_position.y + star_map.size.y * 0.5:
			bottom = minf(bottom, region.position.y - star_map.global_position.y - 12.0)
	decoy_panel.position = Vector2((star_map.size.x - decoy_panel.size.x) * 0.5, bottom - decoy_panel.size.y)
	var at: Vector3 = star_map.decoy_point()
	if at.is_equal_approx(decoy_last_point): return
	decoy_last_point = at
	var turret: bool = deployment_kind == "turret"
	var reason: String = state.turret_placement(at) if turret else state.decoy_placement(at)
	var radius: float = state.defense.tuning.turret_radius if turret else state.defense.tuning.decoy_attraction_radius
	var positions: Array[Vector3] = []
	if reason.is_empty():
		if turret:
			for unit in state.defense.units:
				if unit.status == "active" and unit.position.distance_to(at) <= radius:
					positions.append(unit.position)
		else:
			for index in state.defense.decoy_targets(at, radius):
				positions.append(state.defense.unit_for(index).position)
	decoy_place.disabled = not reason.is_empty()
	decoy_status.text = reason
	if reason.is_empty():
		match positions.size():
			0: decoy_status.text = "No enemies in range"
			1: decoy_status.text = "1 enemy in range"
			_: decoy_status.text = "%d enemies in range" % positions.size()
	star_map.decoy_preview.position = at
	star_map.decoy_preview.draw(radius, State.Defense.point(state.navigation.position),
		0.0 if turret else state.defense.tuning.decoy_deploy_range, positions, reason.is_empty())

func _place_decoy() -> void:
	if decoy_camera.is_empty() or not _map_input_allowed(): return
	var at: Vector3 = star_map.decoy_point()
	var placed: bool = state.place_turret(at) if deployment_kind == "turret" else state.deploy_decoy(at)
	if not placed: return
	Sound.starfront(&"turret_deploy" if deployment_kind == "turret" else &"decoy_deploy", self)
	_cancel_decoy(false)
	star_map.sync_defense(state.defense_map_view())
	_refresh_defense_hud()

func _cancel_decoy(restore_camera: bool = true) -> void:
	_cancel_ion_targeting()
	if is_instance_valid(decoy_confirmation) and decoy_confirmation.shade.visible: decoy_confirmation.dismiss()
	if decoy_camera.is_empty(): return
	if is_instance_valid(star_map):
		var camera = star_map.camera
		if restore_camera:
			camera.cancel()
			camera.transform = decoy_camera.transform
			camera.pan_offset = decoy_camera.pan
			camera.zoom_scale = decoy_camera.zoom
			camera.zoom_target = decoy_camera.target
		if is_instance_valid(star_map.decoy_preview):
			star_map.decoy_preview.hide()
			star_map.decoy_preview.queue_free()
		star_map.decoy_preview = null
		star_map.decoy_controls = null
		star_map._end_pinch()
	if is_instance_valid(decoy_panel):
		decoy_panel.hide()
		decoy_panel.queue_free()
	decoy_camera.clear()
	deployment_kind = "decoy"

# A Control may stop receiving touch-up when strategic-time mode changes the
# map's input state while pressed. Capture matching releases before GUI dispatch.
func _input(event: InputEvent) -> void:
	if not _wait_hold_active: return
	if event is InputEventScreenTouch and not event.pressed:
		var touch_index: int = screen.overview_hud.wait_touch_index if is_instance_valid(screen) else -1
		if touch_index < 0 or event.index == touch_index:
			_end_hold_wait()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_end_hold_wait()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or phase == Phase.EXITED or state == null:
		return
	get_viewport().set_input_as_handled()
	if phase == Phase.INTRO and opening_arrival_duration > 0.0:
		_cancel_presentation()
		opening_arrival_duration = 0.0
		phase = Phase.OVERVIEW
		return
	if engagement.active():
		if not transitioning: engagement.withdraw(self)
		return
	if strategic_overview.active or transitioning or playtest_milestone.shade.visible: return
	if _wait_hold_active:
		_end_hold_wait()
	elif _capture_hold >= 0:
		_stop_capture_hold("Hold cancelled")
	elif warzone_victory_banner.active:
		warzone_victory_banner.finish()
	elif inspecting:
		_dismiss_inspection()
	elif ion_targeting or not decoy_camera.is_empty() or decoy_confirmation.shade.visible:
		_cancel_decoy()
	elif phase == Phase.DESTINATION and state.pending_choice.is_empty():
		show_system()
	elif is_instance_valid(battle):
		battle.settings_button.pressed.emit()
	elif phase in [Phase.OVERVIEW, Phase.TRAVELING] or (phase == Phase.REWARD and screen.poi_reward_mode):
		settings_button.menu.present()


func _unhandled_key_input(event: InputEvent) -> void:
	if decoy_camera.is_empty() or not _map_input_allowed(): return
	if event.is_action_pressed("ui_cancel"):
		_cancel_decoy()
		get_viewport().set_input_as_handled()
		return
	var direction := Vector2(
		int(event.is_action_pressed("ui_right")) - int(event.is_action_pressed("ui_left")),
		int(event.is_action_pressed("ui_down")) - int(event.is_action_pressed("ui_up")))
	if direction == Vector2.ZERO: return
	var center: Vector2 = star_map.size * 0.5
	star_map.camera.pan_screen(center, center - direction * 40.0)
	get_viewport().set_input_as_handled()

# A destination exit never confirms an approach, purchase or capture.
func _can_leave_poi(allow_focus_transition: bool = false) -> bool:
	return state != null and not inspecting and phase == Phase.DESTINATION and view_kind == "poi" \
		and not presenting_outcome and state.pending_choice.is_empty() \
		and return_button.is_visible_in_tree() and not return_button.disabled \
		and _map_input_allowed(false, allow_focus_transition)


func _leave_poi() -> void:
	# The explicit action can cancel the entrance fade. Outside-map gestures
	# still require settled focus and all modal/mandatory-choice guards.
	if not _can_leave_poi(true): return
	if is_instance_valid(star_map) and _uses_3d_map(): star_map.consume_gesture()
	show_system()


func _dismiss_inspection() -> void:
	if not inspecting: return
	inspecting = false
	var backing: HoloFrame = screen.focus_backing.get_theme_stylebox("panel")
	backing.bg_color = inspection_backing_color
	if is_instance_valid(star_map):
		star_map.consume_gesture()
		star_map.inspection_active = false
	map_destination = -1
	phase = Phase.OVERVIEW
	show_system()
	if is_instance_valid(star_map) and view_kind == "system":
		screen._cancel_focus_motion()
		star_map.camera.overview(star_map.settings, true)


func _faction_profile() -> Resource:
	if not (state.is_defense() or state.is_warzone()) or state.faction_id.is_empty(): return null
	return preload("res://scripts/expedition/faction_catalog.gd").find(state.rules, state.faction_id)

func _show_system_details() -> void:
	if state == null: return
	var optional_focus: bool = state.is_defense() and phase == Phase.DESTINATION and view_kind == "poi" and not inspecting
	if (phase not in [Phase.OVERVIEW, Phase.TRAVELING] and not optional_focus) or not _map_input_allowed(): return
	if state.is_defense():
		screen.present_system_details(state)
	elif state.is_warzone():
		screen.system_details_overlay.show_text(preload("res://scripts/ui/system_details.gd").warzone_text(state))
