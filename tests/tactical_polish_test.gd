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
