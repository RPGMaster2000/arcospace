extends SceneTree

const Board = preload("res://scenes/board_3d.tscn")
const Checkpoint = preload("res://scripts/combat/progression_checkpoint.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const Build = preload("res://scripts/build_profile.gd")
const Spatial = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const CardProjection = preload("res://scripts/ui/holographic/card_projection.gd")
const EffectRows = preload("res://scripts/ui/battle_effect_rows.gd")
const Fixture = preload("res://scripts/ui/semantic_audition.gd")
const Framing = preload("res://scripts/presentation/cameras/camera_framing.gd")
const SIZES := [Vector2i(1280, 720), Vector2i(1680, 720), Vector2i(1560, 720), Vector2i(686, 384)]

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func settle() -> void:
	for index in 4: await process_frame


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	var saved_motion := Preferences.ui_motion()
	var saved_fields := Preferences.shield_fields()
	Preferences.set_ui_motion(0)
	Preferences.set_shield_fields(true)
	Build.unlock(Build.DEVELOPER_PIN)
	root.size = SIZES[0]
	var board := make_board(0, preload("res://ships/enemy/marauder.tres"))
	await settle()
	var snapshot := Checkpoint.capture(board)
	await check_public_camera(board)
	var full = board.interface_design.duplicate()
	check(full.command_console and board.hud.console.visible, "The mounted console is the production default")
	for dimensions in SIZES:
		root.size = dimensions
		var quality = full.duplicate()
		quality.compact = dimensions.x < 1000
		board.audition_interface(quality, false, false)
		await settle()
		check_layout(board, dimensions)
		check_camera(board)
		check_lighting(board)
	check(Checkpoint.capture(board) == snapshot, "Viewport, treatment and camera changes preserve the combat snapshot")
	check_shields(board)
	check_utility(board)
	check_status_summary(board)
	await check_hand_projection(board, full)
	await retire(board)
	root.size = SIZES[0]
	board = make_board(2, preload("res://ships/enemy/sentinel_dreadnought.tres"))
	await settle()
	check_camera(board)
	await check_default_shots(board)
	await retire(board)
	Preferences.set_ui_motion(saved_motion)
	Preferences.set_shield_fields(saved_fields)
	print("Battlefield console: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check_public_camera(board: Control) -> void:
	var button: MenuButton = board.get_node("PreviewCamera")
	var popup := button.get_popup()
	Build.lock()
	board.settings_button.menu.developer_settings_changed.emit()
	await settle()
	check(button.visible and not button.flat and not button.disabled,
		"Locked playtest presents a real functional camera button")
	check(popup.item_count == 3 and popup.get_item_text(0) == "Default"
		and popup.get_item_text(1) == "Top Down" and popup.get_item_text(2) == "Over the Shoulder",
		"Locked playtest shows only the three public camera options")
	check(button.text.contains("DEFAULT"), "Public camera button shows the active named view")
	check(not board.set_preview_camera(2), "Locked playtest rejects a developer-only angle")
	if popup.item_count == 3:
		popup.id_pressed.emit(popup.get_item_id(1))
		check(board.battle_camera.global_basis.z.y > 0.90 and button.text.contains("TOP DOWN"),
			"Choosing Top Down mounts a true overhead view and updates the button")
		popup.id_pressed.emit(popup.get_item_id(2))
		check(board.camera_preview_index == 3 and button.text.contains("SHOULDER"),
			"Choosing Over the Shoulder mounts the existing shoulder shot")
	Build.unlock(Build.DEVELOPER_PIN)
	board.settings_button.menu.developer_settings_changed.emit()
	check(popup.item_count >= 7 and board.set_preview_camera(2), "Developer access restores the original extra angles")
	Build.lock()
	board.settings_button.menu.developer_settings_changed.emit()
	check(board.camera_preview_index == 0 and button.text.contains("DEFAULT"),
		"Relocking returns a developer-only camera to Default")
	for dimensions in [Vector2i(1280, 720), Vector2i(1608, 720), Vector2i(804, 360), Vector2i(686, 384)]:
		root.size = dimensions
		await settle()
		var safe: Rect2 = board._battle_bounds()
		var tray: Rect2 = board.hud.console.tray
		tray.position += board.hud.console.position
		check(safe.encloses(button.get_rect()) and button.size.y >= 48.0
			and not button.get_rect().intersects(tray) and not button.get_rect().intersects(board._discard_toggle.get_rect()),
			"Public camera has its own safe touch region at " + str(dimensions))
		popup.id_pressed.emit(popup.get_item_id(1))
		check(board.battle_camera.global_basis.z.y > 0.90 and popup.is_item_checked(1),
			"The overhead selection remains correctly framed and marked after resize at " + str(dimensions))
		var lens: Camera3D = board.battle_camera
		for ship: Node3D in [board.cinematic_director.player, board.cinematic_director.enemy]:
			var center := ship.to_global(ship.measure_hull().get_center())
			check(not lens.is_position_behind(center) and lens.get_viewport().get_visible_rect().has_point(lens.unproject_position(center)),
				"Top Down retains both hull centers inside the visible frame")
		popup.id_pressed.emit(popup.get_item_id(0))
		var banner: Label = board.get_node("EnemyTurnBanner")
		banner.show_enemy_turn(true, board.card_slots)
		await create_timer(0.30).timeout
		var hand: Rect2 = board.hud.cards.front().get_rect().merge(board.hud.cards.back().get_rect())
		check(absf(banner.get_rect().get_center().x - hand.get_center().x) < 0.1 and is_equal_approx(banner.modulate.a, 1.0),
			"Visible enemy-turn text stays centered on the actual resting hand at " + str(dimensions))
		banner.show_enemy_turn(false, board.card_slots)
	root.size = SIZES[0]
	await settle()
	Build.unlock(Build.DEVELOPER_PIN)
	board.settings_button.menu.developer_settings_changed.emit()


func make_board(player: int, enemy: Resource) -> Control:
	var board := Board.instantiate()
	board.setup_settings = {"player_ship": player, "enemy_data": enemy}
	board.normal_battlefield = preload("res://scenes/battlefield_3d.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	board.enemy_timer.paused = true
	return board


func check_layout(board: Control, dimensions: Vector2i) -> void:
	var location := str(dimensions)
	var banner: Label = board.get_node("EnemyTurnBanner")
	var actual_hand: Rect2 = board.hud.cards.front().get_rect().merge(board.hud.cards.back().get_rect())
	check(absf(banner.get_rect().get_center().x - actual_hand.get_center().x) < 0.1,
		"Production enemy-turn banner is geometrically centered on the six resting cards at " + location)
	var hud = board.hud
	var console: Control = hud.console
	var tray := Rect2(console.position + console.tray.position, console.tray.size)
	var first := Rect2(console.position + console.lanes[0].position, console.lanes[0].size)
	var second := Rect2(console.position + console.lanes[1].position, console.lanes[1].size)
	check(is_equal_approx(first.size.x, second.size.x) and not first.intersects(second),
		"Equal defense lanes are separated at " + location)
	for side in ["player", "enemy"]:
		var lane := first if side == "player" else second
		var hull: Control = hud.nodes[side + "_hull_label"]
		var shield: Control = hud.nodes[side + "_shields_label"]
		var segments: Control = hud.nodes[side.capitalize() + "HullBar"]
		check(lane.encloses(hull.get_rect()) and lane.encloses(shield.get_rect())
			and lane.encloses(segments.get_rect()) and lane.position.x >= tray.position.x
			and lane.end.x <= tray.end.x, side + " defense readouts are inside the console at " + location)
		check(not shield.get_rect().intersects(hull.get_rect()) and not shield.get_rect().intersects(segments.get_rect())
			and not hull.get_rect().intersects(segments.get_rect()), side + " defense has no overlap at " + location)
		check(not hud.shield_stack(side).visible and not hud.callout_lines[side].visible,
			side + " has neither a permanent leader nor a shield bar")
	var friendly: Control = board.get_node("FTLPanel")
	var opposing: Control = hud.enemy_emp
	var player_resources: Rect2 = board.get_node("PlayerResource1").get_rect().merge(board.get_node("PlayerResource3").get_rect())
	var enemy_resources: Rect2 = board.get_node("EnemyResource1").get_rect().merge(board.get_node("EnemyResource3").get_rect())
	var emp_safe: Rect2 = board._battle_bounds()
	var emp_width := minf(hud.defense_origins.player.size.x, 244.0)
	check(friendly._horizontal and friendly.visible and not friendly._plate.visible
		and is_equal_approx(friendly.size.x, emp_width)
		and is_equal_approx(friendly.position.x, hud.defense_origins.player.position.x)
		and is_equal_approx(friendly.get_rect().end.y + 3.0, first.position.y)
		and emp_safe.encloses(friendly.get_rect())
		and not friendly.get_rect().intersects(first)
		and emp_safe.encloses(friendly.activation_bounds())
		and not opposing.visible, "Slim shadowless EMP sits above the friendly defense lane with a full input target")
	var trap: Control = hud.header.enemy_trap
	var trap_rect := Rect2(hud.header.enemy.position + trap.position, trap.size * trap.scale)
	check(trap.scale.x >= 1.0 and trap_rect.position.y >= enemy_resources.end.y
		and (is_equal_approx(trap_rect.end.x, enemy_resources.end.x)
			or is_equal_approx(trap_rect.end.x, enemy_resources.end.x - 36.0)),
		"The anonymous trap has a dedicated enlarged slot below the enemy resources")
	check(not trap_rect.intersects(hud.enemy_panel.handle.get_rect())
		and not trap_rect.intersects(hud.enemy_panel.drawer.get_rect()),
		"The status rail and drawer reserve the enemy trap slot")
	var left_status: Rect2 = hud.player_panel.handle.get_rect()
	var right_status: Rect2 = hud.enemy_panel.handle.get_rect()
	var safe: Rect2 = board._battle_bounds()
	check(safe.encloses(left_status) and safe.encloses(right_status)
		and left_status.size.x == 48.0 and right_status.size.x == 48.0
		and is_equal_approx(left_status.get_center().y, right_status.get_center().y)
		and left_status.position.x < player_resources.position.x
		and right_status.end.x > enemy_resources.end.x,
		"Compact mirrored status stacks are aligned to the safe screen edges")
	check(not left_status.intersects(friendly.activation_bounds())
		and not hud.player_panel.drawer.get_rect().intersects(friendly.get_rect())
		and right_status.end.y < console.position.y
		and hud.player_panel.drawer.position.x >= left_status.end.x
		and hud.enemy_panel.drawer.get_rect().end.x <= right_status.position.x,
		"Status stacks and inward drawers clear EMP and the defense console")
	var effects: Node = board.get_node("BattleEffects")
	var tile: Control = board.get_node("PlayerResource1")
	var gain: Rect2 = effects._console_resource_rect(tile, false)
	var production: Rect2 = effects._console_resource_rect(tile, true)
	check(gain.is_equal_approx(tile.get_node("ResourceGlyph").get_rect().merge(tile.get_node("materials").get_rect()))
		and production.is_equal_approx(tile.get_node("synthesizer").get_rect()),
		"Resource gain and production effects use their live telemetry bounds")
	check(board.allocation_button.get_node("ModeGlyph").allocation_icons
		and is_equal_approx(board.allocation_button.get_node("ModeGlyph").glyph_scale, 0.72),
		"Allocation launcher uses smaller authored glyphs without shrinking the button")
	var bounds: Rect2 = board._battle_bounds()
	var keys: Array[Control] = [board.settings_button, board.allocation_button, hud.boon_button, board._camera_button]
	if is_instance_valid(board._lighting_button) and board._lighting_button.visible: keys.append(board._lighting_button)
	if board._discard_toggle.visible: keys.append(board._discard_toggle)
	for key in keys:
		check(bounds.grow(0.1).encloses(key.get_rect()) and key.size.y >= 48.0
			and not key.get_rect().intersects(tray), "%s has its own accessible region at %s" % [key.name, location])
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			check(not keys[i].get_rect().intersects(keys[j].get_rect()),
				"%s and %s do not overlap at %s" % [keys[i].name, keys[j].name, location])
	var card: Control = hud.cards.back()
	var was_visible := card.visible
	card.hide()
	board._fit_combat_controls()
	check(console.tray.size == tray.size and console.position.x == tray.position.x,
		"The defense mounting stays fixed when a card slot is hidden")
	card.visible = was_visible


func check_lighting(board: Control) -> void:
	var rig = board.lighting_rig
	check(rig != null and is_instance_valid(board._lighting_button) and board._lighting_button.visible,
		"Developer lighting selector is available independently of CAM")
	if rig == null: return
	check(board.set_preview_camera(0), "Default tactical camera is selectable")
	var authored: Transform3D = board._authored_pose
	var rest: Transform3D = board._classic_pose
	check(rest.basis.z.y > authored.basis.z.y and rest.basis.z.angle_to(authored.basis.z) < deg_to_rad(5.0),
		"Default tactical camera has a small upward elevation change")
	var snapshot := Checkpoint.capture(board)
	var reference: Dictionary = rig.capture_audition()
	var pose: Transform3D = board.battle_camera.global_transform
	var fov: float = board.battle_camera.fov
	var environment: Environment = rig.world.environment
	var sky: Sky = environment.sky
	var profile = board._lighting_profile
	var key_direction: Vector3 = rig.key.basis.z
	for index in range(1, board.LightingRig.AUDITION_NAMES.size()):
		check(board.set_preview_lighting(index), "Lighting look %d is selectable" % index)
		check(board.lighting_preview_index == index and board._lighting_button.text == "LGT %d" % (index + 1),
			"Selector displays the active lighting look")
		check(board.battle_camera.global_transform.is_equal_approx(pose) and board.battle_camera.fov == fov,
			"Lighting changes do not move the camera")
		check(rig.world.environment == environment and environment.sky == sky and board._lighting_profile == profile,
			"Auditions reuse the existing environment, reflection map and authored profile")
		if index == 1:
			var before_horizontal := Vector2(key_direction.x, key_direction.z).normalized()
			var after_horizontal := Vector2(rig.key.basis.z.x, rig.key.basis.z.z).normalized()
			check(before_horizontal.dot(after_horizontal) < -0.99, "Reverse lighting flips the key azimuth by 180 degrees")
	check(board.set_preview_lighting(0) and rig.capture_audition() == reference,
		"Authored lighting restores exactly with no accumulated changes")
	check(not board.set_preview_lighting(-1) and not board.set_preview_lighting(99),
		"Invalid lighting indices are rejected")
	check(Checkpoint.capture(board) == snapshot, "Lighting auditions preserve combat state")
	board.cinematic_director._begin("lighting_fixture", true)
	check(not board._lighting_button.visible and not board.set_preview_lighting(1),
		"Cinematic ownership hides and locks the lighting selector")
	board.cinematic_director.cancel()


func check_status_summary(board: Control) -> void:
	var ink := Color.WHITE
	var rows := [
		EffectRows.row("Test attack bonus", "", "2 turns", "attack", ink, "", "buff"),
		EffectRows.row("Test guard", "", "Ready", "shield", ink, "", "buff"),
		EffectRows.row("Test tax", "", "1 use", "resource_store", ink, "", "debuff"),
		EffectRows.row("Test storm", "", "Active", "energy", ink),
		EffectRows.row("Unknown trap", "", "Armed", "risk", ink, "", "trap"),
		EffectRows.row("Resource Overdrive", "", "Ready", "energy", ink, "", "boon"),
		EffectRows.row("Spent passive", "", "Used", "shield", ink, "", "buff"),
		EffectRows.row("Starting resources", "", "Applied", "resource_store", ink, "", "buff"),
	]
	var counts := EffectRows.status_counts(rows)
	check(counts == Vector3i(1, 2, 1), "Live summary counts buffs, debuffs and conditions but excludes traps, boons and resolved effects")
	var panel: Control = board.hud.player_panel
	panel.set_status_counts(Vector3i.ZERO)
	var idle: Rect2 = panel.handle.get_rect()
	var reserved: Rect2 = panel.flight_bounds()
	check(idle.size.x >= 44 and idle.size.y >= 44 and idle.size.y <= 48
		and panel._edge_rows[0].visible and not panel._edge_rows[1].visible and not panel._edge_rows[2].visible,
		"Idle handle has a compact touch target without empty effect categories")
	panel.set_status_counts(counts)
	check(panel._edge_counts[0].text == "1"
		and panel._edge_counts[1].text == "2"
		and panel._edge_counts[2].text == "1" and panel._edge_rows[1].visible and panel._edge_rows[2].visible,
		"Each active semantic status count is visible on the edge")
	check(panel.handle.size.y >= idle.size.y and is_equal_approx(panel.handle.get_rect().get_center().y, idle.get_center().y)
		and reserved.encloses(panel.handle.get_rect()), "Active rows expand around the fixed center within the reserved flight footprint")
	panel.set_status_counts(Vector3i(0,1,0))
	check(panel._edge_rows[1].visible and not panel._edge_rows[2].visible, "Only the active effect category appears")
	board.refresh_display()


func check_camera(board: Control) -> void:
	var lens: Camera3D = board.battle_camera
	var player: Node3D = board.cinematic_director.player
	var enemy: Node3D = board.cinematic_director.enemy
	var before: Rect2 = board.hud.console.get_rect()
	check(board.set_preview_camera(3), "Original Over the Shoulder remains selectable")
	var shoulder_fov := lens.fov
	var shoulder_distance := lens.global_position.distance_to(player.global_position)
	if not board.set_preview_camera(5):
		check(false, "Close Pursuit is selectable")
		return
	check(lens.fov >= shoulder_fov + 5.0 and lens.global_position.distance_to(player.global_position) < shoulder_distance,
		"Close Pursuit uses a wider lens and a closer camera")
	check(board.hud.console.get_rect().is_equal_approx(before), "Camera changes leave the console anchored")
	var field: Rect2 = board.get_node("BattleView").get_rect()
	var foreground := Spatial.projected_bounds(lens, player, board._ship_bounds[player], field)
	var opposing := Spatial.projected_bounds(lens, enemy, board._ship_bounds[enemy], field)
	check(is_equal_approx(lens.fov, 55.0) and foreground.get_center().x < opposing.get_center().x,
		"Close Pursuit uses its revised wide lens and keeps the foreground left of the opponent")
	check(opposing.position.x >= field.position.x - 4.0 and opposing.end.x <= field.end.x + 4.0,
		"The distant target remains horizontally readable")
	print("Close Pursuit coverage: %s foreground %.1f%% target %.1f%%" % [
		str(field.size), foreground.intersection(field).size.x / field.size.x * 100.0,
		opposing.intersection(field).size.x / field.size.x * 100.0])
	for ship in [player, enemy]:
		var coverage := Spatial.projected_bounds(lens, ship, board._ship_bounds[ship], field)
		check(coverage.has_area() and coverage.size.x > field.size.x * 0.075
			and coverage.end.y <= before.position.y + 4.0,
			"Close Pursuit keeps %s readable above the console (%s, console %.1f)" % [ship.name, coverage, before.position.y])


func check_default_shots(board: Control) -> void:
	var saved_skip := Preferences.skip_cinematics()
	var saved_motion := Preferences.ui_motion()
	Preferences.set_skip_cinematics(false)
	Preferences.set_ui_motion(2)
	board._drift_enabled = false
	var motion := board.get_node("CardMotion")
	motion.settings = motion.settings.duplicate()
	motion.settings.enabled = false
	check(board.set_preview_camera(0), "Default camera selected for cadence")
	var rest: Transform3D = board._classic_pose
	var rest_fov: float = board._classic_fov
	var lens: Camera3D = board.battle_camera
	var sample: Dictionary = Fixture.CASES[6]
	Fixture.prepare(board, sample, "player", 0)
	check(await board._act("player", 0, true), "Real discard settles without consuming a camera move")
	check(board._default_shot_moves == 0 and lens.global_transform.is_equal_approx(rest), "Discard leaves the resting composition alone")
	for i in board.DEFAULT_SHOT_INTERVAL:
		var side: String = board.current_actor
		Fixture.prepare(board, sample, side, 0)
		check(await board._act(side, 0, false), "Real utility card %d settles" % (i + 1))
		board._update_default_shot(0.0)
		if i < board.DEFAULT_SHOT_INTERVAL - 1:
			check(lens.global_transform.is_equal_approx(rest) and board._default_shot_requested == 0, "Resting shot stays stable before cadence boundary")
	check(board._default_shot_moves == board.DEFAULT_SHOT_INTERVAL and board._default_shot_requested == 1, "Four actual card plays request one camera variation")
	var checkpoint := Checkpoint.capture(board)
	var hud_rect: Rect2 = board.hud.console.get_rect()
	board._update_default_shot(board.DEFAULT_SHOT_SECONDS * .5)
	var interim: Transform3D = lens.global_transform
	check(not interim.is_equal_approx(rest) and not board._default_shot_blend.is_empty(), "First variation eases through intermediate framing")
	board._update_default_shot(board.DEFAULT_SHOT_SECONDS)
	check(board._default_shot_index == 1 and not lens.global_transform.is_equal_approx(interim) and not lens.global_transform.is_equal_approx(rest), "Four moves reach a distinct focused composition")
	check(not is_equal_approx(lens.fov, rest_fov), "Variation also changes the lens")
	check(Checkpoint.capture(board) == checkpoint and board.hud.console.get_rect().is_equal_approx(hud_rect), "Camera variation preserves combat state, RNG and HUD anchors")
	var varied: Transform3D = lens.global_transform
	var varied_fov := lens.fov
	var director = board.cinematic_director
	director._begin("camera_fixture", true)
	# A pending variation must wait for the real cinematic owner.
	board._default_shot_requested = 2
	board._update_default_shot(1.0)
	check(lens.global_transform.is_equal_approx(varied) and is_equal_approx(lens.fov, varied_fov), "Cinematic ownership pauses automatic changes")
	director._finish()
	board._update_default_shot(1.0)
	check(board._default_shot_index == 2 and not lens.global_transform.is_equal_approx(varied), "Next cadence resumes after cinematic settlement")
	Preferences.set_ui_motion(0)
	board._update_default_shot(1.0)
	check(lens.global_transform.is_equal_approx(rest) and is_equal_approx(lens.fov, rest_fov) and board._default_shot_index == 0, "Reduced Motion restores the fixed authored camera")
	Preferences.set_ui_motion(2)
	check(board.set_preview_camera(3), "Over the Shoulder remains explicitly selectable")
	var explicit: Transform3D = lens.global_transform
	for i in 12: board.action_finished.emit("enemy", false)
	board._update_default_shot(2.0)
	check(lens.global_transform.is_equal_approx(explicit) and board.camera_preview_index == 3, "Explicit manual preset is never overridden")
	check(board.set_preview_camera(0), "Manual Default resets cadence")
	Preferences.set_skip_cinematics(true)
	for i in board.DEFAULT_SHOT_INTERVAL: board.action_finished.emit("player", false)
	board._update_default_shot(1.0)
	check(lens.global_transform.is_equal_approx(rest) and board._default_shot_requested == 0, "Skipping cinematics retains the authored default")
	Preferences.set_skip_cinematics(false)
	# Check the production camera recipes at compact and wide viewport fits.
	for dimensions in [Vector2i(1280, 720), Vector2i(1680, 720), Vector2i(804, 360)]:
		root.size = dimensions
		await settle()
		check(board.set_preview_camera(0), "Default fits %s" % str(dimensions))
		var aspect: float = board.get_node("BattleView").size.aspect()
		for index in range(1, board.DEFAULT_SHOTS.size()):
			var shot: Dictionary = board._compose_default_shot(index, board._classic_pose, board._classic_fov)
			check(not (shot.pose as Transform3D).is_equal_approx(board._classic_pose), "Variant %d is distinct at %s" % [index, dimensions])
			check(board._default_shot_fits(shot.pose, shot.fov, aspect), "Variant %d retains both hulls at %s" % [index, dimensions])
	Preferences.set_skip_cinematics(saved_skip)
	Preferences.set_ui_motion(saved_motion)


func check_hand_projection(board: Control, profile: Resource) -> void:
	var checkpoint := Checkpoint.capture(board)
	for dimensions in SIZES:
		root.size = dimensions
		await settle()
		check(board.audition_interface(profile, false, true), "Perspective audition is available")
		await settle()
		var console: Control = board.hud.console
		var card: Control = board.hud.cards[0]
		var normal_lens: Vector2 = card._lens
		var sample := Vector2(17, 42)
		var projected := CardProjection.project(sample, card.size, normal_lens, card._projection_hinge_x())
		var hand_point: Vector2 = card.get_transform() * sample - console.position
		var shared_point: Vector2 = card.get_transform() * projected - console.position
		check(console.hand_lean > 0.0 and card.material == card._projected_material
			and console.project_mount_point(hand_point).is_equal_approx(shared_point),
			"Mount and cards share a common projection at " + str(dimensions))
		var mount := CardProjection.mount_source_rect(console.tray, console.hand_plane, console.hand_lean)
		var top_left: Vector2 = console.project_mount_point(mount.position)
		var top_right: Vector2 = console.project_mount_point(Vector2(mount.end.x, mount.position.y))
		check(top_left.x > console.tray.position.x and top_right.x < console.tray.end.x
			and is_equal_approx(console.lanes[0].position.x, top_left.x)
			and is_equal_approx(console.lanes[1].end.x, top_right.x)
			and is_equal_approx(console.lanes[0].end.y + 2.0, top_left.y),
			"Defense lanes are attached to the narrowed upper mount edge")
		check(is_equal_approx(top_left.y, console.tray.position.y)
			and console.position.y + console.lanes[0].end.y <= card.position.y - 8.0,
			"Projected mount preserves flat deal-packet clearance above the nominal hand")
		for side in ["player", "enemy"]:
			var hull: Control = board.hud.nodes[side + "_hull_label"]
			var shield: Control = board.hud.nodes[side + "_shields_label"]
			var bar: Control = board.hud.nodes[side.capitalize() + "HullBar"]
			check(not hull.get_rect().intersects(bar.get_rect()) and not shield.get_rect().intersects(bar.get_rect())
				and not hull.get_rect().intersects(shield.get_rect()), "Tapered defense telemetry remains separated")
		var tray_before: Rect2 = console.tray
		# Switching presentation faces is cosmetic and must not perform an action.
		card.set_hand_face(true, true, "+3\nEnergy", true, profile.aerospace, profile.card_depth,
			profile.card_edge, profile.tactical_polish, profile.card_padding, profile.hand_lean, profile.exo_card_titles)
		check(card.recovery_face and card.material == card._projected_material
			and card._lens.is_equal_approx(normal_lens) and card._has_point(projected)
			and console.tray == tray_before, "Recovery preserves the same perspective and input plane")
		card.set_armed(true)
		check(card.material == card._projected_material, "Armed disarm face retains the same plane")
		card.set_armed(false)
		board._update_hand_face()
		check(card.material == card._projected_material and not card.recovery_face,
			"Normal card face restores without changing the mount")
		check(board.audition_interface(profile, false, false), "Reduced Motion audition is available")
		await settle()
		check(card.material == null and is_zero_approx(console.hand_lean)
			and console.project_mount_point(console.tray.position).is_equal_approx(console.tray.position),
			"Reduced Motion flattens card and mount together")
	check(Checkpoint.capture(board) == checkpoint, "Perspective changes preserve the combat snapshot")


func check_shields(board: Control) -> void:
	var ship = board.cinematic_director.player
	var origin: Vector3 = board.cinematic_director.enemy.global_position
	var contact: Vector3 = ship.shield_contact_from(origin, ship.global_position)
	ship.set_shield_strength(8)
	check(ship.shield.visible and ship.shield_material.get_shader_parameter("idle_field"),
		"Active shields show a faint resting field")
	Preferences.set_shield_fields(false)
	check(not ship.shield.visible and ship.shield_strength == 8
		and ship.shield_contact_from(origin, ship.global_position).is_equal_approx(contact),
		"The preference hides the surface without modifying shield contact or strength")
	var pulse: Tween = ship.create_tween()
	ship.flash_shield(pulse, contact, origin.direction_to(contact), 4, -1.0, Color.TRANSPARENT, 1.0, true)
	check(ship.shield_contacts.patches[0].visible and not ship.shield_material.get_shader_parameter("idle_field"),
		"An actual contact is rendered when the resting field is disabled")
	pulse.kill()
	ship.clear_shield_effects()
	Preferences.set_shield_fields(true)
	ship.set_shield_strength(0)
	check(not ship.shield.visible, "Depleted shields retire the resting draw")
	board.hud.console.show_shields(8, 0)
	check(board.hud.console.shield_arc_visible(0) and not board.hud.console.shield_arc_visible(1),
		"The console arc is present only for the active side")
	check(not board.hud.console.is_processing(), "The console does not pulse in Reduced Motion")
	check(is_instance_valid(board.hud.console.get_node_or_null("ShieldIllumination")),
		"Animated shield accents are isolated from the static console mount")
	board.refresh_display()


func check_utility(board: Control) -> void:
	var snapshot: Dictionary = board._display_snapshot()
	var meter: Control = board.get_node("FTLPanel")
	var target: int = snapshot.emp.charge_target
	for charge in [0, int(target * 0.4), target]:
		snapshot.emp.charge = charge
		board.hud.refresh_emp(snapshot)
		check(is_equal_approx(meter.ratio, float(charge) / target), "EMP gauge reads the supplied snapshot")
	check(board.hud.boon_button.visible, "The command dock retains its Boons key without ownership")
	var player_panel: Control = board.hud.player_panel
	var enemy_panel: Control = board.hud.enemy_panel
	player_panel.handle.pressed.emit()
	check(player_panel.drawer.visible and player_panel.drawer.get_rect().end.y < board.hud.console.position.y,
		"The attached player drawer opens above the defense console")
	enemy_panel.handle.pressed.emit()
	check(not player_panel.drawer.visible and enemy_panel.drawer.visible
		and enemy_panel.drawer.get_rect().end.y < board.hud.console.position.y,
		"The opposing latch replaces the open drawer and leaves defenses visible")
	enemy_panel.handle.pressed.emit()
	check(not enemy_panel.drawer.visible, "The active latch closes its drawer")
	board.refresh_display()


func retire(board: Control) -> void:
	board.checkpoint_exit = true
	(board.get_node("BattleView/Viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	await settle()
