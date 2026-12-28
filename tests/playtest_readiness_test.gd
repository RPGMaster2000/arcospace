extends SceneTree

const Build = preload("res://scripts/build_profile.gd")
const Details = preload("res://scripts/ui/system_details.gd")
const Rules = preload("res://encounters/expedition_rules.tres")
const State = preload("res://scripts/expedition_state.gd")
const Text = preload("res://scripts/ui/expedition_text.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	if "--playtest" in OS.get_cmdline_user_args():
		await verify_playtest_profile()
		print("Clean playtest profile: %d checks, %d failures" % [checks, failures])
		quit(1 if failures else 0)
		return

	var child_output := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "tests/playtest_readiness_test.gd", "--", "--playtest"], child_output, true)
	var child_log := "".join(child_output)
	check(code == 0 and child_log.contains("Clean playtest profile:") and child_log.contains("0 failures"), child_log)
	check(Build.developer_tools(), "Source runs retain intentional developer access")

	var state := State.new()
	state.start(0, Rules, 777)
	var previous := state.rng.state
	var initial := Details.text(state)
	check(initial.contains("Protect the Homeworld") and initial.contains("Incoming threats"), "Fresh status gives the active objective and threats")
	check(not initial.contains("Expedition upgrades") and not initial.contains("Temporary effects"), "Empty report sections are omitted")
	check(state.rng.state == previous, "Status is read-only")

	var poi_index := -1
	for index in state.encounters.size():
		if state.encounter_at(index).get("poi") == null: continue
		if state.poi_approaches(index).is_empty(): continue
		poi_index = index
		break
	check(poi_index >= 0, "Fresh Starfront has a timed PoI")
	if poi_index >= 0:
		var approach: Resource = state.poi_approaches(poi_index)[0]
		var offer := Text.approach_text(state, approach, true, poi_index)
		check(offer.contains("%d strategic seconds" % approach.get_meta("strategic_seconds"))
			and offer.contains(approach.get_meta("strategic_description")), "Preview shows committed time and exact payment or benefit")

	var overlay = preload("res://scripts/ui/info_overlay.gd").new()
	root.add_child(overlay)
	overlay.show_text("Short status")
	var detail := Button.new()
	detail.text = "Threats and Conditions"
	overlay.extra.add_child(detail)
	overlay.extra.show()
	for frame in 6: await process_frame
	var compact: float = overlay.panel.size.y
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab, true)
	check(root.gui_get_focus_owner() == detail, "Tab reaches the visible detail action")
	root.push_input(tab, true)
	check(root.gui_get_focus_owner() == overlay.close, "Tab stays inside the compact modal")
	overlay.show_text("Long status\n".repeat(45))
	for frame in 6: await process_frame
	check(compact < overlay.panel.size.y, "Short content uses a smaller window")
	check(root.get_visible_rect().encloses(overlay.panel.get_global_rect()), "Long content fits the safe viewport")
	check(overlay.panel.get_global_rect().encloses(overlay.close.get_global_rect()), "Close is always reachable")
	check(overlay.body.get_parent().get_v_scroll_bar().visible, "Long content scrolls independently of Close")
	overlay.free()
	print("Playtest readiness: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func verify_playtest_profile() -> void:
	check(not Build.developer_tools(), "Explicit playtest run disables developer tools")
	var title = preload("res://scenes/battle_setup.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title._select(1)
	check(title.start_button.disabled and title.begin_button.disabled, "Locked source honors a fresh profile's fleet restriction")
	title._select(0)
	check(not title.start_button.disabled, "The training ship remains available")
	var settings: CanvasLayer = title.settings_button.menu
	settings.present()
	check(not settings.main_menu_button.visible, "Playtest title has no developer launch or disabled menu button")
	var shafts: CheckButton = settings.stellar_shafts_toggle
	check(not shafts.is_visible_in_tree() and not shafts.button_pressed,
		"Experimental stellar shafts are hidden from playtesters and off by default")
	for control in [settings.strategic_time_toggle, settings.cinematic_drift_toggle,
		settings.shield_fields_toggle, settings.celestial_cutouts_toggle, settings._lens_toggle,
		settings._qvantor_toggle, settings._overdrive_toggle, settings._grade_button,
		settings._force_ftue_button, settings.find_child("CrescentPreview", true, false)]:
		check(is_instance_valid(control) and not control.is_visible_in_tree(), "Locked settings hide " + str(control.name))
	for control in settings.extra_settings.find_children("*", "OptionButton", true, false):
		if control.accessibility_name.begins_with("Battle choreography"):
			check(not control.is_visible_in_tree(), "Locked settings hide experimental choreography tuning")
	for control in [settings.music_toggle, settings.music_volume, settings.sfx_volume,
		settings.cinematics_toggle, settings.battle_vfx_toggle, settings.ui_motion,
		settings.card_interaction, settings.skip_tutorials, settings._feedback]:
		check(control.is_visible_in_tree(), "Locked settings retain " + str(control.name))
	check(not settings.highlight_glow_toggle.visible, "Experimental battle glow is hidden before developer unlock")
	check(settings.build_label.text == "Build " + Build.identification(), "Visible build ID matches the release identifier")
	title._open_developer_testing()
	check(not is_instance_valid(title.developer_menu), "Direct launch opener is also gated")
	settings._developer_button.pressed.emit()
	check(settings._pin.is_visible_in_tree() and settings._pin.entry.secret and settings._pin.entry.max_length == 4,
		"Developer access offers masked four-digit entry")
	settings._pin.entry.text = "1234" if Build.DEVELOPER_PIN != "1234" else "5432"
	settings._pin.submit()
	check(not Build.developer_tools() and settings._pin.feedback.text.contains("Incorrect"), "A wrong PIN is retryable")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	check(settings.shade.visible and not settings._pin.visible, "Android Back closes only the PIN entry")
	settings._developer_button.pressed.emit()
	settings._pin.entry.text = Build.DEVELOPER_PIN
	settings._pin.submit()
	check(Build.developer_tools() and settings.main_menu_button.is_visible_in_tree(),
		"Correct PIN, including any leading zero, reveals developer controls")
	check(settings.highlight_glow_toggle.is_visible_in_tree(), "Developer unlock exposes experimental battle glow")
	check(shafts.is_visible_in_tree() and settings.celestial_cutouts_toggle.is_visible_in_tree()
		and settings.cinematic_drift_toggle.is_visible_in_tree(), "Developer unlock retains all experimental tuning")
	check(not Build.overdrive_enabled(), "Unlock does not enable Overdrive")
	settings._overdrive_toggle.set_pressed(true)
	check(Build.overdrive_enabled(), "Overdrive is a separate opt-in")
	settings._developer_button.pressed.emit()
	check(not Build.developer_tools() and not Build.overdrive_enabled() and not settings.main_menu_button.visible,
		"Relock immediately removes developer controls and resets Overdrive")
	check(not settings.highlight_glow_toggle.visible, "Relock hides experimental battle glow")
	check(not shafts.is_visible_in_tree() and not shafts.button_pressed, "Relock hides the experimental option without changing its preference")

	settings.dismiss()
	title.free()

	var state := State.new()
	state.start(0, Rules, 777, {"mode": "warzone", "stage": 5, "rank": 2, "seed": "123"})
	check(state.developer_test.is_empty(), "Developer launch settings are ignored in playtest mode")
	check(state.is_defense() and state.system_number == 1, "Normal campaign routing remains active")
	check(state.seed_used == 777, "A developer seed cannot override playtest generation")
	var battle_menu = preload("res://scripts/ui/battle_menu.gd").new()
	battle_menu.developer_one_hit_kill_available = true
	root.add_child(battle_menu)
	check(not battle_menu.panel.find_child("DeveloperOneHitKill", true, false).visible, "Playtest battle never exposes One-Hit Kill")
	battle_menu.free()
