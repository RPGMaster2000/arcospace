extends Node
## Native desktop layout policy. Keep the existing touch-first reference on
## Android/iOS/Web and in small desktop windows. Do not select by renderer:
## native desktop can run Mobile or Compatibility just as before.
var capture := preload("res://scripts/ui/frame_capture.gd").new()
var quality := preload("res://scripts/presentation/graphics_quality.gd").new()

const LEGACY_SIZE := Vector2i(1280, 720)
const DESKTOP_MIN := Vector2i(1600, 900)
const DESKTOP_MAX_HEIGHT := 1440
const ACTIVE_META := &"desktop_display_profile"

static func native_desktop() -> bool:
	return OS.has_feature("windows") or OS.has_feature("linux") or OS.has_feature("macos")

static func logical_size(output: Vector2i, desktop: bool) -> Vector2i:
	if not desktop or output.x < LEGACY_SIZE.x or output.y < LEGACY_SIZE.y:
		return LEGACY_SIZE
	# Split the difference in *visible UI size*, not logical pixel count.
	# The old desktop policy used a 900–1440 logical-height reference;
	# a harmonic mean produces the midpoint of its UI scale and the
	# mobile-style 720 reference, at the same physical output resolution.
	var previous_factor := maxf(1.0, maxf(float(DESKTOP_MIN.x) / output.x, float(DESKTOP_MIN.y) / output.y))
	var previous_height := minf(output.y * previous_factor, DESKTOP_MAX_HEIGHT)
	var height := 2.0 / (1.0 / LEGACY_SIZE.y + 1.0 / previous_height)
	return Vector2i(roundi(height * output.x / output.y), roundi(height))

# Render 3D at the actual output-pixel density where the renderer permits it.
# Keep viewport coordinates and UI input unchanged. The composited texture still
# follows logical layout size; this is supersampling, not a native 2D target.
static func render_scale(window: Window, desktop_quality: float, legacy_quality: float) -> float:
	if not active(window):
		return legacy_quality
	var logical := window.get_visible_rect().size
	var density := minf(float(window.size.x) / maxf(1.0, logical.x), float(window.size.y) / maxf(1.0, logical.y))
	return clampf(desktop_quality * maxf(1.0, density), 1.0, 2.0)

# Android battles use less supersampling to reduce GPU pixel workload.
# Other platforms retain the existing desktop/legacy density policy.
static func battle_render_scale(window: Window, android: bool) -> float:
	if android:
		return 1.5
	return render_scale(window, 1.5, 2.0)

# Match the 16:9 Android reference's horizontal framing. Extra vertical
# space reveals scenery, rather than zooming the ships out; wider displays
# reveal more horizontally. Never alter the authored camera transform.
static func desktop_battle_fov(reference_fov: float, board_size: Vector2) -> float:
	var height := maxf(1.0, board_size.y - 325.0)
	var reference_aspect := 1280.0 / 395.0
	var standard_width := minf(board_size.x, board_size.y * 16.0 / 9.0)
	var aspect := standard_width / height
	var factor := maxf(1.0, reference_aspect / maxf(0.01, aspect))
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(reference_fov) * 0.5) * factor))


static func apply(window: Window, desktop: bool) -> void:
	var target := logical_size(window.size, desktop)
	window.set_meta(ACTIVE_META, desktop and target != LEGACY_SIZE)
	if window.content_scale_size != target:
		window.content_scale_size = target

static func active(window: Window) -> bool:
	return bool(window.get_meta(ACTIVE_META, false))

func _ready() -> void:
	quality.initialize()
	add_child(capture)
	quality.resolution_changed.connect(_refresh_viewports)
	get_tree().node_added.connect(_on_render_node_added)
	_refresh_viewports()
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

# Event-driven, including parked/hidden 3D views and late-created miniatures.
# Never modify the logical or 2D target size, or visit nodes every frame.
func _refresh_viewports() -> void:
	var window := get_tree().root
	quality.refresh_viewport_density(window)
	for camera in window.find_children("*", "Camera3D", true, false):
		quality.refresh_viewport_density(camera.get_viewport())
	for child in window.find_children("*", "Viewport", true, false):
		if child.has_meta(quality.AUTHORED_SCALE_META):
			quality.refresh_viewport_density(child)

func _on_render_node_added(node: Node) -> void:
	if quality.resolution_percent != 0 and node is Camera3D:
		_apply_new_3d_view.call_deferred(node.get_viewport().get_instance_id())

func _apply_new_3d_view(view_id: int) -> void:
	var view := instance_from_id(view_id) as Viewport
	if is_instance_valid(view): quality.refresh_viewport_density(view)
