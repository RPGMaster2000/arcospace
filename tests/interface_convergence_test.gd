extends SceneTree

const Board := preload("res://scenes/board_3d.tscn")
const Design := preload("res://scripts/ui/battle_interface_profile.gd")
const Spatial := preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Checkpoint := preload("res://scripts/combat/progression_checkpoint.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1536, 688),
	Vector2i(1560, 720), Vector2i(1680, 720), Vector2i(2560, 1080), Vector2i(686, 384)]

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
	for index in 4: await process_frame


func run() -> void:
	check_hysteresis()
	check_negative_space()
	Preferences.set_ui_motion(0)
	root.size = SIZES[0]
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": 4, "enemy_data": preload("res://ships/enemy/marauder.tres")}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	board.enemy_timer.paused = true
	await settle()
	var start := Checkpoint.capture(board)
	var backdrop_material: ShaderMaterial = board.backdrop_binding._override
	var backdrop: Resource = board.environment_look.profile.backdrop
	var compact := Design.new()
	compact.compact = true
	check(board.audition_interface(compact, false, false), "Compact treatment can be applied to a live board")
	check(board.backdrop_binding._override == backdrop_material
		and backdrop_material.get_shader_parameter("panorama") == backdrop.resolve_panorama(true),
		"Compact treatment selects the compact panorama in the existing scene-local material")
	check(board.audition_interface(Design.new(), false, false), "Full treatment can be restored")
	check(board.backdrop_binding._override == backdrop_material
		and backdrop_material.get_shader_parameter("panorama") == backdrop.resolve_panorama(false),
		"Restoring Full rebinds the authored panorama without recreating the material")
	var saved_glow := Preferences.highlight_glow()
	board.audition_highlight_glow(not saved_glow)
	check(board._highlight_glow_audition == (not saved_glow) and Preferences.highlight_glow() == saved_glow,
		"Glow audition leaves the player preference untouched")
	board.audition_highlight_glow()
	for dimensions in SIZES:
		root.size = dimensions
		await settle()
		var safe: Rect2 = board._battle_bounds()
		var hand: Control = board.hud.cards[0]
		for control: Control in [board.settings_button, board.allocation_button, board._camera_button, board._discard_toggle]:
			check(safe.encloses(control.get_rect()) and control.size.y >= 48.0,
				"%s has a full safe target at %s" % [control.name, dimensions])
			check(control.get_rect().end.x <= hand.position.x or control.get_rect().end.y >= safe.end.y - 115.0,
				"Command stays at the lower rail")
		for shot in 5:
			check(board.set_preview_camera(shot), "Every authored camera is selectable")
			await process_frame
			check_composition(board, dimensions, shot)

	root.size = SIZES[2]
	await settle()
	check(board.set_preview_camera(4), "Confrontation is available across resize")
	check(board.audition_interface(Design.new(), true, true), "Ambient movement can be auditioned")
	board._update_spatial_defense(1.0)
	var line: Node2D = board.hud.callout_lines.player
	check(line.visible and line._points.size() == 3, "The player callout has a visible line")
	var fixed: Vector2 = board.player_hull_label.position
	var camera: Transform3D = board.battle_camera.global_transform
	var mount: Node3D = board._hud_mounts[board.cinematic_director.player]
	var canvas: Rect2 = board.get_node("BattleView").get_rect()
	var first := Spatial.project(board.battle_camera, mount, Vector3.ZERO, canvas)
	for sample in 18:
		board._update_cinematic_drift(0.25)
		board._update_spatial_defense(0.25)
		var projected := Spatial.project(board.battle_camera, mount, Vector3.ZERO, canvas)
		check(line.visible and line._points[2].is_equal_approx(projected), "Drift projects the actual attachment")
		check(board.player_hull_label.position.distance_to(fixed) <= 1.0, "Minor orbit leaves the label in its slot")
	check(not board.battle_camera.global_transform.is_equal_approx(camera)
		and first.distance_to(line._points[2]) > 1.0, "The camera and attachment actually moved")
	var visible_pose: Transform3D = board.battle_camera.global_transform
	var visible_fov: float = board.battle_camera.fov
	board.cinematic_director._begin("heavy_beam", false)
	check(board.battle_camera.global_transform.is_equal_approx(visible_pose) and board.battle_camera.fov == visible_fov,
		"A normal combat shot takes ownership of the currently visible composition")
	board.battle_camera.position += Vector3.ONE
	board.cinematic_director.cancel()
	check(board.battle_camera.global_transform.is_equal_approx(visible_pose) and board.battle_camera.fov == visible_fov,
		"Cancellation restores the exact camera pose and lens captured at handoff")
	board.cinematic_director._begin("convergence_fixture", true)
	board._update_spatial_defense(0.1)
	check(not line.visible and board.player_hull_label.position == fixed, "Scripted ownership retires the line and keeps the HUD")
	board.cinematic_director.cancel()
	check(board.audition_interface(Design.stage09(), false, false), "The baseline audition applies after cancellation")
	check(board.gameplay_shots().size() == 5, "Stage 09 audition retains all four original views and the new overhead view")
	check(not board.get_node("FTLPanel")._radial, "Stage 09 audition restores the previous EMP strip")
	check(not line.visible, "Stage 09 audition retires the revised leader")
	check(Checkpoint.capture(board) == start, "Resizing, orbit, camera ownership and auditions preserve the combat snapshot")
	(board.get_node("BattleView/Viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	await settle()
	print("Interface convergence: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_composition(board: Control, dimensions: Vector2i, shot: int) -> void:
	var hand: Control = board.hud.cards[0]
	var field: Rect2 = board.get_node("BattleView").get_rect()
	var hull: Control = board.player_hull_label
	var enemy: Control = board.enemy_hull_label
	var emp: Control = board.get_node("FTLPanel")
	check(not hull.get_rect().intersects(enemy.get_rect()) and hull.get_rect().end.y < hand.position.y,
		"Primary groups clear each other and the hand")
	check(emp.get_rect().end.y < hand.position.y and emp._radial, "Round EMP stays above the cards")
	var results: Array[Rect2] = []
	for ship: Node3D in [board.cinematic_director.player, board.cinematic_director.enemy]:
		var envelope := Spatial.projected_bounds(board.battle_camera, ship, board._ship_bounds[ship], field)
		check(envelope.has_area() and envelope.end.y <= hand.position.y + 4.0
			and envelope.position.x >= field.position.x - field.size.x * 0.045
			and envelope.end.x <= field.end.x + field.size.x * 0.045, "Hull clears camera safety limits at " + str(dimensions))
		results.append(envelope)
	if shot == 4:
		# The requested 8% wider tangent reduces the prior minimum projected
		# widths by exactly the reciprocal; clearance and safety limits are unchanged.
		check(results[0].size.x / field.size.x >= 0.31 / 1.08 and results[1].size.x / field.size.x >= 0.24 / 1.08
			and results[0].end.x + 0.03 * field.size.x < results[1].position.x,
			"Widened Confrontation retains its proportional hull coverage and separation")


func check_hysteresis() -> void:
	var area := Rect2(0, 0, 600, 400)
	var size := Vector2(100, 60)
	var slots: Array[Vector2] = [Vector2(100, 100), Vector2(300, 100)]
	var exclusions: Array[Rect2] = []
	check(Spatial.stable_slot(Vector2(275, 130), size, area, slots, exclusions, 0, 46.0) == 0,
		"A small improvement does not evict the retained slot")
	check(Spatial.stable_slot(Vector2(350, 130), size, area, slots, exclusions, 0, 46.0) == 1,
		"A materially shorter line selects a better slot")
	exclusions.append(Rect2(slots[0], size))
	check(Spatial.stable_slot(Vector2.INF, size, area, slots, exclusions, 0, 46.0) == 1,
		"Drawer collisions override retention and make fallback deterministic")


func check_negative_space() -> void:
	var area := Rect2(0, 0, 600, 400)
	var extent := Vector2(100, 60)
	var ship := Rect2(180, 90, 240, 180)
	var hulls: Array[Rect2] = [ship]
	var reserved: Array[Rect2] = [Rect2(0, 0, 600, 60)]
	var slots := Spatial.negative_slots(area, extent, ship.position)
	var selected := Spatial.negative_slot(ship.get_center(), extent, area, slots, reserved, hulls, 0, 46.0, true, ship)
	check(selected >= 0 and not Rect2(slots[selected], extent).intersects(ship),
		"A free negative-space slot always wins over the previous overlapping position")
	check(Rect2(slots[selected], extent).position.y >= ship.end.y,
		"Player telemetry prefers a free lower lane")
	var Framing := preload("res://scripts/presentation/cameras/camera_framing.gd")
	var frame := Rect2(0, 0, 1, 1)
	check(Framing.thirds_cost(Rect2(0.23, 0.56, 0.2, 0.2), Rect2(0.57, 0.23, 0.2, 0.2), frame)
		< Framing.thirds_cost(Rect2(0.02, 0.02, 0.2, 0.2), Rect2(0.78, 0.02, 0.2, 0.2), frame),
		"Composition favours opposing thirds over edge-crowded silhouettes")
