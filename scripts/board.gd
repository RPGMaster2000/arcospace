extends Control

const BattleSound = preload("res://scripts/audio/sfx.gd")

const BuildProfile = preload("res://scripts/build_profile.gd")

# Combat renderers share the frozen entry configuration; no independent phenomenon roll.
var battle_environment: Dictionary:
	get: return battle_setup.environment if battle_setup != null else {}

# RESPONSIBILITY: Coordinate both hands, turns, effects and board display.
# DOES NOT: Choose AI moves, implement card effects or render HUD controls.

# EXTEND: _resolve_card commits state; BattleEffects owns VFX, BattleHUD owns UI, MatchRules owns wins.
signal action_finished(side: String, discarded: bool)
signal expedition_continue
signal expedition_develop
signal expedition_restart
signal expedition_exit
signal developer_one_hit_kill_changed(enabled: bool)
signal battle_progress_committed
signal command_resolved(events: Array[Dictionary])
signal turn_effects_resolved(events: Array[Dictionary])
const CommandEvents = preload("res://scripts/combat/combat_presentation_events.gd")
const CommandDirector = preload("res://scripts/presentation/command_presentation_director.gd")
var command_director: CommandDirector
# Starfront authorization can establish the battle track before the HUD wakes.
var opening_music_prepared := false
var _command_exchange := 0
const BattleResult = preload("res://scripts/combat/battle_result.gd")
const BattleSetup = preload("res://scripts/combat/battle_setup.gd")
const BattleEnvironment = preload("res://scripts/expedition/battle_environment.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const BattleAdapter = preload("res://scripts/combat/battle_adapter.gd")
var battle_setup: BattleSetup
var expedition: Resource
var expedition_encounter: int = -1
var developer_one_hit_kill := false
## TUNE: Static Power Allocation weight; copied into the player hand at battle start.
@export var allocation_settings: Resource = preload("res://resources/power_allocation.tres")
var settings_button: Button
var allocation_button: Button
var allocation_popup: CanvasLayer

const PendingHullDamage = preload("res://scripts/combat/pending_hull_damage.gd")
var damage_timeline: PendingHullDamage
const BattleHUD = preload("res://scripts/ui/battle_hud.gd")
var hud: BattleHUD
const BattleCardFocus = preload("res://scripts/ui/battle_card_focus.gd")
const GuidedBattle = preload("res://scripts/tutorial/guided_battle.gd")
const CardPreferences = preload("res://scripts/ui/menu_preferences.gd")
const CombatWeapons = preload("res://resources/presentation/combat_weapons.tres")
const CombatWeaponStyle = preload("res://scripts/effects/weapon_style.gd")
const WeaponFactions = preload("res://scripts/expedition/faction_doctrines.gd")
var card_focus: BattleCardFocus
var _ui_turn_ready := false

const Ships = preload("res://scripts/ships/ship_library.gd")
const ResultPresentation = preload("res://scripts/ui/encounter_presentation.gd")
var player_ship_data: Resource
var enemy_ship_data: Resource

const ShipCombatState = preload("res://scripts/combat/ship_combat_state.gd")
var _player_state = ShipCombatState.new()
var _enemy_state = ShipCombatState.new()

const MatchRules = preload("res://scripts/match_rules.gd")
const Execution = preload("res://scripts/combat/combat_execution.gd")
# Assign the six editable scene card buttons in the Inspector.
@export var card_slots: Array[NodePath] = [
	NodePath("ShieldPlatingCard"),
	NodePath("SynthesizerUpgradeCard"),
	NodePath("LaserBurstCard"),
	NodePath("EnergyCellCard"),
	NodePath("QuartersUpgradeCard"),
	NodePath("TorpedoSalvoCard")
]
## TUNE: Full affected-ship turns available to recover production after activation.
@export_range(1, 20, 1) var systems_failure_turns: int = 3
const SystemsFailure = preload("res://scripts/combat/systems_failure.gd")
var systems_failure = SystemsFailure.new()
var result_cause: String = ""
## TUNE in Board3D Inspector: permanent capacity for each ship; excess is temporary plating.
@export_range(1, 1000, 1) var player_hull_capacity: int = 30:
	get: return _player_state.hull_capacity
	set(value): _player_state.hull_capacity = value
@export_range(1, 1000, 1) var enemy_hull_capacity: int = 30:
	get: return _enemy_state.hull_capacity
	set(value): _enemy_state.hull_capacity = value
const ProgressionActions = preload("res://scripts/combat/progression_actions.gd")
var progression_actions := ProgressionActions.new()
const ProgressionCheckpoint = preload("res://scripts/combat/progression_checkpoint.gd")
var resume_combat: Dictionary = {}
var settled_combat: Dictionary = {}
var overdrive_triggered := false
const ResourceOverdrive = preload("res://scripts/combat/resource_overdrive.gd")
var major_overdrive = ResourceOverdrive.new()
var overdrive_button: MenuButton
var overdrive_choices: Array[Dictionary] = []
var beam_notice: Label
var current_actor: String = "player"
var turn_number: int = 1
var last_turret_round: int = 0
var winner: String = ""
var escaped_by_ftl: bool = false
# A continuation carries only hull; setup resources/production and shields reset normally.
var continuation_hull: int = -1
var encounter_number: int = 1
var next_modifier: int = -1
var salvage: int = 0
var salvage_rewards: Dictionary = {}
var earned_skill_points := 0
var earned_card_upgrades := 0
var expedition_result_committed := false
var strategic_summary := ""
var battles_won: int = 0
var result_recorded: bool = false
var result_salvage_gained: int = 0
# Leaving an unfinished battle preserves its entry checkpoint, including during VFX cleanup.
var checkpoint_exit: bool = false
var _trap_refill: Dictionary = {}
var _trap_shield_preview: Dictionary = {}
# Presentation-only latch: reward recording can precede the visible result.
var result_music_started: bool = false
var earned_tactical: bool = false
var earned_strategic: bool = false
var awarded_resource_bonus: int = 0
var awarded_shield_bonus: int = 0
var result_hull: int = 0
## TUNE: Salvage per destroyed enemy.
const DESTRUCTION_SALVAGE: int = 10
var starting_player_hull: int = 0
var player_hull_damage_taken: int = 0
# Pending rewards belong only to this encounter, never permanent setup values.
var pending_resource_bonus: int = 0
var pending_shield_bonus: int = 0
## TUNE: Next-battle rewards for tactical and strategic victories.
const TACTICAL_RESOURCES: int = preload("res://scripts/combat/battle_result.gd").TACTICAL_RESOURCES
const STRATEGIC_SHIELDS: int = preload("res://scripts/combat/battle_result.gd").STRATEGIC_SHIELDS
# Settings are assigned before adding the board to the scene tree.
var setup_settings: Dictionary = {}
@onready var modifier = $CombatModifier
var extra_action_requested: bool = false
# Card replacement is delayed until its owner begins the next turn.
const Tactics = preload("res://scripts/combat/hand_tactics.gd")
const InfoOverlay = preload("res://scripts/ui/info_overlay.gd")
var tactic_picker: CanvasLayer
var pending_card_draws: Dictionary = {"player": [], "enemy": []}
const InterfaceMotion = preload("res://scripts/ui/battle_interface_motion.gd")
var interface_motion: InterfaceMotion
var resolving_card: bool = false
@onready var ftl = $FTLDrive
@onready var hand = $CardHand
@onready var enemy_hand = $EnemyHand
@onready var enemy_ai = $EnemyAI
@onready var battle_effects = $BattleEffects
@onready var enemy_timer: Timer = $EnemyThinkTimer

#PLAYER
## TUNE: Starting hull for the player. Edit the board node in the Inspector if it has a saved override.
@export var player_hull: int = 30:
	get: return _player_state.hull
	set(value): _player_state.hull = value
## TUNE: Starting shields for the player. Edit the board node in the Inspector if it has a saved override.
@export var player_shields: int = 10:
	get: return _player_state.shields
	set(value): _player_state.shields = value

## TUNE: Starting materials for the player. Edit the board node in the Inspector if it has a saved override.
@export var player_materials: int = 16:
	get: return _player_state.materials
	set(value): _player_state.materials = value
## TUNE: Starting energy for the player. Edit the board node in the Inspector if it has a saved override.
@export var player_energy: int = 16:
	get: return _player_state.energy
	set(value): _player_state.energy = value
## TUNE: Starting crew for the player. Edit the board node in the Inspector if it has a saved override.
@export var player_crew: int = 16:
	get: return _player_state.crew
	set(value): _player_state.crew = value

## TUNE: Starting materials gained each player turn. Edit the board node in the Inspector if it has a saved override.
@export var player_synthesizer: int = 2:
	get: return _player_state.synthesizer
	set(value): _player_state.synthesizer = value
## TUNE: Starting energy gained each player turn. Edit the board node in the Inspector if it has a saved override.
@export var player_reactor: int = 2:
	get: return _player_state.reactor
	set(value): _player_state.reactor = value
## TUNE: Starting crew gained each player turn. Edit the board node in the Inspector if it has a saved override.
@export var player_quarters: int = 2:
	get: return _player_state.quarters
	set(value): _player_state.quarters = value

# ENEMY
## TUNE: Starting hull for the enemy. Edit the board node in the Inspector if it has a saved override.
@export var enemy_hull: int = 30:
	get: return _enemy_state.hull
	set(value): _enemy_state.hull = value
## TUNE: Starting shields for the enemy. Edit the board node in the Inspector if it has a saved override.
@export var enemy_shields: int = 10:
	get: return _enemy_state.shields
	set(value): _enemy_state.shields = value

## TUNE: Starting materials for the enemy. Edit the board node in the Inspector if it has a saved override.
@export var enemy_materials: int = 16:
	get: return _enemy_state.materials
	set(value): _enemy_state.materials = value
## TUNE: Starting energy for the enemy. Edit the board node in the Inspector if it has a saved override.
@export var enemy_energy: int = 16:
	get: return _enemy_state.energy
	set(value): _enemy_state.energy = value
## TUNE: Starting crew for the enemy. Edit the board node in the Inspector if it has a saved override.
@export var enemy_crew: int = 16:
	get: return _enemy_state.crew
	set(value): _enemy_state.crew = value

## TUNE: Starting materials gained each enemy turn. Edit the board node in the Inspector if it has a saved override.
@export var enemy_synthesizer: int = 2:
	get: return _enemy_state.synthesizer
	set(value): _enemy_state.synthesizer = value
## TUNE: Starting energy gained each enemy turn. Edit the board node in the Inspector if it has a saved override.
@export var enemy_reactor: int = 2:
	get: return _enemy_state.reactor
	set(value): _enemy_state.reactor = value
## TUNE: Starting crew gained each enemy turn. Edit the board node in the Inspector if it has a saved override.
@export var enemy_quarters: int = 2:
	get: return _enemy_state.quarters
	set(value): _enemy_state.quarters = value

@onready var player_hull_label: Label = $PlayerHullLabel
@onready var player_shields_label: Label = $PlayerShieldsLabel
@onready var enemy_hull_label: Label = $EnemyHullLabel
@onready var enemy_shields_label: Label = $EnemyShieldsLabel

@onready var player_materials_label = $PlayerResource1/materials
@onready var player_synthesizer_label = $PlayerResource1/synthesizer

@onready var player_energy_label: Label = $PlayerResource2/energy
@onready var player_reactor_label: Label = $PlayerResource2/reactor
@onready var player_crew_label: Label = $PlayerResource3/crew
@onready var player_quarters_label: Label = $PlayerResource3/quarters
@onready var enemy_materials_label: Label = $EnemyResource1/materials
@onready var enemy_synthesizer_label: Label = $EnemyResource1/synthesizer
@onready var enemy_energy_label: Label = $EnemyResource2/energy
@onready var enemy_reactor_label: Label = $EnemyResource2/reactor
@onready var enemy_crew_label: Label = $EnemyResource3/crew
@onready var enemy_quarters_label: Label = $EnemyResource3/quarters

var mode_rule_origin: Vector2
var hand_rule_origin: Vector2

#region Initialization


func _enter_tree() -> void:
	# Ship selection persists in setup settings. Enemy is rolled anew per board instance.
	if setup_settings.has("player_ship"):
		player_ship_data = Ships.PLAYERS[clampi(
			int(setup_settings.player_ship), 0, Ships.PLAYERS.size() - 1
		)]
		if setup_settings.has("player_data"):
			player_ship_data = setup_settings.player_data
		var generator = RandomNumberGenerator.new()
		generator.randomize()
		enemy_ship_data = Ships.ENEMIES[generator.randi_range(0, Ships.ENEMIES.size() - 1)]
		if setup_settings.has("enemy_ship"):
			enemy_ship_data = Ships.ENEMIES[clampi(
				int(setup_settings.enemy_ship), 0, Ships.ENEMIES.size() - 1
			)]
		if setup_settings.has("enemy_data"):
			enemy_ship_data = setup_settings.enemy_data


func _apply_ship(side: String, data: Resource) -> void:
	if data == null:
		return
	(_player_state if side == "player" else _enemy_state).configure_profile(data)


# Initialize ship stats and expedition overrides before dealing hands and starting turn income.
func _ready() -> void:
	set_meta(&"space_audio_board", true)
	command_director = CommandDirector.new()
	command_director.name = "CommandPresentationDirector"
	add_child(command_director)
	if not opening_music_prepared:
		var boss: bool = expedition != null and expedition.is_defense() and expedition.defense.unit_for(expedition_encounter).get("mothership", false)
		get_node("/root/Music").play_battle(0.36, "mothership" if boss else "space")
	settings_button = preload("res://scripts/ui/battle_menu.gd").new()
	if expedition != null and not expedition.developer_test.is_empty():
		settings_button.developer_one_hit_kill_available = true
		settings_button.developer_one_hit_kill_enabled = developer_one_hit_kill
		settings_button.developer_one_hit_kill_changed.connect(func(enabled: bool):
			developer_one_hit_kill = enabled
			developer_one_hit_kill_changed.emit(enabled))
	settings_button.z_index = 110  # Keep settings accessible above the result screen's shade.
	add_child(settings_button)
	settings_button.main_menu_requested.connect(_return_to_setup)
	$MatchResult/Panel/Details.add_theme_font_override("font", ResultPresentation.UI_FONT)
	$MatchResult/Panel/Rewards.add_theme_font_override("font", ResultPresentation.UI_FONT)
	_apply_ship("player", player_ship_data)
	_apply_ship("enemy", enemy_ship_data)
	for side in ["player", "enemy"]:
		for key in MatchRules.RESOURCES + MatchRules.PRODUCTION:
			var setting: String = side + "_" + key
			if setup_settings.has(setting):
				set(setting, int(setup_settings[setting]))
	if continuation_hull >= 0:
		player_hull = mini(continuation_hull, player_hull_capacity)
	starting_player_hull = player_hull
	for key in MatchRules.RESOURCES:
		set("player_" + key, get("player_" + key) + pending_resource_bonus)
	player_shields += pending_shield_bonus
	$MatchResult/Panel/Continue.pressed.connect(_continue_encounter)
	$MatchResult.develop_requested.connect(func():
		if expedition != null and result_recorded and not resolving_card and not battle_effects.busy and not _presentation_locked():
			expedition_develop.emit())
	ftl.charge_target = (
		player_ship_data.ftl_turns
		if player_ship_data != null
		else maxi(1, int(setup_settings.get("ftl_turns", ftl.FULL_CHARGE)))
	)
	ftl.failure_multiplier = (
		1.0 - player_ship_data.ftl_resistance if player_ship_data != null else 1.0
	)
	if (
		player_ship_data != null
		and hand.card_pool.is_empty()
		and not player_ship_data.starting_cards.is_empty()
	):
		hand.card_pool.assign(player_ship_data.starting_cards)
	if player_ship_data != null:
		hand.signature_card = player_ship_data.signature_card
	if enemy_ship_data != null:
		if not enemy_ship_data.starting_cards.is_empty():
			enemy_hand.card_pool.assign(enemy_ship_data.starting_cards)
		enemy_hand.family_weights = enemy_ship_data.card_family_weights
		enemy_hand.effect_weights = enemy_ship_data.card_effect_weights
		enemy_ai.tactical_weights = enemy_ship_data.tactical_weights
		enemy_ai.tactical_variation = enemy_ship_data.tactical_variation
		enemy_ai.planning_proficiency = enemy_ship_data.enemy_planning
		enemy_ai.hull_capacity = enemy_ship_data.hull_capacity
	if expedition != null:
		if battle_setup == null:
			battle_setup = expedition.prepare_battle(expedition_encounter, enemy_ship_data)
		BattleAdapter.apply_setup(self, battle_setup)
		expedition.deck_changed.connect(_sync_expedition_hand)
		starting_player_hull = player_hull
	if expedition == null and enemy_ship_data != null and enemy_ship_data.resource_path.begins_with("res://ships/enemy/"):
		var library = preload("res://scripts/cards/card_library.gd")
		enemy_hand.card_pool = library.enemy_trap_pool(enemy_hand.card_pool if not enemy_hand.card_pool.is_empty() else library.BASE_CARDS, enemy_ship_data)
	if Persistent.uses_history(hand.card_pool) or Persistent.uses_history(enemy_hand.card_pool):
		_player_state.combat_history = Persistent.history()
		_enemy_state.combat_history = Persistent.history()
	modifier.configure(int(setup_settings.get("modifier", 0)), battle_setup.battle_seed if battle_setup != null else -1)
	if expedition != null and expedition.system_number < 3:
		enemy_hand.tier_three_chance = 0.0
	if battle_setup != null and battle_setup.battle_seed >= 0:
		hand.rng.seed = battle_setup.battle_seed ^ 101
		enemy_hand.rng.seed = battle_setup.battle_seed ^ 103
		enemy_ai.rng.seed = battle_setup.battle_seed ^ 107
		ftl.rng.seed = battle_setup.battle_seed ^ 109
	for active_hand in [hand, enemy_hand]:
		active_hand.drop_multiplier = (
			modifier.TEMPORAL_DROP_MULTIPLIER if modifier.kind == 5 or BattleEnvironment.temporal_draw(battle_environment) else 1.0
		)
	_setup_allocation()
	$MatchResult/Panel/Configure.pressed.connect(_return_to_setup)
	damage_timeline = PendingHullDamage.new()
	add_child(damage_timeline)
	var failure_display = preload("res://scripts/ui/systems_failure_display.gd").new()
	failure_display.name = "SystemsFailureDisplay"
	add_child(failure_display)
	hud = BattleHUD.new(self)
	interface_motion = InterfaceMotion.new()
	interface_motion.name = "BattleInterfaceMotion"
	add_child(interface_motion)
	interface_motion.configure(hud)
	interface_motion.boot_finished.connect(_settle_hud_boot)
	interface_motion.skip_requested.connect(interface_motion.finish_boot)
	mode_rule_origin = $ModeRule.position
	hand_rule_origin = $HandRule.position
	resized.connect(_fit_board_lines)
	_fit_board_lines()
	$FTLPanel/WarpButton.pressed.connect(_warp_out)
	for active_hand in [hand, enemy_hand]:
		active_hand.current_round = turn_number
	hand.occupied_trap_slot = func(): return _player_state.armed_trap.get("slot", -1)
	enemy_hand.occupied_trap_slot = func(): return _enemy_state.armed_trap.get("slot", -1)
	if resume_combat.is_empty():
		if battle_setup != null and battle_setup.guided:
			hand.cards.assign(GuidedBattle.PLAYER_HAND)
			enemy_hand.cards.assign(GuidedBattle.ENEMY_HAND)
		else:
			hand.deal_player_opening()
			enemy_hand.deal(card_slots.size())
	if battle_setup != null and battle_setup.guided:
		hand.guided_refill = func(slot: int): return GuidedBattle.player_refill(self, slot)
	for slot in range(card_slots.size()):
		var button: Button = get_node(card_slots[slot])
		button.pressed.connect(_hand_pressed.bind(slot, false))
		button.discard_requested.connect(_hand_pressed.bind(slot, true))
		button.hold_input.ready_to_inspect = card_input_ready
		button.hold_input.tactical_hold = _tactical_hold.bind(slot)
	# TUNE in the scene: EnemyThinkTimer > Wait Time sets the AI pause in seconds.
	enemy_timer.timeout.connect(_on_enemy_timeout)
	if expedition != null:
		progression_actions.rng.seed = battle_setup.battle_seed ^ 0x42524159
		if expedition.uses_skill_grid():
			major_overdrive.linked_resource = expedition.boons.overdrive_link()
		_setup_progression_actions()
	card_focus = BattleCardFocus.new()
	add_child(card_focus)
	card_focus.setup(self)
	settings_button.focus_demo_requested.connect(card_focus.demo)
	CardPreferences.events.card_interaction_changed.connect(func(_value: int):
		card_focus.focus.dismiss(false)
		refresh_display())
	if not resume_combat.is_empty():
		ProgressionCheckpoint.restore(self, resume_combat)
		settled_combat = resume_combat.duplicate(true)
		overdrive_triggered = progression_actions.overdrive_used
		if progression_actions.beam == ProgressionActions.Beam.CHARGING:
			_show_beam_notice("BEAM CHARGING · 25 damage next enemy turn")
		elif progression_actions.beam == ProgressionActions.Beam.DISRUPTED:
			_show_beam_notice("BEAM DISRUPTED · Enemy will skip its next turn")
		_ui_turn_ready = major_overdrive.charging < 0
		refresh_display()
		if major_overdrive.charging >= 0:
			resolving_card = true
			_complete_overdrive_turn.call_deferred()
	else:
		_begin_battle_presentation()


# The first authoritative turn still starts after the entrance presentation.
func _begin_battle_presentation() -> void:
	_start_hud_boot()
	if interface_motion.booting:
		await interface_motion.boot_finished
	if is_inside_tree() and not is_queued_for_deletion() and not checkpoint_exit:
		_begin_turn("player")


func _start_hud_boot() -> void:
	if interface_motion.boot_started or not InterfaceMotion.allowed(): return
	refresh_display()
	interface_motion.begin(hud, _display_snapshot(), $CardMotion.settings.enabled)
	hud.set_panels_locked(true, true)
	hud.tactical.dismiss(true)
	allocation_button.disabled = true


func _settle_hud_boot() -> void:
	if is_queued_for_deletion(): return
	hud.finish_boot()
	allocation_button.disabled = false
	refresh_display()


func _presentation_locked() -> bool:
	return (is_instance_valid(interface_motion) and interface_motion.booting
		or is_instance_valid(tactic_picker) and tactic_picker.shade.visible)

func _card_resolution_presented(_side: String, _damage: int, _discard: bool) -> void:
	pass

func _committed_damage_presented() -> void:
	pass

func _prepare_beam_presentation(_side: String, _card: Resource, _exchange: Dictionary = {}) -> float:
	return 0.0

func _beam_reached_target() -> void:
	pass

func _wait_action_presentation() -> void:
	pass

#endregion

#region Battle state


func ship_snapshot(side: String) -> Dictionary:
	return (_player_state if side == "player" else _enemy_state).snapshot()


func apply_ship_snapshot(side: String, state: Dictionary) -> void:
	(_player_state if side == "player" else _enemy_state).apply_snapshot(state)


func _both_states() -> Dictionary:
	return {"player": ship_snapshot("player"), "enemy": ship_snapshot("enemy")}


static func permanent_damage(before: int, after: int, capacity: int) -> int:
	return maxi(0, mini(before, capacity) - mini(after, capacity))


#endregion

#region Turns and cards


func card_input_ready(include_pause := true) -> bool:
	return (_ui_turn_ready and (not include_pause or not get_tree().paused)
		and not _presentation_locked() and not resolving_card and not battle_effects.busy
		and damage_timeline.pending.is_empty() and current_actor == "player" and winner.is_empty())


func _hand_pressed(slot: int, discard: bool) -> void:
	if not card_input_ready(): return
	if CardPreferences.card_interaction() == CardPreferences.CardInteraction.TACTICAL_SELECTION or card_focus.focus.active:
		card_focus.choose(slot)
	elif discard:
		_discard_card(slot)
	else:
		_on_card_pressed(slot)


func _tactical_hold(slot: int) -> bool:
	if CardPreferences.card_interaction() != CardPreferences.CardInteraction.TACTICAL_SELECTION and not card_focus.focus.active:
		return false
	card_focus.choose(slot)
	return true


func _on_card_pressed(slot: int) -> void:
	if Execution.Traps.occupied(ship_snapshot("player")) == slot:
		var view = get_node(card_slots[slot])
		view.hold_input.overlay().present(view, view, view.presentation_settings)
		return
	var card: Resource = hand.cards[slot]
	if card != null and card.effects.get("hand_tactic", {}).get("kind", "") == "replace":
		_pick_tactical_target(slot, card)
	else:
		_act("player", slot, false)


func _pick_tactical_target(slot: int, card: Resource) -> void:
	if _presentation_locked() or resolving_card or current_actor != "player" or not winner.is_empty():
		return
	if not _can_play_card(card, false, "player"): return
	var spec: Dictionary = card.effects.hand_tactic
	var targets := Tactics.candidates(hand, slot, spec.get("filter", ""))
	if targets.is_empty(): return
	hud.close_panels()
	hud.tactical.dismiss(true)
	if not is_instance_valid(tactic_picker):
		tactic_picker = InfoOverlay.new()
		tactic_picker.name = "TacticalTargetPicker"
		add_child(tactic_picker)
		tactic_picker.close.text = "Cancel"
	for child in tactic_picker.extra.get_children():
		tactic_picker.extra.remove_child(child)
		child.queue_free()
	tactic_picker.show_text("[b]%s[/b] · %s\nSelect one other card. Replacing it grants no discard refund." % [card.card_name, Tactics.describe(spec)])
	var grid := GridContainer.new()
	grid.columns = 2
	tactic_picker.extra.add_child(grid)
	for target_slot in targets:
		var candidate: Resource = hand.cards[target_slot]
		var choice := Button.new()
		choice.text = "%d · %s" % [target_slot + 1, candidate.card_name]
		choice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		choice.custom_minimum_size = Vector2(48, 48)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ResultPresentation.action(choice)
		choice.pressed.connect(_confirm_tactical_target.bind(slot, card, target_slot, candidate))
		grid.add_child(choice)
	tactic_picker.extra.show()


func _confirm_tactical_target(slot: int, card: Resource, selected: int, candidate: Resource) -> void:
	if not is_instance_valid(tactic_picker) or not tactic_picker.shade.visible: return
	tactic_picker.dismiss()
	if hand.cards[slot] == card and hand.cards[selected] == candidate:
		_act("player", slot, false, selected)


func _discard_card(slot: int) -> void:
	_act("player", slot, true)


# Apply round events and player escape charging, then income; wait for presentation before AI input.
func _begin_turn(side: String) -> void:
	_ui_turn_ready = false
	for active_hand in [hand, enemy_hand]:
		active_hand.current_round = turn_number
	current_actor = side
	extra_action_requested = false
	if side == "player":
		progression_actions.overdrive_used = false
	elif progression_actions.beam == ProgressionActions.Beam.DISRUPTED:
		progression_actions.beam = ProgressionActions.Beam.SPENT
		_show_beam_notice("BEAM DISRUPTED · Enemy turn skipped")
		await _finish_turn("enemy")
		return
	if _check_winner():
		refresh_display()
		return
	var before: Dictionary = _both_states()
	var asteroid_event: bool = false
	var asteroid_hit_player: bool = false
	var turret_event: bool = false
	if side == "player":
		var event_due: bool = (
			(modifier.kind in [1, 3] or modifier.STORMS.has(modifier.kind))
			and not modifier.active
			and turn_number >= modifier.next_round
		)
		if event_due:
			resolving_card = true
			refresh_display()
			await $ModifierDisplay.warning(modifier.kind)
			if is_queued_for_deletion():
				return
		var modifier_was_active: bool = modifier.active
		var announcement: String = modifier.begin_round(turn_number)
		if modifier.kind == 1 and not announcement.is_empty():
			var player: Dictionary = ship_snapshot("player")
			var enemy: Dictionary = ship_snapshot("enemy")
			announcement = modifier.asteroid_strike(player, enemy)
			for combatant in ["player", "enemy"]:
				var values: Dictionary = player if combatant == "player" else enemy
				var previous: Dictionary = before[combatant]
				battle_effects.play_timed_event("asteroid", combatant, {
					"hit": values.hull < previous.hull or values.shields < previous.shields,
					"intercept": values.shields < previous.shields,
					"magnitude": previous.hull - values.hull + previous.shields - values.shields})
			var report: Dictionary = {
				"actor": maxi(0, before.player.hull - player.hull),
				"target": maxi(0, before.enemy.hull - enemy.hull),
				"actor_before": before.player.hull
			}
			asteroid_hit_player = (
				player.hull < before.player.hull or player.shields < before.player.shields
			)
			var pending: Array[Dictionary] = _stage_overflow(
				before, {"player": player, "enemy": enemy}, report, "player"
			)
			apply_ship_snapshot("player", player)
			apply_ship_snapshot("enemy", enemy)
			if pending.is_empty():
				_apply_hull_report(report, "player", true, false)
			else:
				battle_effects.play_changes(before, _both_states(), "", "", 0, true, true)
				_arm_pending_damage(pending, report, "player", false)
				refresh_display()
				await damage_timeline.damage_applied
				if damage_timeline.closing or is_queued_for_deletion():
					return
				# The staged impacts were already scheduled; subsequent income has its own delta.
				before = _both_states()
			asteroid_event = true
		$ModifierDisplay.announce(announcement, modifier.storm_color(modifier.kind) if modifier.kind in [6,7] else Color.WHITE)
		if event_due:
			var player_hit: bool = asteroid_event and asteroid_hit_player
			$ModifierDisplay.impact(modifier.kind, player_hit)
			if modifier.kind in [2, 3, 6, 7] and modifier.active:
				var event_kind: String = {2: "ion", 3: "solar", 6: "metal", 7: "psionic"}[modifier.kind]
				for combatant in ["player", "enemy"]: battle_effects.play_timed_event(event_kind, combatant)
		elif modifier.kind == 3 and modifier_was_active and not modifier.active:
			for combatant in ["player", "enemy"]: battle_effects.play_timed_event("solar_restore", combatant)
		elif modifier.kind == 5 and turn_number == 1:
			for combatant in ["player", "enemy"]: battle_effects.play_timed_event("rift", combatant)
		var round_ended: bool = _check_winner()
		if not round_ended:
			turret_event = _fire_turret_support()
			if turret_event: round_ended = _check_winner()
		if not round_ended:
			var was_offline: bool = ftl.disabled_turns > 0
			ftl.begin_player_turn()
			if was_offline and ftl.disabled_turns == 0:
				$ModifierDisplay.ftl_online(ftl.can_warp())
	var scheduled_impact := false
	if winner.is_empty():
		var other := "enemy" if side == "player" else "player"
		var before_income := _both_states()
		var states: Dictionary = before_income.duplicate(true)
		var observer := _turn_observer(side, states)
		var report: Dictionary = Execution.begin_turn(states[side], states[other], modifier.shields_disabled(), observer)
		var pending: Array[Dictionary] = _stage_overflow(before_income, states, report, side)
		for combatant in states: apply_ship_snapshot(combatant, states[combatant])
		_present_turn_events(observer)
		hud.production_pulse(side, report.income)
		scheduled_impact = int(report.get("direct_damage", 0)) > 0
		if scheduled_impact: $ModifierDisplay.announce("AUTOMATED FIRE")
		if pending.is_empty():
			if scheduled_impact: _apply_hull_report(report, side, true)
		else:
			_arm_pending_damage(pending, report, side)
	battle_effects.play_changes(before, _both_states(), "", "", 0, asteroid_event or turret_event or scheduled_impact)
	resolving_card = battle_effects.busy or resolving_card
	_check_winner()
	refresh_display()
	if asteroid_event or (side == "player" and modifier.active):
		await $ModifierDisplay.hold_result()
	if not damage_timeline.pending.is_empty():
		await damage_timeline.damage_applied
	if battle_effects.busy:
		await battle_effects.finished
	if battle_effects.cancelling or is_queued_for_deletion():
		return
	if winner.is_empty() and side == "player" and major_overdrive.charging >= 0:
		await _release_major_overdrive()
		if checkpoint_exit or is_queued_for_deletion(): return
	resolving_card = false
	_ui_turn_ready = side == "player" and winner.is_empty()
	if _ui_turn_ready and turn_number > 1: BattleSound.space(&"turn", self)
	refresh_display()
	if winner.is_empty() and side == "enemy":
		enemy_timer.start()
	elif winner.is_empty():
		_checkpoint_prototype_turn()
		if turn_number == 1 and expedition != null and not major_overdrive.linked_resource.is_empty():
			match expedition.developer_test.get("overdrive_state", 0):
				1: activate_overdrive(ResourceOverdrive.Mode.ATTACK, major_overdrive.linked_resource)
				2: activate_overdrive(ResourceOverdrive.Mode.SHIELDS, major_overdrive.linked_resource)
				3:
					major_overdrive.cooldown = ResourceOverdrive.DATA.cooldown
					refresh_display()


# Round 3 opens after two completed rounds. Latch before effects to prevent re-entry.
func _fire_turret_support() -> bool:
	var support: Dictionary = battle_environment.get("friendly_support", {})
	if support.is_empty() or turn_number <= last_turret_round or turn_number <= 1:
		return false
	if (turn_number - 1) % int(support.interval) != 0:
		return false
	last_turret_round = turn_number
	var enemy: Dictionary = ship_snapshot("enemy")
	var previous_shields: int = enemy.shields
	modifier.shielded_hit(enemy, int(support.damage))
	apply_ship_snapshot("enemy", enemy)
	var allied: bool = support.get("source") == "allied_fleet"
	battle_effects.play_timed_event("allied_fleet" if allied else "friendly_turret", "enemy",
		{"intercept": previous_shields > enemy.shields, "magnitude": support.damage})
	var title := "ALLIED FLEET SUPPORT" if allied else "FRIENDLY TURRET SUPPORT"
	$ModifierDisplay.announce("%s · %d DAMAGE" % [title, support.damage], Color("7dc6ff") if allied else Color("64d7ad"))
	return true


# Guard legality and lock input while CardMotion invokes _resolve_card at its animation cue.
# After all presentation finishes, either retain the extra action or advance the actor/round.
func _can_play_card(card: Resource, discard: bool, side: String) -> bool:
	return Execution.can_play(card, discard, ship_snapshot(side), modifier.forecast_context())


func _act(side: String, slot: int, discard: bool, selected := -1) -> bool:
	if (
		resolving_card
		or _presentation_locked()
		or not damage_timeline.pending.is_empty()
		or current_actor != side
		or not winner.is_empty()
	):
		return false
	if _check_winner():
		refresh_display()
		return false
	var active_hand = hand if side == "player" else enemy_hand
	if slot < 0 or slot >= active_hand.cards.size():
		return false
	var card: Resource = active_hand.cards[slot]
	if card == null:
		return false
	if side == "player" and GuidedBattle.active(self) and expedition.guided.step != "battle":
		return false
	var guided_slot := GuidedBattle.expected_slot(self) if side == "player" else -1
	if guided_slot >= 0 and (slot != guided_slot or discard != (guided_slot == 4)):
		return false
	if not _can_play_card(card, discard, side) or not Tactics.legal(card, slot, discard, _hand_action(side, selected)):
		return false
	resolving_card = true
	if is_instance_valid(card_focus): card_focus.focus.dismiss(false, false)
	_trap_refill.clear()
	if side == "player":
		interface_motion.complete_slot(slot)
		hud.header.clear_extra_action()
	enemy_timer.stop()
	refresh_display()
	var storm_card: bool = (
		not discard and modifier.affects_card(card)
	)
	if storm_card:
		await $ModifierDisplay.warning(modifier.kind, true, modifier.storm_text())
		if is_queued_for_deletion():
			return false
	var source: Control = get_node(card_slots[slot]) if side == "player" else null
	var motion = $CardMotion
	if (not discard and card.effects.has("trap")) or Execution.Traps.occupied(ship_snapshot(side)) == slot:
		# Never pass a private card to the ordinary played-card reveal.
		_resolve_card(side, slot, discard, card)
	else:
		await motion.animate_action(
			_card_preview(card, side) if not discard else modifier.preview(card), source, side, discard,
			_resolve_after_activation.bind(side, slot, discard, card, selected)
		)
	if storm_card:
		await $ModifierDisplay.hold_result()
	if motion.cancelling or not is_inside_tree() or is_queued_for_deletion():
		return false
	if not damage_timeline.pending.is_empty():
		await damage_timeline.damage_applied
	if battle_effects.busy:
		await battle_effects.finished
	if battle_effects.cancelling or is_queued_for_deletion():
		return false
	await _wait_action_presentation()
	if checkpoint_exit or is_queued_for_deletion(): return false
	await motion.finish_player_action()
	if checkpoint_exit or is_queued_for_deletion() or motion.cancelling: return false
	if not _trap_refill.is_empty() and winner.is_empty():
		_refill_trap(_trap_refill.side, _trap_refill.slot)
	_trap_refill.clear()
	battle_effects.end_card_presentation()
	resolving_card = false
	if _check_winner():
		refresh_display()
	elif extra_action_requested:
		# Clear outgoing visuals before refilling; no change to turn timing.
		var extra_hand = hand if side == "player" else enemy_hand
		for pending_slot in pending_card_draws[side]:
			extra_hand.replace_card(pending_slot)
			_receive_seek_reward(side, extra_hand)
			if side == "player": _present_replacement(pending_slot)
		pending_card_draws[side].clear()
		refresh_display()
		if side == "player": hud.header.show_extra_action()
		battle_effects.present_feedback(&"command", side, 2, false)
		if side == "enemy":
			enemy_timer.start()
	else:
		await _finish_turn(side)
	if not resolving_card and current_actor == "player": _checkpoint_prototype_turn()
	action_finished.emit(side, discard)
	return true


func _sync_systems_failure() -> void:
	var notices: PackedStringArray = systems_failure.sync(
		_both_states(), current_actor, systems_failure_turns
	)
	_announce_failure(notices)


func _announce_failure(notices: PackedStringArray) -> void:
	var display = get_node_or_null("ModifierDisplay")
	if (
		not notices.is_empty()
		and is_instance_valid(display)
		and display.is_inside_tree()
		and not is_queued_for_deletion()
	):
		display.announce(" · ".join(notices))
		for notice in notices:
			var side := "player" if notice.begins_with("YOUR") else "enemy"
			battle_effects.present_feedback(&"failure" if notice.ends_with("FAILURE") else &"command", side, 3, false)


func _ai_state(side: String) -> Dictionary:
	var state: Dictionary = ship_snapshot(side)
	state.systems_failure_remaining = systems_failure.remaining[side]
	return state


func _finish_turn(side: String) -> void:
	_ui_turn_ready = false
	hud.close_panels()
	var states := _both_states()
	var observer := _turn_observer(side, states)
	_announce_failure(Execution.end_turn(states, systems_failure, side, systems_failure_turns, null, observer))
	for combatant in states: apply_ship_snapshot(combatant, states[combatant])
	_present_turn_events(observer)
	if _check_winner():
		refresh_display()
		return
	var next: Dictionary = Execution.next_turn(side, turn_number)
	if side == "player":
		major_overdrive.end_player_turn()
	var completed_hand = hand if side == "player" else enemy_hand
	completed_hand.end_tactical_turn()
	turn_number = next.round
	# At the turn transition, refill the outgoing actor\'s emptied slots.
	# Player visuals must disappear before the visible hand refills.
	# Enemy visuals may persist into the player's turn: their hand is hidden.
	var outgoing_hand = hand if side == "player" else enemy_hand
	outgoing_hand.current_round = turn_number
	for pending_slot in pending_card_draws[side]:
		outgoing_hand.replace_card(pending_slot)
		_receive_seek_reward(side, outgoing_hand)
		if side == "player": _present_replacement(pending_slot)
	pending_card_draws[side].clear()
	await _begin_turn(next.side)


func _receive_seek_reward(side: String, active_hand: Node) -> void:
	if side == "player" and active_hand.last_seek_matched:
		var values := ship_snapshot(side)
		Execution.Skills.after_tactic(values, "seek_success")
		apply_ship_snapshot(side, values)


# Potential attacks and trap reactions preview a copied exchange. The board
# commits it at contact and presents deferred hand actions only once.
static func _may_fire_beam(effects: Dictionary) -> bool:
	if int(effects.get("damage", 0)) > 0: return true
	var conditional: Dictionary = effects.get("conditional", {})
	if not conditional.is_empty():
		return _may_fire_beam(conditional.get("then", {})) or _may_fire_beam(conditional.get("else", {}))
	return false


func _resolve_after_activation(side: String, slot: int, discard: bool, card: Resource, selected := -1) -> void:
	var other := "enemy" if side == "player" else "player"
	var exchange: Dictionary = {}
	var reacting := Execution.Traps.occupied(ship_snapshot(other)) >= 0
	var can_show_shot: bool = (
		not discard and battle_effects.enabled and battle_effects.Preferences.battle_vfx()
		and _may_fire_beam(card.effects)
	)
	var ordered: bool = command_director.pilots_enabled and not discard \
		and battle_effects.enabled and CardPreferences.battle_vfx() and not modifier.shields_disabled() \
		and card.identity_key().begins_with("res://") and _allows_ordered_card(card) \
		and CommandDirector.Coverage.supports(card.effects)
	if reacting or can_show_shot or ordered:
		exchange = _determine_card_resolution(side, slot, discard, card, selected, true)
		if exchange.is_empty(): return
	if reacting and exchange.resolution.hull_damage.has("trap") and command_director.pilots_enabled \
			and battle_effects.enabled and CardPreferences.battle_vfx():
		await _play_trap_exchange(side, slot, discard, card, exchange)
		return
	if ordered and command_director.accepts(exchange, side) and _ordered_contact_available(exchange, side, card):
		await _play_command_exchange(side, slot, card, exchange)
		return
	if reacting:
		var report: Dictionary = exchange.resolution.hull_damage
		if report.has("trap"):
			var trap_slot: int = report.trap.slot
			await _present_confirmed_trap(other, trap_slot)
			if not _command_live(): return
			if report.has("trap_shields_before_hit") and report.trap_value > 0:
				var before_restore: int = report.trap_shields_before_hit - report.trap_value
				if exchange.before[other].shields != before_restore:
					# Shield removal on the triggering card happens before the trap restores Shields.
					exchange.before[other].shields = before_restore
					_trap_shield_preview = {"side": other, "value": before_restore}
					refresh_display()
					await get_tree().create_timer(0.16, false).timeout
					if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
				var preview: Dictionary = exchange.before.duplicate(true)
				preview[other].shields = report.trap_shields_before_hit
				_trap_shield_preview = {"side": other, "value": preview[other].shields}
				battle_effects.play_changes(exchange.before, preview)
				hud.accent_trap(other, "screen")
				exchange.before = preview
				refresh_display()
				await get_tree().create_timer(0.38, false).timeout
				if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
	var shot: bool = can_show_shot and exchange.resolution.direct_damage > 0
	if shot:
		var minimum_travel: float = await _prepare_beam_presentation(side, card, exchange)
		if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
		battle_effects.anticipate_payment(side, card.family)
		await battle_effects.fire_before_impact(side, minimum_travel, false, _weapon_context(card, exchange.resolution, side))
		if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
		_beam_reached_target()
	_trap_shield_preview.clear()
	if not exchange.is_empty():
		_commit_card_resolution(side, slot, discard, card, exchange, false, shot, reacting)
		if reacting and exchange.resolution.hull_damage.has("trap"):
			await get_tree().create_timer(0.42, false).timeout
	else:
		_resolve_card(side, slot, discard, card, false, shot, selected)


func _present_confirmed_trap(side: String, slot: int, clock: Node = null, seconds := 0.6) -> void:
	var defending_hand = hand if side == "player" else enemy_hand
	if slot < 0 or slot >= defending_hand.cards.size(): return
	var revealed: Resource = defending_hand.cards[slot]
	if revealed == null: return
	var source: Control = hud.cards[slot].trap_back if side == "player" else hud.header.enemy_trap
	var title := "" if side == "player" else BattleHUD.EnemyCardFlavor.title(revealed, enemy_ship_data)
	if is_instance_valid(source):
		await hud.present_trap(self, revealed, source, _battle_bounds(), side, title, clock, seconds)


func _play_trap_exchange(side: String, slot: int, discard: bool, card: Resource, exchange: Dictionary) -> void:
	var director := command_director
	await director.play_trap_exchange(self, card, exchange.before, exchange.resolution.presentation.snapshot())
	if _command_live():
		_commit_card_resolution(side, slot, discard, card, exchange, false, true, true)
	if is_instance_valid(director) and is_instance_valid(battle_effects):
		director.end(self)
		if _command_live(): refresh_display()


func _play_command_exchange(side: String, slot: int, card: Resource, exchange: Dictionary) -> void:
	var director := command_director
	var commit := _commit_card_resolution.bind(side, slot, false, card, exchange, false, true)
	await director.play_card_exchange(self, card, exchange.before, exchange.resolution.presentation.snapshot(), commit)
	if _command_live() and not exchange.get("committed", false): commit.call()
	if is_instance_valid(director) and is_instance_valid(battle_effects):
		director.end(self)
		if _command_live(): refresh_display()


func _command_live() -> bool:
	return is_inside_tree() and not checkpoint_exit and not is_queued_for_deletion() and not battle_effects.cancelling


func _allows_ordered_card(card: Resource) -> bool:
	# The flat test/layout board retains the original pilot scope. Battle hosts
	# with the full presentation surface can opt into the wider catalogue.
	return CommandDirector.pilot(card)


func _ordered_contact_available(exchange: Dictionary, side: String, _card: Resource = null) -> bool:
	var other := "enemy" if side == "player" else "player"
	if exchange.resolution.extra_action and Execution.Skills.available(exchange.actor, "coordinated_action") > 0:
		return false
	return Execution.outcome({side: exchange.actor, other: exchange.target}, systems_failure).is_empty()


func _turn_observer(side: String, states: Dictionary) -> RefCounted:
	if not turn_effects_resolved.has_connections():
		if not battle_effects.enabled or not CardPreferences.battle_vfx(): return null
		if states.player.get("active_effects", {}).is_empty() and states.enemy.get("active_effects", {}).is_empty():
			return null
	_command_exchange += 1
	return CommandEvents.new(_command_exchange, side, "", 0)


func _present_turn_events(observer: RefCounted) -> void:
	if observer == null: return
	var events: Array[Dictionary] = observer.snapshot()
	turn_effects_resolved.emit(events)
	if not battle_effects.enabled or not CardPreferences.battle_vfx(): return
	var announced := {}
	for event in events:
		if event.get("cause") == "scheduled":
			match event.kind:
				"attack":
					battle_effects.play_timed_event("scheduled_fire", event.side,
						{"source": event.get("source", ""), "intercept": event.get("intercept", false),
						"magnitude": absi(event.requested)})
				"resource":
					if event.amount > 0: battle_effects.play_timed_event("supply", event.side,
						{"color": battle_effects.overdrive_ink(event.stat)})
				"shield_restore":
					if event.amount > 0: battle_effects.play_timed_event("shield", event.side)
		elif event.kind == "effect_spent" and event.get("effect_kind") in ["production_boost", "production_jam"]:
			battle_effects.play_timed_event("production" if event.effect_kind == "production_boost" else "jam", event.side)
		if event.kind not in ["effect_spent", "effect_expired"] or announced.has(event.side): continue
		var label := tr(str(event.effect_kind).replace("_", " ").to_upper())
		var caption := (tr("%s EXPIRED") if event.kind == "effect_expired" else tr("%s USED")) % label
		battle_effects.command_subsystem(event.side, event.effect_before.get("stat", ""), caption, 0,
			event.effect_kind in Execution.Persistent.HOSTILE and event.kind == "effect_spent")
		announced[event.side] = true


func _weapon_faction(side: String) -> String:
	return WeaponFactions.faction_for(enemy_ship_data, "") if side == "enemy" and enemy_ship_data != null else ""


func _weapon_context(card: Resource, resolution: RefCounted, side := "") -> Dictionary:
	var style := CombatWeapons.for_card(card)
	return {
		"sound_card": card.identity_key().get_file().get_basename(),
		"family": (battle_effects.FeedbackProfile.weapon_family(card) if style.delivery == "local" else style.family),
		"style": style if style.delivery != "local" else null,
		"faction": _weapon_faction(side),
		"compact": _compact_combat_effects(),
		"magnitude": resolution.direct_damage,
		"intercept": int(resolution.hull_damage.get("direct_absorption", 0)) > 0,
		"hull_hit": int(resolution.hull_damage.get("target", 0)) > 0,
	}


func _hide_combat_callouts() -> bool:
	return false


func _compact_combat_effects() -> bool:
	return OS.has_feature("android")


# Determine once, stage shield-break Hull loss, replace the slot, then present deltas.
# CombatModifier.play delegates cost/effects to CardEffects; discard uses its own refund path.
func _resolve_card(side: String, slot: int, discard: bool, card: Resource, card_visible: bool = false, beam_fired: bool = false, selected := -1) -> bool:
	var exchange := _determine_card_resolution(side, slot, discard, card, selected)
	return not exchange.is_empty() and _commit_card_resolution(side, slot, discard, card, exchange, card_visible, beam_fired)


func _determine_card_resolution(side: String, slot: int, discard: bool, card: Resource, selected: int, defer_hand_result := false) -> Dictionary:
	damage_timeline.finish_now()
	if not winner.is_empty():
		return {}
	var before: Dictionary = _both_states()
	var other: String = "enemy" if side == "player" else "player"
	var actor: Dictionary = ship_snapshot(side)
	var target: Dictionary = ship_snapshot(other)
	var developer_lethal_hit: bool = side == "player" and developer_one_hit_kill \
		and BuildProfile.developer_tools() and expedition != null and not expedition.developer_test.is_empty()
	var advantage: String = battle_environment.get("mothership_advantage", "") if side == "player" else ""
	var action := _hand_action(side, selected)
	var rng_before: int = modifier.rng.state
	var last_report: Dictionary = modifier.last_hull_damage.duplicate(true) if defer_hand_result else {}
	_command_exchange += 1
	var private_card: bool = (not discard and card.effects.has("trap")) \
		or (slot >= 0 and Execution.Traps.occupied(actor) == slot)
	var events := CommandEvents.new(_command_exchange, side, "" if private_card else card.identity_key(),
		0 if private_card else card.upgrade_level)
	var resolution = Execution.resolve(card, discard, actor, target, modifier, null, advantage, developer_lethal_hit,
		slot, turn_number, action, defer_hand_result, events)
	var exchange := {"before": before, "actor": actor, "target": target, "resolution": resolution,
		"deferred_hand": action if defer_hand_result else {}}
	if defer_hand_result:
		exchange.modifier_rng = modifier.rng.state
		exchange.modifier_report = modifier.last_hull_damage
		modifier.rng.state = rng_before
		modifier.last_hull_damage = last_report
	return {} if resolution == null else exchange


func _refill_trap(side: String, slot: int) -> void:
	var defending_hand = hand if side == "player" else enemy_hand
	defending_hand.replace_card(slot)
	if side == "player": _present_replacement(slot, false)


func _commit_card_resolution(
	side: String, slot: int, discard: bool, card: Resource, exchange: Dictionary,
	card_visible: bool, beam_fired: bool, staged_trap := false
) -> bool:
	if exchange.get("committed", false): return false
	exchange.committed = true
	var before: Dictionary = exchange.before
	var actor: Dictionary = exchange.actor
	var target: Dictionary = exchange.target
	var resolution = exchange.resolution
	var other := "enemy" if side == "player" else "player"
	var active_hand = hand if side == "player" else enemy_hand
	if exchange.has("modifier_rng"):
		modifier.rng.state = exchange.modifier_rng
		modifier.last_hull_damage = exchange.modifier_report
	if not exchange.deferred_hand.is_empty():
		Execution.presented_hand_result(resolution, card, slot, actor, target, exchange.deferred_hand)
	$ModifierDisplay.announce(resolution.announcement, modifier.storm_color(modifier.kind) if modifier.kind in [6,7] else Color.WHITE)
	if not discard and modifier.affects_card(card):
		$ModifierDisplay.impact(modifier.kind)
		battle_effects.play_timed_event({2: "ion", 6: "metal", 7: "psionic"}.get(modifier.kind, "ion"), side)
	if not discard and resolution.announcement.begins_with("MISS"):
		battle_effects.play_timed_event("nebula_miss", other, {"hit": false})
	var delay_visuals: bool = card_visible and resolution.direct_damage > 0 and battle_effects.enabled and battle_effects.Preferences.battle_vfx()
	if delay_visuals: battle_effects.defer_card_presentation()
	var report: Dictionary = resolution.hull_damage
	var semantic_trap: bool = command_director.trap_exchange
	var semantic_card: bool = command_director.ordered_card
	var determined: Dictionary = {side: actor, other: target}
	var terminal_exchange := report.has("trap") and not Execution.outcome(determined, systems_failure).is_empty()
	var pending: Array[Dictionary] = _stage_overflow(before, determined, report, side)
	apply_ship_snapshot(side, actor)
	apply_ship_snapshot(other, target)
	_sync_systems_failure()
	if pending.is_empty():
		_apply_hull_report(report, side, true)
	if not resolution.armed:
		active_hand.cards[slot] = null
		pending_card_draws[side].append(slot)
	extra_action_requested = resolution.extra_action
	var who: String = "You" if side == "player" else "Enemy"
	var action: String = "discarded" if discard else "played"
	var shown_name: String = card.card_name
	if side == "enemy":
		shown_name = preload("res://scripts/ui/enemy_card_flavor.gd").title(card, enemy_ship_data)
	$LastActionLabel.text = "%s %s %s" % [who, action, shown_name]
	if resolution.armed: BattleSound.space(&"trap_arm", battle_effects)
	if resolution.extra_action: BattleSound.space(&"extra", battle_effects)
	if resolution.armed or resolution.disarmed:
		$LastActionLabel.text = "%s %s a trap" % [who, "armed" if resolution.armed else "disarmed"]
	elif discard:
		$LastActionLabel.text += (
			" (+%d %s)" % [int(floor(card.cost / 3.0)), card.family.capitalize()]
		)
	elif extra_action_requested:
		$LastActionLabel.text += " — play again"
	if not resolution.tactic.is_empty():
		if resolution.tactic.kind != "empty":
			battle_effects.present_feedback(&"command", side, 1, false)
			BattleSound.space(&"jam" if resolution.tactic.kind in ["jam", "scramble"] else &"tactic", battle_effects)
		_notify_tactic(side, resolution.tactic)
	var reaction_style: CombatWeaponStyle
	if report.has("trap"):
		var triggered: Dictionary = report.trap
		reaction_style = CombatWeapons.for_identity(triggered.get("card", ""))
		if not semantic_trap:
			battle_effects.present_feedback(&"trap", other, maxi(1, int(report.get("trap_value", 1))), true,
				0.0, false, false, {"style": reaction_style, "compact": _compact_combat_effects()})
		var defending_slot := int(triggered.slot)
		var reaction := Execution.Traps.reaction_text(triggered, report)
		$LastActionLabel.text += " · " + reaction.replace("\n", " · ")
		if not _hide_combat_callouts():
			$ModifierDisplay.announce_reaction(reaction, BattleHUD.DeckBack.TRAP_INK.lightened(0.35), _battle_bounds())
		if not semantic_trap and triggered.kind != "screen": hud.accent_trap(other, triggered.kind)
		# Evaluate the determined exchange, even when visual Hull loss is staged.
		if not terminal_exchange:
			if staged_trap:
				_trap_refill = {"side": other, "slot": defending_slot}
				var defending_hand = hand if other == "player" else enemy_hand
				defending_hand.cards[defending_slot] = null
			else:
				_refill_trap(other, defending_slot)
	var presentation := {"actor": side, "direct": resolution.direct_damage > 0, "trap_style": reaction_style,
		"compact": _compact_combat_effects(), "semantic_card": semantic_card}
	var sfx := get_node_or_null("/root/Sfx")
	if not semantic_card and not semantic_trap and resolution.presentation != null \
			and sfx != null and sfx.space_preview_active() and battle_effects.enabled:
		for accent in BattleSound.SpaceBank.annotate(resolution.presentation.snapshot(), presentation):
			BattleSound.space(accent, battle_effects)
		if resolution.direct_damage > 0 and not CardPreferences.battle_vfx():
			var style := CombatWeapons.for_card(card)
			var id: String = card.identity_key().get_file().get_basename()
			BattleSound.space(BattleSound.SpaceBank.launch(id, style, style.sound), battle_effects)
	var feedback_before := before
	if semantic_trap:
		feedback_before = before.duplicate(true)
		command_director.apply_display(feedback_before)
		var shown_hull := command_director.trap_displayed_hull()
		presentation.semantic_hull = shown_hull
		for event in pending:
			if shown_hull.has(event.side): feedback_before[event.side].hull += event.amount
		for combatant in shown_hull:
			if shown_hull[combatant] <= 0 and determined[combatant].hull <= 0:
				battle_effects.present_feedback(&"destroyed", combatant, before[combatant].hull)
	if not discard and not resolution.armed and not resolution.disarmed:
		presentation.style = CombatWeapons.for_card(card)
	if not semantic_card: battle_effects.play_changes(
		feedback_before,
		_both_states(),
		side,
		card.family,
		0 if semantic_trap else resolution.paid,
		(
			int(report.get("trap_damage", 0)) > 0
			or not discard
			and (
				resolution.direct_damage > 0
				or card.effects.get("break_shields", 0) > 0
				or card.effects.has("shield_collapse_below")
				or card.effects.has("shield_collapse")
			)
		),
		not pending.is_empty(),
		presentation
	)
	# Resolved provenance excludes misses, discards, self-hits and modifier-only damage.
	if resolution.direct_damage > 0 and not beam_fired and battle_effects.Preferences.battle_vfx():
		battle_effects.play_direct_damage(side, false, -1, _weapon_context(card, resolution, side))
	if not semantic_trap and report.get("trap_damage", 0) > 0:
		if battle_effects.Preferences.battle_vfx():
			battle_effects.play_direct_damage(other, false, -1, {"family": reaction_style.family, "style": reaction_style,
				"magnitude": report.trap_damage, "intercept": int(report.get("trap_shields", 0)) > int(report.get("trap_strip", 0)),
				"hull_hit": int(report.get("trap_hull", 0)) > 0, "compact": _compact_combat_effects()})
	if not pending.is_empty():
		_arm_pending_damage(pending, report, side, true, presentation)
	_check_winner()
	_card_resolution_presented(side, resolution.direct_damage, discard)
	refresh_display()
	if resolution.presentation != null: command_resolved.emit(resolution.presentation.snapshot())

	return delay_visuals


# EnemyAI returns a slot/discard decision; _act still enforces the same real action rules.
func _on_enemy_timeout() -> void:
	if resolving_card or current_actor != "enemy" or not winner.is_empty():
		return
	var guided_slot := GuidedBattle.enemy_move(self)
	if guided_slot >= 0:
		_act("enemy", guided_slot, false)
		return
	if progression_actions.beam == ProgressionActions.Beam.CHARGING:
		await _fire_charged_beam()
		return
	if (_enemy_can_charge_beam() and turn_number >= 2
		and progression_actions.beam == ProgressionActions.Beam.READY):
		progression_actions.beam = ProgressionActions.Beam.CHARGING
		progression_actions.charge_hull = enemy_hull
		_show_beam_notice("BEAM CHARGING · 25 damage next enemy turn")
		await _finish_turn("enemy")
		return
	var move: Dictionary = enemy_ai.choose(
		enemy_hand.cards, _ai_state("enemy"), _ai_state("player"),
		Tactics.ai_options(enemy_hand, hand, _ai_state("enemy"), _ai_state("player"), modifier.forecast_context())
	)
	if move.is_empty():
		# A deliberately undersized custom pool may leave the AI with no cards.
		$LastActionLabel.text = "Enemy has no cards — passes"
		_finish_turn("enemy")
		return
	_act("enemy", move.slot, move.discard, move.get("selected", -1))


func _hand_action(side: String, selected := -1) -> Dictionary:
	return {"hand": hand if side == "player" else enemy_hand,
		"opposing": enemy_hand if side == "player" else hand, "selected": selected}


func _notify_tactic(side: String, result: Dictionary) -> void:
	match result.kind:
		"replace":
			if side == "player": _present_replacement(int(result.slot), false)
			$ModifierDisplay.announce("HAND CARD REPLACED")
		"scan":
			var revealed: Resource = enemy_hand.revealed_card() if side == "player" else null
			$ModifierDisplay.announce("SCAN · " + revealed.card_name if revealed != null else "ENEMY SCANNED YOUR HAND")
		"empty": $ModifierDisplay.announce("NO ELIGIBLE REPLACEMENT")
		"jam": $ModifierDisplay.announce("ENEMY CARD JAMMED" if side == "player" else "YOUR CARD IS JAMMED")
		"scramble":
			if side == "enemy": _present_replacement(int(result.slot), false)
			$ModifierDisplay.announce("SCANNED CARD REPLACED")


func _enemy_can_charge_beam() -> bool:
	if GuidedBattle.active(self): return false
	return (expedition != null and expedition.battles_won >= 4 and expedition.system_number > 1
		and expedition.battles_won % 2 == 0)


func _setup_progression_actions() -> void:
	overdrive_button = MenuButton.new()
	overdrive_button.name = "ResourceOverdrive"
	overdrive_button.text = "Resource Overdrive"
	overdrive_button.custom_minimum_size.y = 48
	ResultPresentation.action(overdrive_button)
	hud.add_overdrive(overdrive_button)
	settings_button.menu.developer_settings_changed.connect(_update_overdrive)
	var menu := overdrive_button.get_popup()
	if expedition.uses_skill_grid():
		var definition: Dictionary = ResourceOverdrive.DATA
		var payment: String = major_overdrive.linked_resource
		overdrive_choices.assign([{"action": 0, "payment": payment}, {"action": 1, "payment": payment}])
		menu.add_item("Shield Surge · +%d Shields" % definition.shields)
		menu.add_item("Devastating Attack · %d damage" % definition.damage)
	else:
		for action in ProgressionActions.OVERDRIVE.size():
			var option: Dictionary = ProgressionActions.OVERDRIVE[action]
			for payment in option.payments:
				var effect := "+%d Shields" % option.shields if option.shields > 0 else "%d damage" % option.damage
				overdrive_choices.append({"action": action, "payment": payment})
				menu.add_item("%s · %s · %d %s" % [option.title, effect, option.cost, payment.capitalize()])
	menu.id_pressed.connect(func(index: int):
		var choice: Dictionary = overdrive_choices[index]
		activate_overdrive(choice.action, choice.payment))
	beam_notice = Label.new()
	beam_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	beam_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	beam_notice.offset_left = -225
	beam_notice.offset_right = 225
	beam_notice.offset_top = 20
	beam_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beam_notice.add_theme_color_override("font_color", Color("ffcd82"))
	add_child(beam_notice)


func _show_beam_notice(value: String) -> void:
	if is_instance_valid(beam_notice):
		beam_notice.text = value


func _update_overdrive() -> void:
	if not is_instance_valid(overdrive_button): return
	if expedition.uses_skill_grid():
		_update_major_overdrive()
		return
	var locked := not _overdrive_available()
	var menu := overdrive_button.get_popup()
	var available := false
	for index in menu.item_count:
		var choice: Dictionary = overdrive_choices[index]
		var option: Dictionary = ProgressionActions.OVERDRIVE[choice.action]
		var enabled: bool = (not locked and not (option.shields > 0 and modifier.shields_disabled())
			and int(get("player_" + choice.payment)) >= option.cost)
		menu.set_item_disabled(index, not enabled)
		available = available or enabled
	overdrive_button.visible = BuildProfile.overdrive_enabled() and winner.is_empty() and not _presentation_locked()
	overdrive_button.disabled = not available
	overdrive_button.tooltip_text = "Once per player turn · 30 Materials, Energy or Crew"


func _overdrive_available() -> bool:
	if expedition == null or current_actor != "player" or not winner.is_empty() or resolving_card \
		or _presentation_locked() or battle_effects.busy or not damage_timeline.pending.is_empty():
		return false
	if expedition.uses_skill_grid():
		return not major_overdrive.linked_resource.is_empty() and not extra_action_requested \
			and major_overdrive.charging < 0 and major_overdrive.cooldown == 0
	return BuildProfile.overdrive_enabled() and not progression_actions.overdrive_used


func activate_overdrive(action: int, payment: String) -> bool:
	if not _overdrive_available() or (action == 0 and modifier.shields_disabled()):
		return false
	if expedition.uses_skill_grid():
		return _charge_major_overdrive(action, payment)
	var before := _both_states()
	var player: Dictionary = before.player.duplicate()
	var enemy: Dictionary = before.enemy.duplicate()
	if not ProgressionActions.overdrive(action, payment, player, enemy):
		return false
	progression_actions.overdrive_used = true
	overdrive_triggered = true
	resolving_card = true
	if modifier.shields_disabled() and action == 1:
		var unshielded: Dictionary = before.enemy.duplicate()
		unshielded.shields = 0
		ProgressionActions.Modifier.shielded_hit(unshielded, ProgressionActions.OVERDRIVE[action].damage)
		enemy.hull = unshielded.hull
		enemy.shields = before.enemy.shields
	apply_ship_snapshot("player", player)
	apply_ship_snapshot("enemy", enemy)
	_interrupt_charged_beam(before.enemy.hull - enemy.hull)
	_checkpoint_prototype_turn()
	battle_effects.play_changes(before, _both_states(), "player", payment, ProgressionActions.OVERDRIVE[action].cost)
	_check_winner()
	refresh_display()
	_complete_overdrive_turn()
	return true


func _update_major_overdrive() -> void:
	var link: String = major_overdrive.linked_resource
	overdrive_button.visible = not link.is_empty() and winner.is_empty() and not _presentation_locked()
	if link.is_empty(): return
	var reserve := int(get("player_" + link))
	var cost: int = ResourceOverdrive.DATA.cost
	var ready: bool = _overdrive_available() and reserve >= cost
	var popup := overdrive_button.get_popup()
	popup.set_item_disabled(0, not ready or modifier.shields_disabled())
	popup.set_item_disabled(1, not ready)
	overdrive_button.disabled = not ready
	var label: String = "%d/%d %s" % [reserve, cost, link.capitalize()]
	if major_overdrive.charging >= 0: label = "Charging"
	elif major_overdrive.cooldown > 0: label = "Recharging %d" % major_overdrive.cooldown
	overdrive_button.text = "Overdrive · " + label
	overdrive_button.add_theme_font_size_override("font_size", 15 if size.x < 850.0 else 20)
	overdrive_button.tooltip_text = "%s · %s\nCosts %d %s and ends this turn. Releases next turn." % [
		ResourceOverdrive.Boons.PRODUCTION[link], major_overdrive.status(), cost, link.capitalize()]
	battle_effects.set_overdrive_charge(link if major_overdrive.charging >= 0 and winner.is_empty() else "")


func _charge_major_overdrive(mode: int, payment: String) -> bool:
	var before := _both_states()
	var player: Dictionary = before.player.duplicate(true)
	if payment != major_overdrive.linked_resource or not major_overdrive.activate(mode, player, modifier.shields_disabled()):
		return false
	apply_ship_snapshot("player", player)
	resolving_card = true
	hud.header.clear_extra_action()
	_checkpoint_prototype_turn()
	battle_progress_committed.emit()
	battle_effects.play_changes(before, _both_states(), "player", payment, ResourceOverdrive.DATA.cost)
	battle_effects.present_feedback(&"overdrive", "player", 10, false)
	$ModifierDisplay.announce("OVERDRIVE CHARGING · Releases next turn", battle_effects.overdrive_ink(payment))
	refresh_display()
	_complete_overdrive_turn()
	return true


func _release_major_overdrive() -> void:
	resolving_card = true
	var before := _both_states()
	var states := before.duplicate(true)
	var observer: RefCounted
	if Execution.Traps.occupied(states.enemy) >= 0:
		_command_exchange += 1
		observer = CommandEvents.new(_command_exchange, "player", "", 0)
	var report: Dictionary = major_overdrive.release(states.player, states.enemy, modifier.shields_disabled(), observer)
	if report.is_empty(): return
	var ink: Color = battle_effects.overdrive_ink(major_overdrive.linked_resource)
	var defensive: bool = report.defensive
	var trap_slot: int = report.get("trap", {}).get("slot", -1)
	var semantic: bool = trap_slot >= 0 and observer != null and command_director.pilots_enabled \
		and battle_effects.enabled and CardPreferences.battle_vfx()
	var visual_before := before
	if semantic:
		await command_director.play_trap_exchange(self, null, before, observer.snapshot())
		if not _command_live():
			command_director.end(self)
			return
		visual_before = before.duplicate(true)
		command_director.apply_display(visual_before)
		for combatant in command_director.trap_displayed_hull():
			if visual_before[combatant].hull <= 0 and states[combatant].hull <= 0:
				battle_effects.present_feedback(&"destroyed", combatant, before[combatant].hull)
		command_director.end(self)
	elif trap_slot >= 0:
		await _present_confirmed_trap("enemy", trap_slot)
		if not _command_live(): return
	if not semantic and not defensive and battle_effects.Preferences.ui_motion() > 0:
		await battle_effects.fire_before_impact("player")
		if checkpoint_exit or is_queued_for_deletion(): return
	for side in states: apply_ship_snapshot(side, states[side])
	_apply_hull_report(report, "player", true)
	var terminal := _check_winner()
	if trap_slot >= 0:
		var reaction := Execution.Traps.reaction_text(report.trap, report)
		if not _hide_combat_callouts():
			$ModifierDisplay.announce_reaction(reaction, BattleHUD.DeckBack.TRAP_INK.lightened(0.35), _battle_bounds())
		if not semantic:
			hud.accent_trap("enemy", report.trap.kind)
			battle_effects.present_feedback(&"trap", "enemy", maxi(1, int(report.get("trap_value", 1))))
		if not terminal: _refill_trap("enemy", trap_slot)
	var outcome := "%d Hull · %d Shields" % [int(report.target), int(report.get("absorbed", 0))]
	if defensive:
		outcome = "+%d Shields" % report.shields_gained if not modifier.shields_disabled() else "Shields offline"
	$LastActionLabel.text = "Resource Overdrive · " + outcome
	$ModifierDisplay.announce(("SHIELD SURGE · " if defensive else "OVERDRIVE DISCHARGED · ") + outcome, ink)
	battle_effects.play_changes(visual_before, _both_states(), "", "", 0, true)
	if observer != null: command_resolved.emit(observer.snapshot())
	if not terminal:
		_checkpoint_prototype_turn()
		battle_progress_committed.emit()
	refresh_display()
	if battle_effects.busy: await battle_effects.finished


func _complete_overdrive_turn() -> void:
	if battle_effects.busy:
		await battle_effects.finished
	if battle_effects.cancelling or checkpoint_exit or is_queued_for_deletion():
		return
	resolving_card = false
	if not _check_winner():
		await _finish_turn("player")
	else:
		refresh_display()


func _checkpoint_prototype_turn() -> void:
	if (expedition != null and current_actor == "player" and winner.is_empty()
		and player_hull > 0 and enemy_hull > 0
		and (expedition.uses_skill_grid() or overdrive_triggered or progression_actions.beam != ProgressionActions.Beam.READY)):
		settled_combat = ProgressionCheckpoint.capture(self)


func _interrupt_charged_beam(amount: int) -> void:
	if enemy_hull > 0 and progression_actions.interrupt(amount):
		_show_beam_notice("BEAM DISRUPTED · Enemy will skip its next turn")


func _fire_charged_beam() -> void:
	resolving_card = true
	progression_actions.beam = ProgressionActions.Beam.SPENT
	_show_beam_notice("CHARGED BEAM · Firing")
	refresh_display()
	var travel := 0.0
	if battle_effects.enabled and battle_effects.Preferences.battle_vfx():
		var shot := preload("res://scripts/cards/card_data.gd").new()
		shot.family = "energy"
		shot.effects = {"damage": ProgressionActions.BEAM_DAMAGE}
		travel = await _prepare_beam_presentation("enemy", shot)
		if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
	await battle_effects.fire_before_impact("enemy", travel)
	if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
	_beam_reached_target()
	var before := _both_states()
	var player: Dictionary = before.player.duplicate()
	var shields: int = player.shields
	if modifier.shields_disabled(): player.shields = 0
	ProgressionActions.Modifier.shielded_hit(player, ProgressionActions.BEAM_DAMAGE)
	if modifier.shields_disabled(): player.shields = shields
	apply_ship_snapshot("player", player)
	_apply_hull_report({"target": before.player.hull - player.hull, "target_before": before.player.hull}, "enemy", true)
	battle_effects.play_changes(before, _both_states(), "enemy", "", 0, true)
	_check_winner()
	_card_resolution_presented("enemy", ProgressionActions.BEAM_DAMAGE, false)
	refresh_display()
	if battle_effects.busy: await battle_effects.finished
	await _wait_action_presentation()
	if checkpoint_exit or is_queued_for_deletion() or battle_effects.cancelling: return
	resolving_card = false
	_show_beam_notice("")
	await _finish_turn("enemy")


func _stage_overflow(
	before: Dictionary, determined: Dictionary, report: Dictionary, actor_side: String
) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if (
		not battle_effects.enabled
		or not battle_effects.visual_settings.shield_shatter.shatter_enabled
		or modifier.shields_disabled()
	):
		return events
	for side in ["player", "enemy"]:
		var previous: Dictionary = before[side]
		var result: Dictionary = determined[side]
		var key: String = "actor" if side == actor_side else "target"
		if previous.shields > 0 and result.shields == 0:
			# Use the existing capped damage report, including mixed pierce/self-damage.
			var amount: int = maxi(0, int(report.get(key, 0)))
			if amount > 0:
				result.hull += amount
				events.append({"side": side, "amount": amount})
	return events


func _arm_pending_damage(events: Array[Dictionary], report: Dictionary, side: String, can_interrupt: bool = true,
		presentation: Dictionary = {}) -> void:
	var settings: Resource = battle_effects.visual_settings.shield_shatter
	var updates: Array[Callable] = []
	if not presentation.get("semantic_card", false): updates = battle_effects.shatter_updates
	damage_timeline.arm(
		events,
		settings.shatter_burst_start,
		settings.shatter_total_duration,
		_apply_pending_hull.bind(report, side, can_interrupt, presentation),
		updates,
		func():
			return (
				not battle_effects.enabled
				or battle_effects.cancelling
				or not settings.shatter_enabled
			)
	)


func _apply_hull_report(report: Dictionary, side: String, visuals: bool, can_interrupt: bool = true) -> void:
	var key: String = "actor" if side == "player" else "target"
	var amount: int = int(report.get(key, 0))
	if can_interrupt and side == "player": _interrupt_charged_beam(int(report.get("target", 0)))
	player_hull_damage_taken += amount
	var before: int = int(report.get(key + "_before", player_hull))
	var permanent: int = permanent_damage(before, before - amount, player_hull_capacity)
	if visuals:
		_damage_ftl(permanent)
	else:
		ftl.take_hull_damage(permanent)


func _apply_pending_hull(
	events: Array[Dictionary], visuals: bool, report: Dictionary, side: String, can_interrupt: bool, presentation: Dictionary
) -> void:
	visuals = visuals and is_instance_valid(battle_effects) and not battle_effects.cancelling
	var before: Dictionary = _both_states()
	for event in events:
		set(event.side + "_hull", maxi(0, int(get(event.side + "_hull")) - event.amount))
		var displayed: Dictionary = presentation.get("semantic_hull", {})
		if displayed.has(event.side):
			before[event.side].hull = displayed[event.side]
			if visuals and displayed[event.side] <= 0 and get(event.side + "_hull") <= 0:
				battle_effects.present_feedback(&"destroyed", event.side, event.amount)
	_apply_hull_report(report, side, visuals, can_interrupt)
	if visuals and battle_effects.enabled and not battle_effects.cancelling and not presentation.get("semantic_card", false):
		battle_effects.play_changes(before, _both_states(), "", "", 0, false, false, presentation)
	_check_winner()
	_committed_damage_presented()
	if visuals and not is_queued_for_deletion():
		refresh_display()
	elif not winner.is_empty():
		_record_result()


#endregion

#region Match control


# Latch the terminal transition and rewards once, after all required impact cues.
func _check_winner() -> bool:
	if not winner.is_empty():
		return true
	_sync_systems_failure()
	if is_instance_valid(damage_timeline) and not damage_timeline.pending.is_empty():
		return false
	var result: String = Execution.outcome(_both_states(), systems_failure)
	if not result.is_empty():
		winner = "player" if result.begins_with("win") else ("enemy" if result.begins_with("loss") else "draw")
		result_cause = "hull" if result.ends_with("hull") else "systems_failure"
	if not winner.is_empty():
		enemy_timer.stop()
		_record_result()
	return not winner.is_empty()


func _restart_match() -> void:
	damage_timeline.finish_now(false)
	if expedition != null:
		expedition_restart.emit()
		return
	# Reload the scene that is actually being played (2D or 3D).
	var fresh: Node = load(scene_file_path).instantiate()
	fresh.setup_settings = setup_settings.duplicate(true)
	get_parent().add_child(fresh)
	if get_tree().current_scene == self:
		get_tree().current_scene = fresh
	queue_free()


func _return_to_setup() -> void:
	damage_timeline.finish_now(false)
	if expedition != null:
		expedition_exit.emit()
		return
	var setup = load("res://scenes/battle_setup.tscn").instantiate()
	setup.initial_settings = setup_settings.duplicate(true)
	get_parent().add_child(setup)
	get_tree().current_scene = setup
	queue_free()


# Resolve combat escape as a player win, without generating a new star system here.
func _warp_out() -> void:
	if GuidedBattle.expected_slot(self) >= 0: return
	if (
		current_actor != "player"
		or _presentation_locked()
		or resolving_card
		or not damage_timeline.pending.is_empty()
		or battle_effects.busy
		or not winner.is_empty()
	):
		return
	if _check_winner() or not ftl.can_warp():
		refresh_display()
		return
	hud.close_panels(true)
	winner = "player"
	escaped_by_ftl = true
	_record_result()
	enemy_timer.stop()
	$LastActionLabel.text = battle_setup.emp_victory_message if battle_setup != null and not battle_setup.emp_victory_message.is_empty() else "EMP Pulse complete — escaped!"
	battle_effects.present_feedback(&"emp", "player", 7, false)
	_begin_emp_presentation()
	refresh_display()


func _begin_emp_presentation() -> void:
	hud.emp_interference()


func _damage_ftl(amount: int) -> void:
	if ftl.take_hull_damage(amount):
		$ModifierDisplay.ftl_offline()


func _continue_encounter() -> void:
	damage_timeline.finish_now(false)
	if winner != "player" or player_hull <= 0 or resolving_card or battle_effects.busy or _presentation_locked():
		return
	$MatchResult/Panel/Continue.disabled = true
	if expedition != null:
		expedition_continue.emit()
		return
	var fresh = load(scene_file_path).instantiate()
	fresh.setup_settings = setup_settings.duplicate(true)
	fresh.setup_settings.modifier = next_modifier
	fresh.player_hull_capacity = player_hull_capacity
	fresh.enemy_hull_capacity = enemy_hull_capacity
	fresh.continuation_hull = mini(player_hull, player_hull_capacity)
	fresh.encounter_number = encounter_number + 1
	fresh.salvage = salvage
	fresh.battles_won = battles_won
	fresh.pending_resource_bonus = TACTICAL_RESOURCES if tactical_victory() else 0
	fresh.pending_shield_bonus = STRATEGIC_SHIELDS if strategic_victory() else 0
	get_parent().add_child(fresh)
	get_tree().current_scene = fresh
	queue_free()


#endregion

#region Display and allocation


# Render detached state; combat transitions and rewards are committed by their owners.
# Layout helpers below override scene offsets on resize, so inspect them before moving scene controls.
func refresh_display() -> void:
	_update_overdrive()
	hud.refresh(_display_snapshot())
	if is_instance_valid(card_focus): card_focus.synchronize()
	for slot in range(card_slots.size()):
		var view: Control = get_node(card_slots[slot])
		view.visible = not interface_motion.flights.has(slot)
		view.self_modulate.a = 0.0 if hand.cards[slot] == null else 1.0
	if $MatchResult.visible and not result_music_started and _result_music_allowed():
		result_music_started = true
		# Start music only when the result is revealed, after combat presentation.
		get_node("/root/Music").play_result(winner == "player", enemy_ship_data.enemy_rank if enemy_ship_data != null else 0)


func _result_music_allowed() -> bool:
	return true


func _present_replacement(slot: int, fade_played := true) -> void:
	var motion = $CardMotion
	if winner.is_empty() and motion.settings.enabled and interface_motion.replacement(slot, _shown_card(hand.cards[slot])):
		if fade_played: motion.fade_played_player()


func _card_preview(card: Resource, side: String) -> Resource:
	var preview: Resource = modifier.preview(card)
	var ship = _player_state if side == "player" else _enemy_state
	if card != null and (ship.active_effects.has("discount") or ship.active_effects.has("tax")):
		var cost := Persistent.cost(card, ship.snapshot())
		if cost != card.cost:
			if preview == card: preview = card.duplicate()
			preview.set_meta("inspection_base", card.get_meta("inspection_base", card))
			preview.set_meta("payable_cost", cost)
	var active_hand = hand if side == "player" else enemy_hand
	if card != null and card.effects.has("hand_tactic") and card.play_again and active_hand.tactical_extra_used:
		if preview == card: preview = card.duplicate()
		preview.set_meta("inspection_base", card.get_meta("inspection_base", card))
		preview.set_meta("tactical_extra_spent", true)
	return preview


func _shown_card(card: Resource, slot := -1) -> Dictionary:
	return _card_display(card, slot, ship_snapshot("player"), modifier.forecast_context())


func _card_display(card: Resource, slot: int, player: Dictionary, context: Dictionary) -> Dictionary:
	var affordable := Execution.can_play(card, false, player, context)
	if affordable and slot >= 0:
		var selected := -1
		var spec: Dictionary = card.effects.get("hand_tactic", {})
		if spec.get("kind") == "replace":
			var targets := Tactics.candidates(hand, slot, spec.get("filter", ""))
			if not targets.is_empty(): selected = targets[0]
		affordable = Tactics.legal(card, slot, false, _hand_action("player", selected))
	return {
		"preview": _card_preview(card, "player"),
		"identity": card,
		"present": card != null,
		"affordable": affordable,
		"jammed": slot >= 0 and slot == hand.locked_slot,
		"ion_glow": modifier.affects_card(card),
		"storm_color": modifier.storm_color(modifier.kind, true)
	}


func _display_snapshot() -> Dictionary:
	# Reuse one authoritative read for legality and system status. Apply
	# display masking only after the summaries are computed.
	var public_ships := _both_states()
	var failure_status := systems_failure.snapshot(public_ships)
	var context: Dictionary = modifier.forecast_context()
	var shown_cards: Array[Dictionary] = []
	for slot in hand.cards.size():
		shown_cards.append(_card_display(hand.cards[slot], slot, public_ships.player, context))
	var scanned: Resource = _card_preview(enemy_hand.revealed_card(), "enemy")
	var intel := ""
	if scanned != null:
		intel = "%s · %d %s · %s" % [scanned.card_name, scanned.payable_cost(), scanned.family.capitalize(), scanned.description]
		if enemy_hand.locked_slot == enemy_hand.revealed_slot: intel += " · Jammed"
	if not _trap_shield_preview.is_empty():
		public_ships[_trap_shield_preview.side].shields = _trap_shield_preview.value
	if command_director != null: command_director.apply_display(public_ships)
	return {
		"player": public_ships.player,
		"enemy": Execution.Traps.public_ship(public_ships.enemy),
		"enemy_intel": intel,
		"scan_duration": "%d enemy %s" % [enemy_hand.reveal_turns, "turn" if enemy_hand.reveal_turns == 1 else "turns"],
		"player_scanned": hand.revealed_card().card_name if hand.revealed_card() != null else "",
		"player_scan_duration": "%d %s" % [hand.reveal_turns, "turn" if hand.reveal_turns == 1 else "turns"],
		"enemy_jammed": enemy_hand.locked_slot >= 0,
		"player_jammed": hand.locked_slot >= 0,
		"player_name": player_ship_data.ship_name if player_ship_data != null else "Player Ship",
		"player_subtitle": (player_ship_data.signature_card.card_name if player_ship_data.signature_card != null
			else player_ship_data.subtitle) if player_ship_data != null else "",
		"enemy_name": enemy_ship_data.ship_name if enemy_ship_data != null else "Enemy Ship",
		"enemy_subtitle": enemy_ship_data.subtitle if enemy_ship_data != null else "Unknown Vessel",
		"combat_other": _other_combat_effects(),
		"presentation_locked": _presentation_locked(),
		"card_input_ready": card_input_ready(false),
		"tactical_selection": CardPreferences.card_interaction() == CardPreferences.CardInteraction.TACTICAL_SELECTION,
		"emp":
		{
			"charge": ftl.charge,
			"charge_target": ftl.charge_target,
			"disabled_turns": ftl.disabled_turns,
			"can_warp": ftl.can_warp()
		},
		"cards": shown_cards,
		"effects_busy": battle_effects.busy,
		"shields_disabled": modifier.shields_disabled(),
		"nebula_miss_rate": modifier.miss_rate if modifier.kind == 4 else 0,
		"attack_advantage": battle_environment.get("mothership_advantage", ""),
		"rewards_text": victory_description(),
		"resource_bonus_earned": awarded_resource_bonus,
		"shield_bonus_earned": awarded_shield_bonus,
		"strategic_summary": strategic_summary,
		"salvage_earned": result_salvage_gained,
		"skill_points_earned": earned_skill_points,
		"card_upgrades_earned": earned_card_upgrades,
		"skill_points_available": expedition.skills.unspent if expedition != null and expedition.uses_skill_grid() else 0,
		"can_develop": expedition != null and expedition.uses_skill_grid() and winner == "player"
			and player_hull > 0 and not expedition.run_ended and expedition.pending_choice.is_empty()
			and expedition.boons.pending.is_empty(),
		"upgrades_available": mini(expedition.upgrades_remaining,expedition.upgrade_candidates().size()) if expedition != null and expedition.pending_choice == "upgrade" else 0,
		"defense_recovery": salvage_rewards.has("recovery"),
		"system_secured": salvage_rewards.has("secured"),
		"homeworld_lost": expedition != null and expedition.is_defense() and expedition.defense != null and expedition.defense.integrity <= 0,
		"mothership_destroyed": (expedition != null and expedition.is_defense()
			and expedition.defense != null and winner == "player"
			and expedition.defense.unit_for(expedition.active_battle).get("mothership", false)),
		"command_collapse": expedition != null and expedition.is_defense() and expedition.defense != null
			and expedition.defense.invasion != null and expedition.defense.invasion.collapsed(expedition.defense),
		"in_expedition": expedition != null,
		"pending_choice": expedition.pending_choice if expedition != null else "",
		"next_modifier_name": modifier.NAMES[next_modifier] if next_modifier >= 0 else "",
		"salvage": salvage,
		"winner": winner,
		"result_cause": result_cause,
		"systems_failure": failure_status,
		"battles_won": battles_won,
		"resolving_card": resolving_card or interface_motion.booting or not damage_timeline.pending.is_empty(),
		"current_actor": current_actor,
		"turn_number": turn_number,
		"escaped_by_ftl": escaped_by_ftl,
		"starting_player_hull": starting_player_hull,
		"result_hull": result_hull,
		"result_recorded": result_recorded,
		"player_hull_damage_taken": player_hull_damage_taken,
		"encounter_number": encounter_number,
	}


func _other_combat_effects() -> Dictionary:
	var rows := BattleHUD.EffectRows
	var skin := BattleHUD.Holo.DEFAULT
	var player: Array = []
	var enemy: Array = []
	if not major_overdrive.linked_resource.is_empty():
		var link: String = major_overdrive.linked_resource
		var detail: String = "%d %s · costs one action · releases next turn" % [ResourceOverdrive.DATA.cost, link.capitalize()]
		if modifier.shields_disabled(): detail += " · Shield Surge disabled"
		player.append(rows.row("Resource Overdrive", detail, major_overdrive.status(), link, battle_effects.overdrive_ink(link), "", "boon"))
	if modifier.kind != 0:
		var title: String = modifier.NAMES[modifier.kind].capitalize()
		var status := BattleHUD.modifier_status(modifier, turn_number)
		var tint: Color = modifier.storm_color(modifier.kind) if modifier.kind in [2, 6, 7] else skin.reward
		var weather := rows.row(title, status if not status.is_empty() else modifier.description(modifier.kind),
			"", "energy", tint)
		weather.tooltip = modifier.description(modifier.kind)
		player.append(weather)
		enemy.append(weather)
	if battle_environment.has("temporal_anomaly"):
		var rift := rows.row("Temporal Rift", "Tier 2 draw chance ×2", "Active", "energy", skin.reward)
		player.append(rift)
		enemy.append(rift)
	if pending_resource_bonus > 0:
		player.append(rows.row(BattleResult.RESOURCE_BONUS_NAME, "Starting resources +%d each" % pending_resource_bonus, "Applied", "resource_store", skin.reward))
	if pending_shield_bonus > 0:
		player.append(rows.row(BattleResult.SHIELD_BONUS_NAME, "Starting Shields +%d" % pending_shield_bonus, "Applied", "shield", skin.friendly))
	if battle_setup != null:
		for title in battle_setup.start_adjustments:
			for key in battle_setup.start_adjustments[title]:
				var value: int = battle_setup.start_adjustments[title][key]
				var icon := "hull" if key == "hull_capacity" else ("shield" if key == "shields" else ("production" if key in MatchRules.PRODUCTION else "resource_store"))
				var label := "Maximum Hull" if key == "hull_capacity" else "Starting " + str(key).capitalize()
				player.append(rows.row(title, "%s %+d" % [label, value], "Applied",
					icon, skin.friendly if value > 0 else skin.hostile))
		if battle_setup.emp_requirement_bonus > 0:
			player.append(rows.row("Mothership defenses", "EMP requires +%d charge" % battle_setup.emp_requirement_bonus, "Active", "energy", skin.hostile, "", "debuff"))
		if battle_setup.emp_charge != 0:
			player.append(rows.row("EMP preparation", "Starting charge %+d" % battle_setup.emp_charge, "Applied", "energy", skin.reward))
	var packages: Dictionary = battle_environment.get("preparations", {})
	var preparation = preload("res://scripts/combat/combat_preparation.gd")
	for side in ["player", "enemy"]:
		var own: Dictionary = packages.get(side, {}).duplicate()
		own.erase("disrupt")
		var target: Array = player if side == "player" else enemy
		if not own.is_empty():
			target.append(rows.row("Combat preparation", "Starting %s" % preparation.summary(own), "Applied", "resource_store", skin.friendly))
		var opposing: String = "enemy" if side == "player" else "player"
		var disrupted: String = packages.get(opposing, {}).get("disrupt", "")
		if not disrupted.is_empty():
			target.append(rows.row("Supply disruption", "Up to −%d starting %s" % [preparation.DISRUPTION, disrupted.capitalize()],
				"Applied", "sabotage", skin.hostile))
	var support: Dictionary = battle_environment.get("friendly_support", {})
	if support.get("source") == "allied_fleet":
		var next_round: int = turn_number + posmod(1 - turn_number, support.interval)
		if next_round <= maxi(1, last_turret_round): next_round += support.interval
		player.append(rows.row("Allied fleet", "%d damage to the enemy" % support.damage, "Round %d" % next_round, "attack", skin.friendly, "", "buff"))
	elif not support.is_empty():
		player.append(rows.row("Kinetic Turret", "%d damage every %d rounds" % [support.damage, support.interval], "Active", "attack", skin.friendly, "", "buff"))
	var advantage: String = battle_environment.get("mothership_advantage", "")
	if advantage.begins_with("orbital_superiority:"):
		player.append(rows.row("Orbital Superiority", "+%d%% attack damage" % roundi(float(advantage.get_slice(":", 1)) * 100.0), "Active", "attack", skin.friendly, "", "buff"))
	if advantage.begins_with("orbital_superiority:"): advantage = advantage.get_slice(":", 2)
	if not advantage.is_empty():
		player.append(rows.row("Mothership advantage", "Attacks bypass Shields" if advantage == "penetration" else "Attack damage ×1.5",
			"Active", "pierce" if advantage == "penetration" else "attack", skin.friendly, "", "buff"))
	match progression_actions.beam:
		ProgressionActions.Beam.CHARGING:
			enemy.append(rows.row("Charged beam", "%d damage. Hull hits can disrupt it." % ProgressionActions.BEAM_DAMAGE,
				"Next enemy turn", "attack", skin.hostile, "", "buff"))
		ProgressionActions.Beam.DISRUPTED:
			enemy.append(rows.row("Disrupted beam", "Enemy skips its next turn", "Next enemy turn", "sabotage", skin.hostile, "", "debuff"))
	if ftl.disabled_turns > 0:
		player.append(rows.row("EMP offline", "EMP cannot be used", "%d turns" % ftl.disabled_turns, "energy", skin.hostile, "", "debuff"))
	if player_ship_data != null and not is_zero_approx(player_ship_data.ftl_resistance):
		var reduction := roundi(player_ship_data.ftl_resistance * 100.0)
		player.append(rows.row("EMP resilience", "Hull-hit EMP disruption chance %+d%%" % -reduction,
			"Active", "energy", skin.friendly if reduction > 0 else skin.hostile, "", "buff" if reduction > 0 else "debuff"))
	for side in ["player", "enemy"]:
		var remaining: int = systems_failure.remaining[side]
		if remaining < 0: continue
		var rows_for_side: Array = player if side == "player" else enemy
		rows_for_side.append(rows.row("Systems Failure", "Restore production before combat systems fail",
			"%d %s" % [remaining, "turn" if remaining == 1 else "turns"], "sabotage", skin.hostile, "", "debuff"))
	return {"player": player, "enemy": enemy}


# Control nodes use editor-visible anchors; these decorative lines are Node2Ds.
func _fit_board_lines() -> void:
	hud.fit_board_lines(size, mode_rule_origin, hand_rule_origin)
	_fit_combat_controls()


func _fit_combat_controls() -> void:
	hud.fit_combat_controls(_battle_bounds())
	_fit_allocation_button()
	if not major_overdrive.linked_resource.is_empty():
		_update_overdrive()


func _fit_allocation_button() -> void:
	if not is_instance_valid(allocation_button):
		return
	var bounds := _battle_bounds()
	preload("res://scripts/ui/battle_layout.gd").fit(self, settings_button, allocation_button, bounds)
	allocation_popup.fit()
	hud.fit_side_panels(self)
	if is_instance_valid(interface_motion): interface_motion.fit_deck(bounds)


func _battle_bounds() -> Rect2:
	var layout := preload("res://scripts/ui/battle_layout.gd")
	return layout.safe_bounds(size, layout.safe_insets(self))


func _defense_flank_offset() -> float:
	return absf($EnemyShip.position.x - $PlayerShip.position.x) * 0.5


func _setup_allocation() -> void:
	hand.configure_player_allocation(allocation_settings.matching_draw_weight)
	allocation_popup = preload("res://scripts/ui/power_allocation_popup.gd").new()
	add_child(allocation_popup)
	allocation_button = Button.new()
	allocation_button.name = "PowerAllocation"
	allocation_button.custom_minimum_size = preload("res://scripts/ui/battle_layout.gd").BUTTON_SIZE
	var skin := preload("res://scripts/ui/holographic/skin.gd")
	allocation_button.toggle_mode = true
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var frame := skin.frame("focus" if state == "focus" else "status.allocation", skin.DEFAULT.friendly,
			"pressed" if state == "hover_pressed" else state)
		frame.set_content_margin_all(skin.DEFAULT.compact_padding)
		allocation_button.add_theme_stylebox_override(state, frame)
	add_child(allocation_button)
	allocation_popup.bind_anchor(allocation_button)
	allocation_popup.mode_selected.connect(_select_allocation)
	allocation_button.pressed.connect(func():
		hud.close_panels()
		allocation_popup.toggle(hand.allocation_mode, hand._allocation_multiplier))
	_select_allocation("balanced")


func _select_allocation(mode: String) -> void:
	if is_instance_valid(damage_timeline) and not damage_timeline.pending.is_empty():
		return
	var changed: bool = hand.allocation_mode != mode
	if not hand.select_allocation(mode):
		return
	if hud != null:
		hud.close_panels()
	if changed: BattleSound.space(&"allocate", self)
	allocation_popup.set_mode(mode)


#endregion

#region Results


func tactical_victory() -> bool:
	if result_recorded:
		return earned_tactical
	return winner == "player" and player_hull > starting_player_hull


func strategic_victory() -> bool:
	if result_recorded:
		return earned_strategic
	var player_total: int = player_synthesizer + player_reactor + player_quarters
	var enemy_total: int = enemy_synthesizer + enemy_reactor + enemy_quarters
	return winner == "player" and player_total > enemy_total


func victory_description() -> String:
	if winner != "player":
		return strategic_summary
	var lines: PackedStringArray = []
	var bonuses: PackedStringArray = []
	var result := battle_result()
	if expedition != null:
		if expedition.is_defense():
			if salvage_rewards.has("standard"):
				lines.append("Standard reward · +%d Salvage" % salvage_rewards.standard)
			if salvage_rewards.has("victory"):
				lines.append("Defense victory bonus · +%d Salvage" % salvage_rewards.victory)
			if salvage_rewards.has("recovery"):
				lines.append("Allied EMP recovery · +%d Salvage" % salvage_rewards.recovery)
			if salvage_rewards.has("secured"):
				lines.append("System secured · +%d Salvage" % salvage_rewards.secured)
			if salvage_rewards.has("extraction"):
				lines.append("Mining extraction · +%d Salvage" % salvage_rewards.extraction)
			if salvage_rewards.has("evacuation"):
				lines.append("Civilian evacuation · +%d Salvage" % salvage_rewards.evacuation)
		else:
			var destruction: int = (result_salvage_gained - int(salvage_rewards.get("operation", 0))
				- int(salvage_rewards.get("engineering", 0))) if expedition_result_committed else expedition.victory_salvage(result)
			lines.append("🪨 +%d Salvage" % destruction)
			if salvage_rewards.has("operation"):
				lines.append("Warzone secured · +%d Salvage" % salvage_rewards.operation)
		var upgrades: int = expedition.battle_upgrade_count(result)
		if earned_skill_points > 0:
			lines.append("+%d Skill Point%s" % [earned_skill_points, "" if earned_skill_points == 1 else "s"])
		if earned_card_upgrades > 0:
			lines.append("+%d Card Upgrade%s · Grid complete" % [earned_card_upgrades, "" if earned_card_upgrades == 1 else "s"])
		if not expedition.uses_skill_grid() and upgrades > 0 and not lines.is_empty():
			lines[0] += " · Upgrade %d cards" % upgrades
		if salvage_rewards.has("engineering"):
			lines.append("Engineering · +%d Salvage" % salvage_rewards.engineering)
		if expedition_result_committed and expedition.hull != result_hull:
			lines.append("Hull available for exploration · %d" % expedition.hull)
		var elite_bonus: int = expedition.elite_resource_reward(result)
		if elite_bonus > 0:
			bonuses.append("Elite: " + _resource_reward_text(elite_bonus))
	elif not escaped_by_ftl:
		lines.append("🪨 +%d Salvage" % DESTRUCTION_SALVAGE)
	var resource_bonus := awarded_resource_bonus if result_recorded else (result.tactical_resources if tactical_victory() else 0)
	var shield_bonus := awarded_shield_bonus if result_recorded else (result.strategic_shields if strategic_victory() else 0)
	if resource_bonus > 0:
		bonuses.append(BattleResult.RESOURCE_BONUS_NAME + ": " + _resource_reward_text(resource_bonus))
	if shield_bonus > 0:
		bonuses.append(BattleResult.SHIELD_BONUS_NAME + ": 🛡️ +%d" % shield_bonus)
	if not bonuses.is_empty():
		if expedition != null:
			bonuses[0] = "Next battle · " + bonuses[0]
		else:
			lines.append("Next battle")
		lines.append_array(bonuses)
	if expedition != null and expedition.is_defense() and expedition.defense != null:
		if expedition.defense.mothership_destroyed() and not expedition.defense.complete and expedition.defense.unit_for(expedition.active_battle).get("mothership", false):
			lines.append("Clear remaining threats to secure the system.")
	if not strategic_summary.is_empty():
		lines.append(strategic_summary)
	return "\n".join(lines)


func _resource_reward_text(amount: int) -> String:
	return "🛠️ +%d · ⚡ +%d · 👥 +%d" % [amount, amount, amount]


func _record_result() -> void:
	if winner.is_empty() or result_recorded or checkpoint_exit:
		return
	var salvage_before: int = salvage
	# Freeze combat rewards at the authoritative result boundary.
	earned_tactical = tactical_victory()
	earned_strategic = strategic_victory()
	result_hull = player_hull
	result_recorded = true
	for active_hand in [hand, enemy_hand]: active_hand.reset_tactics()
	for ship in [_player_state, _enemy_state]:
		ship.armed_trap.clear()
		ship.active_effects.clear()
		ship.combat_history.clear()
	if winner == "player":
		battles_won += 1
		if expedition != null and not expedition.is_defense():
			salvage += expedition.victory_salvage(battle_result())
		elif expedition == null and not escaped_by_ftl:
			salvage += DESTRUCTION_SALVAGE
	if expedition == null and winner == "player":
		awarded_resource_bonus = TACTICAL_RESOURCES if earned_tactical else 0
		awarded_shield_bonus = STRATEGIC_SHIELDS if earned_strategic else 0
	if expedition != null:
		var result := battle_result()
		var before_sp: int = expedition.skills.unspent
		var before_upgrades: int = expedition.skills.upgrades
		if expedition.record_battle(result):
			expedition_result_committed = true
			awarded_resource_bonus = result.awarded_resource_bonus
			awarded_shield_bonus = result.awarded_shield_bonus
			salvage = result.salvage
			salvage_rewards = result.salvage_rewards
			if expedition.uses_skill_grid():
				# Include rewards committed by the same transaction, such as system completion.
				earned_skill_points = maxi(0, expedition.skills.unspent - before_sp)
				earned_card_upgrades = maxi(0, expedition.skills.upgrades - before_upgrades)
			strategic_summary = result.strategic_summary
	result_salvage_gained = maxi(0,salvage-salvage_before)
	if winner == "player" and player_hull > 0 and expedition == null and next_modifier < 0:
		next_modifier = randi_range(1, modifier.NAMES.size() - 1)


func battle_result() -> BattleResult:
	return BattleAdapter.result(self)


func _sync_expedition_hand() -> void:
	BattleAdapter.sync_hand(hand, expedition.player_pool(), expedition.acquired_draw_weights(), expedition.upgraded_cards, Execution.Traps.occupied(ship_snapshot("player")))


#endregion
