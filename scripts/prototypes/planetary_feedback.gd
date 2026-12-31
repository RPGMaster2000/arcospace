extends RefCounted
## Small, non-authoritative presentation layer; no combat RNG, no rule changes.
const Anchor = preload("res://scripts/ui/holographic/spatial_anchor.gd")
const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Typography = preload("res://scripts/ui/holographic/typography.gd")
const Sound = preload("res://scripts/audio/sfx.gd")
const Persistent = preload("res://scripts/combat/persistent_effects.gd")
const ALLY = Color("80e1ed")
const ENEMY = Color("ff9c8b")
const ARMOR = Color("83bfff")
const REPAIR = Color("a5f2ae")
const KEYS = ["materials", "energy", "crew", "synthesizer", "reactor", "quarters"]
const LABELS = ["M", "E", "C", "Synth", "Reactor", "Quarters"]
var host: Control
var world: Node3D
var groups: Array[Dictionary]
var map: Control
var reveal_area: Control
var text_column: Control
var readouts: Array[Dictionary] = []
var card_scene: PackedScene
var overlay: Panel
var title: Label
var result: Label
var face_mount: Control
var face: Control
var fx_root: Node3D
var hud_fx: Node2D

func setup(owner: Control, field: Node3D, formations: Array[Dictionary], map_control: Control, template: PackedScene) -> void:
	host = owner
	world = field
	groups = formations
	map = map_control
	card_scene = template
	fx_root = Node3D.new()
	world.add_child(fx_root)
	hud_fx = Node2D.new()
	hud_fx.z_index = 9
	host.add_child(hud_fx)
	overlay = Panel.new()
	overlay.clip_contents = true
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.z_index = 10
	var style := Holo.instrument_frame(Color("698a9d"), 0.97, 8.0)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	overlay.add_theme_stylebox_override("panel", style)
	host.add_child(overlay)
	# A fixed-size panel must not inherit the wrapped labels’ minimum height.
	# The card reveal belongs inside the command tray, never over the field.
	var row := Control.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.clip_contents = true
	face_mount = Control.new()
	face_mount.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(face_mount)
	text_column = Control.new()
	text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.clip_contents = true
	row.add_child(text_column)
	title = Label.new()
	title.add_theme_font_override("font", Typography.face(Typography.Command))
	title.add_theme_font_size_override("font_size", 18)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.add_child(title)
	result = Label.new()
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size", 17)
	result.max_lines_visible = 6
	result.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.add_child(result)
	map.resized.connect(_layout)
	overlay.hide()

func set_reveal_area(area: Control) -> void:
	reveal_area = area
	reveal_area.resized.connect(_layout)
	_layout()

func _layout() -> void:
	if not is_instance_valid(overlay): return
	var area := reveal_area if is_instance_valid(reveal_area) else map
	var bounds := area.get_global_rect()
	if bounds.size.x < 1.0 or bounds.size.y < 1.0: return
	var width := maxf(1.0, minf(720.0, bounds.size.x - 12.0))
	var height := bounds.size.y
	var scale_factor := clampf(minf((height - 16.0) / 294.0, width * 0.26 / 198.0), 0.0, 0.74)
	var card_extent := Vector2(198, 294) * scale_factor
	face_mount.position = Vector2(10,8)
	face_mount.size = card_extent
	if is_instance_valid(face):
		face.scale = Vector2.ONE * scale_factor
		face.position = Vector2.ZERO
	var text_x := 10.0 + (card_extent.x + 12.0 if face_mount.visible else 0.0)
	var text_width := maxf(1.0,width - text_x - 10.0)
	text_column.position = Vector2(text_x,8)
	text_column.size = Vector2(text_width,maxf(1.0,height - 16.0))
	title.position = Vector2.ZERO
	title.size = Vector2(text_width,26)
	result.position = Vector2(0,30)
	result.size = Vector2(text_width,maxf(1.0,text_column.size.y - 30.0))
	result.max_lines_visible = maxi(1, floori(result.size.y / 23.0))
	overlay.position = bounds.position - host.global_position + Vector2((bounds.size.x - width) * 0.5, 0)
	overlay.size = Vector2(width,height)

func clear() -> void:
	hide_order()
	for item in fx_root.get_children(): item.queue_free()
	for item in hud_fx.get_children(): item.queue_free()
	for entry in readouts:
		if is_instance_valid(entry.label): entry.label.queue_free()
	readouts.clear()

func show_order(card: Resource, caption: String, hidden: bool, discard: bool, color: Color) -> void:
	hide_order()
	title.text = caption
	title.add_theme_color_override("font_color", color)
	var displayed: Resource = preload("res://scripts/prototypes/planetary_cards.gd").display(card)
	result.text = "Hidden trap" if hidden else ("Discard · reserve recovery" if discard else displayed.description)
	result.tooltip_text = result.text
	face_mount.visible = not hidden
	if not hidden:
		var view = card_scene.instantiate()
		view.use_collection_face()
		view.card_data = displayed
		face_mount.add_child(view)
		face = view
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.disabled = true
		for child in face.find_children("*", "Control", true, false): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.show()
	_layout()

func support_pulse(lane: int, side: String) -> void:
	_pulse(lane, side, ALLY if side == "player" else ENEMY)

func order_result(text: String) -> void:
	result.text = text
	result.tooltip_text = text
	_layout()

func hide_order() -> void:
	if is_instance_valid(face):
		face.hide()
		face.queue_free()
	face = null
	if is_instance_valid(overlay): overlay.hide()

static func _signed(amount: int) -> String:
	return "+%d" % amount if amount > 0 else str(amount)

static func formation_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	for key in ["hull", "shields"]:
		var delta := int(after.get(key, 0)) - int(before.get(key, 0))
		if delta != 0: changes.append(_signed(delta) + (" HP" if key == "hull" else " ARM"))
	return " · ".join(changes)

static func shared_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	for i in KEYS.size():
		var delta := int(after.get(KEYS[i], 0)) - int(before.get(KEYS[i], 0))
		if delta != 0: changes.append(_signed(delta) + " " + LABELS[i])
	return " · ".join(changes)

static func effect_delta(before: Dictionary, after: Dictionary) -> String:
	var changes := PackedStringArray()
	var old: Dictionary = before.get(Persistent.ACTIVE, {})
	var current: Dictionary = after.get(Persistent.ACTIVE, {})
	for key in current:
		if current[key] != old.get(key, {}):
			changes.append(Persistent.describe(current[key]))
	for key in old:
		if not current.has(key): changes.append(str(old[key].get("kind", key)).replace("_", " ").capitalize() + " spent")
	return preload("res://scripts/prototypes/planetary_cards.gd").words(" · ".join(changes))

func shared_gains(before: Dictionary, after: Dictionary, anchors: Dictionary) -> void:
	for i in KEYS.size():
		if int(after.get(KEYS[i], 0)) > int(before.get(KEYS[i], 0)) and anchors.has(KEYS[i % 3]):
			_hud_gain(anchors[KEYS[i % 3]], Holo.family(KEYS[i % 3]), i >= 3)

func shared_sounds(before: Dictionary, after: Dictionary, anchors: Dictionary = {}) -> void:
	shared_gains(before, after, anchors)
	var gains := [&"materials_gain", &"energy_gain", &"crew_gain"]
	var lost := false
	var production_up := false
	var production_down := false
	for i in KEYS.size():
		var delta := int(after.get(KEYS[i], 0)) - int(before.get(KEYS[i], 0))
		if i < 3:
			if delta > 0: Sound.play(gains[i], host, 0.65)
			elif delta < 0: lost = true
		else:
			production_up = production_up or delta > 0
			production_down = production_down or delta < 0
	if lost: Sound.play(&"resource_drain", host, 0.55)
	if production_up: Sound.play(&"production_gain", host, 0.75)
	if production_down: Sound.play(&"production_loss", host, 0.75)

# Cosmetic particle emitters do not use combat RNG.
func _hud_gain(anchor: Control, color: Color, production: bool) -> void:
	var burst := CPUParticles2D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.amount = 32 if production else 14
	burst.lifetime = 1.65 if production else 0.85
	burst.explosiveness = 0.85
	burst.direction = Vector2.UP
	burst.spread = 65.0 if production else 35.0
	burst.gravity = Vector2(0, -22)
	burst.initial_velocity_min = 24.0
	burst.initial_velocity_max = 78.0 if production else 48.0
	burst.scale_amount_min = 0.25
	burst.scale_amount_max = 0.65 if production else 0.4
	burst.texture = preload("res://third_party/combat_vfx/kenney/spark.png")
	burst.color = color
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	burst.color_ramp = fade
	hud_fx.add_child(burst)
	burst.global_position = anchor.get_global_rect().get_center() + Vector2(0, 12)
	burst.finished.connect(burst.queue_free)
	burst.emitting = true


# QZForge Movement Smooth v1.1.0 (CC0, owner-confirmed). The vendor shaders
# read normalized particle age from COLOR.r; no addon timeline is needed.
func movement_dust(point: Vector3, heading: Vector3, tint: Color) -> void:
	var dust := CPUParticles3D.new()
	dust.emitting = false
	dust.one_shot = true
	dust.amount = 8
	dust.lifetime = 0.8
	dust.explosiveness = 1.0
	dust.local_coords = false
	dust.direction = -heading + Vector3.UP * 0.35
	dust.spread = 45.0
	dust.gravity = Vector3(0, 0.25, 0)
	dust.initial_velocity_min = 0.5
	dust.initial_velocity_max = 1.5
	dust.scale_amount_min = 0.55
	dust.scale_amount_max = 1.0
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust.emission_sphere_radius = 0.45
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.BLACK, Color.WHITE])
	dust.color_ramp = fade
	var material := ShaderMaterial.new()
	material.shader = preload("res://third_party/combat_vfx/qzforge/move_smoke.gdshader")
	material.set_shader_parameter("noise_tex", preload("res://third_party/combat_vfx/qzforge/noise.png"))
	material.set_shader_parameter("col_light", tint.lightened(0.55))
	material.set_shader_parameter("col_mid", tint.lightened(0.25))
	material.set_shader_parameter("col_dark", tint.darkened(0.15))
	material.set_shader_parameter("col_rim", tint.darkened(0.35))
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.2)
	quad.material = material
	dust.mesh = quad
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(dust)
	dust.position = point
	dust.finished.connect(dust.queue_free)
	dust.emitting = true

	var debris := CPUParticles3D.new()
	debris.emitting = false
	debris.one_shot = true
	debris.amount = 4
	debris.lifetime = 0.45
	debris.explosiveness = 1.0
	debris.direction = -heading + Vector3.UP
	debris.spread = 35.0
	debris.gravity = Vector3(0, -6, 0)
	debris.initial_velocity_min = 1.0
	debris.initial_velocity_max = 2.0
	var chip := BoxMesh.new()
	chip.size = Vector3(0.07, 0.05, 0.09)
	debris.color_ramp = fade
	var chip_material := ShaderMaterial.new()
	chip_material.shader = preload("res://third_party/combat_vfx/qzforge/move_chunk.gdshader")
	chip_material.set_shader_parameter("noise_tex", preload("res://third_party/combat_vfx/qzforge/noise.png"))
	chip_material.set_shader_parameter("col_yellow", tint.lightened(0.45))
	chip_material.set_shader_parameter("col_orange", tint.lightened(0.2))
	chip_material.set_shader_parameter("col_red", tint)
	chip_material.set_shader_parameter("col_deep", tint.darkened(0.4))
	chip.material = chip_material
	debris.mesh = chip
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(debris)
	debris.position = point
	debris.finished.connect(debris.queue_free)
	debris.emitting = true

func restoration(lane: int, side: String, hp: int, armor: int) -> void:
	var optics = preload("res://scripts/effects/weapon_optics.gd")
	if hp > 0:
		# Rising green and white additive sparks around the receiving formation.
		var sparks := CPUParticles3D.new()
		sparks.emitting = false
		sparks.one_shot = true
		sparks.amount = 28
		sparks.lifetime = 1.35
		sparks.explosiveness = 0.7
		sparks.direction = Vector3.UP
		sparks.spread = 38.0
		sparks.gravity = Vector3(0, 0.8, 0)
		sparks.initial_velocity_min = 0.7
		sparks.initial_velocity_max = 1.8
		sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sparks.emission_sphere_radius = 0.65
		var mesh := QuadMesh.new()
		mesh.size = Vector2(0.48, 0.48)
		var age_ramp := Gradient.new()
		age_ramp.colors = PackedColorArray([Color.BLACK, Color.WHITE])
		sparks.color_ramp = age_ramp
		var healing := ShaderMaterial.new()
		healing.shader = preload("res://third_party/combat_vfx/qzforge/character_fx_glint.gdshader")
		healing.set_shader_parameter("col_core", Color.WHITE)
		healing.set_shader_parameter("col_yellow", REPAIR)
		mesh.material = healing
		sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sparks.mesh = mesh
		fx_root.add_child(sparks)
		sparks.position = _point(lane, side)
		sparks.finished.connect(sparks.queue_free)
		sparks.emitting = true
	if armor > 0:
		# Two staggered QZForge Character FX rings expand horizontally around the formation.
		for i in range(2):
			var material := ShaderMaterial.new()
			material.shader = preload("res://third_party/combat_vfx/qzforge/character_fx_ring.gdshader")
			material.set_shader_parameter("col_core", Color.WHITE)
			material.set_shader_parameter("col_yellow", ARMOR.lightened(0.3))
			material.set_shader_parameter("col_orange", ARMOR)
			var wave: MeshInstance3D = optics.quad(material)
			fx_root.add_child(wave)
			wave.position = _point(lane, side) + Vector3(0, -0.25 + i * 0.45, 0)
			wave.rotation.x = -PI * 0.5
			wave.scale = Vector3.ONE * 3.2
			wave.hide()
			var tween := wave.create_tween()
			tween.tween_interval(i * 0.18)
			tween.tween_callback(wave.show)
			tween.tween_method(func(age: float): material.set_shader_parameter("age", age), 0.0, 1.0, 0.95)
			tween.tween_callback(wave.queue_free)

func _ink(color: Color) -> StandardMaterial3D:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = color
	ink.emission_enabled = true
	ink.emission = color
	return ink

func _point(lane: int, side: String) -> Vector3:
	var group: Node3D = groups[lane][side]
	return group.position + Vector3(0, 0.65, 0)

# Collapse the existing starship delivery profiles into two orbital visuals.
static func card_uses_torpedo(card: Resource) -> bool:
	var catalog = preload("res://resources/presentation/combat_weapons.tres")
	var style = catalog.for_card(card)
	return style != null and style.delivery in ["guided", "orb", "pod", "breach", "rail"]


func card_tracer(lane: int, side: String, card: Resource) -> void:
	var target_side := "enemy" if side == "player" else "player"
	var finish := _point(lane, target_side)
	var start := finish + Vector3(-1.5 if side == "player" else 1.5, 6.0, 0)
	var ink := ALLY if side == "player" else ENEMY
	var root := Node3D.new()
	fx_root.add_child(root)
	root.position = start
	root.look_at(finish, Vector3.FORWARD)
	var reach := start.distance_to(finish)
	var torpedo := card_uses_torpedo(card)
	var core := MeshInstance3D.new()
	var shell := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.5
	rod.bottom_radius = 0.5
	rod.height = 1.0
	rod.radial_segments = 12
	core.mesh = rod
	shell.mesh = rod
	core.material_override = _ink(Color.WHITE)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(ink, 0.65)
	shell.material_override = glow
	for part in [core, shell]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(part)
		part.rotation.x = PI * 0.5
	var tween := root.create_tween()
	tween.tween_method(func(p: float):
		var front := reach * p if torpedo else reach * minf(p * 5.0, 1.0)
		var length := minf(front, 0.65) if torpedo else front
		var wake := minf(front, 1.6) if torpedo else front
		var fade := 1.0 if torpedo else maxf(0.03, 1.0 - smoothstep(0.25, 1.0, p))
		core.position.z = -front + length * 0.5
		core.scale = Vector3(0.14 * fade, maxf(0.001, length), 0.14 * fade)
		shell.position.z = -front + wake * 0.5
		shell.scale = Vector3(0.32 * fade, maxf(0.001, wake), 0.32 * fade)
	, 0.0, 1.0, 0.24)
	tween.tween_callback(_weapon_impact.bind(finish, ink))
	tween.tween_callback(root.queue_free)


func tracer(lane: int, side: String, orbital: bool) -> void:
	var target_side := "enemy" if side == "player" else "player"
	var finish := _point(lane, target_side)
	var start := _point(lane, side) if not orbital else finish + Vector3(-1.5 if side == "player" else 1.5, 6.0, 0)
	var direction := finish - start
	if direction.length_squared() < 0.001: return
	var ink := ALLY if side == "player" else ENEMY
	var optics = preload("res://scripts/effects/weapon_optics.gd")
	if not orbital:
		var muzzle: ShaderMaterial = optics.layer(optics.WAVE, ink, Color.WHITE)
		var flash: MeshInstance3D = optics.quad(muzzle)
		fx_root.add_child(flash)
		flash.position = start
		flash.look_at_from_position(start, finish, Vector3.UP)
		flash.scale = Vector3.ONE * 1.6
		var burst := flash.create_tween()
		burst.tween_method(func(age: float): muzzle.set_shader_parameter("age", age), 0.0, 1.0, 0.18)
		burst.tween_callback(flash.queue_free)
	var material: ShaderMaterial = optics.layer(optics.ORB, ink, Color.WHITE)
	var shot: MeshInstance3D = optics.quad(material)
	fx_root.add_child(shot)
	shot.position = start
	shot.scale = Vector3(0.85, 0.85, 0.85)
	var tween := shot.create_tween()
	tween.tween_property(shot, "position", finish, 0.24 if orbital else 0.30)
	tween.tween_callback(_weapon_impact.bind(finish, ink))
	tween.tween_callback(shot.queue_free)

func _weapon_impact(point: Vector3, ink: Color) -> void:
	var optics = preload("res://scripts/effects/weapon_optics.gd")
	var material: ShaderMaterial = optics.layer(optics.RADIANT, ink, Color.WHITE)
	var flash: MeshInstance3D = optics.quad(material)
	fx_root.add_child(flash)
	flash.position = point
	flash.scale = Vector3.ONE * 1.8
	var tween := flash.create_tween().set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * 2.4, 0.35)
	tween.tween_method(func(age: float): material.set_shader_parameter("age", age), 0.0, 1.0, 0.35)
	tween.chain().tween_callback(flash.queue_free)

func float_text(lane: int, side: String, text: String, color: Color, seconds := 1.6) -> void:
	# Pixel-sized, world-tracked battle callouts rather than tiny 3D font meshes.
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Typography.face(Typography.Command))
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("101820"))
	label.add_theme_constant_override("outline_size", 6)
	label.z_index = 8
	host.add_child(label)
	label.hide()
	if readouts.size() >= 12:
		var old: Dictionary = readouts.pop_front()
		if is_instance_valid(old.label): old.label.queue_free()
	var entry := {"label": label, "lane": lane, "side": side, "age": 0.0, "seconds": seconds, "slot": -1}
	# A checkpoint callout belongs to the installation hit, even after the
	# lane's current target switches to another position.
	if side == "enemy": entry.anchor = _point(lane, side)
	readouts.append(entry)

func update_readouts(camera: Camera3D, global_occupied: Array[Rect2], delta: float) -> void:
	if not is_instance_valid(camera) or map.size.x < 1.0 or map.size.y < 1.0: return
	var area := Rect2(map.get_global_rect().position - host.global_position, map.size)
	var safe := area.grow(-5.0)
	var occupied: Array[Rect2] = []
	for rect in global_occupied: occupied.append(Rect2(rect.position - host.global_position, rect.size).grow(4.0))
	for i in range(readouts.size() - 1, -1, -1):
		var entry := readouts[i]
		var label: Label = entry.label
		entry.age += delta
		if not is_instance_valid(label) or entry.age >= entry.seconds:
			if is_instance_valid(label): label.queue_free()
			readouts.remove_at(i)
			continue
		var origin: Vector3 = entry.get("anchor", _point(entry.lane, entry.side))
		var point := Anchor.project_world(camera, origin + Vector3.UP * 0.9, area)
		var extent := label.get_combined_minimum_size()
		if not point.is_finite() or not area.grow(18).has_point(point):
			label.hide()
			continue
		var rise := 18.0 * float(entry.age) / float(entry.seconds)
		var preferred := point - Vector2(extent.x * 0.5, extent.y + 10.0 + rise)
		var candidates := Anchor.negative_slots(safe, extent, preferred)
		var empty: Array[Rect2] = []
		var slot := Anchor.negative_slot(point, extent, safe, candidates, occupied, empty, entry.slot, 12.0)
		label.visible = slot >= 0
		if slot < 0: continue
		entry.slot = slot
		label.position = candidates[slot]
		label.size = extent
		label.modulate.a = 1.0 - smoothstep(float(entry.seconds) * 0.72, float(entry.seconds), float(entry.age))
		occupied.append(Rect2(label.position, extent).grow(3.0))

func _pulse(lane: int, side: String, color: Color) -> void:
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.55
	mesh.outer_radius = 0.68
	mesh.rings = 16
	mesh.ring_segments = 8
	ring.mesh = mesh
	ring.material_override = _ink(color)
	fx_root.add_child(ring)
	ring.position = _point(lane, side) + Vector3(0, -0.45, 0)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(2.4, 1, 2.4), 0.65)
	tween.tween_callback(ring.queue_free)

func formation_effect(lane: int, side: String, before: Dictionary, after: Dictionary) -> void:
	var hp := int(after.hull) - int(before.hull)
	var armor := int(after.shields) - int(before.shields)
	var detail := formation_delta(before, after)
	if detail.is_empty(): return
	var color := REPAIR if hp > 0 else (ENEMY if hp < 0 else ARMOR)
	float_text(lane, side, detail, color)
	if hp < 0 or armor < 0: _pulse(lane, side, color)
	restoration(lane, side, hp, armor)
	if hp < 0 and not (side == "enemy" and after.hull <= 0):
		Sound.ground(&"formation_destroyed" if after.hull <= 0 else Sound.GroundBank.committed_hit(-hp), host, &"ship_destroyed" if after.hull <= 0 else &"hull_hit", 0.75)
	elif hp > 0: Sound.play(&"hull_repair", host, 0.75)
	if armor < 0: Sound.ground(&"armor_break" if after.shields == 0 else &"armor_hit", host, &"shield_break" if after.shields == 0 else &"shield_hit", 0.65)
	elif armor > 0: Sound.play(&"shield_restore", host, 0.7)


func checkpoint_destroyed(lane: int, caption: String) -> void:
	# Reuse the shipped QZForge radiant explosion at the destroyed checkpoint.
	var material := ShaderMaterial.new()
	material.shader = preload("res://third_party/combat_vfx/qzforge/explosion_radiant.gdshader")
	material.set_shader_parameter("turbulence", preload("res://third_party/combat_vfx/qzforge/noise.png"))
	material.set_shader_parameter("age", 0.0)
	var flash := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4.5, 4.5)
	flash.mesh = quad
	flash.material_override = material
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx_root.add_child(flash)
	flash.position = _point(lane, "enemy")
	var tween := flash.create_tween().set_parallel(true)
	tween.tween_property(flash, "scale", Vector3.ONE * 1.5, 0.8)
	tween.tween_property(material, "shader_parameter/age", 1.0, 0.8)
	tween.chain().tween_callback(flash.queue_free)
	float_text(lane, "enemy", caption, ENEMY, 2.15)
	Sound.ground(&"checkpoint_destroyed", host, &"ship_destroyed", 0.85)
