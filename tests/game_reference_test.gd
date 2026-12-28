extends SceneTree
var failures: int = 0
var checks: int = 0
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var guide = preload("res://scripts/ui/game_reference.gd")
	var chapters: Dictionary = guide.sections(ThemeDB.fallback_font)
	var beginner: String = guide.text(ThemeDB.fallback_font)
	check(beginner.find("[url=start]") < beginner.find("[url=map]"), "Beginner reference follows expedition order")
	check(beginner.find("[url=map]") < beginner.find("[url=battle]"), "Map comes before combat")
	check(beginner.find("[url=system]") < beginner.find("[url=rewards]"), "Core loop includes system objectives and deck progression")
	check(["Synthesizer", "Reactor", "Quarters"].all(func(name): return chapters.resources[1].contains(name)), "Resource topic explains all three production systems")
	check(chapters.defenses[1].contains("Shields") and chapters.defenses[1].contains("Hull")
		and chapters.rewards[1].contains("Salvage"), "Topics explain protection and persistent currency")
	check(chapters.system[1].contains("optional") and chapters.system[1].contains("already on the map remain"),
		"Starfront reference distinguishes optional liberation from the victory condition and existing threats")
	var style = preload("res://scripts/ui/encounter_presentation.gd")
	check(style.meaning("jump").contains("disable") and style.meaning("travel").contains("FTL Jump")
		and chapters.emp[1].contains("60% before resistance") and chapters.emp[1].contains("keep your charge")
		and chapters.emp[1].contains("EMP Disruption") and chapters.emp[1].contains("FTL Jump"), "Separate the Pulse, missile interception and departure")
	check(chapters.assault[1].contains("three checkpoints") and chapters.assault[1].contains("simultaneously"), "Assault explains lane and volley timing")
	check(chapters.hand[1].contains("Scramble") and chapters.cards[1].contains("printed") and chapters.battle[1].contains("Direct Play"), "Explain tactical commands, discard basis and default controls")
	var profile = preload("res://scripts/build_profile.gd")
	check(beginner.contains("[url=warzone]") == profile.developer_tools(), "Keep the locked index focused on the playable expedition")
	var lessons = preload("res://scripts/tutorial/tutorial_lessons.gd")
	for id in lessons.CONTEXT:
		var topic: String = guide.topic_for_lesson(id)
		check(chapters.has(topic) or (topic.is_empty() and id in ["boon", "overdrive", "overdrive_release"]), "Context help resolves: " + id)
	check(guide.topic_for_lesson("modifier.2") == "modifiers", "Variant lessons resolve to the same topic")
	check(chapters.rewards[1].contains("Tactical Archive") and chapters.rewards[1].contains("Engineering"), "Reference uses current progression UI")
	check(chapters.installation[1].contains("stored stock"), "Turret reference describes inventory placement")
	for key in chapters:
		if key == "warzone" and not profile.developer_tools(): continue
		check(beginner.contains("[url=%s]" % key), "Every topic remains reachable from the index")
	for dimensions in [Vector2i(1280,720), Vector2i(960,540)]:
		root.size = dimensions
		var board = load("res://scenes/board_3d.tscn").instantiate()
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		board.enemy_timer.stop()
		await process_frame
		var reference = board.settings_button.information
		var state: String = str(board._both_states())
		var charge = board.get_node("FTLPanel/Charge")
		var event := InputEventScreenTouch.new()
		event.position = charge.get_global_rect().get_center()
		event.pressed = true
		root.push_input(event, true)
		await create_timer(0.1).timeout
		check(reference.shade.visible and reference.body.text.contains("EMP Pulse"), "EMP label opens shared reference")
		check(str(board._both_states()) == state and board.winner.is_empty(), "Help tap performs no combat action")
		for key in preload("res://scripts/ui/game_reference.gd").sections(ThemeDB.fallback_font):
			reference.show_reference(key)
			await create_timer(0.05).timeout
			check(reference.body.text.contains(chapters[key][0]) and reference.body.text.contains("[url=index]"), "Contextual topic has its heading and a way back")
		check(root.get_visible_rect().encloses(reference.panel.get_global_rect()), "Reference panel fits landscape viewport")
		reference.show_reference("icons")
		var scroll = reference.body.get_parent()
		reference.show_text(reference.body.text + "\nTall content".repeat(40))
		await create_timer(0.1).timeout
		check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page, "Long reference scrolls")
		scroll.scroll_vertical = 100
		check(scroll.scroll_vertical > 0, "Reference accepts scrolling")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/testlogs/game-reference-%d.png" % dimensions.x)
		reference.dismiss()
		board.queue_free()
		await process_frame
	profile.lock()
	check(not guide.text(ThemeDB.fallback_font).contains("[url=warzone]") and guide.text(ThemeDB.fallback_font, "warzone").contains("Lattice"),
		"Locked index omits future systems while legacy contextual help still resolves")
	print("Game reference: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
