extends RefCounted
# RESPONSIBILITY: Persist cinematic preference alongside the existing audio preference.
const PATH: String = "user://music.cfg"
enum CardInteraction { TACTICAL_SELECTION, DIRECT_PLAY }
static var _card_interaction := -1


static func card_interaction() -> int:
	if _card_interaction < 0:
		var config := ConfigFile.new()
		config.load(PATH)
		# Direct Play is the default for unconfigured installs; explicit choices
		# remain authoritative on existing installations.
		_card_interaction = clampi(int(config.get_value("presentation", "card_interaction",
			CardInteraction.DIRECT_PLAY)), 0, 1)
		if not config.has_section_key("presentation", "card_interaction"):
			config.set_value("presentation", "card_interaction", _card_interaction)
			config.save(PATH)
	return _card_interaction


static func set_card_interaction(value: int) -> Error:
	var config := ConfigFile.new()
	config.load(PATH)
	value = clampi(value, 0, 1)
	config.set_value("presentation", "card_interaction", value)
	var error := config.save(PATH)
	if error == OK:
		_card_interaction = value
		events.card_interaction_changed.emit(value)
	return error


static func skip_cinematics() -> bool:
	var settings := ConfigFile.new()
	settings.load(PATH)
	return bool(settings.get_value("presentation", "skip_cinematics", false))


static func set_skip_cinematics(enabled: bool) -> Error:
	var settings := ConfigFile.new()
	settings.load(PATH)
	settings.set_value("presentation", "skip_cinematics", enabled)
	return settings.save(PATH)


static func preview_hint_seen() -> bool:
	var settings := ConfigFile.new()
	settings.load(PATH)
	return bool(settings.get_value("presentation", "preview_hint_seen", false))


static func mark_preview_hint_seen() -> Error:
	var settings := ConfigFile.new()
	settings.load(PATH)
	settings.set_value("presentation", "preview_hint_seen", true)
	return settings.save(PATH)


# Shared presentation notification, without an autoload or save-game fields.
class Events extends RefCounted:
	signal battle_vfx_changed(enabled: bool)
	signal ui_motion_changed(profile: int)
	signal card_interaction_changed(mode: int)
	signal cinematic_drift_changed(enabled: bool)
	signal highlight_glow_changed(enabled: bool)
	signal stellar_shafts_changed(enabled: bool)
	signal celestial_cutouts_changed(enabled: bool)
	signal shield_fields_changed(enabled: bool)
static var events := Events.new()
static var _presentation_switches: Dictionary[String, bool] = {}


static func _presentation_switch(key: String, default: bool) -> bool:
	if not _presentation_switches.has(key):
		var settings := ConfigFile.new()
		settings.load(PATH)
		_presentation_switches[key] = bool(settings.get_value("presentation", key, default))
	return _presentation_switches[key]


static func _save_presentation_switch(key: String, enabled: bool) -> Error:
	# Save against the latest audio and preference values in the shared file.
	var settings := ConfigFile.new()
	settings.load(PATH)
	settings.set_value("presentation", key, enabled)
	var error := settings.save(PATH)
	if error == OK: _presentation_switches[key] = enabled
	return error


static func cinematic_drift() -> bool:
	return _presentation_switch("cinematic_drift", false)


static func set_cinematic_drift(enabled: bool) -> Error:
	var error := _save_presentation_switch("cinematic_drift", enabled)
	if error == OK: events.cinematic_drift_changed.emit(enabled)
	return error


static func highlight_glow() -> bool:
	return _presentation_switch("highlight_glow", false)


static func set_highlight_glow(enabled: bool) -> Error:
	var error := _save_presentation_switch("highlight_glow", enabled)
	if error == OK: events.highlight_glow_changed.emit(enabled)
	return error


static func starfront_free_rotation() -> bool:
	return _presentation_switch("starfront_free_rotation", false)


static func set_starfront_free_rotation(enabled: bool) -> Error:
	return _save_presentation_switch("starfront_free_rotation", enabled)


static func celestial_cutouts() -> bool:
	return _presentation_switch("celestial_cutouts", false)


static func set_celestial_cutouts(enabled: bool) -> Error:
	var error := _save_presentation_switch("celestial_cutouts", enabled)
	if error == OK: events.celestial_cutouts_changed.emit(enabled)
	return error


static func stellar_shafts() -> bool:
	return _presentation_switch("stellar_shafts", false)


static func set_stellar_shafts(enabled: bool) -> Error:
	var error := _save_presentation_switch("stellar_shafts", enabled)
	if error == OK: events.stellar_shafts_changed.emit(enabled)
	return error


static func battle_vfx() -> bool:
	return _presentation_switch("battle_vfx", true)


static func shield_fields() -> bool:
	return _presentation_switch("shield_fields", true)


static func set_shield_fields(enabled: bool) -> Error:
	var error := _save_presentation_switch("shield_fields", enabled)
	if error == OK: events.shield_fields_changed.emit(enabled)
	return error


static func set_battle_vfx(enabled: bool) -> Error:
	var error := _save_presentation_switch("battle_vfx", enabled)
	if error == OK:
		events.battle_vfx_changed.emit(enabled)
	return error


static func strategic_time_overview() -> bool:
	var settings := ConfigFile.new()
	settings.load(PATH)
	return bool(settings.get_value("presentation", "strategic_time_overview", true))


static func set_strategic_time_overview(enabled: bool) -> Error:
	var settings := ConfigFile.new()
	settings.load(PATH)
	settings.set_value("presentation", "strategic_time_overview", enabled)
	return settings.save(PATH)


static var _ui_motion := -1
static var _command_presentation := Vector2i(-1, -1)


static func command_presentation() -> Vector2i:
	if _command_presentation.x < 0:
		var settings := ConfigFile.new()
		settings.load(PATH)
		var saved: Variant = settings.get_value("presentation", "command_presentation", Vector2i(1, 0))
		_command_presentation = _command_options(saved) if saved is Vector2i else Vector2i(1, 0)
	return _command_presentation


static func set_command_presentation(options: Vector2i) -> Error:
	var settings := ConfigFile.new()
	settings.load(PATH)
	var value := _command_options(options)
	settings.set_value("presentation", "command_presentation", value)
	var result := settings.save(PATH)
	if result == OK: _command_presentation = value
	return result


static func _command_options(value: Vector2i) -> Vector2i:
	return value.clamp(Vector2i.ZERO, Vector2i(2, 3))


static func ui_motion() -> int:
	if _ui_motion < 0:
		var settings := ConfigFile.new()
		settings.load(PATH)
		_ui_motion = clampi(int(settings.get_value("presentation", "ui_motion", 1)), 0, 2)
	return _ui_motion


static func set_ui_motion(profile: int) -> Error:
	var settings := ConfigFile.new()
	settings.load(PATH)
	settings.set_value("presentation", "ui_motion", clampi(profile, 0, 2))
	var result := settings.save(PATH)
	if result == OK:
		_ui_motion = clampi(profile, 0, 2)
		events.ui_motion_changed.emit(_ui_motion)
	return result


# Session-latched test model: change the requested preference, then restart.
# Existing instantiated ships never change geometry halfway through a run.
static var _crescent_session := -1

static func crescent_preview_requested() -> bool:
	return _presentation_switch("crescent_preview", false)

static func crescent_preview() -> bool:
	if _crescent_session < 0:
		_crescent_session = int(crescent_preview_requested() or "--crescent" in OS.get_cmdline_user_args())
	return _crescent_session == 1

static func set_crescent_preview(enabled: bool) -> Error:
	# Lock the current session even if no Endeavour instance has been created yet.
	crescent_preview()
	return _save_presentation_switch("crescent_preview", enabled)
