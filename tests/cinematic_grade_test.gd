extends SceneTree

const GradeCurve = preload("res://scripts/presentation/cinematic_grade_curve.gd")
const Build = preload("res://scripts/build_profile.gd")
const Settings = preload("res://scripts/ui/settings_menu.gd")

var checks := 0
var failures := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var service := root.get_node("CinematicGrade")
	var sfx := root.get_node("Sfx")
	var old_volume: float = sfx.volume
	sfx.set_volume(0.0, false)
	var neutral := GradeCurve.sanitized()
	var invalid := GradeCurve.sanitized({"exposure": 30, "saturation": "bad", "gamma_b": NAN, "sky_peak": 0})
	check(not GradeCurve.has_color_grade(neutral), "Neutral edit is a render no-op")
	check(invalid.exposure == 1.5 and invalid.saturation == 1.0 and invalid.gamma_b == 0.0 and invalid.sky_peak == 0.45,
		"Unknown, non-finite, and out-of-range preset values cannot leak into grade")
	check(is_equal_approx(GradeCurve.channel(0.5, 0.0, 0.0, 0.0, neutral), 0.5), "Neutral tone curve has identity response")
	var trial := GradeCurve.sanitized({"exposure": 0.4, "contrast": 1.3, "gamma": 0.1, "shoulder": 0.8})
	check(GradeCurve.channel(0.0, 0.0, trial.gamma, 0.0, trial) == 0.0, "Exposure and contrast do not wash black to grey")
	var soft := GradeCurve.sanitized({"shoulder": 0.8})
	check(GradeCurve.channel(1.0, 0.0, 0.0, 0.0, soft) < GradeCurve.channel(1.0, 0.0, 0.0, 0.0, neutral),
		"Roll-off compresses high values at equal exposure")
	check(GradeCurve.channel(0.5, 0.0, 0.3, 0.0, neutral) > GradeCurve.channel(0.5, 0.0, 0.0, 0.0, neutral),
		"Independent gamma brightens its midtones")
	# Isolate persistence from anybody's actual local grade presets.
	var saved_config: ConfigFile = service._config
	service._config = ConfigFile.new()
	service._config_path = "user://cinematic_grade_fixture.cfg"
	service.load_slot(1)
	service.set_grade({"gamma_b": 0.22})
	check(service.save_slot() == OK, "Save writes a local grade preset")
	service.load_slot(2)
	service.set_grade({"exposure": -0.5})
	check(service.save_slot() == OK, "A second slot can be saved independently")
	service._config = ConfigFile.new()
	check(service._config.load(service._config_path) == OK, "Saved grade config can be reopened")
	service.load_slot(1)
	check(is_equal_approx(service.grade.gamma_b, 0.22) and service.grade.exposure == 0.0, "Restoring one grade does not load another's controls")
	DirAccess.remove_absolute(service._config_path)
	service._config = saved_config
	service._config_path = service.CONFIG
	service.load_slot(0)
	Build.lock()
	var menu := Settings.new()
	root.add_child(menu)
	menu.present()
	check(not menu._grade_button.visible, "The grade panel is not public playtest UI")
	Build._unlocked = true
	menu._refresh_developer_controls()
	menu.present()
	check(menu._grade_button.visible, "Settings exposes the lab on developer access")
	menu._grade_button.pressed.emit()
	var panel: CanvasLayer = service._panel
	check(panel != null and panel.opened and paused and not menu.shade.visible,
		"Production Settings entry opens the undimmed lab and preserves pause ownership")
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.adjustment_saturation = 1.23
	root.add_child(world)
	var inset := SubViewport.new()
	inset.own_world_3d = true
	root.add_child(inset)
	var cameo := WorldEnvironment.new()
	cameo.environment = Environment.new()
	inset.add_child(cameo)
	service.set_grade({"gamma_b": 0.2, "saturation": 0.8, "sky_exposure": -0.5})
	service.set_enabled(true)
	await process_frame
	await process_frame
	check(world.environment.adjustment_enabled and cameo.environment.adjustment_enabled
		and world.environment.adjustment_color_correction == cameo.environment.adjustment_color_correction
		and is_equal_approx(world.environment.adjustment_saturation, 0.8),
		"The same native grade reaches the main scene and independent PoI viewports")
	check(service.sky_parameters() == Vector4(-0.5, 0.0, 1.0, 1.0), "Sky tweaks are independent of the scene LUT")
	service.compare_original(true)
	check(not world.environment.adjustment_enabled and world.environment.adjustment_color_correction == null
		and is_equal_approx(world.environment.adjustment_saturation, 1.23) and not cameo.environment.adjustment_enabled,
		"A/B exactly restores authored environment before returning to the grade")
	service.compare_original(false)
	panel.close()
	check(not panel.opened and not paused and world.environment.adjustment_enabled,
		"Closing the panel restores simulation without dropping the preview grade")
	Build.lock()
	service.settings_access_changed()
	await process_frame
	await process_frame
	check(not world.environment.adjustment_enabled and not cameo.environment.adjustment_enabled,
		"Developer lock releases the grade on all active environments")
	menu.free()
	inset.free()
	world.free()
	sfx.set_volume(old_volume, false)
	print("Cinematic Grade: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
