extends SceneTree

const Board := preload("res://scenes/board_3d.tscn")
const Catalog := preload("res://resources/presentation/combat_weapons.tres")
const Cards := preload("res://scripts/expedition/faction_doctrines.gd")
const Weapon := preload("res://scripts/effects/weapon_presentation.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Checkpoint := preload("res://scripts/combat/progression_checkpoint.gd")
const Forecast := preload("res://scripts/combat/combat_forecast.gd")
const State := preload("res://scripts/combat/ship_combat_state.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	check(Catalog.styles.size() == 35, "The expanded catalog includes all authored profiles")
	var cards := Cards.card_catalog()
	for card in preload("res://scripts/cards/card_library.gd").TITANIA_HULL_TEST_CARDS:
		cards[card.identity_key()] = card
	check(cards.size() == Catalog.cards.size(), "Every canonical card has one explicit profile assignment")
	for identity: String in cards:
		var card: Resource = cards[identity]
		var style := Catalog.for_card(card)
		check(Catalog.cards.has(identity.get_file().get_basename()) and style != null, "Canonical assignment: " + identity)
		for level in [1, 2]:
			check(Catalog.for_card(card.with_upgrade(level)) == style, "Upgrades retain the style: " + identity)
		check(style.compact_count <= style.count, "Compact budgets stay within Full")
	check(Catalog.for_card(preload("res://cards/experimental/reactive_bastion.tres")) == Catalog.styles[&"counter_salvo"], "Reactive Bastion uses the existing counter-salvo style")
	check(Catalog.for_card(preload("res://cards/experimental/last_stand.tres")) == Catalog.styles[&"execution_beam"], "Last Stand uses a deliberate heavy-damage style")
	var polaron := preload("res://cards/29_polaron_burst.tres")
	var actor := State.new()
	var defender := State.new()
	actor.energy = 50
	var base := Forecast.predict(polaron, actor.snapshot(), defender.snapshot())
	check(base.outcomes.size() > 0 and base.outcomes.all(func(value): return value.damage.get("direct_damage", 0) == 0),
		"Ordinary Polaron feedback has no damaging discharge")
	check(Catalog.for_card(polaron).cue == &"shield_hit", "Polaron carries its field identity into resolved shield feedback")
	check(Catalog.for_card(preload("res://cards/129_shield_discharge.tres")).shield_fed,
		"Shield Discharge draws its charge from the fitted shield surface")
	check(not Catalog.for_card(preload("res://cards/12_laser_burst.tres")).shield_fed,
		"Ordinary lasers retain the normal muzzle charge")

	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	Preferences.set_skip_cinematics(true)
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": 0, "enemy_data": preload("res://ships/enemy/rustjack.tres")}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	root.add_child(board)
	board.enemy_timer.paused = true
	for frame in 8: await process_frame
	var fx: Node = board.battle_effects
	fx.preview_vfx = true
	fx.reduced_override = 0
	var snapshot := Checkpoint.capture(board)
	# Exercise every authored delivery and both quality budgets, not only missiles.
	for key: StringName in Catalog.styles:
		var profile := Catalog.styles[key]
		for compact in [false, true]:
			var effect := Weapon.new()
			effect.configure({"style": profile, "family": profile.family}, compact)
			board.cinematic_director.player.get_parent().add_child(effect)
			var origin := Vector3.ZERO
			var contact := Vector3(3.0, 0.4, -2.0)
			for progress: float in [0.0, 0.35, 0.8, 1.0]:
				effect.update_discharge(origin, contact, progress)
				check(effect.contact.is_equal_approx(contact) and effect.global_position.is_equal_approx(origin),
					"Shared contact for %s / compact %s" % [key, compact])
			check(effect.packets.size() == (profile.compact_count if compact else profile.count),
				"Authored packet budget for %s / compact %s" % [key, compact])
			effect.hide()
			effect.queue_free()
	await process_frame
	var events: Array = []
	fx.weapon_presented.connect(func(side, family): events.append([side, family]))
	for side in ["player", "enemy"]:
		for compact in [false, true]:
			var style := Catalog.styles[&"missile_swarm"]
			var options := {"style": style, "family": style.family, "compact": compact, "intercept": true, "magnitude": 14}
			var shot: Tween = fx._play_direct_damage(side, 0.45, false, false, 1, options)
			shot.pause()
			check(not fx.active_beam.visible, "Charge precedes discharge")
			shot.custom_step(0.31)
			var weapon := fx.active_beam as Weapon
			check(weapon.visible and weapon.packets.size() == (2 if compact else 4), "Cosmetic salvo respects the quality budget")
			var actor_ship: Node3D = board.cinematic_director.player if side == "player" else board.cinematic_director.enemy
			var victim: Node3D = board.cinematic_director.enemy if side == "player" else board.cinematic_director.player
			var origin: Vector3 = fx.ImportedVFX.muzzle_origin(actor_ship, victim)
			var contact: Vector3 = fx.ImportedVFX.weapon_endpoint(origin, victim, true, true)
			check(weapon.contact.distance_to(contact) < 0.02 and weapon.global_position.distance_to(origin) < 0.02,
				"All missiles share the authored muzzle and resolved contact")
			for packet in weapon.packets:
				check(-packet.position.z <= origin.distance_to(contact), "Packet paths remain before contact")
			fx.cancel_preview()
			await process_frame
			check(not is_instance_valid(weapon) and fx.imported_nodes.is_empty(), "Cancelling removes the whole salvo")
	check(events == [["player", "missile"], ["player", "missile"], ["enemy", "missile"], ["enemy", "missile"]],
		"Cosmetic missile count never multiplies discharge events")
	fx.reduced_override = 1
	var heavy := Catalog.styles[&"torpedoes"]
	var reduced: Tween = fx._play_direct_damage("player", 0.45, false, false, 0,
		{"style": heavy, "family": heavy.family, "intercept": false})
	reduced.pause()
	reduced.custom_step(0.27)
	check(fx.active_beam.packets.size() == heavy.compact_count, "Reduced Motion uses the bounded Compact salvo")
	fx.cancel_preview()
	fx._hit(board.cinematic_director.enemy, true, false, "enemy", false, {}, 12, heavy)
	check(fx.imported_nodes.size() == 1, "Resolved hull feedback owns one profile impact")
	fx.preview_vfx = false
	Preferences.set_battle_vfx(false)
	await process_frame
	check(fx.imported_nodes.is_empty(), "Turning Battle VFX off retires a live profile impact")
	var hidden: Tween = fx._play_direct_damage("player", 0.45, false, false, 0, {"style": heavy, "family": heavy.family})
	hidden.pause()
	hidden.custom_step(0.43)
	check(fx.imported_nodes.is_empty() and hidden.is_valid(), "Battle VFX Off retains the contact interval without allocating the salvo")
	fx.cancel_preview()
	Preferences.set_battle_vfx(true)
	check(Checkpoint.capture(board) == snapshot, "Auditions preserve combat state and RNG")
	(board.get_node("BattleView/Viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	root.get_node("Music").play_track("")
	for frame in 8: await process_frame
	print("Combat weapon profiles: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
