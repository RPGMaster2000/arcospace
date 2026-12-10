extends Node
## Native desktop layout policy. Keep the existing touch-first reference on
## Android/iOS/Web and in small desktop windows. Do not select by renderer:
## native desktop can run Mobile or Compatibility just as before.
const LEGACY_SIZE := Vector2i(1280, 720)
const DESKTOP_MIN := Vector2i(1600, 900)
const DESKTOP_MAX_HEIGHT := 1440
const ACTIVE_META := &"desktop_display_profile"

static func native_desktop() -> bool:
	return OS.has_feature("windows") or OS.has_feature("linux") or OS.has_feature("macos")

static func logical_size(output: Vector2i, desktop: bool) -> Vector2i:
	if not desktop or output.x < LEGACY_SIZE.x or output.y < LEGACY_SIZE.y:
		return LEGACY_SIZE
	# At 1080p and 1440p the UI and SubViewport coordinates are 1:1 with
	# output pixels. Small desktop windows remain readable; on very high-DPI
	# outputs cap logical height rather than shrinking text indefinitely.
	var factor := maxf(1.0, maxf(float(DESKTOP_MIN.x) / output.x, float(DESKTOP_MIN.y) / output.y))
	factor = minf(factor, float(DESKTOP_MAX_HEIGHT) / output.y)
	return Vector2i(Vector2(output) * factor)

static func apply(window: Window, desktop: bool) -> void:
	var target := logical_size(window.size, desktop)
	window.set_meta(ACTIVE_META, desktop and target != LEGACY_SIZE)
	if window.content_scale_size != target:
		window.content_scale_size = target

static func active(window: Window) -> bool:
	return bool(window.get_meta(ACTIVE_META, false))

func _ready() -> void:
	if not native_desktop() or DisplayServer.get_name() == "headless":
		return
	# Standalone regression and capture scripts own their own fixture sizes.
	# The desktop integration test explicitly exercises apply() instead.
	var args := OS.get_cmdline_args()
	if args.has("--script") or args.has("-s") or OS.get_cmdline_user_args().has("--legacy-display"):
		return
	var window := get_tree().root
	apply(window, true)
	window.size_changed.connect(_resize)

func _resize() -> void:
	apply(get_tree().root, true)
