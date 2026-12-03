extends SceneTree

const Grid = preload("res://scripts/ui/skill_grid_screen.gd")
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.content_scale_size = Vector2i(686, 384)
	root.size = Vector2i(686, 384)
	var rules := Rules.duplicate()
	rules.game_mode = "exploration"
	rules.warzone_campaign_enabled = false
	var state := State.new()
	state.start(1, rules, 88115, {}, State.SkillProgress.GRID)
	var screen := Grid.new()
	root.add_child(screen)
	state.grant_skill_points(7)
	screen.present(state)
	for frame in 5: await process_frame
	var canvas := screen.canvas
	check(root.get_visible_rect().encloses(screen.sidebar.get_global_rect()), "Grid sidebar fits the compact viewport")
	await tap(canvas.position + canvas._overview_point("orion"), canvas, true)
	check(screen.region == "orion" and "orion" not in state.skills.disciplines, "Touch can inspect a locked discipline")
	screen._overview()
	await tap(canvas.position + canvas._overview_point("thunderbolt"), canvas, false)
	check(screen.region == "thunderbolt", "Mouse opens a detailed tree")
	var node: Dictionary = State.SkillGraph.nodes()["thunderbolt/energy"]
	await tap(canvas.position + canvas._point(node), canvas, true)
	check(screen.selected_id == node.id, "Touch selects a reachable node")
	screen._purchase("")
	check(state.skills.purchased.has(node.id) and state.skills.upgrades == 1, "Purchase updates the active viewport ledger")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = canvas.size / 2.0
	wheel.pressed = true
	canvas._gui_input(wheel)
	check(canvas.zoom > 1.0, "Mouse wheel changes zoom")
	var before := canvas.zoom
	for index in 2:
		var contact := InputEventScreenTouch.new()
		contact.pressed = true
		contact.index = index
		contact.position = Vector2(90.0 + index * 75, 110)
		canvas._gui_input(contact)
	var pinch := InputEventScreenDrag.new()
	pinch.index = 1
	pinch.position = Vector2(200, 110)
	pinch.relative = Vector2(35, 0)
	canvas._gui_input(pinch)
	check(canvas.zoom > before, "Two touch points pinch-zoom")
	for index in 2:
		var contact := InputEventScreenTouch.new()
		contact.index = index
		canvas._gui_input(contact)
	var pan_before := canvas.pan
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_MIDDLE
	down.pressed = true
	down.position = Vector2(80, 90)
	canvas._gui_input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(110, 110)
	drag.relative = Vector2(30, 20)
	canvas._gui_input(drag)
	check(canvas.pan == pan_before + drag.relative, "Mouse drag pans without purchasing a node")
	screen.queue_free()
	await process_frame
	print("Skill grid UI: %d failures" % failures)
	quit(1 if failures else 0)


func tap(position: Vector2, canvas: Control, touch: bool) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = position - canvas.position + canvas.get_global_rect().position
		root.push_input(event, true)
		await process_frame


func check(condition: bool, issue: String) -> void:
	if not condition:
		failures += 1
		push_error(issue)
