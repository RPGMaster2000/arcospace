extends RefCounted
## Local convenience gate for development options. No credentials or save data.
const DEVELOPER_FEATURE := "arcospace_dev"
const DEVELOPER_PIN := "0427"

static var _unlocked := false
static var _overdrive := false
static var _titania_siege := false


static func developer_tools() -> bool:
	return _unlocked or ((OS.has_feature("editor") or OS.has_feature(DEVELOPER_FEATURE))
		and "--playtest" not in OS.get_cmdline_user_args() and not _explicitly_locked)


static var _explicitly_locked := false


static func unlock(pin: String) -> bool:
	if pin != DEVELOPER_PIN: return false
	_unlocked = true
	_explicitly_locked = false
	return true


static func lock() -> void:
	_unlocked = false
	_explicitly_locked = true
	_overdrive = false
	_titania_siege = false


static func overdrive_enabled() -> bool:
	return developer_tools() and _overdrive


static func set_overdrive(enabled: bool) -> void:
	_overdrive = enabled and developer_tools()


static func titania_siege_enabled() -> bool:
	return developer_tools() and _titania_siege


static func set_titania_siege(enabled: bool) -> void:
	_titania_siege = enabled and developer_tools()


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "Unversioned"))


static func identification() -> String:
	var revision := str(ProjectSettings.get_setting("application/config/playtest_revision", ""))
	return "%s · %s%s" % [version(), OS.get_name(), " · " + revision if not revision.is_empty() else ""]
