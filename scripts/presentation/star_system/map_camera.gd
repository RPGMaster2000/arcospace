extends Camera3D
# Owns map camera framing; never reads or modifies expedition state.
const Layout = preload("res://scripts/expedition/system_layout.gd")
var motion: Tween
var viewing: StringName = &"overview"
var zoom_scale: float = 1.0
var zoom_target: float = 1.0
var calibration: Resource
var pan_offset := Vector2.ZERO
var layout_expansion := -1.0
var scale_overview_to_bounds := false
var overview_yaw := 0.0
var overview_tilt := 0.0
var default_pitch_offset := 0.0
var _chart_fit_zoom := 0.0
const MAX_OVERVIEW_YAW := 75.0
const MIN_OVERVIEW_PITCH := 20.0
const MAX_OVERVIEW_PITCH := 80.0


func _process(delta: float) -> void:
	if calibration == null or viewing != &"overview" or (motion and motion.is_running()):
		return
	zoom_scale = lerpf(zoom_scale, zoom_target, 1.0 - exp(-18.0 * delta))
	position = _overview_position(calibration)
	if not is_zero_approx(overview_yaw) or not is_zero_approx(overview_tilt): look_at(_overview_target(calibration), Vector3.UP)


func _overview_position(settings: Resource) -> Vector3:
	return _overview_target(settings) + _overview_direction(settings) / zoom_scale


# Offset the authored pitch only for the modern Starfront chart. The
# orbit radius, zoom calibration and user-relative tilt limits remain intact.
func design_overview_offset(settings: Resource) -> Vector3:
	var offset: Vector3 = settings.overview_position - settings.overview_target
	if is_zero_approx(default_pitch_offset): return offset
	var right := Vector3.UP.cross(offset.normalized())
	return offset.rotated(right.normalized(), deg_to_rad(-default_pitch_offset)) if right.length_squared() > 0.001 else offset


func sky_compensation(settings: Resource) -> Basis:
	var offset: Vector3 = settings.overview_position - settings.overview_target
	var right := Vector3.UP.cross(offset.normalized())
	return Basis(right.normalized(), deg_to_rad(default_pitch_offset)) if right.length_squared() > 0.001 else Basis.IDENTITY


func _overview_direction(settings: Resource) -> Vector3:
	var offset := design_overview_offset(settings)
	if is_zero_approx(overview_yaw) and is_zero_approx(overview_tilt): return offset
	var elevation := asin(clampf(offset.normalized().y,-1.0,1.0))
	var pitch := deg_to_rad(clampf(rad_to_deg(elevation) + overview_tilt, MIN_OVERVIEW_PITCH, MAX_OVERVIEW_PITCH))
	var horizontal := Vector3(offset.x,0,offset.z).normalized().rotated(Vector3.UP,deg_to_rad(overview_yaw))
	return (horizontal * cos(pitch) + Vector3.UP * sin(pitch)) * offset.length()


func set_overview_angles(yaw_degrees: float, tilt_degrees: float) -> void:
	if calibration == null or viewing != &"overview" or (motion and motion.is_running()): return
	var offset := design_overview_offset(calibration)
	var base_pitch := rad_to_deg(asin(clampf(offset.normalized().y,-1.0,1.0)))
	overview_yaw = clampf(yaw_degrees,-MAX_OVERVIEW_YAW,MAX_OVERVIEW_YAW)
	overview_tilt = clampf(tilt_degrees,MIN_OVERVIEW_PITCH - base_pitch,MAX_OVERVIEW_PITCH - base_pitch)
	position = _overview_position(calibration)
	look_at(_overview_target(calibration),Vector3.UP)


func zoom_by(factor: float) -> void:
	if calibration == null or viewing != &"overview":
		return
	var low: float = minf(calibration.minimum_zoom, calibration.maximum_zoom) / Layout.scale_factor(layout_expansion)
	if not is_zero_approx(default_pitch_offset) and _chart_fit_zoom > 0.0:
		# Wide sectors may need a default fit below the nominal zoom floor.
		# Preserve an actual farther view for the new summary.
		low = minf(low, chart_fitted_overview_zoom(calibration) * 0.75)
	var high: float = maxf(calibration.minimum_zoom, calibration.maximum_zoom)
	zoom_target = clampf(zoom_target * factor, maxf(0.1, low), maxf(0.1, high))

func set_layout_expansion(expansion: float, scale_to_bounds: bool = false, pitch_offset: float = 0.0) -> void:
	if layout_expansion == expansion and scale_overview_to_bounds == scale_to_bounds and is_equal_approx(default_pitch_offset, pitch_offset): return
	default_pitch_offset = pitch_offset
	_chart_fit_zoom = 0.0
	layout_expansion = expansion
	scale_overview_to_bounds = scale_to_bounds
	calibration = null
	pan_offset = Vector2.ZERO
	overview_yaw = 0.0
	overview_tilt = 0.0


func frame(position_to: Vector3, target: Vector3, duration: float, state: StringName) -> void:
	viewing = state
	if motion and motion.is_valid():
		motion.kill()
	var destination := Transform3D(Basis.IDENTITY, position_to).looking_at(target, Vector3.UP)
	if duration <= 0.0:
		transform = destination
		return
	motion = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(self, "transform", destination, duration)


func fitted_overview_zoom(settings: Resource) -> float:
	var scale := Layout.scale_factor(layout_expansion)
	var fitted: float = settings.default_zoom / (scale / sqrt(1.2) if scale_overview_to_bounds else sqrt(scale))
	var minimum: float = minf(settings.minimum_zoom, settings.maximum_zoom) / scale
	var maximum: float = maxf(settings.minimum_zoom, settings.maximum_zoom)
	return clampf(fitted, maxf(0.1, minimum), maxf(0.1, maximum))


# Use the actual framed overview for chart visibility if a taller view
# needs more pullback. Keep the deliberate far-zoom band reachable at
# the unchanged camera floor; do not change navigation zoom itself.
func chart_fitted_overview_zoom(settings: Resource) -> float:
	var nominal := fitted_overview_zoom(settings)
	if is_zero_approx(default_pitch_offset) or _chart_fit_zoom <= 0.0: return nominal
	return minf(nominal, _chart_fit_zoom / 0.94)


func overview(settings: Resource, immediate: bool = false) -> void:
	if calibration == null:
		calibration = settings
		zoom_target = fitted_overview_zoom(settings)
		zoom_by(1.0)
		zoom_scale = zoom_target
	frame(
		_overview_position(settings), _overview_target(settings),
		0.0 if immediate else settings.camera_duration, &"overview"
	)


func focus(point: Vector3, settings: Resource, radius: float = 0.0) -> void:
	# Aim to the right of the object: it appears in the left half of the viewport.
	var offset: Vector3 = settings.destination_offset * maxf(1.0, radius * 1.2)
	var right := offset.cross(Vector3.UP).normalized() * -1.0
	var aspect: float = get_viewport().get_visible_rect().size.aspect()
	var shift: Vector3 = right * offset.length() * tan(deg_to_rad(fov * 0.5)) * aspect * 0.52
	frame(point + offset + shift, point + shift, settings.camera_duration, &"destination")


func close_ship(point: Vector3, duration: float, state: StringName) -> void:
	frame(ship_view(point).origin, point, duration, state)


func _overview_target(settings: Resource) -> Vector3:
	return settings.overview_target + Vector3(pan_offset.x, 0, pan_offset.y)


func pan_screen(from: Vector2, to: Vector2) -> void:
	if calibration == null or viewing != &"overview":
		return
	var plane := Plane(Vector3.UP, calibration.overview_target.y)
	var origin: Variant = plane.intersects_ray(project_ray_origin(from), project_ray_normal(from))
	var destination: Variant = plane.intersects_ray(project_ray_origin(to), project_ray_normal(to))
	if origin == null or destination == null:
		return
	var shift: Vector3 = origin - destination
	var bounds := Layout.bounds(layout_expansion, calibration.pan_bounds)
	pan_offset = (pan_offset + Vector2(shift.x, shift.z)).clamp(bounds.position, bounds.end)
	position = _overview_position(calibration)


func cancel() -> void:
	if motion and motion.is_valid():
		motion.kill()


func _exit_tree() -> void:
	cancel()


func ship_view(point: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, point + Vector3(1.5, 1.5, 2.2)).looking_at(point, Vector3.UP)

# Fit a fixed 16:9 design box, or the actual narrower aspect. No cosmetic RNG.
func fit_system(points: Array[Vector3], settings: Resource, center_on_content: bool = false) -> void:
	calibration = settings
	pan_offset = Vector2.ZERO
	overview_yaw = 0.0
	overview_tilt = 0.0
	if center_on_content and not points.is_empty():
		var area := Rect2(Vector2(points[0].x, points[0].z), Vector2.ZERO)
		for point in points:
			area = area.expand(Vector2(point.x, point.z))
		pan_offset = area.get_center() - Vector2(settings.overview_target.x, settings.overview_target.z)
	var target := _overview_target(settings)
	var direction: Vector3 = design_overview_offset(settings).normalized()
	var axes := Basis.looking_at(-direction,Vector3.UP)
	var tangent: float = tan(deg_to_rad(fov*0.5))
	var aspect: float = minf(16.0/9.0,get_viewport().get_visible_rect().size.aspect())
	var distance: float = 1.0
	for point in points:
		var local: Vector3 = axes.inverse() * (point - target)
		distance = maxf(distance,local.z+maxf(absf(local.x)/(tangent*aspect),absf(local.y)/tangent)*settings.introduction_margin)
	zoom_scale = design_overview_offset(settings).length()/distance
	_chart_fit_zoom = zoom_scale
	zoom_target = zoom_scale
	frame(_overview_position(settings), target, 0.0, &"overview")

func introduce(settings: Resource) -> void:
	var final: Vector3 = _overview_position(settings)
	var target := _overview_target(settings)
	var close := target + (final - target).normalized() * 22.0
	frame(close, target, 0.0, &"introduction")
	frame(final, target, settings.introduction_duration * 0.9, &"introduction")
	motion.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)

func introduce_from_ship(at: Vector3, settings: Resource, seconds: float) -> void:
	var target := _overview_target(settings)
	var final := _overview_position(settings)
	cancel()
	transform = ship_view(at)
	viewing = &"introduction"
	var start_offset := transform.origin - at
	var final_offset := final - target
	motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	# Give the ship a clean establishing shot before any camera movement.
	motion.tween_interval(seconds * 0.25)
	motion.tween_method(_opening_pullback.bind(at, target, start_offset, final_offset), 0.0, 1.0, seconds * 0.69).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _opening_pullback(progress: float, start_target: Vector3, end_target: Vector3, start_offset: Vector3, end_offset: Vector3) -> void:
	# Keep the logarithmic dolly, but blend the aim in perspective-scaled units.
	# A fixed world-space pan at close range sends the ship off screen long before
	# the system is visible. Scale the pan by the current camera distance so the
	# ship's apparent displacement builds gradually as the field of view opens.
	var end_distance := end_offset.length()
	var distance := exp(lerpf(log(start_offset.length()), log(end_distance), progress))
	var pan_weight := smoothstep(0.0, 1.0, progress) * minf(1.0, distance / end_distance)
	var target := start_target.lerp(end_target, pan_weight)
	var direction := start_offset.normalized().lerp(end_offset.normalized(), progress).normalized()
	transform = Transform3D(Basis.IDENTITY, target + direction * distance).looking_at(target, Vector3.UP)


func finish_introduction() -> void:
	cancel()
	viewing = &"overview"
	transform = Transform3D(Basis.IDENTITY, _overview_position(calibration)).looking_at(_overview_target(calibration), Vector3.UP)
