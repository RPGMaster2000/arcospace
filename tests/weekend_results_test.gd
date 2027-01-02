extends SceneTree
const State = preload("res://scripts/expedition_state.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const Adapter = preload("res://scripts/combat/battle_adapter.gd")
var checks := 0
var failures := 0
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(text)
func _initialize() -> void: call_deferred("run")
func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://.godot/testlogs/weekend")
	root.get_texture().get_image().save_png("res://.godot/testlogs/weekend/"+label+"-"+RenderingServer.get_current_rendering_method()+".png")
func run() -> void:
	for outcome in ["hull","systems_failure","emp","mothership","mothership_emp","mothership_systems_failure","last_fighter","return_loss"]:
		root.size = Vector2i(960,540) if outcome == "emp" else Vector2i(1280,720)
		var rules: Resource = Rules.duplicate(true)
		rules.game_mode = "defense"
		rules.log_rolls = false
		var state := State.new()
		state.start(0,rules,31025)
		var boss: bool = outcome.begins_with("mothership")
		if boss: state.defense.revealed = true
		var index: int = state.defense.mothership_index() if boss else 0
		if outcome == "last_fighter":
			for unit in state.defense.units:
				if unit.encounter != index and state.defense.available(unit):
					state.defense.neutralize(unit.encounter)
					state.encounters[unit.encounter].completed = true
		if outcome == "return_loss":
			state.defense.integrity = 1
			state.defense.missiles.launch_from(state.defense.home - Vector3.RIGHT, state.defense)
		state.defense.contact = index
		var balance: int = state.salvage
		var board = preload("res://scenes/board_3d.tscn").instantiate()
		board.expedition = state
		Adapter.configure(board,state.prepare_battle(index))
		board.get_node("BattleEffects").enabled = false
		root.add_child(board)
		board.enemy_timer.stop()
		if outcome.ends_with("emp"):
			board.ftl.charge = board.ftl.charge_target
			board._warp_out()
		elif outcome.ends_with("systems_failure"):
			board.enemy_reactor = 0
			board.enemy_quarters = 0
			board._sync_systems_failure()
			board.systems_failure.remaining.enemy = 0
		else: board.enemy_hull = 0
		board._check_winner()
		board.refresh_display()
		var result: Control = board.get_node("MatchResult")
		var deadline := Time.get_ticks_msec()+6000
		while not result.started and Time.get_ticks_msec() < deadline: await process_frame
		check(result.started,"Committed result starts presentation")
		if not result.started:
			board.queue_free()
			await process_frame
			continue
		result.skip()
		var heading := ("MOTHERSHIP DISABLED" if outcome.ends_with("emp") or outcome.ends_with("systems_failure") else "MOTHERSHIP DESTROYED") if boss else ("VESSEL DISABLED" if outcome == "emp" else "VICTORY")
		if outcome == "last_fighter":
			heading = "SYSTEM SECURED"
			check(state.defense.complete and not result.subtitle.text.contains("Mothership"), "Final fighter keeps its own identity when securing Starfront")
		if outcome == "return_loss":
			check(state.run_ended and result.subtitle.text.contains("Homeworld"), "Battle win distinguishes Homeworld defeat during committed time")
		if boss:
			var method := "EMP PULSE" if outcome.ends_with("emp") else ("SYSTEMS FAILURE" if outcome.ends_with("systems_failure") else "HULL DESTROYED")
			check(result.subtitle.text == method, "Mothership receipt identifies the actual defeat method")
			check(is_instance_valid(result.command_status) and result.command_status.is_visible_in_tree()
				and result.command_status.modulate.a > 0.99
				and result.command_status.text.contains("CLEAR REMAINING THREATS")
				and not result.command_status.text.contains("SYSTEM SECURED"),
				"Mothership win explains remaining threats in the visible command status")
		check(result.banner.text == heading,"Correct heading for "+outcome)
		if boss: check(not state.system_objective_complete() and state.defense.mothership_destroyed(), "Mothership victory leaves system cleanup pending")
		check(result.summary.earned == state.salvage-balance and result.summary.balance == state.salvage,"Summary uses committed earned reward and balance")
		if outcome == "systems_failure": check(result.subtitle.text == "Enemy Systems Disabled","Systems Failure does not imply hull destruction")
		if outcome == "emp": check(result.subtitle.text.contains("neutralized") and result.summary.upgrades == 0,"EMP describes recovery without inventing upgrade rewards")
		var committed: int = state.salvage
		result.skip()
		board._record_result()
		board.refresh_display()
		check(state.salvage == committed,"Repeated skip and refresh never duplicate rewards")
		check(not result.get_node("Panel/Continue").disabled,"Skip immediately enables existing continuation action")
		for dimensions in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540),Vector2i(900,600),Vector2i(686,386)]:
			root.size = dimensions
			for frame in range(3): await process_frame
			result.fit()
			var next: Control = result.get_node("Panel/Continue")
			check(result.details_button == null and result.lines == null,"Victory has no details or balance block")
			if is_instance_valid(result.develop_button):
				check(result.develop_button.text == "Command Center","Development is labeled Command Center")
				check(not next.get_global_rect().intersects(result.develop_button.get_global_rect()),"Essential actions remain separate after resize")
				check(not result.rewards.get_global_rect().intersects(result.develop_button.get_global_rect()),"Large stat icons leave space for Command Center")
			check(result.get_global_rect().encloses(result.rewards.get_global_rect()),"Rewards fit without essential scrolling")
		root.size = Vector2i(960,540) if outcome == "emp" else Vector2i(1280,720)
		for frame in range(4): await process_frame
		await capture("result-"+outcome)
		board.queue_free()
		for frame in range(4): await process_frame
	print("Weekend results: %d checks, %d failures" % [checks,failures])
	quit(1 if failures else 0)
