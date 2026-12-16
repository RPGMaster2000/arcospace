extends Control
## Quick graybox: stock card faces, separate SubViewport, no expedition mutations.
const Model = preload("res://scripts/prototypes/planetary_lanes.gd")
const CardScene = preload("res://scenes/card.tscn")
const Ships = preload("res://scripts/ships/ship_library.gd")
const Presentation = preload("res://scripts/ui/encounter_presentation.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const Traps = preload("res://scripts/combat/traps.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Feedback = preload("res://scripts/prototypes/planetary_feedback.gd")
const ALLY = Color("6dcbd5")
const HOSTILE = Color("d67b70")
const STONE = Color("555761")
const LANE_Z = [-4.3, 0.0, 4.3]
var player_profile: Resource = Ships.PLAYERS[0]
var player_pool: Array[Resource] = []
var model: Model
var selected := 1
var busy := false
var revision := 0
var status: Label
var player_stats: Label
var enemy_stats: Label
var notice: Label
var lane_buttons: Array[Button] = []
var cards: Array[Control] = []
var tray: Control
var pass_button: Button
var restart_button: Button
var map_container: SubViewportContainer
var world: Node3D
var camera: Camera3D
var groups: Array[Dictionary] = []
var roads: Array[MeshInstance3D] = []
var map_tween: Tween
var feedback: Feedback
var phase_text := ""
var enemy_text := ""
var cue_lane := -1
var cue_color := Color.WHITE
var hold_positions := false

static func launch(host: Node, profile: Resource, pool: Array = []) -> void:
	var tree := host.get_tree()
	var old := tree.current_scene
	var scene = load("res://scenes/prototypes/planetary_assault.tscn").instantiate()
	scene.player_profile = profile
	scene.player_pool.assign(pool)
	tree.root.add_child(scene)
	tree.current_scene = scene
	if is_instance_valid(old): old.queue_free()

func _ready() -> void:
	var background := ColorRect.new()
	background.color = Color("0d1822")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 8)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	status = _label(top, "MOUNTAIN PASS · PLANETARY ASSAULT", 19)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart_button = _button(top, "Restart", _restart)
	_button(top, "Exit to title", _exit)
	var stats := HBoxContainer.new()
	column.add_child(stats)
	player_stats = _label(stats, "", 16)
	player_stats.add_theme_color_override("font_color", ALLY)
	player_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_stats = _label(stats, "", 16)
	enemy_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	enemy_stats.add_theme_color_override("font_color", HOSTILE)
	enemy_stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_map(column)
	feedback = Feedback.new()
	feedback.setup(self, world, groups, map_container, CardScene)
	var lane_row := HBoxContainer.new()
	column.add_child(lane_row)
	for i in range(3):
		var button := _button(lane_row, "", _select_lane.bind(i))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 56
		button.toggle_mode = true
		lane_buttons.append(button)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	notice = _label(footer, "", 14)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y = 64
	notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_button = _button(footer, "Pass", _pass)
	tray = Control.new()
	tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(tray)
	for i in range(6):
		var card = CardScene.instantiate()
		tray.add_child(card)
		card.inspection_enabled = false
		card.pressed.connect(_player_order.bind(i, false))
		card.discard_requested.connect(_player_order.bind(i, true))
		cards.append(card)
	resized.connect(_fit_hand)
	tray.resized.connect(_fit_hand)
	_restart()
	_fit_hand.call_deferred()

func _label(parent: Control, caption: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label

func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 40
	Presentation.action(button)
	parent.add_child(button)
	button.pressed.connect(action)
	return button

func _fit_hand() -> void:
	if not is_instance_valid(tray): return
	var scale_factor := clampf(minf((size.x - 26.0) / (6.0 * 202.0), size.y * 0.32 / 294.0), 0.25, 1.0)
	var height := ceilf(294.0 * scale_factor)
	if not is_equal_approx(tray.custom_minimum_size.y, height):
		tray.custom_minimum_size.y = height
	var span := 6.0 * 202.0 * scale_factor
	for i in cards.size():
		cards[i].scale = Vector2.ONE * scale_factor
		cards[i].position = Vector2(maxf(0.0, (tray.size.x - span) * 0.5) + i * 202.0 * scale_factor, 0)
	_fit_camera()

func _build_map(parent: Control) -> void:
	map_container = SubViewportContainer.new()
	map_container.stretch = true
	map_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_container.custom_minimum_size.y = 100
	parent.add_child(map_container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	map_container.add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("51616b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d3e2ef")
	env.ambient_light_energy = 0.72
	environment.environment = env
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	world.add_child(sun)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 15
	camera.position = Vector3(0, 22, 22)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	camera.current = true
	_box(world, Vector3(0, -0.5, 0), Vector3(29, 1, 16), Color("555b61"))
	for i in range(3):
		var z: float = LANE_Z[i]
		var road := _box(world, Vector3(0, 0.035, z), Vector3(24, 0.13, 2.85), Color("333d46"))
		roads.append(road)
		# Lane checkpoints and clearly marked assault destination.
		for x in [-12.0, -6.0, 0.0, 6.0, 12.0]:
			_box(world, Vector3(x, 0.11, z), Vector3(0.10, 0.04, 2.65), Color("b0b3b0"))
		_box(world, Vector3(-12.2, 0.3, z), Vector3(1.0, 0.6, 2.5), ALLY)
		_box(world, Vector3(12.2, 0.9, z), Vector3(1.1, 1.8, 2.5), HOSTILE.darkened(0.38))
		for x in [-4.0, 4.0, 9.0]:
			for edge in [-1, 1]:
				_box(world, Vector3(x, 0.52, z + 1.45 * edge), Vector3(0.55, 1.0, 0.45), STONE.lightened(0.15))
		groups.append({"player": _formation_mesh(ALLY, z, false), "enemy": _formation_mesh(HOSTILE, z, true)})
	# Low-poly mountain walls outside and between the lanes.
	var terrain_rng := RandomNumberGenerator.new()
	terrain_rng.seed = 114
	for z in [-7.0, -2.15, 2.15, 7.0]:
		for i in range(9):
			var mountain := MeshInstance3D.new()
			var shape := CylinderMesh.new()
			shape.top_radius = 0.08
			shape.bottom_radius = terrain_rng.randf_range(0.65, 1.1)
			shape.height = terrain_rng.randf_range(1.3, 3.4) if absf(z) > 5.0 else terrain_rng.randf_range(0.3, 0.9)
			shape.radial_segments = 5
			mountain.mesh = shape
			mountain.material_override = _material(STONE.lightened(terrain_rng.randf_range(0.0, 0.22)))
			mountain.position = Vector3(-12.0 + i * 3.0, shape.height * 0.5, z)
			world.add_child(mountain)
	map_container.resized.connect(_fit_camera)
	map_container.gui_input.connect(_map_input)

func _fit_camera() -> void:
	if not is_instance_valid(camera) or map_container.size.y <= 1: return
	var aspect := map_container.size.x / map_container.size.y
	camera.size = maxf(13.5, 30.0 / maxf(aspect, 0.1))

func _map_input(event: InputEvent) -> void:
	var point := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: point = event.position
	elif event is InputEventScreenTouch and event.pressed: point = event.position
	else: return
	if map_container.size.y <= 0: return
	var i := 0
	var distance := INF
	for lane in range(3):
		var screen_point := camera.unproject_position(Vector3(0, 0, LANE_Z[lane]))
		var delta := absf(point.y - screen_point.y)
		if delta < distance:
			distance = delta
			i = lane
	_select_lane(i)

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material

func _box(parent: Node3D, at: Vector3, dimensions: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dimensions
	part.mesh = shape
	part.material_override = _material(tint)
	part.position = at
	parent.add_child(part)
	return part

func _formation_mesh(tint: Color, z: float, enemy: bool) -> Node3D:
	var group := Node3D.new()
	group.position.z = z
	world.add_child(group)
	for i in range(6):
		var unit := Node3D.new()
		unit.position = Vector3(float(i / 2) * (-0.75 if not enemy else 0.75), 0, -0.62 if i % 2 == 0 else 0.62)
		group.add_child(unit)
		_box(unit, Vector3(0, 0.23, 0), Vector3(0.63, 0.34, 0.46), tint.darkened(0.22))
		_box(unit, Vector3(0, 0.49, 0), Vector3(0.34, 0.25, 0.32), tint)
		_box(unit, Vector3(-0.25 if enemy else 0.25, 0.5, 0), Vector3(0.44, 0.10, 0.10), tint.lightened(0.25))
	return group

func _restart() -> void:
	revision += 1
	busy = false
	phase_text = ""
	enemy_text = ""
	cue_lane = -1
	hold_positions = false
	feedback.clear()
	selected = 1
	if is_instance_valid(model): model.free()
	model = Model.new()
	add_child(model)
	model.configure(player_profile, Ships.ENEMIES[0], player_pool)
	_refresh(false)

func _select_lane(i: int) -> void:
	if not is_instance_valid(model) or busy: return
	selected = i
	_refresh(false)

func _resources(side: String) -> String:
	var data: Dictionary = model.shared[side]
	return "%s   M %d (+%d)   E %d (+%d)   C %d (+%d)" % [
		player_profile.ship_name if side == "player" else "Occupation",
		data.materials, data.synthesizer, data.energy, data.reactor, data.crew, data.quarters]

func _refresh(animate: bool) -> void:
	if not model.active_lane(selected):
		for i in range(3):
			if model.active_lane(i):
				selected = i
				break
	status.text = "MOUNTAIN PASS · ROUND %d · %d/2 secured%s" % [
		model.round_number, model.secured_count(), " · " + model.outcome if not model.outcome.is_empty() else ""]
	player_stats.text = _resources("player")
	enemy_stats.text = _resources("enemy")
	for i in range(3):
		var lane: Dictionary = model.lanes[i]
		var p: Dictionary = lane.player
		var e: Dictionary = lane.enemy
		var suffix: String = lane.status.to_upper() if not lane.status.is_empty() else ("%d%% advance" % roundi(lane.progress))
		var trap := " · TRAP" if p.has(Traps.KEY) else ""
		lane_buttons[i].text = "%s · %s\n%d HP / %d ARM   vs   %d HP / %d ARM%s" % [
			Model.NAMES[i], suffix, p.hull, p.shields, e.hull, e.shields, trap]
		lane_buttons[i].set_pressed_no_signal(i == selected)
		lane_buttons[i].disabled = busy or not model.active_lane(i)
		(roads[i].material_override as StandardMaterial3D).albedo_color = cue_color.darkened(0.35) if i == cue_lane else (Color("354f53") if i == selected else Color("333d46"))
	var usable := not busy and model.current_actor == "player" and model.outcome.is_empty()
	for i in cards.size():
		var card: Resource = model.hands.player.cards[i]
		var face = cards[i]
		face.visible = card != null
		if card == null: continue
		var i_lane: int = model.target_lane("player", i, selected)
		var price := Persistent.cost(card, model.snapshot("player", i_lane))
		var displayed: Resource = card
		if price != card.cost:
			displayed = card.duplicate()
			displayed.set_meta("payable_cost", price)
		face.card_data = displayed
		face.set_armed(model.trap_slot("player") == i)
		var allowed: bool = usable and model.can_use("player", i, selected, false)
		face.set_playable(allowed, int(allowed))
		face.set_discardable(usable and model.can_use("player", i, selected, true))
	pass_button.disabled = not usable
	restart_button.disabled = busy
	var message := model.last_order
	if not model.last_round.is_empty(): message += "  |  " + model.last_round
	if message.is_empty(): message = "Select a lane and play a card. Secure two fronts before losing two."
	if not model.outcome.is_empty(): message = model.outcome + " · " + message
	notice.text = (phase_text if not phase_text.is_empty() else message) + ("\nLAST HOSTILE ORDER: " + enemy_text if not enemy_text.is_empty() else "")
	_sync_world(animate)

func _sync_world(animate: bool) -> void:
	if map_tween != null and map_tween.is_valid(): map_tween.kill()
	if animate: map_tween = create_tween().set_parallel(true)
	for i in range(3):
		var lane: Dictionary = model.lanes[i]
		var progress := float(lane.progress) / 100.0
		for side in ["player", "enemy"]:
			var group: Node3D = groups[i][side]
			var formation: Dictionary = lane[side]
			var count := clampi(ceili(float(formation.hull) / formation.hull_capacity * 6.0), 0, 6)
			for j in group.get_child_count(): (group.get_child(j) as Node3D).visible = j < count and not (side == "enemy" and lane.status == "secured")
			var x := lerpf(-10.2, 11.0, progress)
			if side == "enemy": x = minf(11.9, x + 3.5)
			if hold_positions: continue
			if animate: map_tween.tween_property(group, "position:x", x, 1.0)
			else: group.position.x = x

func _player_order(slot: int, discard: bool) -> void:
	if busy or model.current_actor != "player": return
	var result := model.play("player", slot, selected, discard)
	if result.is_empty(): return
	_refresh(true)
	if not result.extra and model.outcome.is_empty(): _next_round()

func _pass() -> void:
	if not busy and model.current_actor == "player" and model.outcome.is_empty(): _next_round()

func _next_round() -> void:
	busy = true
	var ticket := revision
	model.finish_turn()
	_refresh(true)
	# Keep opposing actions and territorial movement visible at separate beats.
	await get_tree().create_timer(0.40).timeout
	if ticket != revision or is_queued_for_deletion(): return
	for count in range(8):
		if not model.outcome.is_empty(): break
		var move := model.enemy_move()
		if move.is_empty(): break
		var result := model.play("enemy", move.slot, move.lane, move.discard, move.get("selected", -1))
		_refresh(true)
		await get_tree().create_timer(0.40).timeout
		if ticket != revision or is_queued_for_deletion(): return
		if result.is_empty() or not result.extra: break
	if model.outcome.is_empty(): model.finish_turn()
	busy = false
	_refresh(true)

func _exit() -> void:
	revision += 1
	get_tree().change_scene_to_file("res://scenes/battle_setup.tscn")
