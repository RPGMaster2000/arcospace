extends "res://scripts/audio/space_bank.gd"
## Short unobtrusive inputs, distinct positive progression and panel transitions.
const UI_ROOTS = ["user://ui_sfx/", "res://private/ui_sfx/"]
const UI_CUES = {
	"ui_select": ["18-024 19-051 19-048", -17, 1.0, 0, "select", 0.075],
	"ui_confirm": ["18-021 18-034 16-066", -12, 1.0, 0, "confirm", 0.12],
	"card_select": ["17-100 19-048", -15, 0.96, 0, "select", 0.09],
	"upgrade_acquired": ["18-023 19-056 19-045", -7, 0.96, 2, "upgrade", 0.35],
	"panel_open": ["19-054 19-060", -12, 1.0, 1, "panel", 0.32],
	"panel_close": ["18-026 18-043", -14, 1.0, 1, "panel", 0.30],
	"tab_change": ["19-059 18-043", -15, 1.0, 1, "tab", 0.15],
}

func _init() -> void:
	roots = UI_ROOTS

func resolve(id: StringName) -> Resource:
	if not UI_CUES.has(id): return null
	return resolve_spec(StringName("ui_preview_" + str(id)), UI_CUES[id], "ui_preview_")
