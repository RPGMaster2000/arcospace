extends SceneTree
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
# Exercise real menu, map and battle viewports at the desktop layout size.
const Policy = preload("res://scripts/presentation/display_profile.gd")
const Quality = preload("res://scripts/presentation/graphics_quality.gd")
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

func check_resolution() -> void:
	var policy := Quality.new()
	check(policy.mobile(true) and not policy.mobile(false), "Auto follows the platform even on software Mobile")
	for target in [30, 60]:
		var control := Quality.Resolution.new()
		var now := 1_000_000
		var budget := roundi(1_000_000.0 / target)
		for i in 8 * target:
			now += budget if i % 60 else 500_000
			check(not control.sample(now, target), "Occasional stalls do not change resolution")
		for i in 4 * target:
			now += roundi(budget * 1.4)
			control.sample(now, target)
		check(control.level == 1, "Sustained overload drops only one step")
		for i in 10 * target:
			now += roundi(budget * 1.10)
			check(not control.sample(now, target), "Dead band avoids thrashing")
		for i in 12 * target:
			now += budget
			control.sample(now, target)
		check(control.level == 0, "Sustained recovery restores the ceiling")

func run() -> void:
	var previous_drift := Preferences.cinematic_drift()
	# Geometry / camera restoration comparison needs the fixed reference pose.
	Preferences.set_cinematic_drift(false)
	check_resolution()
	var quality: Quality = root.get_node("DisplayProfile").quality
	var saved := quality.preset
	var saved_resolution := quality.resolution_percent
	quality.select_resolution(0)
	quality.select(Quality.Preset.HIGH)
	for output in [Vector2i(686, 384), Vector2i(2340, 1080), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		check(Policy.logical_size(output, false) == Vector2i(1280, 720), "Mobile and Web retain existing stretch reference")
	check(Policy.logical_size(Vector2i(960, 540), true) == Vector2i(1280, 720), "Small desktop retains legacy fit")
	var desktop_sizes := {
		Vector2i(1280, 720): Vector2i(1422, 800),
		Vector2i(1600, 900): Vector2i(1422, 800),
		Vector2i(1920, 1080): Vector2i(1536, 864),
		Vector2i(2560, 1440): Vector2i(1707, 960),
		Vector2i(3440, 1440): Vector2i(2293, 960),
		Vector2i(3840, 2160): Vector2i(1707, 960),
	}
	for output in desktop_sizes:
		var logical: Vector2i = Policy.logical_size(output, true)
		check(logical == desktop_sizes[output], "Balanced desktop logical pixels: " + str(output))
		var previous_height := clampf(output.y, 900.0, 1440.0)
		var relative_scale := 720.0 / logical.y
		check(absf(relative_scale - (1.0 + 720.0 / previous_height) * 0.5) < 0.002, "UI scale is the midpoint between legacy and original desktop profiles")
		var fov := Policy.desktop_battle_fov(18.64, Vector2(logical))
		var standard_width := minf(logical.x, logical.y * 16.0 / 9.0)
		var horizontal := tan(deg_to_rad(fov) * 0.5) * standard_width / (logical.y - 325.0)
		var reference := tan(deg_to_rad(18.64) * 0.5) * 1280.0 / 395.0
		check(is_equal_approx(horizontal, reference), "Reference combat horizontal perspective retained")

	root.size = Vector2i(1600, 900)
	await settle()
	Policy.apply(root, true)
	await settle()
	var expected := Policy.logical_size(root.size, true)
	check(root.content_scale_size == expected and Policy.active(root), "Desktop profile applied to real window")
	check(Vector2i(root.get_visible_rect().size).distance_to(expected) <= 2.0, "Logical root matches desktop reference")
	var visible := Vector2i(root.get_visible_rect().size)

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
	check(Vector2i(menu.size) == visible, "Desktop menu uses balanced canvas")
	check(is_equal_approx(menu_view.scaling_3d_scale, Policy.render_scale(root, 1.0, 1.0)), "Hangar 3D sampling compensates desktop UI scale")
	await capture("hangar")
	# Consume the title's outstanding load before a direct scene mount.
	# Starting a second synchronous load here bypasses the real handoff.
	if menu.expedition_prefetch:
		check(await menu.expedition_prefetch.assets_ready(), "Title prefetch finishes while its owner is current")
	var destination: PackedScene = load(menu.EXPEDITION_SCENE)
	menu.free()

	var host = destination.instantiate()
	host.persistence_enabled = false
	host.play_system_intro = false
	root.add_child(host)
	await settle()
	check(host.star_map.viewport.size == Vector2i(host.size), "Strategic map texture follows desktop canvas")
	check(Vector2i(host.size) == visible, "Strategic scene fills desktop reference")
	check(is_equal_approx(host.star_map.viewport.scaling_3d_scale, Policy.render_scale(root, 1.0, 1.0)), "Map 3D sampling compensates desktop UI scale")
	await capture("map")
	var map_size: Vector2i = host.star_map.viewport.size
	for percent in [33, 150]:
		quality.select_resolution(percent)
		await settle()
		check(is_equal_approx(host.star_map.viewport.scaling_3d_scale, percent / 100.0) and host.star_map.viewport.size == map_size,
			"Real Starfront map uses manual 3D sampling without resizing")
	quality.select_resolution(0)
	host.free()

	var board = load("res://scenes/board_3d.tscn").instantiate()
	# Check the original profile kept for the Lab's matched comparison.
	board.interface_design = preload("res://scripts/ui/battle_interface_profile.gd").legacy()
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	if board._presentation_locked():
		board.cinematic_director.skip()
	board.enemy_timer.stop()
	await settle()
	var battle_view: SubViewport = board.get_node("BattleView/Viewport")
	check(Vector2i(board.size) == visible, "Combat fills balanced desktop canvas")
	check(battle_view.size == Vector2i(board.get_node("BattleView").size), "Battle texture matches its visible desktop region")
	check(is_equal_approx(battle_view.scaling_3d_scale, Policy.battle_render_scale(root, OS.has_feature("android"))), "Combat uses platform-specific render density")
	check(is_equal_approx(Policy.battle_render_scale(root, false), Policy.render_scale(root, 1.5, 2.0)), "Active desktop combat retains existing density policy")
	var camera: Camera3D = board.battle_camera
	var desktop_pose := camera.global_transform
	var desktop_fov := camera.fov
	var desktop_centers := projected_centers(board)
	check(is_equal_approx(desktop_fov, Policy.desktop_battle_fov(board.baseline_fov, board.size)), "Desktop uses reference combat framing")
	check_shields(board)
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
	check(is_equal_approx(battle_view.scaling_3d_scale, 1.5 if OS.has_feature("android") else 2.0), "Platform-specific legacy combat supersampling retained")
	check(is_equal_approx(Policy.battle_render_scale(root, true), 1.5), "Android combat uses reduced supersampling")
	check(is_equal_approx(Policy.battle_render_scale(root, false), 2.0), "Non-Android legacy combat keeps existing supersampling")
	check(camera.global_transform.is_equal_approx(desktop_pose), "Desktop camera position and rotation are identical to Android reference")
	check(is_equal_approx(camera.fov, board.baseline_fov), "Android reference field of view is unchanged")
	var mobile_centers := projected_centers(board)
	for i in mobile_centers.size():
		check(absf(mobile_centers[i] - desktop_centers[i]) < 0.005, "Desktop preserves reference ship placement across viewport width")
	await capture("battle-legacy-reference")
	var viewport_size := battle_view.size
	var previous_rect := hand.get_global_rect()
	quality.select(Quality.Preset.MOBILE)
	check(battle_view.scaling_3d_scale == 1.0 and Engine.max_fps == 60, "Mobile removes only 3D supersampling")
	quality.select(Quality.Preset.POWER)
	check(battle_view.scaling_3d_scale == 1.0 and Engine.max_fps == 30, "Low power caps presentation")
	check(battle_view.size == viewport_size and previous_rect == hand.get_global_rect() and camera.global_transform == desktop_pose,
		"Quality changes preserve card input and camera geometry")
	quality.select_resolution(67)
	check(is_equal_approx(battle_view.scaling_3d_scale, 0.67), "Manual battle density overrides power preset")
	quality.select(Quality.Preset.HIGH)
	check(is_equal_approx(battle_view.scaling_3d_scale, 0.67) and battle_view.size == viewport_size
		and previous_rect == hand.get_global_rect() and camera.global_transform == desktop_pose,
		"Manual sampling overrides graphics preset without shifting UI or camera")
	quality.select_resolution(0)
	quality.select(saved)
	# Exercise the restored render target before destroying the viewport.
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	check(Engine.max_fps == quality.frame_limit() and battle_view.size == viewport_size,
		"Restored profile applies its frame cap without resizing the battle surface")
	board.free()
	quality.select_resolution(saved_resolution)
	await process_frame
	Preferences.set_cinematic_drift(previous_drift)
	print("Desktop display: %d failures" % failures)
	quit(1 if failures else 0)

func projected_centers(board: Node) -> Array[float]:
	var camera: Camera3D = board.battle_camera
	var viewport: SubViewport = board.get_node("BattleView/Viewport")
	var centers: Array[float] = []
	for side in ["PlayerShip", "EnemyShip"]:
		var model: Node3D = viewport.get_node("Battlefield/" + side)
		centers.append(camera.unproject_position(model.global_position).x / viewport.size.x)
	return centers

func check_shields(board: Node) -> void:
	var camera: Camera3D = board.battle_camera
	var viewport: SubViewport = board.get_node("BattleView/Viewport")
	var bounds := Rect2(Vector2.ZERO, Vector2(viewport.size))
	for side in ["PlayerShip", "EnemyShip"]:
		var shield: Node3D = viewport.get_node("Battlefield/" + side + "/Shield")
		var inside := true
		for step in range(32):
			var azimuth := TAU * step / 32.0
			for ring in range(17):
				var polar := PI * ring / 16.0
				var point := shield.to_global(Vector3(sin(polar) * cos(azimuth), cos(polar), sin(polar) * sin(azimuth)))
				inside = inside and not camera.is_position_behind(point) and bounds.has_point(camera.unproject_position(point))
		check(inside, "Desktop framing contains complete " + side + " shield")
