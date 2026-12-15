extends Node3D

const Holo = preload("res://scripts/ui/holographic/skin.gd")
const Type = preload("res://scripts/ui/holographic/typography.gd")
const Installations = preload("res://scripts/expedition/defense_installations.gd")

const READY := Color(0.25, 0.85, 0.72, 0.45)
const COVERED := Color(0.6, 1.0, 0.36, 0.85)
const PREVIEW := Color(0.36, 0.73, 1.0, 0.75)

var query: Callable
var deploy: Callable
var button: Button
var popup: Control
var detail: Label
var build: Button
var close: Button
var rings: Dictionary = {}
var preview: Node3D
var snapshot: Dictionary
var map: Control
var centered: CenterContainer

func configure(column: VBoxContainer, overlay: Control, options: Callable, request: Callable) -> void:
	map = overlay
	query = options
	deploy = request
	button = Button.new()
	button.name = "DefensiveConstruction"
	button.text = "Defenses"
	Holo.tactical_action(button, false, Holo.DEFAULT.friendly, true)
	column.add_child(button)
	button.pressed.connect(_open)
	popup = Control.new()
	popup.name = "KineticTurretConstruction"
	popup.z_index = 30
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.hide()
	overlay.add_child(popup)
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centered = CenterContainer.new()
	centered.name = "ConstructionPanel"
	centered.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(centered)
	centered.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backing := PanelContainer.new()
	backing.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := Holo.frame("dialog")
	style.shadow_size = 0
	style.set_content_margin_all(12)
	backing.add_theme_stylebox_override("panel", style)
	centered.add_child(backing)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size.x = 300
	panel.add_theme_constant_override("separation", 6)
	backing.add_child(panel)
	var title := Label.new()
	title.name = "ConstructionTitle"
	title.text = "Kinetic Turret"
	title.add_theme_font_override("font", Type.face(Type.Identity))
	title.add_theme_font_size_override("font_size", 22)
	panel.add_child(title)
	detail = Label.new()
	detail.add_theme_font_override("font", Type.face(Type.Body))
	panel.add_child(detail)
	build = Button.new()
	build.name = "BuildTurret"
	Holo.tactical_action(build, true)
	panel.add_child(build)
	build.pressed.connect(_build)
	close = Button.new()
	close.name = "CloseConstruction"
	close.text = "Close"
	Holo.tactical_action(close, false, Color.TRANSPARENT, true)
	panel.add_child(close)
	close.pressed.connect(popup.hide)
	map.resized.connect(_fit_popup)

func _fit_popup() -> void:
	if not is_instance_valid(centered) or not popup.visible: return
	# Keep every modal action above the persistent lower HUD.
	var top: float = map.size.y - 12.0
	for region: Rect2 in map.hud_regions:
		if region.get_center().y > map.global_position.y + map.size.y * 0.5:
			top = minf(top, region.position.y - map.global_position.y - 12.0)
	centered.offset_bottom = top - map.size.y

func _open() -> void:
	if popup.visible: return
	popup.show()
	_fit_popup()
	_refresh_purchase()

func _refresh_purchase() -> void:
	var options: Dictionary = query.call("")
	detail.text = "%d Salvage available · %d / %d deployed\n%d stored · %.1f units engagement radius\nDeploy from inventory anywhere clear on the map." % [
		options.salvage, Installations.purchased_count(snapshot.turrets), options.capacity,
		options.inventory, options.radius]
	build.text = "Store turret · %d Salvage" % options.cost
	build.disabled = not options.allowed

func _build() -> void:
	if build.disabled: return
	deploy.call("")
	_refresh_purchase()

func refresh(value: Dictionary) -> void:
	snapshot = value
	for id in value.get("turrets", {}):
		var turret: Dictionary = value.turrets[id]
		var center := _point(turret.position)
		if not rings.has(id):
			var model := _model()
			if str(id).begins_with(Installations.FREE_PREFIX):
				# Keep the authoritative root/range centered on the PoI; show the
				# weapon above the existing rocky body instead of inside its mesh.
				var height := preload("res://scripts/expedition/system_layout.gd").planetary_radius("mining_operation")
				for part in model.get_children(): part.position.y += height
			model.position = center
			add_child(model)
			var ring := _ring(turret.radius, READY)
			model.add_child(ring)
			rings[id] = ring
		var covered: bool = value.units.any(func(unit):
			return unit.status == "active" and (not unit.mothership or value.revealed) \
				and Installations.covers(turret, _point(unit.position)))
		rings[id].material_override.albedo_color = COVERED if covered else READY

static func _point(at: Array) -> Vector3:
	return Vector3(at[0], at[1], at[2])

static func _ring(radius: float, tint: Color) -> MeshInstance3D:
	var geometry := ImmediateMesh.new()
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in range(65):
		var angle := TAU * float(index) / 64.0
		var direction := Vector3(cos(angle), 0, sin(angle))
		geometry.surface_add_vertex(direction * (radius - 0.07) + Vector3.UP * 0.05)
		geometry.surface_add_vertex(direction * (radius + 0.07) + Vector3.UP * 0.05)
	geometry.surface_end()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = tint
	var ring := MeshInstance3D.new()
	ring.mesh = geometry
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring

static func _model() -> Node3D:
	var model := Node3D.new()
	model.name = "KineticTurret"
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("64d7ad")
	for part in [
		[Vector3(0.85, 0.22, 0.85), Vector3(0, 0.11, 0)],
		[Vector3(0.48, 0.45, 0.52), Vector3(0, 0.43, 0)],
		[Vector3(0.18, 0.16, 0.8), Vector3(-0.18, 0.65, 0.28)],
		[Vector3(0.18, 0.16, 0.8), Vector3(0.18, 0.65, 0.28)],
	]:
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.position = part[1]
		model.add_child(instance)
	return model

func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(popup) and popup.visible and event.is_action_pressed("ui_cancel"):
		popup.hide()
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	if is_instance_valid(popup): popup.queue_free()
