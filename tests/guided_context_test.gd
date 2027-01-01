extends SceneTree
## Staged public gameplay states for later lessons. No automatic purchases or combat actions.
const PROFILE = preload("res://scripts/tutorial/tutorial_profile.gd")
const PREFS = preload("res://scripts/ui/menu_preferences.gd")
const STATE = preload("res://scripts/expedition_state.gd")
const RULES = preload("res://encounters/expedition_rules.tres")
const HOST = preload("res://scenes/expedition.tscn")
const CONTACT = preload("res://tests/fixtures/expedition_contact.gd")

var checks := 0
var failures := 0
var photos := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	photos = "--captures" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	PROFILE.initialize()
	PROFILE.skip(false)
	PREFS.set_skip_cinematics(true)
	PREFS.set_ui_motion(0)
	PREFS.set_battle_vfx(false)
	root.size = Vector2i(1280, 720)
	await combat_lessons()
	await system_lessons()
	await invasion_lessons()
	await warzone_lesson()
	print("Guided context: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func combat_lessons() -> void:
	var state := STATE.new()
	state.start(0, RULES, 88115, {}, STATE.SkillProgress.GRID)
	state.boons.award(1)
	state.boons.assign_resource(state.MajorBoons.OVERDRIVE, "energy")
	var index: int = state.defense.units[0].encounter
	if state.defense.units[0].mothership: index = state.defense.units[1].encounter
	check(CONTACT.reach(state, index), "Ordinary battle fixture makes contact")
	var host := open(state)
	host.start_battle(index)
	var board: Control = host.battle
	if not is_instance_valid(board):
		check(false, "Ordinary battle starts")
		host.queue_free()
		return
	var deadline := Time.get_ticks_msec() + 20000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	board.hand.cards[0] = preload("res://cards/147_threat_response.tres")
	board.refresh_display()
	await lesson(host, "trap")
	check(board.hand.cards[0].effects.has("trap") and board.ship_snapshot("player").get("armed_trap", {}).is_empty(),
		"Trap instruction leaves the card unarmed")
	end_lesson(host, "trap")
	board.turn_number = 3
	await lesson(host, "allocation")
	check(host.tutorial.focus.allowed.has("context.target"), "Power Allocation explicitly permits the existing control")
	board.allocation_button.pressed.emit()
	for i in 4: await process_frame
	check(board.allocation_popup.shade.visible and PROFILE.seen("allocation"), "Opening Power Allocation acknowledges the contextual hint")
	board.allocation_popup.dismiss()
	board.player_energy = board.ResourceOverdrive.DATA.cost
	board.refresh_display()
	host.tutorial.next_context_at = 0
	for i in 10: await process_frame
	check(host.tutorial.lesson != "context.overdrive", "An affordable Overdrive no longer interrupts play with a tutorial")
	check(board.activate_overdrive(board.ResourceOverdrive.Mode.SHIELDS, "energy"), "The player can still charge Overdrive through its ordinary action")
	check(board.major_overdrive.charging >= 0 and board.battle_effects.overdrive_family == "energy",
		"Charging uses the live combat indicator")
	deadline = Time.get_ticks_msec() + 20000
	while not board.card_input_ready() and Time.get_ticks_msec() < deadline: await process_frame
	for i in 10: await process_frame
	check(board.card_input_ready() and board.major_overdrive.charging < 0 and board.major_overdrive.cooldown > 0,
		"The actual Overdrive release remains functional")
	check(host.tutorial.lesson != "context.overdrive_release", "Overdrive release does not interrupt the next turn")
	host.queue_free()
	await process_frame


func system_lessons() -> void:
	var state := STATE.new()
	state.start(0, RULES, 88115, {}, STATE.SkillProgress.GRID)
	var home: Vector3 = state.defense.start
	for unit in state.defense.units:
		if unit.mothership or unit.status != "active": continue
		state.defense.neutralize(unit.encounter)
		state.encounters[unit.encounter].completed = true
	state._advance_strategy(52.0, home, home, true)
	var host := open(state)
	for i in 30: await process_frame
	check(state.defense.revealed, "Mothership remains revealed")
	check(host.tutorial.lesson != "context.mothership", "Revealed mothership does not interrupt play with a second mission explanation")
	host.queue_free()
	await process_frame
	var completed := STATE.new()
	completed.start(1, RULES, 88115, {}, STATE.SkillProgress.GRID)
	completed.skills.completed_system = 1
	completed.boons.award(1)
	host = open(completed)
	await lesson(host, "fleet")
	end_lesson(host, "fleet")
	await lesson(host, "boon")
	check(completed.boons.overdrive_link().is_empty(), "Boon guidance leaves the permanent family choice to the player")
	host.queue_free()
	await process_frame


func invasion_lessons() -> void:
	var state := STATE.new()
	state.start(0, RULES, 42, {}, STATE.SkillProgress.GRID)
	var invasion: RefCounted = state.defense.invasion
	check(invasion != null, "Normal Starfront starts with an invasion")
	if invasion == null: return
	var host := open(state)
	await lesson(host, "occupied_planet")
	var planet_copy: String = host.tutorial.focus._content.get_child(0).text
	check(planet_copy.contains("Engage Liberation"), "Planet lesson names the occupied dossier action")
	var marker: Control = host.tutorial.focus.resolve("context.target")
	var selected := -1
	for key in invasion.planets:
		if host.star_map.markers.get(int(key)) == marker: selected = int(key)
	check(selected >= 0 and state.can_visit(selected), "Planet lesson highlights a visitable occupied planet")
	check(state.active_battle < 0 and state.battles_won == 0, "Opening the planet lesson does not start combat")
	end_lesson(host, "occupied_planet")
	check(PROFILE.seen("occupied_planet"), "The occupied planet lesson is recorded once")
	if selected >= 0:
		invasion.planet(selected).cooldown = 1.0
		check(host.tutorial._occupied_planet_hint_target() != marker, "A retry cooldown prevents highlighting that planet")
	host.queue_free()
	await process_frame


func warzone_lesson() -> void:
	var state := STATE.new()
	state.start(0, RULES, 88115, {"mode":"warzone", "stage":2, "rank":-1}, STATE.SkillProgress.GRID)
	var host := open(state)
	var effort: int = state.warzone.effort
	await lesson(host, "warzone")
	check(state.is_warzone() and state.warzone.effort == effort, "Warzone introduction changes no objective progress")
	end_lesson(host, "warzone")
	var site: int = state.warzone.links[0].y
	state.warzone.capture_cutoffs[site] = {"side":"allied", "present":[state.warzone.PLAYER]}
	await lesson(host, "supply_cut")
	check(host.tutorial.focus.resolve("context.target") == host.screen.overview_hud.lattice_button,
		"Interrupted captures highlight the existing lattice control")
	host.queue_free()
	await process_frame


func open(state: Resource) -> Control:
	state.guided = {"step":"free", "encounter":-1}
	var host := HOST.instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state":state}
	root.add_child(host)
	return host


func end_lesson(host: Control, id: String) -> void:
	host.tutorial._complete_context(id)
	# Stage the next independent example without waiting for the normal cooldown.
	host.tutorial.next_context_at = 0


func lesson(host: Control, id: String) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while host.tutorial.lesson != "context." + id and Time.get_ticks_msec() < deadline: await process_frame
	check(host.tutorial.lesson == "context." + id, "Public decision boundary offers " + id)
	if photos and host.tutorial.lesson == "context." + id:
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		var dir := "res://.godot/testlogs/guided-expedition"
		DirAccess.make_dir_recursive_absolute(dir)
		root.get_texture().get_image().save_webp("%s/staged-%s-%s.webp" % [dir, id, RenderingServer.get_current_rendering_method()], true, 0.86)


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
