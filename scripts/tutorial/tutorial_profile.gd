extends RefCounted
## Local presentation and fleet availability. Expedition rewards never use this file.
const PATH := "user://tutorials.cfg"
const TRAINING_SHIP := "res://ships/player/endeavour.tres"

class Changes extends RefCounted:
	signal changed

static var events := Changes.new()
static var _profile: ConfigFile


static func initialize() -> void:
	if _profile != null: return
	_profile = ConfigFile.new()
	if _profile.load(PATH) == OK: return
	var established := FileAccess.file_exists("user://expedition_save.json") or FileAccess.file_exists("user://music.cfg")
	_profile.set_value("profile", "skip", established)
	_profile.set_value("profile", "fleet_unlocked", established)
	_profile.set_value("profile", "opening_complete", established)
	_profile.save(PATH)


static func skipped() -> bool:
	initialize()
	return bool(_profile.get_value("profile", "skip", false))


static func skip(value: bool) -> Error:
	initialize()
	return _write("profile", "skip", value)


## Start onboarding again on the next new expedition, without touching its save.
static func reset() -> Error:
	initialize()
	var fresh := ConfigFile.new()
	fresh.set_value("profile", "skip", false)
	fresh.set_value("profile", "fleet_unlocked", false)
	fresh.set_value("profile", "opening_complete", false)
	var error := fresh.save(PATH)
	if error == OK:
		_profile = fresh
		events.changed.emit()
	return error


static func available(ship_id: String) -> bool:
	return ship_id == TRAINING_SHIP or skipped() or fleet_unlocked()


static func fleet_unlocked() -> bool:
	initialize()
	return bool(_profile.get_value("profile", "fleet_unlocked", false))


static func unlock_fleet() -> void:
	if not fleet_unlocked(): _write("profile", "fleet_unlocked", true)


static func opening_complete() -> bool:
	initialize()
	return bool(_profile.get_value("profile", "opening_complete", false))


static func finish_opening() -> void:
	if not opening_complete(): _write("profile", "opening_complete", true)


static func seen(lesson: String) -> bool:
	initialize()
	return bool(_profile.get_value("lessons", lesson, false))


static func complete(lesson: String) -> void:
	if not seen(lesson): _write("lessons", lesson, true)


## Developer-only caller: reset onboarding without touching expedition saves.
static func reset_for_testing() -> Error:
	initialize()
	var reset := ConfigFile.new()
	reset.load(PATH)
	reset.set_value("profile", "skip", false)
	reset.set_value("profile", "fleet_unlocked", false)
	reset.set_value("profile", "opening_complete", false)
	if reset.has_section("lessons"):
		reset.erase_section("lessons")
	var error := reset.save(PATH)
	if error == OK:
		_profile = reset
		events.changed.emit()
	return error


static func _write(section: String, key: String, value: Variant) -> Error:
	_profile.set_value(section, key, value)
	var error := _profile.save(PATH)
	# A live skip must release restrictions even if the device cannot write preferences.
	events.changed.emit()
	return error
