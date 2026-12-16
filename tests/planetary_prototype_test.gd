extends SceneTree
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const Feedback = preload("res://scripts/prototypes/planetary_feedback.gd")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Plating = preload("res://cards/01_shield_plating.tres")
const Upgrade = preload("res://cards/04_synthesizer_upgrade.tres")
const Laser = preload("res://cards/12_laser_burst.tres")
const Trap = preload("res://cards/147_threat_response.tres")
const Orders = preload("res://cards/134_emergency_orders.tres")
const Tactic = preload("res://cards/159_adaptive_planning.tres")
const Scene = preload("res://scenes/prototypes/planetary_assault.tscn")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func fresh() -> Model:
	var result := Model.new()
	root.add_child(result)
	result.configure(Ships.PLAYERS[0], Ships.ENEMIES[0], [], 42)
	for side in ["player", "enemy"]:
		for family in ["materials", "energy", "crew"]: result.shared[side][family] = 50
	return result

func run() -> void:
	var model := fresh()
	check(model.hands.player.card_pool == Ships.PLAYERS[0].starting_cards, "Full selected ship deck is retained")
	check(model.lanes.all(func(lane): return lane.progress == 0.0), "Asymmetric landing starts at zero")
	model.hands.player.cards[0] = Plating
	var before: Dictionary = model.shared.player.duplicate()
	check(not model.play("player", 0, 1, false).is_empty(), "Existing mixed-effect card resolves")
	check(model.lanes[1].player.shields == 12 and model.lanes[0].player.shields == 8 and model.lanes[2].player.shields == 8, "Armor local only")
	check(model.shared.player.materials == before.materials - 3 and model.shared.player.crew == before.crew + 2, "Mixed card updates shared wallet once")
	model.hands.player.cards[1] = Upgrade
	check(not model.play("player", 1, 0, false).is_empty(), "Existing production card resolves")
	check(model.shared.player.synthesizer == before.synthesizer + 1 and model.snapshot("player", 2).synthesizer == before.synthesizer + 1, "Production shared across all lanes")
	model.hands.player.cards[2] = Orders
	check(model.play("player", 2, 0, false).get("extra", false), "Play Again retained")
	model.hands.player.cards[3] = Laser
	var old_energy: int = model.shared.player.energy
	check(not model.play("player", 3, 2, false).is_empty(), "Discounted attack on another lane")
	check(model.shared.player.energy == old_energy - 3 and model.lanes[2].enemy.shields == 2 and model.lanes[0].enemy.shields == 8, "Global discount and lane-local damage")
	model.hands.player.cards[4] = Trap
	check(not model.play("player", 4, 0, false).is_empty() and model.trap_lane("player") == 0, "One armed trap bound to its lane")
	model.hands.player.cards[5] = Trap
	check(not model.can_use("player", 5, 1, false), "Cannot arm a second trap on another lane")
	model.finish_turn()
	check(model.current_actor == "enemy", "Enemy owns next turn")
	model.hands.enemy.cards[0] = Laser
	var order := model.play("enemy", 0, 0, false)
	check(not order.is_empty(), "Enemy uses original card resolver against a chosen lane")
	check(order.get("card") == Laser.card_name and order.get("paid") == Laser.cost and not order.get("trap", {}).is_empty(), "Presentation report contains actual played card, paid cost and trap reaction")
	check(model.trap_lane("player") == -1 and model.hands.player.cards[4] != null, "Triggered trap refills its original shared-hand slot")
	var prior_materials: int = model.shared.player.materials
	model.finish_turn()
	check(model.current_actor == "player" and model.round_number == 2, "One autonomous exchange per complete round")
	check(model.shared.player.materials == prior_materials + model.shared.player.synthesizer, "One income payment, not one per lane")
	check(model.lanes.all(func(lane): return lane.progress > 0.0), "All surviving formations advance")
	check(model.last_volley.size() == 3 and model.last_volley[0].has("after"), "Round report records each autonomous exchange")
	check(Feedback.formation_delta({"hull": 12, "shields": 4}, {"hull": 8, "shields": 0}) == "-4 HP · -4 ARM", "Feedback displays resolved health and armor deltas")
	model.free()
	model = fresh()
	model.lanes[0].progress = 95.0
	model.lanes[0].enemy.hull = 0
	model.autonomous_round()
	check(model.lanes[0].status == "secured" and model.secured_count() == 1 and model.outcome.is_empty(), "First breach is not instant victory")
	check(model.last_round.contains("Infiltration"), "First breach activates global enemy firepower penalty")
	model.lanes[1].progress = 90.0
	model.lanes[1].enemy.hull = 0
	model.autonomous_round()
	check(model.outcome == "VICTORY", "Two breaches liberate the planet")
	model.free()
	model = fresh()
	model.lanes[0].player.hull = 0
	model.lanes[1].player.hull = 0
	model.autonomous_round()
	check(model.outcome == "DEFEAT" and model.lost_count() == 2, "Only lost formation health fails a lane")
	model.free()
	root.size = Vector2i(1280, 720)
	var scene = Scene.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	check(scene.cards.size() == 6 and scene.lane_buttons.size() == 3 and scene.groups.size() == 3, "Production card views and 3D graybox instantiate")
	scene._select_lane(2)
	check(scene.selected == 2 and scene.lane_buttons[2].button_pressed, "Lane selection reaches HUD")
	scene.feedback.show_order(Laser, "HOSTILE ORDER", false, false, Color.RED)
	await process_frame
	check(scene.feedback.overlay.visible and scene.feedback.face.card_data == Laser, "Hostile reveal uses original card face and description")
	scene.feedback.order_result("-6 ARM")
	check(scene.feedback.result.text == "-6 ARM", "Visible resolved effect replaces preview text")
	scene.feedback.hide_order()
	scene._pass()
	await create_timer(0.1).timeout
	check(scene.busy and scene.model.current_actor == "enemy", "Interactive turn advances to opposing command")
	scene.queue_free()
	await process_frame
	print("Planetary prototype: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
