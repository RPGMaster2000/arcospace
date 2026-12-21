extends SceneTree

const Board = preload("res://scenes/board_3d.tscn")
const Field = preload("res://scenes/battlefield_3d.tscn")
const Setup = preload("res://scripts/combat/battle_setup.gd")
const Fixture = preload("res://scripts/ui/semantic_audition.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Attachments = preload("res://scripts/effects/weapon_attachments.gd")
const Reaction = preload("res://scripts/effects/ship_reaction.gd")
const Weapon = preload("res://scripts/effects/weapon_presentation.gd")
const Styles = preload("res://resources/presentation/combat_weapons.tres")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Rustjack = preload("res://ships/enemy/rustjack.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(2)
	if DisplayServer.get_name() != "headless":
		check(RenderingServer.get_current_rendering_method() == OS.get_cmdline_user_args()[0], "Requested backend active")
	var heavy := Reaction.response(Reaction.HULL, 15, 2.0)
	var light := Reaction.response(Reaction.HULL, 15, 0.9)
	var shield := Reaction.response(Reaction.SHIELD, 15, 0.9)
	check(heavy.x < light.x and heavy.z > light.z and shield.x < light.x, "Mass and actual contact type change the physical response")
	await attachments()
	await impulse_curve()
	await projectile_speed()
	for index in [0, 1, 5]:
		var sample: Dictionary = Fixture.WEAPON_CASES[index]
		var old := await exchange(sample, false)
		var directed := await exchange(sample, true)
		for key in old:
			check(old[key] == directed.get(key), "%s preserves %s" % [sample.id, key])
	Preferences.set_ui_motion(0)
	await exchange(Fixture.WEAPON_CASES[2], true, true)
	Preferences.set_ui_motion(2)
	await exchange(Fixture.WEAPON_CASES[7], true)
	await consecutive()
	await cancel_paused()
	root.get_node("Music").play_track("", true)
	root.get_node("Sfx").stop_all()
	for frame in 8: await process_frame
	print("Weapon choreography: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func make_board(player := 0) -> Node:
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": player, "enemy_ship": Ships.ENEMIES.find(Rustjack), "modifier": 0}
	board.normal_battlefield = Field
	board.battle_setup = Setup.new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	var motion := board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate()
	motion.settings.enabled = false
	root.add_child(board)
	board.battle_effects.enabled = true
	board.modifier.configure(0, 4702)
	board.command_director.settings_override = Vector2i(0, 2)
	return board


func attachments() -> void:
	var board := make_board()
	var actor: Node3D = board.battle_effects.get_parent().get_node(board.battle_effects.player_ship_path)
	var target: Node3D = board.battle_effects.get_parent().get_node(board.battle_effects.enemy_ship_path)
	var path := Attachments.new(actor, target, true, true)
	var origin := path.origin()
	var contact := path.hull_point()
	var source_step := Vector3(0.1, 0.2, 0.13)
	var target_step := Vector3(-0.15, 0.17, 0.22)
	actor.global_position += source_step
	target.global_position += target_step
	check(path.origin().is_equal_approx(origin + source_step), "Selected launch attachment follows the source ship")
	check(path.hull_point().is_equal_approx(contact + target_step), "Overflow point stays fixed in moving Hull coordinates")
	var shell: Node3D = target.shield
	var shield_point := shell.to_local(path.endpoint(path.origin()))
	check(absf(shield_point.length() - 1.0) < 0.02 and not path.endpoint(path.origin()).is_equal_approx(path.hull_point()),
		"Shield contact stays on the moved fitted shell and remains distinct from Hull contact")
	board.queue_free()
	await process_frame


func impulse_curve() -> void:
	var board := make_board()
	var ship: Node3D = board.get_node(board.battle_effects.enemy_ship_path)
	var rest: Vector3 = ship.body.position
	var response := Reaction.response(Reaction.HULL, 15, ship.combat_motion_mass())
	var direction := ship.global_basis.x.normalized()
	var pose := ship.create_tween()
	pose.pause()
	ship.animate_combat_impulse(pose, direction, ship.body.to_global(Vector3.UP), response, Color.ORANGE, false, false)
	pose.custom_step(response.z * 0.17)
	check(ship.body.position.x > rest.x and not ship._reaction_rotation.is_equal_approx(Basis.IDENTITY),
		"A localized impact displaces and rotates the body in the incoming direction")
	check(ship.shield.position.is_equal_approx(ship.body.position
		+ (ship._idle_attitude * ship._reaction_rotation) * ship._body_to_shield),
		"The fitted Shield follows the displaced body on the same frame")
	pose.custom_step(response.z)
	check(ship.body.position.is_equal_approx(rest) and ship._reaction_rotation.is_equal_approx(Basis.IDENTITY),
		"The impulse fully recovers without crossing or drifting past its starting pose")
	board.queue_free()
	await process_frame


func projectile_speed() -> void:
	for style in Styles.styles.values():
		if style.delivery not in ["pulse", "rail", "guided", "orb", "pod", "breach"]: continue
		for compact in [false, true]:
			for physical in [false, true]:
				var weapon := Weapon.new()
				weapon.configure({"style": style, "family": style.family, "weapon_choreography": physical}, compact)
				root.add_child(weapon)
				weapon.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 0.5)
				check(not weapon.core.visible and weapon.flight_progress == 0.5, "%s holds the moving projectile before its faster flight" % style.title)
				weapon._fly_packets(0.5)
				var midpoint: Vector3 = weapon.core.position
				weapon.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 0.75)
				check(weapon.core.visible and weapon.core.position.is_equal_approx(midpoint) and weapon.flight_progress == 0.75,
					"%s covers original flight distance in half the time on the unchanged contact clock" % style.title)
				weapon.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 1.0)
				check(not weapon.core.visible and weapon.contact.is_equal_approx(Vector3.FORWARD * 10), "%s completes at the original endpoint" % style.title)
				weapon.free()
		# Resource motion uses the same packet implementation, but retains its original clock.
		var transfer := Weapon.new()
		transfer.configure({"style": style, "family": style.family, "resource_motion": "materials"}, false)
		root.add_child(transfer)
		transfer.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 0.25)
		var original: Vector3 = transfer.core.position
		transfer._fly_packets(0.25)
		check(transfer.core.visible and transfer.core.position.is_equal_approx(original), "Resource packets retain their original travel progress")
		transfer.free()
	for family in [Weapon.PLASMA, Weapon.MISSILE, Weapon.KINETIC]:
		var weapon := Weapon.new()
		weapon.configure({"family": family, "variant": "stage10"}, false)
		root.add_child(weapon)
		weapon.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 0.5)
		check(not weapon.core.visible, "Legacy %s waits for the faster flight" % family)
		weapon.update_discharge(Vector3.ZERO, Vector3.FORWARD * 10, 0.75)
		var expected := 10.0 * lerpf(0.5, 0.25, 0.55 if family == Weapon.MISSILE else 0.1)
		check(weapon.core.visible and is_equal_approx(weapon.core.position.z, -expected), "Legacy %s doubles flight speed" % family)
		weapon.free()
	await process_frame


func exchange(sample: Dictionary, physical: bool, minimal := false) -> Dictionary:
	var board := make_board(sample.get("ship", 0))
	var side: String = sample.get("actor", "player")
	var other := "enemy" if side == "player" else "player"
	Fixture.prepare(board, sample, side, 0)
	board.command_director.weapon_choreography_enabled = physical
	var results: Array = []
	var settlements: Array = []
	var deliveries: Array[String] = []
	var ordered_contacts: Array[String] = []
	board.command_resolved.connect(func(outcome): results.append(outcome))
	board.action_finished.connect(func(actor, _discard): settlements.append(actor))
	board.battle_effects.weapon_presented.connect(func(_actor, family): deliveries.append(family))
	board.command_director.beat_presented.connect(func(event):
		if event.kind in ["shield_absorption", "hull_damage"]: ordered_contacts.append(event.kind))
	var recipient: Node3D = board.get_node(board.battle_effects.enemy_ship_path if other == "enemy" else board.battle_effects.player_ship_path)
	var actor: Node3D = board.get_node(board.battle_effects.player_ship_path if side == "player" else board.battle_effects.enemy_ship_path)
	var rest: Vector3 = recipient.body.position
	var actor_impulse: int = actor._reaction_id
	var recipient_impulse: int = recipient._reaction_id
	var settled: bool = await board._act(side, 0, false)
	check(settled and results.size() == 1 and settlements == [side], "%s commits and settles once" % sample.id)
	check(not board.command_director.active and board.battle_effects.imported_nodes.is_empty()
		and board.battle_effects._weapon_jobs.is_empty() and board.damage_timeline.pending.is_empty(),
		"%s clears its delivery, reaction and overflow state" % sample.id)
	if physical:
		check(recipient.body.position.is_equal_approx(rest), "%s returns to the starting Hull pose" % sample.id)
		var blocked: bool = sample.id == "blocked"
		check((actor._reaction_id > actor_impulse) == not minimal and (
			recipient._reaction_id > recipient_impulse) == (not minimal and not blocked),
			"%s dispatches impulses for the motion profile and realized impact" % sample.id)
		var expected := ["shield_absorption"] if sample.id == "rail-light" else (
			["hull_damage"] if sample.id == "plasma" else ["shield_absorption", "hull_damage"])
		if sample.id == "pulse-overflow": expected.append("hull_damage")
		if blocked: expected.clear()
		check(ordered_contacts == expected and deliveries.size() == (2 if sample.id == "pulse-overflow" else 1),
			"%s presents only the resolved contacts in order" % sample.id)
	var snapshot: Dictionary = {"ships": board._both_states(), "events": results,
		"rng": [board.modifier.rng.state, board.hand.rng.state, board.enemy_hand.rng.state],
		"hands": [board.hand.cards, board.enemy_hand.cards].map(func(cards): return cards.map(func(card):
			return card.identity_key() if card != null else "")), "actor": board.current_actor, "round": board.turn_number}
	board.queue_free()
	await process_frame
	return snapshot


func consecutive() -> void:
	var board := make_board()
	board.command_director.settings_override = Vector2i(0, 2)
	Fixture.prepare(board, Fixture.WEAPON_CASES[0], "player", 0)
	board.enemy_hand.cards[0] = Fixture.WEAPON_CASES[4].card
	var sides: Array[String] = []
	board.action_finished.connect(func(side, _discard): sides.append(side))
	check(await board._act("player", 0, false), "First weapon command settles on the live board")
	check(await board._act("enemy", 0, false), "Enemy follows on the same board")
	check(sides == ["player", "enemy"] and board.battle_effects.imported_nodes.is_empty()
		and board.battle_effects._weapon_jobs.is_empty(), "Consecutive sides retire both independent delivery lifecycles")
	board.queue_free()
	await process_frame


func cancel_paused() -> void:
	var board := make_board()
	Fixture.prepare(board, Fixture.WEAPON_CASES[1], "player", 0)
	board.command_director.settings_override = Vector2i(2, 0)
	var commits: Array = []
	board.command_resolved.connect(func(events): commits.append(events))
	board._act("player", 0, false)
	var deadline := Time.get_ticks_msec() + 8000
	while not is_instance_valid(board.battle_effects.active_beam) and Time.get_ticks_msec() < deadline: await process_frame
	check(is_instance_valid(board.battle_effects.active_beam) and board.command_director.toggle_pause(),
		"An in-progress delivery can be paused")
	await create_timer(0.13).timeout
	check(commits.is_empty(), "Holding the delivery clock cannot commit damage early")
	board.checkpoint_exit = true
	board.battle_effects.cancel_preview()
	await process_frame
	check(commits.is_empty() and board.battle_effects.imported_nodes.is_empty()
		and board.battle_effects._weapon_jobs.is_empty(), "Cancelling a paused exchange drops its presentation and never commits it")
	board.queue_free()
	await process_frame


func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error(message)
