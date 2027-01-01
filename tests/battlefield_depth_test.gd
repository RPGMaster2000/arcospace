extends SceneTree
const Board = preload("res://scenes/board_3d.tscn")
const Settings = preload("res://scripts/presentation/battle_cinematic_settings.gd")
const Stardust = preload("res://scripts/presentation/battle_stardust.gd")
const Graphics = preload("res://scripts/presentation/graphics_quality.gd")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
const ARENAS = [
	preload("res://scenes/battlefield_3d.tscn"),
	preload("res://scenes/battlefield_planetary_orbit.tscn")
]
const PROFILES = [
	preload("res://ships/enemy/scrap_skiff.tres"),
	preload("res://ships/enemy/siege_monitor.tres"),
	preload("res://ships/enemy/axiom_command_nexus.tres")
]
var failures := 0
var checks := 0
var previous_skip := false
var previous_drift := false


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func _initialize() -> void:
	OS.set_environment("ARCOSPACE_BATTLE_CINEMATICS", "1")
	previous_skip = Preferences.skip_cinematics()
	previous_drift = Preferences.cinematic_drift()
	# Compare exact camera poses without ambient motion; the drift test suite covers movement.
	Preferences.set_cinematic_drift(false)
	call_deferred("run")


func fresh(arena: PackedScene, profile: Resource) -> Node:
	Preferences.set_skip_cinematics(true)
	var board = Board.instantiate()
	board.normal_battlefield = arena
	board.cinematic_settings = board.cinematic_settings.duplicate(true)
	board.get_node("CardMotion").settings = board.get_node("CardMotion").settings.duplicate(true)
	board.get_node("CardMotion").settings.enabled = false
	board.setup_settings = {"player_ship": 0, "enemy_data": profile, "modifier": 0}
	board.get_node("BattleEffects").enabled = false
	root.add_child(board)
	board.enemy_timer.stop()
	return board


func capture(board: Node, name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/battlefield-depth")
	root.get_texture().get_image().save_webp(
		(
			"res://.godot/testlogs/battlefield-depth/%s-%s.webp"
			% [RenderingServer.get_current_rendering_method(), name]
		)
	)


func sky_image(board: Node) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return board.get_node("BattleView/Viewport").get_texture().get_image()


func difference(a: Image, b: Image) -> float:
	var total := 0.0
	var samples := 0
	for y in range(3, a.get_height() - 3, 11):
		for x in range(3, a.get_width() - 3, 11):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			samples += 3
	return total / maxi(1, samples)


func visibility_checks(board: Node, label: String) -> void:
	var director = board.cinematic_director
	for ship in [director.player, director.enemy]:
		var light: OmniLight3D = ship.get_node("Body/HullVisibilityLight")
		check(light.visible and not light.shadow_enabled and light.omni_range <= 5.5,
			"Each standard ship has a bounded shadowless fill")
		var other: Node3D = director.enemy if ship == director.player else director.player
		check(light.light_cull_mask & other.get_node("Body/Hull").layers == 0
			and light.light_cull_mask & ship.get_node("Body/Hull").layers != 0,
			"The fill reaches only its own hull layer")
	if DisplayServer.get_name() == "headless":
		return
	var player: Node3D = director.player
	var enemy: Node3D = director.enemy
	player.set_process(false)
	enemy.set_process(false)
	player.get_node("Shield").hide()
	enemy.get_node("Shield").hide()
	var light: OmniLight3D = player.get_node("Body/HullVisibilityLight")
	var other_light: OmniLight3D = enemy.get_node("Body/HullVisibilityLight")
	# The experimental Deep Space profile replaces broad fill with localized
	# accents. Test its actual active lights together, not just the weak omni.
	var accents: Array[SpotLight3D] = []
	for child in player.get_node("Body").get_children():
		if child is SpotLight3D and child.name in [&"HullAccentPort", &"HullAccentStarboard"] and child.visible:
			accents.append(child)
	# Isolate direct hull illumination from the new public Bloom default.
	# Preserve the original pixel threshold and restore live bloom for captures.
	board.audition_highlight_glow(false)
	light.hide()
	other_light.hide()
	for accent in accents: accent.hide()
	var unlit := await sky_image(board)
	light.show()
	other_light.show()
	for accent in accents: accent.show()
	var lit := await sky_image(board)
	var center: Vector2i = Vector2i(board.battle_camera.unproject_position(player.get_node("Body/Hull").global_position))
	var crop := Rect2i(center - Vector2i(65, 40), Vector2i(130, 80))
	if accents.is_empty():
		# Retain the original broad-fill regression for the unchanged arenas.
		var shaping := difference(unlit.get_region(crop), lit.get_region(crop))
		check(shaping > .005,
			"Ship fill adds measurable shaping to the rendered hull (%s, delta %.5f)" % [label, shaping])
	else:
		check(accents.size() == 2 and light.light_energy <= .2,
			"Deep Space replaces broad fill with two localized hull accents")
		# A spotlight deliberately covers less of the hull than an omni. Require
		# a measurable local patch rather than a whole-crop brightness increase.
		# Average each patch so a single changed pixel cannot pass the test.
		var strongest := 0.0
		for y in range(crop.position.y, crop.end.y - 23, 12):
			for x in range(crop.position.x, crop.end.x - 23, 12):
				var patch := Rect2i(x, y, 24, 24)
				strongest = maxf(strongest, difference(unlit.get_region(patch), lit.get_region(patch)))
		check(strongest > .005,
			"Directed hull accents add measurable local shaping (%s, delta %.5f)" % [label, strongest])
	board.audition_highlight_glow()
	await capture(board, label + "-visibility-light")
	player.get_node("Shield").show()
	enemy.get_node("Shield").show()
	player.set_process(true)
	enemy.set_process(true)


func sky_checks(board: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var field: Node3D = board.get_node("BattleView/Viewport/Battlefield")
	var camera: Camera3D = board.battle_camera
	var hidden: Array = []
	for node in field.get_children():
		if node is Node3D and node != camera and node != board.backdrop and node.visible:
			node.hide()
			hidden.append(node)
	var original := camera.global_transform
	var first := await sky_image(board)
	camera.global_position += Vector3(7, 2, 3)
	var translated := await sky_image(board)
	check(
		difference(first, translated) < .001,
		"Infinite sky has no translation-following texture drift"
	)
	camera.global_transform = original
	camera.global_basis = original.basis.rotated(Vector3.UP, .5)
	var rotated := await sky_image(board)
	check(difference(first, rotated) > .005, "Actual sky pixels respond to world camera rotation")
	camera.global_basis = original.basis.rotated(Vector3.UP, TAU)
	var wrapped := await sky_image(board)
	check(difference(first, wrapped) < .001, "Full rotation returns identical panorama orientation")
	camera.global_basis = original.basis.rotated(Vector3.UP, PI - .001)
	var left := await sky_image(board)
	camera.global_basis = original.basis.rotated(Vector3.UP, PI + .001)
	var right := await sky_image(board)
	check(difference(left, right) < .01, "Longitude wrap has no abrupt panorama transition")
	camera.global_transform = original
	for node in hidden:
		node.show()


func stardust_mount(board: Node) -> Stardust:
	var field: Node3D = board.battle_camera.get_parent()
	var dust := field.get_node_or_null("BattleStardust") as Stardust
	check(dust != null, "Space battlefield mounts a single world stardust batch")
	if dust == null: return null
	check(dust.multimesh.instance_count == Stardust.FULL_COUNT and not dust.is_processing()
		and dust.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"One bounded static, shadowless instanced draw")
	check(Stardust.FULL_COUNT == 192 and Stardust.MOBILE_COUNT == 112 and Stardust.POWER_COUNT == 64
		and (dust.multimesh.mesh as QuadMesh).size.is_equal_approx(Vector2.ONE * 0.030),
		"Double density and half-diameter dust stays bounded at each quality tier")
	check(dust.multimesh.mesh.material.get_shader_parameter("world_anchored") == true,
		"Combat reuses the map dust material in its fixed world-space mode")
	return dust


func stardust_checks(board: Node, dust: Stardust) -> void:
	if dust == null: return
	var camera: Camera3D = board.battle_camera
	var original := camera.global_transform
	var world_rest := dust.global_transform
	var anchors := dust.anchors.duplicate()
	var combat: Dictionary = board._both_states()
	var hand_rng: int = board.hand.rng.state
	var nearest := 0.0
	var furthest := INF
	var visible_motes := 0
	var area := Rect2(Vector2.ZERO, Vector2(camera.get_viewport().size))
	for i in anchors.size():
		var anchor: Vector3 = anchors[i]
		check(anchor.length() >= Stardust.CLEAR_RADIUS - 0.001, "Dust clears the center of the arena")
		if DisplayServer.get_name() != "headless":
			check(dust.multimesh.get_instance_transform(i).origin.is_equal_approx(anchor), "Rendered mote keeps authored position")
		var center := dust.to_global(anchor)
		if camera.is_position_behind(center): continue
		var projected := camera.unproject_position(center)
		if not area.has_point(projected): continue
		if i >= Stardust.MOBILE_COUNT: continue
		visible_motes += 1
		camera.global_position += original.basis.x * 0.5
		var shift := projected.distance_to(camera.unproject_position(center))
		camera.global_transform = original
		nearest = maxf(nearest, shift)
		furthest = minf(furthest, shift)
	check(visible_motes >= 3 and nearest > furthest + 0.5,
		"Mobile subset shows multiple dust depths with distinct translational parallax")
	check(dust.global_transform == world_rest and dust.anchors == anchors
		and board._both_states() == combat and board.hand.rng.state == hand_rng,
		"Camera movement leaves the field, combat state and hand RNG unchanged")
	var quality: Graphics = root.get_node("DisplayProfile").quality
	var prior_quality := quality.preset
	var prior_effects := Preferences.battle_vfx()
	var prior_motion := Preferences.ui_motion()
	Preferences.set_battle_vfx(true)
	Preferences.set_ui_motion(1)
	quality.preset = Graphics.Preset.MOBILE
	quality.changed.emit()
	check(dust.visible and dust.multimesh.visible_instance_count == Stardust.MOBILE_COUNT, "Mobile budget is bounded")
	var material: ShaderMaterial = dust.multimesh.mesh.material
	check(is_equal_approx(material.get_shader_parameter("opacity"), Stardust.REST_OPACITY), "Resting dust has the raised but restrained opacity")
	dust.set_cinematic(true)
	dust._emphasis_tween.pause()
	dust._emphasis_tween.custom_step(Stardust.EMPHASIS_SECONDS + .01)
	check(is_equal_approx(material.get_shader_parameter("opacity"), Stardust.CINEMATIC_OPACITY)
		and is_equal_approx(material.get_shader_parameter("world_size_gain"), Stardust.CINEMATIC_SIZE),
		"Cinematic motion increases visible mote size and brightness without allocating new particles")
	check(dust.anchors == anchors and dust.multimesh.visible_instance_count == Stardust.MOBILE_COUNT,
		"Cinematic emphasis preserves the anchored mobile budget")
	dust.set_cinematic(false)
	dust._emphasis_tween.pause()
	dust._emphasis_tween.custom_step(Stardust.EMPHASIS_SECONDS + .01)
	check(is_equal_approx(material.get_shader_parameter("opacity"), Stardust.REST_OPACITY)
		and is_equal_approx(material.get_shader_parameter("world_size_gain"), 1.0), "Settlement restores calm gameplay dust")
	quality.preset = Graphics.Preset.POWER
	quality.changed.emit()
	check(dust.multimesh.visible_instance_count == Stardust.POWER_COUNT and dust.anchors == anchors,
		"Power mode keeps a smaller subset without re-seeding")
	Preferences.set_ui_motion(0)
	check(not dust.visible, "Reduced motion suppresses decorative motes")
	Preferences.set_ui_motion(1)
	Preferences.set_battle_vfx(false)
	check(not dust.visible, "Effects off suppresses decorative motes")
	Preferences.set_battle_vfx(true)
	quality.preset = Graphics.Preset.MOBILE
	quality.changed.emit()
	if DisplayServer.get_name() != "headless":
		# Isolate actual rendered dust against the static infinite sky. No ship,
		# moving camera or scripted effect can supply the measured changed pixels.
		var drift: bool = board._drift_enabled
		board._drift_enabled = false
		board._stop_drift()
		var hidden: Array[Node3D] = []
		for child in camera.get_parent().get_children():
			if child is Node3D and child != camera and child != board.backdrop and child != dust and child.visible:
				child.hide()
				hidden.append(child)
		dust.hide()
		var blank := await sky_image(board)
		dust.show()
		var rendered := await sky_image(board)
		var changed := 0
		for y in rendered.get_height():
			for x in rendered.get_width():
				var a := blank.get_pixel(x, y)
				var b := rendered.get_pixel(x, y)
				if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.015:
					changed += 1
		check(changed >= 6 and float(changed) / (rendered.get_width() * rendered.get_height()) < 0.01,
			"Mobile renderer draws a visible but sparse dust layer (%d changed pixels)" % changed)
		dust.set_cinematic(true)
		dust._emphasis_tween.pause()
		dust._emphasis_tween.custom_step(Stardust.EMPHASIS_SECONDS + .01)
		var enhanced := await sky_image(board)
		var enhanced_pixels := 0
		for y in enhanced.get_height():
			for x in enhanced.get_width():
				var a := blank.get_pixel(x, y)
				var b := enhanced.get_pixel(x, y)
				if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > 0.015:
					enhanced_pixels += 1
		check(enhanced_pixels > changed and float(enhanced_pixels) / (enhanced.get_width() * enhanced.get_height()) < 0.015,
			"Cinematic dust has more visible pixels but stays sparse (%d to %d)" % [changed, enhanced_pixels])
		dust.set_cinematic(false)
		dust._emphasis_tween.pause()
		dust._emphasis_tween.custom_step(Stardust.EMPHASIS_SECONDS + .01)
		for child in hidden: child.show()
		board._drift_enabled = drift
	quality.preset = prior_quality
	quality.changed.emit()
	Preferences.set_battle_vfx(prior_effects)
	Preferences.set_ui_motion(prior_motion)


func timing_checks(board: Node) -> void:
	Preferences.set_skip_cinematics(false)
	var director = board.cinematic_director
	var original: Transform3D = director.camera.global_transform
	var sky_rest: Transform3D = board.backdrop.transform
	var resources: Dictionary = board._both_states()
	var draw_rng: int = board.hand.rng.state
	var seen: Array = []
	director.stage_changed.connect(func(label): seen.append(label))
	director.introduction()
	var dust: Stardust = director.camera.get_parent().get_node("BattleStardust")
	check(dust._cinematic, "Real cinematic start raises the dust emphasis")
	for pair in [["establishing", 1.15 / .75], ["flyby", 1.05 / .75], ["confrontation", 1.25 / .75]]:
		check(director.stage == pair[0], "Introduction shot order remains unchanged")
		var tween: Tween = director.motion
		tween.pause()
		tween.custom_step(pair[1] * .5)
		check(
			director.active and director.stage == pair[0],
			"Half the new duration cannot finish the shot"
		)
		tween.custom_step(pair[1] * .5 + .001)
	check(not dust._cinematic, "Real introduction settlement clears dust emphasis")
	check(
		not director.active and director.camera.global_transform == original,
		"Faster introduction restores the original camera"
	)
	check(
		board.backdrop.transform == sky_rest,
		"World-direction sky never follows the cinematic camera"
	)
	check(
		board._both_states() == resources and board.hand.rng.state == draw_rng,
		"Camera pacing changes neither combat values nor draw RNG"
	)


func ready_for_action(board: Node) -> bool:
	return (
		not board.resolving_card
		and not board.battle_effects.busy
		and not board._presentation_locked()
		and not board.destruction_pending
	)


func wait_ready(board: Node) -> void:
	var deadline := Time.get_ticks_msec() + 40000
	while not ready_for_action(board) and Time.get_ticks_msec() < deadline:
		await process_frame
	check(ready_for_action(board), "Combat VFX and cinematic camera release their busy states")


func stage_capture(board: Node, label: String) -> void:
	await process_frame
	if is_instance_valid(board) and board.cinematic_director.active:
		await capture(board, label)


func combat_depth_checks(board: Node, label: String) -> void:
	await wait_ready(board)
	board.battle_effects.enabled = true
	board.cinematic_settings.attack_seconds = .1
	board.cinematic_settings.orbit_seconds = .4
	board.cinematic_settings.boost_seconds = .4
	board.cinematic_settings.fade_seconds = .04
	var director = board.cinematic_director
	var stages: Array = []
	var departure_state: Array = [{}, 0]
	director.stage_changed.connect(
		func(stage):
			stages.append(stage)
			if stage == "victory_orbit":
				departure_state[0] = board._both_states()
				departure_state[1] = board.turn_number
			stage_capture(board, label + "-" + stage)
	)
	# Capture the authored heavy-camera fallback in both directions. The
	# premium default for Missile Barrage is covered by command_camera_test.
	var previous_premium_camera: bool = board.command_director.premium_camera_enabled
	board.command_director.premium_camera_enabled = false
	for side in ["player", "enemy"]:
		var target := "enemy" if side == "player" else "player"
		var card = load("res://cards/21_phase_lance.tres").with_upgrade(2)
		var hand = board.hand if side == "player" else board.enemy_hand
		hand.cards[0] = card
		board.set(side + "_energy", 99)
		board.set(target + "_hull", 100)
		board.set(target + "_shields", 0)
		await board._resolve_after_activation(side, 0, false, card)
		check(
			board.get(target + "_hull") == 84 and director.kind == "heavy_beam",
			"Both attacker directions retain actual beam damage and camera selection"
		)
		await board._wait_action_presentation()
		await wait_ready(board)
	board.command_director.premium_camera_enabled = previous_premium_camera
	board.hand.cards[0] = load("res://cards/21_phase_lance.tres").with_upgrade(2)
	board.player_energy = 99
	board.enemy_shields = 0
	board.enemy_hull = 3
	var victim_light: OmniLight3D = director.enemy.get_node("Body/HullVisibilityLight")
	var body: Node3D = director.enemy.get_node("Body")
	var shed_light := [false]
	body.visibility_changed.connect(func():
		if not body.visible:
			shed_light[0] = not victim_light.visible and director.player.get_node("Body/HullVisibilityLight").visible
			stage_capture(board, label + "-fragments-unlit"))
	board._act("player", 0, false)
	await process_frame
	await wait_ready(board)
	check(
		(
			board.result_recorded
			and board.winner == "player"
			and "impact_hold" in stages
			and "victory_orbit" not in stages
		),
		"Real lethal resolution finishes destruction before result reveal, not departure"
	)
	check(
		board.victory_ready and board.get_node("MatchResult").visible,
		"Victory result precedes departure in each standard arena"
	)
	check(shed_light[0], "The destroyed hull switches off its fill at fragmentation")
	board.get_node("MatchResult").hide()
	check(await director.departure(board.victory_transition), "Explicit departure completes after result")
	board.victory_transition.cancel()
	check(
		board._both_states() == departure_state[0] and board.turn_number == departure_state[1],
		"Orbit/boost/fade cannot advance combat state or turns"
	)
	check(
		not director.active and board.backdrop.position == Vector3.ZERO,
		"Victory presentation restores camera ownership without moving the infinite sky"
	)


func run() -> void:
	if "--dust-only" in OS.get_cmdline_user_args():
		root.size = Vector2i(1280, 720)
		var board := fresh(ARENAS[0], PROFILES[0])
		await process_frame
		await stardust_checks(board, stardust_mount(board))
		timing_checks(board)
		board.free()
		Preferences.set_skip_cinematics(previous_skip)
		Preferences.set_cinematic_drift(previous_drift)
		await process_frame
		print("Battle stardust: %d checks, %d failures" % [checks, failures])
		quit(int(failures > 0))
		return
	var settings := Settings.new()
	check(settings.playback_speed == .75, "Default cinematic speed is 50 percent faster than the previous .5")
	check(
		settings.introduction_seconds == Vector3(1.15, 1.05, 1.25),
		"Authored shot durations remain independently editable"
	)
	check(
		is_equal_approx(
			settings.duration(
				(
					settings.introduction_seconds.x
					+ settings.introduction_seconds.y
					+ settings.introduction_seconds.z
				)
			),
			4.6
		),
		"Three-shot introduction now totals 4.6 seconds"
	)
	check(
		(
			is_equal_approx(settings.duration(settings.attack_seconds), 1.25 / .75)
			and is_equal_approx(settings.duration(settings.orbit_seconds), .48 / .75)
			and is_equal_approx(settings.duration(settings.boost_seconds), .16 / .75)
		),
		"Attack, orbit and faster boost retain the playback multiplier"
	)
	settings.playback_speed = 1
	check(
		settings.duration(1.25) == 1.25 and Engine.time_scale == 1,
		"Playback scale remains local to cinematics"
	)
	for arena in ARENAS:
		for profile in PROFILES:
			root.size = Vector2i(1280, 720)
			var board := fresh(arena, profile)
			await process_frame
			var field: Node3D = board.get_node("BattleView/Viewport/Battlefield")
			var dust := stardust_mount(board)
			if arena == ARENAS[0] and profile == PROFILES[0]: await stardust_checks(board, dust)
			var scenery: Node3D = field.get_node("BackgroundObjects")
			var debris: MultiMeshInstance3D = scenery.get_node("Debris")
			check(
				(
					board.backdrop.get_meta("infinite_panorama", false)
					and board.backdrop.mesh is SphereMesh
				),
				"Only standard arenas use enclosing direction-sampled skies"
			)
			check(
				debris.multimesh.instance_count == (5 if arena == ARENAS[1] else 8),
				"Sparse scenery uses one instanced draw"
			)
			check(
				board.enemy_ship_data == profile,
				"Requested light/heavy/mothership profile is actually bound"
			)
			await visibility_checks(board, arena.resource_path.get_file().get_basename() + "-" + profile.resource_path.get_file().get_basename())
			var positions: Array = scenery.ORBIT_ROCKS if arena == ARENAS[1] else scenery.DEEP_ROCKS
			var visible_rocks := 0
			var low := INF
			var high := 0.0
			for i in debris.multimesh.instance_count:
				var point: Vector3 = positions[i]
				if DisplayServer.get_name() != "headless":
					check(
						debris.multimesh.get_instance_transform(i).origin.is_equal_approx(point),
						"Rendered instance matches its static authored transform"
					)
				var area := Rect2(Vector2.ZERO, Vector2(board.get_node("BattleView/Viewport").size))
				if (
					not board.battle_camera.is_position_behind(point)
					and area.has_point(board.battle_camera.unproject_position(point))
				):
					visible_rocks += 1
				low = minf(low, point.length())
				high = maxf(high, point.length())
			check(
				visible_rocks >= 2,
				"At least two depth objects are visible in normal gameplay framing"
			)
			check(
				low > 60 and high - low > 25,
				"Debris layers keep a clear central camera/ship envelope"
			)
			check(
				(
					not scenery.is_processing()
					and debris.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				),
				"Scenery is static with no shadow pass"
			)
			var point: Vector3 = positions[0]
			var before: Vector2 = board.battle_camera.unproject_position(point)
			board.battle_camera.position.x += 4
			check(
				board.battle_camera.unproject_position(point).distance_to(before) > 2,
				"Nearby scenery has real translational parallax"
			)
			board.battle_camera.position.x -= 4
			await sky_checks(board)
			timing_checks(board)
			var director = board.cinematic_director
			var token: int = director._begin("framing audit", true)
			for offset in [
				director.settings.establishing_from,
				director.settings.flyby_from,
				director.settings.flyby_to
			]:
				var pose: Transform3D = director._pose(director.enemy, offset)
				director._set_camera(pose, director.settings.cinematic_fov)
				for i in debris.multimesh.instance_count:
					check(
						pose.origin.distance_to(positions[i]) > 10,
						"Cinematic framing cannot clip nearby debris"
					)
				if arena == ARENAS[1]:
					check(
						pose.origin.distance_to(scenery.get_node("Planet").global_position) > 30,
						"Camera stays outside the real planet"
					)
			await capture(
				board,
				(
					arena.resource_path.get_file().get_basename()
					+ "-"
					+ profile.resource_path.get_file().get_basename()
					+ "-flyby"
				)
			)
			director.skip()
			for size in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1280, 573)]:
				root.size = size
				await process_frame
				await capture(
					board,
					(
						arena.resource_path.get_file().get_basename()
						+ "-gameplay-"
						+ str(size.x)
						+ "x"
						+ str(size.y)
					)
				)
			if profile == PROFILES[2]:
				await combat_depth_checks(board, arena.resource_path.get_file().get_basename())
			# Departure resumes this coroutine inside the curtain's settled signal.
			# Defer destruction until that signal has unwound, as the live host does.
			board.queue_free()
			await process_frame
			check(not is_instance_valid(board), "Battle fixture is released after departure signal unwinds")
	# Modifier arenas now share the depth-correct sky but keep fixed world scenery.
	# The standard-arena checks above remain unchanged.
	for index in range(1, 8):
		var board = Board.instantiate()
		Preferences.set_skip_cinematics(true)
		board.setup_settings = {"modifier": index}
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		var field: Node3D = board.battle_camera.get_parent()
		stardust_mount(board)
		check(
			board.backdrop.get_meta("infinite_panorama", false)
			and board.backdrop.mesh is SphereMesh
			and board.backdrop.material_override.shader.resource_path == "res://shaders/battle_space_sky.gdshader",
			"Every modifier uses the enclosing direction-aware sky"
		)
		var shader_source: String = board.backdrop.material_override.shader.code
		check("depth_draw_opaque" in shader_source and not "depth_test_disabled" in shader_source,
			"Modifier backgrounds retain depth writes and foreground occlusion")
		var rest: Transform3D = board.backdrop.global_transform
		var geometry: Node3D = field.get_node("EnvironmentGeometry")
		var scenery_rest: Transform3D = geometry.global_transform
		var panorama_basis: Basis = board.backdrop.material_override.get_shader_parameter("panorama_basis")
		var pose: Transform3D = board.battle_camera.global_transform
		pose.origin += Vector3(7, 2, 3)
		pose.basis = pose.basis.rotated(Vector3.UP, 0.4)
		board.cinematic_director._set_camera(pose, 42)
		check(board.backdrop.global_transform == rest and board.backdrop.position == Vector3.ZERO,
			"Modifier sky stays fixed during camera translation and rotation")
		check(geometry.global_transform == scenery_rest
			and board.backdrop.material_override.get_shader_parameter("panorama_basis") == panorama_basis,
			"World scenery and panorama orientation never follow cinematic cameras")
		check(board.modifier.kind == index, "Sky projection changes never change the active modifier")
		await sky_checks(board)
		board.free()
		await process_frame
	# Keep coverage for custom/legacy flat arenas even though shipped modifiers
	# now use world-direction skies. This is an isolated scene instance only.
	var legacy = Board.instantiate()
	legacy.normal_battlefield = ARENAS[0]
	legacy.setup_settings = {"modifier": 0}
	legacy.get_node("BattleEffects").enabled = false
	root.add_child(legacy)
	legacy.enemy_timer.stop()
	var quad := QuadMesh.new()
	quad.size = Vector2(45, 23)
	legacy.backdrop.mesh = quad
	legacy.backdrop.set_meta("infinite_panorama", false)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/battle_panorama.gdshader")
	legacy.backdrop.material_override = material
	var legacy_rest: Transform3D = legacy.backdrop.transform
	var legacy_pose: Transform3D = legacy.battle_camera.global_transform
	legacy_pose.origin += Vector3(2, 1, 0)
	legacy.cinematic_director._set_camera(legacy_pose, 42)
	check(legacy.backdrop.transform != legacy_rest, "Legacy quad projection remains supported for custom arenas")
	check(legacy.backdrop.mesh is QuadMesh and legacy.backdrop.material_override.shader == material.shader,
		"The legacy projection fallback preserves the caller's mesh and shader")
	legacy.free()
	await process_frame
	Preferences.set_skip_cinematics(previous_skip)
	Preferences.set_cinematic_drift(previous_drift)
	print("Battlefield depth: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
