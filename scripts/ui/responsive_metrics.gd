extends RefCounted
## Resolve logical UI units against the output of the shipping stretch mode.
const Layout = preload("res://scripts/ui/battle_layout.gd")

enum Mode { COMPACT, STANDARD, WIDE }
const ESSENTIAL_PIXELS := 15.0
const ACTION_PIXELS := 40.0

var output: Vector2
var scale: float
var bounds: Rect2
var aspect: float
var density_dpi: float
var text_scale: float
var mode: Mode


static func from_control(view: Control, user_text_scale := 1.0) -> RefCounted:
	var window := view.get_window()
	var mobile := OS.has_feature("android") or OS.has_feature("ios")
	return measure(view.size, Vector2(window.size), Layout.safe_insets(view),
		DisplayServer.screen_get_dpi(window.current_screen) if mobile else 0.0, user_text_scale)


static func measure(logical: Vector2, physical: Vector2, insets := Vector4.ZERO,
		dpi := 0.0, user_text_scale := 1.0) -> RefCounted:
	var metrics := new()
	metrics.output = physical
	metrics.scale = maxf(0.01, minf(physical.x / maxf(1, logical.x), physical.y / maxf(1, logical.y)))
	metrics.bounds = Rect2(Vector2(insets.x, insets.y),
		(logical - Vector2(insets.x + insets.z, insets.y + insets.w)).max(Vector2.ZERO))
	var safe_output: Vector2 = metrics.bounds.size * metrics.scale
	metrics.aspect = safe_output.aspect() if safe_output.y > 0 else 1.0
	metrics.density_dpi = dpi
	metrics.text_scale = maxf(1.0, user_text_scale)
	if safe_output.y < 500 or safe_output.x < 750:
		metrics.mode = Mode.COMPACT
	elif metrics.aspect >= 2.05:
		metrics.mode = Mode.WIDE
	else:
		metrics.mode = Mode.STANDARD
	return metrics


func font_pixels(preferred: int, minimum := ESSENTIAL_PIXELS) -> int:
	return ceili(maxf(preferred, minimum / scale) * text_scale)


func action_height(preferred := 48.0) -> float:
	var physical_target := ACTION_PIXELS
	if density_dpi > 0: physical_target = maxf(physical_target, 48.0 * density_dpi / 160.0)
	return maxf(preferred, ceilf(physical_target / scale))
