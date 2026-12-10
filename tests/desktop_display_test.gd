extends SceneTree
# Exercise real menu, map and battle viewports at the desktop layout size.
const Policy = preload("res://scripts/presentation/display_profile.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)

func settle() -> void:
	for frame in range(6):
		await process_frame

func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/desktop-display")
	root.get_texture().get_image().save_webp("res://.godot/testlogs/desktop-display/" + label + ".webp", false, 0.9)

func run() -> void:
	for output in [Vector2i(686, 384), Vector2i(2340, 1080), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		check(Policy.logical_size(output, false) == Vector2i(1280, 720), "Mobile and Web retain existing stretch reference")
	check(Policy.logical_size(Vector2i(960, 540), true) == Vector2i(1280, 720), "Small desktop retains legacy fit")
	check(Policy.logical_size(Vector2i(1280, 720), true) == Vector2i(1600, 900), "Desktop at 720p uses denser logical canvas")
	for output in [Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]:
		check(Policy.logical_size(output, true) == output, "Native desktop logical pixels: " + str(output))
	check(Policy.logical_size(Vector2i(3840, 2160), true).distance_to(Vector2i(2560, 1440)) <= 1, "HiDPI cap prevents microscopic interface")

	root.size = Vector2i(1600, 900)
	await settle()
	Policy.apply(root, true)
	await settle()
	var expected := Policy.logical_size(root.size, true)
	check(root.content_scale_size == expected and Policy.active(root), "Desktop profile applied to real window")
	check(Vector2i(root.get_visible_rect().size) == expected, "Logical root matches desktop reference")

	var menu = load("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(menu)
	menu.showcase._stop_tween()
	menu.showcase._finish_intro()
	menu.showcase.phase = menu.showcase.Phase.SHIP_SELECTION
	menu.showcase._show_hangar()
	menu._selection_ready()
	await settle()
	var menu_view: SubViewport = menu.get_node("World/Viewport")
	check(menu_view.size == Vector2i(menu.size), "Hangar texture uses full desktop canvas")
	check(Vector2i(menu.size) == expected, "Desktop menu is not pinned to 720p")
	await capture("hangar")
	menu.free()

	var host = load("res://scenes/expedition.tscn").instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	root.add_child(host)
	await settle()
	check(host.star_map.viewport.size == Vector2i(host.size), "Strategic map texture follows desktop canvas")
	check(Vector2i(host.size) == expected, "Strategic scene fills desktop reference")
	await capture("map")
	host.free()

	var board = load("res://scenes/board_3d.tscn").instantiate()
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	if board._presentation_locked():
		board.cinematic_director.skip()
	board.enemy_timer.stop()
	await settle()
	var battle_view: SubViewport = board.get_node("BattleView/Viewport")
	check(Vector2i(board.size) == expected, "Combat fills desktop canvas")
	check(battle_view.size == Vector2i(board.get_node("BattleView").size), "Battle texture matches its visible desktop region")
	check(is_equal_approx(battle_view.scaling_3d_scale, 1.5), "Desktop combat uses 1.5x supersampling")
	var hand: Control = board.get_node(board.card_slots[0])
	check(hand.size == Vector2(198, 294), "Desktop retains authored card dimensions")
	for path in board.card_slots:
		var card: Control = board.get_node(path)
		check(Rect2(Vector2.ZERO, board.size).encloses(card.get_global_rect()), "Card remains accessible at desktop density")
	await capture("battle")
	# Switching policy must restore the existing mobile reference and combat render scale.
	Policy.apply(root, false)
	await settle()
	check(root.content_scale_size == Vector2i(1280, 720) and not Policy.active(root), "Legacy policy restored")
	check(is_equal_approx(battle_view.scaling_3d_scale, 2.0), "Legacy combat supersampling retained")
	board.free()
	print("Desktop display: %d failures" % failures)
	quit(1 if failures else 0)
