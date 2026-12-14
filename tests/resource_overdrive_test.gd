extends SceneTree

const State = preload("res://scripts/expedition_state.gd")
const Save = preload("res://scripts/persistence/expedition_save.gd")
const Boons = State.MajorBoons
const Drive = preload("res://scripts/combat/resource_overdrive.gd")
const Board = preload("res://scenes/board.tscn")
const Adapter = preload("res://scripts/combat/battle_adapter.gd")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	var expedition := State.new()
	expedition.start(4, rules, 95343, {}, State.SkillProgress.GRID)
	check(expedition.boons.owned.is_empty(), "System 1 starts without Overdrive")
	expedition.ftl_access = true
	expedition._award_system_completion()
	var earned := expedition.skills.earned
	expedition._award_system_completion()
	check(expedition.boons.pending == [Boons.OVERDRIVE] and expedition.skills.earned == earned
		and expedition.salvage == 0 and expedition.skills.upgrades == 0, "One free boon and a pending choice")
	var saved := Save.encode(expedition)
	var loaded: Resource = Save.new().decode(JSON.parse_string(JSON.stringify(saved)), rules)
	check(loaded != null and loaded.boons.pending == [Boons.OVERDRIVE], "Pending choice survives round trip")
	saved.erase("major_boons")
	saved.skill_progression.completed_system = 0
	var migrated: Resource = Save.new().decode(saved, rules)
	check(migrated != null and migrated.boons.pending == [Boons.OVERDRIVE], "Completed pre-boon grid receives choice even before its next jump")
	check(expedition.assign_boon_resource(Boons.OVERDRIVE, "energy"), "Player assigns Reactor")
	check(not expedition.assign_boon_resource(Boons.OVERDRIVE, "crew"), "Assignment is permanent")
	_resolver_checks()
	await _board_checks(expedition)
	expedition.start(4, rules, 95343, {}, State.SkillProgress.GRID)
	check(expedition.boons.owned.is_empty(), "New expedition clears ownership")
	expedition.start(4, rules, 95343)
	expedition.ftl_access = true
	expedition._award_system_completion()
	check(expedition.boons.owned.is_empty(), "Legacy expedition does not acquire the new ability")
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Resource Overdrive: %d failures" % failures)
	quit(1 if failures > 0 else 0)


func _resolver_checks() -> void:
	var actor := {"hull": 50, "hull_capacity": 50, "shields": 2, "energy": 44, "crew": 90, "materials": 90,
		"skill_passives": {"opening_volley": 2, "shield_amplification": 3}}
	var target := {"hull": 50, "hull_capacity": 50, "shields": 15, "energy": 0, "materials": 0, "crew": 0}
	var drive := Drive.new()
	check(not drive.activate(Drive.Mode.ATTACK, actor, false), "Locked ability is rejected")
	drive.linked_resource = "energy"
	check(not drive.activate(Drive.Mode.ATTACK, actor, false), "Alternate rich reserves cannot pay")
	actor.energy = 45
	check(not drive.activate(Drive.Mode.SHIELDS, actor, true) and actor.energy == 45, "Solar Flare disallows Shield Surge payment")
	check(drive.activate(Drive.Mode.ATTACK, actor, false) and actor.energy == 0 and target.hull == 50, "Attack pays now and discharges later")
	drive.end_player_turn()
	check(not drive.activate(Drive.Mode.ATTACK, actor, false) and drive.cooldown == 0, "Paying turn excludes cooldown")
	var released := drive.release(actor, target, false)
	check(target.hull == 25 and target.shields == 0 and released.direct_damage == 40
		and not actor.has("used_skill_passives"), "Shield-first hit leaves the next damaging card passive ready")
	check(drive.release(actor, target, false).is_empty() and drive.cooldown == 10, "Release is one-shot")
	actor.energy = 45
	for remaining in range(10, 0, -1):
		check(drive.cooldown == remaining and not drive.activate(Drive.Mode.SHIELDS, actor, false), "Shared cooldown blocks either mode")
		drive.end_player_turn()
	check(drive.activate(Drive.Mode.SHIELDS, actor, false), "Ready after ten completed player turns")
	check(drive.release(actor, target, false).shields_gained == 48 and actor.shields == 50, "General Shield restoration skills apply to Surge")
	drive = Drive.new()
	drive.linked_resource = "energy"
	actor.energy = 45
	drive.activate(Drive.Mode.SHIELDS, actor, false)
	check(drive.release(actor, target, true).shields_gained == 0 and drive.cooldown == 10, "A new Solar Flare suppresses a committed Surge")
	drive = Drive.new()
	drive.linked_resource = "energy"
	actor.energy = 45
	drive.activate(Drive.Mode.ATTACK, actor, false)
	actor.hull = 0
	check(drive.release(actor, target, false).is_empty() and target.hull == 25, "Defeated ships never discharge")
	actor.hull = 5
	actor.shields = 0
	target.hull = 10
	target.shields = 0
	var trap: Resource = preload("res://cards/149_retaliation_salvo.tres")
	Drive.Execution.Traps.arm(trap, target, 0, 1)
	var retaliation := drive.release(actor, target, false)
	check(retaliation.has("trap") and actor.hull <= 0 and target.hull <= 0, "Damage retaliation resolves even on a lethal hit")
	check(not target.has("armed_trap"), "Boons can consume a damage-triggered trap exactly once")


func _board_checks(expedition: Resource) -> void:
	Preferences.set_skip_cinematics(true)
	var index: int = expedition.encounters.find_custom(func(entry): return entry.kind == "battle")
	var setup = expedition.prepare_battle(index)
	setup.battle_seed = 7797
	setup.modifier = 0
	setup.environment = {}
	var board := _make_board(expedition, setup)
	await create_timer(0.35).timeout
	board.interface_motion.finish_boot()
	await create_timer(0.8).timeout
	board.player_energy = 90
	board.enemy_hull = 100
	board.enemy_shields = 15
	board.enemy_timer.wait_time = 30.0
	check(board.current_actor == "player" and board.activate_overdrive(Drive.Mode.ATTACK, "energy"),
		"Live activation pays the linked resource during the player's ordinary action")
	var charged: Dictionary = JSON.parse_string(JSON.stringify(board.settled_combat))
	check(Checkpoint.valid(charged) and charged.major_overdrive.paid == 45 and charged.ships.player.energy == 45,
		"Charging checkpoint contains the committed payment")
	if not charged.has("major_overdrive"):
		board.queue_free()
		return
	board.queue_free()
	await process_frame
	var resumed := _make_board(expedition, setup, charged)
	resumed.enemy_timer.wait_time = 30.0
	await process_frame
	check(resumed.current_actor == "enemy" and resumed.player_energy == 45, "Charged resume takes the enemy turn without a second payment")
	resumed.enemy_timer.stop()
	await resumed._finish_turn("enemy")
	check(resumed.current_actor == "player" and resumed.enemy_hull == 75
		and not resumed.resolving_card and resumed.major_overdrive.cooldown == 10,
		"Player can act after next-turn discharge and cooldown starts at ten")
	var settled: Dictionary = JSON.parse_string(JSON.stringify(resumed.settled_combat))
	check(Checkpoint.valid(settled) and settled.major_overdrive.charging == -1, "Release checkpoint has no pending hit")
	resumed.queue_free()
	await process_frame
	var released := _make_board(expedition, setup, settled)
	await process_frame
	check(released.enemy_hull == 75 and released.major_overdrive.cooldown == 10
		and released.major_overdrive.charging == -1, "Settled resume keeps the hit and cooldown without replaying either")
	released.extra_action_requested = true
	check(not released._overdrive_available() and released.major_overdrive.cooldown == 10, "Extra actions do not advance cooldown")
	released.queue_free()
	await process_frame


func _make_board(expedition: Resource, setup: RefCounted, saved: Dictionary = {}) -> Node:
	var board := Board.instantiate()
	board.expedition = expedition
	Adapter.configure(board, setup)
	board.resume_combat = saved
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	return board
