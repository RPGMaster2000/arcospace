extends SceneTree

const Board := preload("res://scenes/board_3d.tscn")
const Design := preload("res://scripts/ui/battle_interface_profile.gd")
const Spatial := preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Checkpoint := preload("res://scripts/combat/progression_checkpoint.gd")
const Rustjack := preload("res://ships/enemy/rustjack.tres")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func settle() -> void:
	for frame in 4: await process_frame


func tap(control: Control, touch := false) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func run() -> void:
	check_resolver()
	Preferences.set_ui_motion(0)
	root.size = Vector2i(1280, 720)
	var board := Board.instantiate()
	board.interface_design = Design.new()
	board.setup_settings = {"player_ship": 0, "enemy_data": Rustjack}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate()
	board.get_node("CardMotion").settings.enabled = false
	root.add_child(board)
	await settle()
	board.enemy_timer.paused = true
	var view := board.get_node("BattleView") as SubViewportContainer
	var target := view.get_node("Viewport") as SubViewport
	var start := Checkpoint.capture(board)
	for dimensions in [Vector2i(1280, 720), Vector2i(1680, 720), Vector2i(686, 384)]:
		root.size = dimensions
		await settle()
		check(view.size.is_equal_approx(board.size) and target.size == Vector2i(view.size),
			"Continuous 3D canvas follows the board at " + str(dimensions))
		var safe: Rect2 = board._battle_bounds()
		for card: Control in board.hud.cards:
			check(safe.encloses(card.get_rect()) and not card.get_node("DiscardButton").visible,
				"Main hand is legible and footer-free inside the safe area")
		var hull := board.player_hull_label as Control
		var shield := board.player_shields_label as Control
		var enemy := board.enemy_hull_label as Control
		var hand := board.hud.cards[0] as Control
		check(hull.get_rect().merge(shield.get_rect()).end.y < hand.position.y
			and not hull.get_rect().intersects(enemy.get_rect()), "Defense readouts clear one another and the hand")
		check(not board.allocation_popup.panel.get_rect().intersects(board.get_node("FTLPanel").get_rect()),
			"Power allocation's flyout clears the EMP readout")
		if board.hud.integrated_resources:
			check(board.player_synthesizer_label.text.begins_with("/") and not board.get_node("PlayerResource1/ProductionBadge").visible,
				"Production and reserve share a line in the integrated strip")
		for i in 4:
			check(board.set_preview_camera(i), "All four views remain available")
			await process_frame
			for ship: Node3D in [board.cinematic_director.player, board.cinematic_director.enemy]:
				var projected := Spatial.project(board.battle_camera, ship, Vector3.ZERO, view.get_rect())
				check(board._flight_frame().grow(12.0).has_point(projected), "Ship center clears the hand in every view")
	check(Checkpoint.capture(board) == start, "Resizing and camera selection leave combat state intact")
	root.size = Vector2i(1280, 720)
	await settle()
	check_drift(board)
	check(Checkpoint.capture(board) == start, "The interface and drift never modify combat state")
	await check_discard(board)
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	await settle()
	print("Spatial interface: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_resolver() -> void:
	var safe := Rect2(20, 40, 540, 300)
	var extent := Vector2(100, 44)
	var fallback := Vector2(34, 260)
	var none: Array[Rect2] = []
	check(Spatial.resolve(Vector2.INF, extent, Vector2.ZERO, safe, fallback, none) == fallback,
		"Missing or offscreen anchor returns a readable fallback")
	check(Spatial.resolve(Vector2(545, 330), extent, Vector2.ZERO, safe, fallback, none) == safe.end - extent,
		"Projected controls clamp as a group")
	var blocked: Array[Rect2] = [Rect2(190, 110, 150, 70)]
	check(Spatial.resolve(Vector2(200, 125), extent, Vector2.ZERO, safe, fallback, blocked) == fallback,
		"Another label has priority over the projected anchor")
	check(Spatial.resolve(Vector2(200, 125), extent, Vector2.ZERO, safe, fallback, none, Vector2.INF, 0.1, true) == fallback,
		"An occluded anchor returns to its home")
	var eased := Spatial.resolve(Vector2(400, 125), extent, Vector2.ZERO, safe, fallback, none, Vector2(150, 125), 0.04)
	check(eased.x > 150.0 and eased.x < 400.0, "Spatial telemetry interpolates toward the projected anchor")


func check_drift(board: Node) -> void:
	check(board.set_preview_camera(0), "Classic is selectable before drift")
	var rest: Transform3D = board.battle_camera.global_transform
	var lens: float = board.battle_camera.fov
	check(board.audition_interface(Design.new(), true, true), "Interface Lab applies a local profile")
	board._update_cinematic_drift(7.5)
	check(not board.battle_camera.global_transform.is_equal_approx(rest)
		and is_equal_approx(board.battle_camera.fov, lens) and board.card_input_ready(), "Drift changes only the idle camera pose")
	var director = board.cinematic_director
	director._begin("spatial_fixture", true)
	var scripted: Transform3D = board.battle_camera.global_transform
	board._update_cinematic_drift(10.0)
	check(board._drift_weight == 0.0 and board.battle_camera.global_transform == scripted,
		"Scripted shots own the camera exclusively")
	director.cancel()
	check(board.battle_camera.global_transform.is_equal_approx(rest), "Cancel restores the gameplay shot")
	board._update_cinematic_drift(0.1)
	check(board._drift_weight > 0.0 and board._drift_weight < 0.12, "Drift eases in after the scripted shot")
	board.audition_interface(Design.new(), true, false)
	board._update_cinematic_drift(7.5)
	check(board.battle_camera.global_transform.is_equal_approx(rest) and board._drift_weight == 0.0,
		"Reduced motion stops ambient camera movement")


func check_discard(board: Node) -> void:
	var toggle := board.get_node("DiscardMode") as Button
	var card := board.hud.cards[0] as Button
	var current: Resource = board.hand.cards[0]
	var before := Checkpoint.capture(board)
	await tap(toggle, true)
	check(board.discard_mode and toggle.text == "Cancel" and toggle.accessibility_name == "Cancel discard"
		and card.get_node("RecoveryValue").visible,
		"Touch opens an explicit resource recovery state")
	check(card.get_node("RecoveryCaption").visible and card.get_node("RecoveryValue").get_theme_font("font").base_font == card.Typography.Price,
		"Recovery uses the same authored tactical type system")
	check(not card.get_node("CostLabel").visible and not card.get_node("DescriptionLabel").visible
		and card.get_node("DiscardButton").text == "Discard",
		"Recovery has one refund readout and one action, without the irrelevant play cost")
	var recovery_style = card.get_theme_stylebox("normal")
	check(recovery_style.bg_color.a == 1.0 and recovery_style.border_color.a == 1.0,
		"An available recovery is opaque and high contrast regardless of play affordability")
	await tap(toggle)
	check(not board.discard_mode and not card.get_node("RecoveryValue").visible and Checkpoint.capture(board) == before,
		"Cancel restores the hand and spends nothing")
	check(card.get_node("CostLabel").visible and card.get_node("DescriptionLabel").visible
		and not card.get_node("RecoveryCaption").visible and not card.get_node("DiscardButton").visible,
		"Cancel restores every normal face element without a leftover recovery footer")
	var refund := floori(current.cost / 3.0)
	var family: String = current.family
	var resources: int = board.get("player_" + family)
	var damage: int = board.enemy_hull
	var events: Array[bool] = []
	board.action_finished.connect(func(side, discarded):
		if side == "player": events.append(discarded))
	await tap(toggle)
	check(card.get_node("RecoveryValue").text == "+%d\n%s" % [refund, family.capitalize()], "Recovery shows the actual card refund")
	await tap(card, true)
	await settle()
	check(events == [true] and board.get("player_" + family) == resources + refund
		and board.enemy_hull == damage and not board.discard_mode, "Card touch commits exactly one discard and never plays the card")
