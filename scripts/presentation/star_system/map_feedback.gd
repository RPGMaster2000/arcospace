extends Node3D
# Scene-local, reusable map feedback only; no navigation decisions or gameplay RNG.
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Models = preload("res://scripts/presentation/star_system/destination_models.gd")
const Propulsion = preload("res://scripts/presentation/spacecraft_propulsion.gd")
const EngineLoop = preload("res://scripts/audio/engine_loop.gd")
const Sfx = preload("res://scripts/audio/sfx.gd")
var camera: Camera3D
var canvas: Control
var player_marker: Control
var ship: Node3D
var identification: MeshInstance3D
var pulse: MeshInstance3D
var pulse_motion: Tween
var engine_audio: EngineLoop
var engine_level: float:
 get: return engine_audio.level if is_instance_valid(engine_audio) else 0.0
var _visual_thrust := 0.0
var moving := false
var tactical := false
var suppressed := false
var defense_contrast := false
const PLAYER_INK := Color("24eaff")
var locator_phase := 0.0
var offscreen := false
@export var arrow_margin := Vector4(28, 90, 28, 180)
var direction_arrow: Control
var direction_caption: Label
var exclusion_regions: Callable

func _ready() -> void:
 player_marker = Control.new()
 player_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
 player_marker.z_index = 18
 player_marker.draw.connect(func():
  var ink := PLAYER_INK if defense_contrast else Holo.STRATEGIC.friendly
  var radius := 14.0 if defense_contrast else 11.0
  player_marker.draw_circle(Vector2.ZERO,radius,Color("03101ff0") if defense_contrast else Holo.STRATEGIC.surface_depth)
  if defense_contrast:
   for segment in 4:
    var start := float(segment)*TAU/4.0+0.20
    player_marker.draw_arc(Vector2.ZERO,radius+1.0,start,start+1.10,12,Color(ink,0.75),1.2,true)
  if not defense_contrast: player_marker.draw_arc(Vector2.ZERO,radius,0,TAU,32,ink,1.5,true)
  var glyph_scale := 1.35 if defense_contrast else 1.0
  player_marker.draw_set_transform(Vector2.ZERO,0,Vector2.ONE*glyph_scale)
  var hull := PackedVector2Array([Vector2(0,-8),Vector2(-7,6),Vector2(0,3),Vector2(7,6),Vector2(0,-8)])
  player_marker.draw_colored_polygon(hull.slice(0,4),Color(ink,0.35) if defense_contrast else ink)
  player_marker.draw_polyline(hull,ink,1.3,true)
  player_marker.draw_set_transform(Vector2.ZERO))
 canvas.add_child(player_marker)
 direction_arrow = Control.new()
 direction_arrow.name = "PlayerDirectionArrow"
 direction_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
 direction_arrow.z_index = 18
 direction_arrow.draw.connect(func():
  direction_arrow.draw_circle(Vector2.ZERO,21,Color(0.01,0.04,0.08,0.95))
  direction_arrow.draw_arc(Vector2.ZERO,20,0,TAU,32,PLAYER_INK if defense_contrast else Holo.STRATEGIC.friendly,2.0,true)
  direction_arrow.draw_colored_polygon(PackedVector2Array([Vector2(14,0),Vector2(-9,-8),Vector2(-4,0),Vector2(-9,8)]),PLAYER_INK if defense_contrast else Holo.STRATEGIC.friendly))
 canvas.add_child(direction_arrow)
 direction_caption = Label.new()
 direction_caption.text = "YOU"
 direction_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
 direction_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 direction_caption.add_theme_font_override("font", Holo.STRATEGIC.font)
 direction_caption.add_theme_font_size_override("font_size", 16)
 direction_caption.add_theme_color_override("font_color", PLAYER_INK)
 direction_caption.add_theme_color_override("font_outline_color", Color("020611"))
 direction_caption.add_theme_constant_override("outline_size", 5)
 direction_arrow.add_child(direction_caption)
 identification = Models.ring(self,0.65,Color(0.3,0.85,1.0,0.5))
 identification.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 identification.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
 identification.material_override.no_depth_test = true
 identification.material_override.render_priority = 21
 pulse = Models.ring(get_parent(),1.0,Color.WHITE)
 pulse.name = "SelectionPulse"
 pulse.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 pulse.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
 pulse.material_override.no_depth_test = true
 pulse.material_override.render_priority = 12
 pulse.hide()
 engine_audio = EngineLoop.new()
 add_child(engine_audio)

func set_travel(active: bool, arrival: bool = false) -> void:
 moving = active
 if active:
  if defense_contrast: Sfx.starfront(&"departure",self,&"map_departure")
  else: Sfx.play(&"map_departure",self)
 elif arrival:
  if defense_contrast: Sfx.starfront(&"arrival",self,&"map_arrival")
  else: Sfx.play(&"map_arrival",self)

func acknowledge(at: Vector3, radius: float, tint: Color) -> void:
 if pulse_motion and pulse_motion.is_valid(): pulse_motion.kill()
 pulse.position = at + Vector3(0,-radius*0.3,0)
 pulse.scale = Vector3.ONE*maxf(0.5,radius*0.7)
 pulse.material_override.albedo_color = Color(tint,0.85)
 pulse.show()
 pulse_motion = create_tween().set_parallel(true)
 pulse_motion.tween_property(pulse,"scale",Vector3.ONE*maxf(1.7,radius*1.9),0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
 pulse_motion.tween_property(pulse.material_override,"albedo_color:a",0.0,0.5)
 pulse_motion.chain().tween_callback(pulse.hide)

func _process(delta: float) -> void:
 if not is_instance_valid(ship): return
 position = ship.position
 player_marker.visible = not tactical and not suppressed and not camera.is_position_behind(ship.position)
 identification.visible = not tactical and not suppressed
 player_marker.position = camera.unproject_position(ship.position)
 var heading: Vector2 = camera.unproject_position(ship.position+ship.basis.x)-player_marker.position
 player_marker.rotation = heading.angle()+PI*0.5
 identification.position.y = -0.22
 locator_phase = fmod(locator_phase + delta * 0.65,1.0)
 var depth := maxf(0.1,-camera.to_local(ship.global_position).z)
 var pixel_radius := depth * tan(deg_to_rad(camera.fov * 0.5)) * 24.0 / maxf(1.0,canvas.size.y)
 identification.scale = Vector3.ONE * maxf(1.0,pixel_radius/0.65) * (1.0+locator_phase*0.35)
 identification.material_override.albedo_color = Color(PLAYER_INK if defense_contrast else Holo.STRATEGIC.friendly,(0.32 if defense_contrast else 0.17)+(1.0-locator_phase)*0.16)
 update_direction(camera.unproject_position(ship.global_position),camera.is_position_behind(ship.global_position))
 var audio_target := (0.12 if tactical else 1.0) if moving and not suppressed else 0.0
 engine_audio.drive(audio_target)
 var target := (0.26 if tactical else 0.58) if moving and not suppressed else 0.0
 var previous := _visual_thrust
 _visual_thrust = move_toward(_visual_thrust, target, delta * (1.7 if moving else 1.25))
 if not is_equal_approx(previous, _visual_thrust):
  var state := Propulsion.Mode.DECELERATE
  if moving: state = Propulsion.Mode.ACCELERATE if _visual_thrust < target else Propulsion.Mode.SUSTAINED
  _present_propulsion(state, _visual_thrust)

func _present_propulsion(state: Propulsion.Mode, power: float) -> void:
 if not is_instance_valid(ship) or ship.get_child_count() == 0: return
 var model := ship.get_child(0)
 if model.is_inside_tree() and model.has_method("set_propulsion"):
  # Starfront's player uses real movement propulsion rather than stationary
  # decorative glow. Keep exploration and shared combat engines unchanged.
  if defense_contrast and power <= 0.0:
   model.set_propulsion(Propulsion.Mode.OFFLINE, 0.0, 0.0, true)
  else:
   model.set_propulsion(state, maxf(0.0 if defense_contrast else 0.045, power), 0.0, true)

# Pure screen geometry with hysteresis. Large bottom/top insets protect the
# existing action/status bars; the arrow never receives pointer events.
func update_direction(projected: Vector2, behind: bool = false) -> void:
 var viewport := Rect2(Vector2.ZERO,canvas.size)
 var inset := 36.0 if offscreen else 12.0
 offscreen = behind or not viewport.grow(-inset).has_point(projected)
 direction_arrow.visible = offscreen and not tactical and not suppressed
 if not direction_arrow.visible: return
 var safe := Rect2(Vector2(arrow_margin.x,arrow_margin.y),canvas.size-Vector2(arrow_margin.x+arrow_margin.z,arrow_margin.y+arrow_margin.w))
 if OS.has_feature("android"):
  var window := Vector2(DisplayServer.window_get_size())
  var safe_area := DisplayServer.get_display_safe_area()
  if window.x > 0 and window.y > 0:
   var scale := canvas.size/window
   var usable := Rect2(Vector2(safe_area.position)*scale,Vector2(safe_area.size)*scale)
   if usable.has_area(): safe = safe.intersection(usable.grow(-20))
 var center := safe.get_center()
 var direction := projected-center
 if behind: direction = -direction
 if direction.length_squared() < 0.001: direction = Vector2.UP
 var half := safe.size * 0.5
 var extent := minf(half.x/maxf(0.001,absf(direction.x)),half.y/maxf(0.001,absf(direction.y)))
 var desired := center + direction * extent
 var obstacles: Array = exclusion_regions.call() if exclusion_regions.is_valid() else []
 var best := desired
 if obstacles.any(func(rect): return rect.grow(20).has_point(desired)):
  var best_distance := INF
  for step in range(25):
   var t := float(step)/24.0
   for at in [Vector2(lerpf(safe.position.x,safe.end.x,t),safe.position.y),Vector2(lerpf(safe.position.x,safe.end.x,t),safe.end.y),Vector2(safe.position.x,lerpf(safe.position.y,safe.end.y,t)),Vector2(safe.end.x,lerpf(safe.position.y,safe.end.y,t))]:
    if obstacles.any(func(rect): return rect.grow(20).has_point(at)): continue
    var distance: float = at.distance_squared_to(desired)
    if distance < best_distance:
     best_distance = distance
     best = at
  if best_distance == INF:
   direction_arrow.hide()
   return
 direction_arrow.position = best
 direction_arrow.rotation = (projected-best).angle() if not behind else direction.angle()
 direction_caption.rotation = -direction_arrow.rotation
 direction_caption.position = Vector2(-direction_caption.size.x * 0.5, 20.0).rotated(-direction_arrow.rotation)
 direction_arrow.queue_redraw()

func cancel() -> void:
 var service = get_node_or_null("/root/Sfx") if is_inside_tree() else null
 if service != null: service.stop_scope(get_instance_id())
 moving = false
 _visual_thrust = 0.0
 _present_propulsion(Propulsion.Mode.STANDBY, 0.0 if defense_contrast else 0.045)
 if is_instance_valid(engine_audio): engine_audio.reset()
 if pulse_motion and pulse_motion.is_valid(): pulse_motion.kill()
 if is_instance_valid(pulse): pulse.hide()

func _exit_tree() -> void:
 cancel()
 if is_instance_valid(pulse): pulse.queue_free()
 if is_instance_valid(direction_arrow): direction_arrow.queue_free()
 if is_instance_valid(player_marker): player_marker.queue_free()
 if is_instance_valid(player_marker): player_marker.queue_free()
