extends RefCounted
## Editor runs and explicitly tagged exports can use development tools.
const DEVELOPER_FEATURE := "arcospace_dev"


static func developer_tools() -> bool:
	return (OS.has_feature("editor") or OS.has_feature(DEVELOPER_FEATURE)) \
		and "--playtest" not in OS.get_cmdline_user_args()


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "Unversioned"))
