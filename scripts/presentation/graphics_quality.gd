extends RefCounted
## Owned by DisplayProfile. Only render density and presentation budgets
## depend on this choice. Keep logical pixels, input and game clocks intact.
const Prefs = preload("res://scripts/ui/menu_preferences.gd")
const Dev = preload("res://scripts/build_profile.gd")
enum Preset { AUTO, MOBILE, POWER, HIGH }
const TITLES := ["Auto", "Mobile · 60", "Mobile · 30", "High"]

signal changed
signal resolution_changed
var preset := Preset.AUTO
var adaptive := false
# Zero retains the current scene-specific authored/automatic render budgets.
var resolution_percent := 0
const AUTHORED_SCALE_META := &"authored_3d_scale"
var _default_limit := Engine.max_fps

func initialize() -> void:
	var config := ConfigFile.new()
	config.load(Prefs.PATH)
	var saved = config.get_value("presentation", "graphics", Preset.AUTO)
	if typeof(saved) == TYPE_INT and saved >= 0 and saved < TITLES.size():
		preset = saved
	var saved_scale: Variant = config.get_value("presentation", "internal_resolution_percent", 0)
	resolution_percent = saved_scale if typeof(saved_scale) == TYPE_INT and (saved_scale == 0 or (saved_scale >= 33 and saved_scale <= 150)) else 0
	Engine.max_fps = frame_limit()

func select(value: int) -> void:
	if value < 0 or value >= TITLES.size() or value == preset: return
	var config := ConfigFile.new()
	var error := config.load(Prefs.PATH)
	if error not in [OK, ERR_FILE_NOT_FOUND]: return
	config.set_value("presentation", "graphics", value)
	if config.save(Prefs.PATH) != OK: return
	preset = value
	adaptive = false
	Engine.max_fps = frame_limit()
	changed.emit()

func set_adaptive(enabled: bool) -> void:
	enabled = enabled and resolution_percent == 0 and Dev.developer_tools() and mobile()
	if enabled == adaptive: return
	adaptive = enabled
	changed.emit()

# A manual value is absolute, never a multiplier on authored supersampling.
func select_resolution(percent: int) -> Error:
	if percent != 0: percent = clampi(percent, 33, 150)
	if percent == resolution_percent: return OK
	var config := ConfigFile.new()
	var error := config.load(Prefs.PATH)
	if error not in [OK, ERR_FILE_NOT_FOUND]: return error
	config.set_value("presentation", "internal_resolution_percent", percent)
	error = config.save(Prefs.PATH)
	if error != OK: return error
	resolution_percent = percent
	if percent != 0: adaptive = false
	changed.emit()
	resolution_changed.emit()
	return OK

func apply_viewport_density(view: Viewport, authored: float) -> void:
	view.set_meta(AUTHORED_SCALE_META, authored)
	var effective := authored if resolution_percent == 0 else float(resolution_percent) / 100.0
	if not is_equal_approx(view.scaling_3d_scale, effective):
		view.scaling_3d_scale = effective

func refresh_viewport_density(view: Viewport) -> void:
	if view.disable_3d: return
	if resolution_percent == 0 and not view.has_meta(AUTHORED_SCALE_META): return
	apply_viewport_density(view, float(view.get_meta(AUTHORED_SCALE_META, view.scaling_3d_scale)))


func mobile(platform_default := OS.has_feature("android")) -> bool:
	return platform_default if preset == Preset.AUTO else preset in [Preset.MOBILE, Preset.POWER]

func frame_limit() -> int:
	if preset == Preset.POWER: return 30
	return 60 if mobile() else _default_limit

func density(authored: float) -> float:
	return minf(authored, 1.0) if mobile() else authored

# Optional experiment. One controller per battle so even preview disposal
# cannot carry sampling history into the next fight. Ignore loading stalls.
class Resolution:
	const SCALES := [1.0, 0.9, 0.8]
	var level := 0
	var last := 0
	var _elapsed := 0
	var _frames := 0
	var _debt := 0
	var _cooldown := 2_000_000

	func sample(now: int, target: int) -> bool:
		var dt := now - last
		last = now
		if dt <= 0 or dt > 120_000:
			_elapsed = 0
			_frames = 0
			_debt = 0
			return false
		if _cooldown > 0:
			_cooldown -= dt
			return false
		_elapsed += dt
		_frames += 1
		if _elapsed < 1_000_000: return false
		var ratio := float(_elapsed) * target / (_frames * 1_000_000.0)
		_elapsed = 0
		_frames = 0
		if ratio > 1.20 and level < SCALES.size() - 1:
			_debt = maxi(0, _debt) + 1
		elif ratio < 1.04 and level > 0:
			_debt = mini(0, _debt) - 1
		else:
			_debt = 0
		if _debt < 3 and _debt > -10: return false
		level += 1 if _debt > 0 else -1
		_debt = 0
		_cooldown = 5_000_000
		return true
