extends SceneTree

const PROFILE = preload("res://scripts/tutorial/tutorial_profile.gd")
const PREFS = preload("res://scripts/ui/menu_preferences.gd")
const STATE = preload("res://scripts/expedition_state.gd")
const RULES = preload("res://encounters/expedition_rules.tres")
const HOST = preload("res://scenes/expedition.tscn")
const CONTACT = preload("res://tests/fixtures/expedition_contact.gd")
const SAVE = preload("res://scripts/persistence/expedition_save.gd")
const GUIDED_BATTLE = preload("res://scripts/tutorial/guided_battle.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	PROFILE.initialize()
	PREFS.set_skip_cinematics(true)
	PREFS.set_ui_motion(0)
	PREFS.set_battle_vfx(false)
	root.size = Vector2i(1280, 720)
	for step in ["welcome", "intercept", "briefing", "skill_open", "upgrade", "battle", "rewards_skills"]:
		await skip_step(step)
	PREFS.set_card_interaction(PREFS.CardInteraction.TACTICAL_SELECTION)
	await skip_step("battle")
	PREFS.set_card_interaction(PREFS.CardInteraction.DIRECT_PLAY)
	await resume_with_skip()
	var state := STATE.new()
	state.start(0, RULES, 88115, {}, STATE.SkillProgress.GRID)
	var legacy := SAVE.new().decode(SAVE.encode(state))
	check(legacy != null and legacy.guided.is_empty(), "A legacy expedition needs no tutorial record")
	var bad := SAVE.encode(state)
	bad.guided = {"step":"unknown", "encounter":3000}
	var restored := SAVE.new().decode(bad)
	check(restored != null and restored.guided.is_empty(), "Unknown tutorial progress cannot invalidate the expedition")
	var host = HOST.instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state":state}
	state.guided = {"step":"free", "encounter":-1}
	root.add_child(host)
	state.skills.completed_system = 1
	await process_frame
	await process_frame
	check(PROFILE.fleet_unlocked() and PROFILE.available("res://ships/player/orion.tres"), "A committed completion marker unlocks the rest of the fleet even with tutorials off")
	host.queue_free()
	await process_frame
	print("Guided lifecycle: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func skip_step(step: String) -> void:
	PROFILE.skip(false)
	var state := STATE.new()
	state.start(0, RULES, 88115, {}, STATE.SkillProgress.GRID)
	var target := -1
	if step in ["briefing", "battle"]:
		for unit in state.defense.units:
			if not unit.mothership and state.defense.available(unit):
				target = unit.encounter
				break
		check(target >= 0 and CONTACT.reach(state, target), "Fixture establishes a real encounter contact")
	state.guided = {"step":step, "encounter":target}
	if step == "rewards_skills":
		state.battles_won = 1
		state.salvage = 10
		state.guided.receipt = {"salvage":10, "skills":2, "hull":state.hull}
		var restored := SAVE.new().decode(SAVE.encode(state))
		check(restored != null and restored.guided.receipt.skills == 2, "A finished battle can resume its committed receipt lesson")
	var host = HOST.instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state":state}
	root.add_child(host)
	match step:
		"skill_open":
			state.grant_skill_points(2)
			host._show_skill_grid()
		"upgrade":
			state.skills.upgrades = 1
			host._show_current_deck()
		"battle":
			host.start_battle(target)
	var deadline := Time.get_ticks_msec() + 18000
	while not host.tutorial.focus.active and Time.get_ticks_msec() < deadline: await process_frame
	check(host.tutorial.focus.active, "Guidance is visible before skipping " + step)
	var board: Control = host.battle
	var combat: Dictionary = {}
	var cards: Array = []
	var presenter: CanvasLayer = host.tutorial.focus
	if is_instance_valid(board):
		combat = board._both_states()
		cards = board.hand.cards.duplicate()
		if PREFS.card_interaction() == PREFS.CardInteraction.TACTICAL_SELECTION:
			board.get_node(board.card_slots[0]).pressed.emit()
			await process_frame
			check(board.card_focus.focus.active, "Explicit Tactical Selection still offers its focused descriptor")
			if board.card_focus.focus.active: presenter = board.card_focus.focus
		else:
			# Skipping during a highlighted Direct Play card must not commit it.
			check(not board.card_focus.focus.active, "Guided Direct Play does not force a tactical descriptor")
	var pressed := false
	for control in presenter._actions.get_children():
		if control.text == "Skip Tutorial":
			control.pressed.emit()
			pressed = true
			break
	check(pressed and PROFILE.skipped() and state.guided.step == "free", "Visible Skip Tutorial releases phase " + step)
	check(not host.tutorial.focus.active and host.tutorial.permits_travel(-3), "Skip immediately restores normal map input")
	if is_instance_valid(board):
		check(board._both_states() == combat and board.hand.cards == cards and not board.card_focus.focus.active,
			"Skipping a selected card preserves the existing hand and battle state")
		PROFILE.skip(false)
		check(not GUIDED_BATTLE.active(board) and GUIDED_BATTLE.expected_slot(board) == -1,
			"Re-enabling contextual guidance cannot restart a skipped battle script")
	check(state.battles_won == int(step == "rewards_skills") and state.salvage == (10 if step == "rewards_skills" else 0),
		"Skipping cannot grant or replay a reward")
	host.queue_free()
	await process_frame


func resume_with_skip() -> void:
	PROFILE.skip(true)
	var state := STATE.new()
	state.start(0, RULES, 88115, {}, STATE.SkillProgress.GRID)
	var target: int = state.defense.units[0].encounter
	state.guided = {"step":"intercept", "encounter":target}
	var host := HOST.instantiate()
	host.persistence_enabled = false
	host.resume_data = {"state":state}
	root.add_child(host)
	await process_frame
	await process_frame
	check(state.guided.step == "free" and state.guided.encounter == -1 and not host.tutorial.focus.active,
		"Skip Tutorials set at the title takes effect on a resumed opening map")
	host.queue_free()
	await process_frame


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
