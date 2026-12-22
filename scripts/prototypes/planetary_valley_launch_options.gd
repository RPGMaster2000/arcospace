extends RefCounted
## Pre-launch-only choices for the disposable valley trial, separate from saves.
const PATH := "user://music.cfg"
enum Shadows { AUTO, REALTIME, BAKED, OFF }
const SHADOW_LABELS := ["Auto (mobile baked)", "Real-time", "Baked mobile", "Off"]
const LIGHT_LABELS := ["Seeded", "Morning", "Day · 13:30", "Dusk"]
static var _selection: Dictionary = {}

static func selected() -> Dictionary:
	if _selection.is_empty():
		var config := ConfigFile.new()
		config.load(PATH)
		_selection = {"seed": clampi(int(config.get_value("valley_preview", "seed", 42)), 1, 2147483647),
			"phase": clampi(int(config.get_value("valley_preview", "phase", -1)), -1, 2),
			"shadows": clampi(int(config.get_value("valley_preview", "shadows", Shadows.AUTO)), 0, 3)}
	return _selection.duplicate()

static func set_selection(seed: int, phase: int, shadows: int) -> void:
	_selection = {"seed": clampi(seed, 1, 2147483647), "phase": clampi(phase, -1, 2), "shadows": clampi(shadows, 0, 3)}
	var config := ConfigFile.new()
	config.load(PATH)
	for key in _selection:
		config.set_value("valley_preview", key, _selection[key])
	if config.save(PATH) != OK:
		push_warning("Valley launch options could not be saved; this launch still uses the selected values.")

static func mode(requested: int, mobile: bool) -> int:
	if requested == Shadows.AUTO:
		return Shadows.BAKED if mobile else Shadows.REALTIME
	return clampi(requested, Shadows.REALTIME, Shadows.OFF)
