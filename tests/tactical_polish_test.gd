extends SceneTree

const Board := preload("res://scenes/board_3d.tscn")
const Design := preload("res://scripts/ui/battle_interface_profile.gd")
const Preferences := preload("res://scripts/ui/menu_preferences.gd")
const Checkpoint := preload("res://scripts/combat/progression_checkpoint.gd")
const Typography := preload("res://scripts/ui/holographic/typography.gd")
const CardProjection := preload("res://scripts/ui/holographic/card_projection.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures += 1
	push_error(message)


func run() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "0")
	OS.set_environment("ARCOSPACE_BATTLE_HUD_BOOT", "0")
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	root.size = Vector2i(1280, 720)
	var board := Board.instantiate()
	board.interface_design = Design.new()
	board.setup_settings = {"player_ship": 0, "enemy_data": preload("res://ships/enemy/rustjack.tres")}
	board.normal_battlefield = preload("res://scenes/battlefield_planetary_orbit.tscn")
	board.battle_setup = preload("res://scripts/combat/battle_setup.gd").new()
	board.battle_setup.battle_seed = 4702
	root.add_child(board)
	board.enemy_timer.paused = true
	for index in 12: await process_frame
	var checkpoint := Checkpoint.capture(board)
	check(board.hud.header.player.get_theme_font("font").base_font == Typography.Identity,
		"Ship identity uses the authored Exo italic")
	check(not board.hud.header.player.get_node("Subtitle").visible
		and not board.hud._subtitle_rows.player.text.is_empty(), "Ship subtitle remains in its drawer")
	check(board.get_node("EnemyHeaderContrast").get_index() < board.get_node("EnemyResource1").get_index(),
		"Corner shade is painted behind resource typography")
	check(board.hud.boon_button.visible and board.hud.boon_button.disabled, "Empty Boons stays in the dock")
	var boon_rect: Rect2 = board.hud.boon_button.get_rect()
	board.hud.update_boons({"resource_overdrive": "energy"}, true, false)
	check(not board.hud.boon_button.disabled and board.hud.boon_button.get_rect() == boon_rect,
		"Owned Boons activates the same target without moving the dock")

	var card: Control = board.hud.cards[0]
	check(card.material == card._projected_material and card.material != null, "Resting hand uses the projective canvas path")
	check(card.get_node("DescriptionLabel").get_theme_font("font").base_font == Typography.Body, "Card text uses the authored Barlow face")
	check(not card._has_point(Vector2(card.size.x * 0.5, 1)) and card._has_point(card.size * 0.5),
		"Hit testing follows the projected face boundaries")
	card.set_preview_selected(true)
	check(card.material == null and card._has_point(Vector2(card.size.x * 0.5, 1)), "Selected card restores flat interaction coordinates")
	card.set_preview_selected(false)
	check(card.material == card._projected_material, "Dismissal restores the projected face")
	check(card.get_node("DescriptionLabel").horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and card.get_node("DescriptionLabel").vertical_alignment == VERTICAL_ALIGNMENT_CENTER,
		"Card copy is centered in its reserved region")
	var clone = preload("res://scenes/card.tscn").instantiate()
	clone.adopt_face(card)
	clone.card_data = card.card_data
	board.add_child(clone)
	check(clone._compact_finish == card._compact_finish and clone.get_node("DescriptionLabel").get_theme_font("font").base_font == Typography.Body
		and clone.get_node("DescriptionLabel").horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and not clone.get_node("DiscardButton").visible and clone.material == null,
		"Animated face inherits the exact hand design without its resting perspective")
	var art: Control = card.get_node("ArtPlaceholder")
	var motif: Control = art.get_node("EffectMotif")
	var maximum_zoom: float = maxf(1.0, maxf(card.visual_settings.card_hover_scale, card.visual_settings.card_selected_scale))
	check(motif.size.y * motif.scale.y * maximum_zoom + 2.0 * card.visual_settings.card_hover_elevation <= art.size.y - 5.0,
		"Compact card motif reserves space for the configured hover and press animation")
	clone.queue_free()
	var last: Control = board.hud.cards[-1]
	var hinge: Vector2 = card.get_transform() * Vector2(card._projection_hinge_x(), card.size.y)
	var last_hinge: Vector2 = last.get_transform() * Vector2(last._projection_hinge_x(), last.size.y)
	check(hinge.is_equal_approx(last_hinge), "All resting cards share one perspective hinge")
	var sample := Vector2(17, 42)
	var projected := CardProjection.project(sample, card.size, card._lens, card._projection_hinge_x())
	check(CardProjection.unproject(projected, card.size, card._lens, card._projection_hinge_x()).is_equal_approx(sample)
		and card._has_point(projected), "Shared perspective and hit testing use the same mapping")
	var was_armed: bool = card.armed
	card.set_armed(true)
	check(card.trap_back.use_parent_material, "Armed trap inherits the common perspective")
	card.set_armed(was_armed)
	check(board.player_hull_label.get_theme_color("font_color") == Color.WHITE
		and board.player_hull_label.get_theme_font("font").base_font == Typography.Price,
		"Hull uses high contrast white and authored extra bold")
	check(board.player_shields_label.get_theme_color("font_color") == board.hud.SHIELD_READOUT,
		"Shield readout retains strong blue after refresh")
	board._update_spatial_defense(0.0)
	var emp: Control = board.get_node("FTLPanel")
	check(emp.get_rect().end.x < board.player_hull_label.position.x and board.hud.emp_leader.visible,
		"EMP remains grouped to the left of player defense")
	var emp_anchor: Vector2 = board.Spatial.project(board.battle_camera, board._hud_mounts["emp"], Vector3.ZERO, board.get_node("BattleView").get_rect())
	check(board.hud.emp_leader._points[2].is_equal_approx(emp_anchor), "EMP traces its own physical ship mount")
	var allocation: Control = board.allocation_button
	var flyout: Control = board.allocation_popup.panel
	check(board.allocation_popup.vertical and flyout.get_rect().end.y < allocation.position.y
		and board.allocation_popup.choices[0].position.x == board.allocation_popup.choices[3].position.x
		and board.allocation_popup.choices[0].position.y > board.allocation_popup.choices[3].position.y,
		"Allocation choices unfold vertically from the dock launcher")
	var lean := CardProjection.coefficients(15.0)
	check(CardProjection.unproject(Vector2(99, 294), Vector2(198, 294), lean) == Vector2(99, 294),
		"The physical bottom hinge stays fixed at the strongest audition angle")

	var player: Node3D = board.cinematic_director.player
	var shield: Node3D = player.shield
	var identity: Node3D = player.shield_identity
	var mounts: MultiMeshInstance3D = identity.get_child(0)
	check(mounts.multimesh.instance_count == 2, "Two authored-style housings mount to Endeavour")
	var before_hull: AABB = player.measure_hull()
	var before_shield: Transform3D = shield.transform
	identity._age = identity.interval
	identity._process(0.25)
	check(identity._sweep.visible and not shield.visible, "Online sweep is brief and independent of the persistent shield shell")
	player.set_shield_strength(0)
	check(not identity.online and not identity._sweep.visible and identity._lamps.emission == identity.OFFLINE,
		"Depletion immediately retires the sweep and shows the warning lamp")
	player.set_shield_strength(board.player_shields)
	check(identity.online and identity._lamps.emission == identity.ONLINE and identity._burst > 0.0,
		"Restored shields resume blue with a charge-up")
	check(player.measure_hull() == before_hull and shield.transform == before_shield,
		"Shield emitters never modify the measured hull or fitted shield")
	var compact := Design.new()
	compact.compact_callouts = true
	board.audition_interface(compact, true, false)
	check(identity.reduced_motion and not identity._sweep.visible and card.material == null,
		"Reduced Motion settles shield emitters and the card face")
	check(board.hud.defense_origins.player.size.y <= 35.0, "Compact callouts use a single telemetry strip")
	board.audition_interface(Design.stage09b(), false, true)
	check(not identity.visible and not board.hud.boon_button.visible and card.material == null,
		"Stage 09B audition restores previous presentation owners")
	check(Checkpoint.capture(board) == checkpoint, "Auditions leave authoritative battle state unchanged")
	(board.get_node("BattleView/Viewport") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	board.queue_free()
	for index in 4: await process_frame
	print("Tactical polish: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
