extends RefCounted

const Storms = preload("res://scripts/expedition/storm_regions.gd")
const Modifiers = preload("res://scripts/combat_modifier.gd")
const Cloud = preload("res://shaders/space_storm.gdshader")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
# Existing, original Arcospace art, with varied silhouettes: branching sheet,
# broken cloud islands, and a curling dust ridge. No new texture memory on disk.
const PLATES = [
	preload("res://assets/background/starfront_clouds/silver-dawn.webp"),
	preload("res://assets/background/starfront_clouds/aquamarine-tide.webp"),
	preload("res://assets/background/starfront_clouds/amethyst-veil.webp"),
]
const SLICES = [-0.54, 0.0, 0.52]
const BOUNDARY_SEGMENTS = 72

static func primary(instances: Array) -> Dictionary:
	for item in instances:
		if item.get("type") != Storms.TYPE or not Storms.valid(item): continue
		if Storms.valid_visual(item.get("visual"), item.configuration.subtype): return item
	return {}

# Read-only cosmetic stream deliberately separate from strategic RNG and saves.
static func appearance(storm: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%s:storm-art-v2" % [storm.id, storm.generation.seed])
	return {"profile":rng.randi_range(0, PLATES.size()-1),
		"angle":rng.randf_range(0.0, TAU), "offset":Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.035, 0.035)),
		"flip":1.0 if rng.randf() < 0.5 else -1.0,
		"drift":rng.randf_range(0.08, 0.16) if rng.randf() < 0.35 else 0.0}

class StormRoot extends Node3D:
	var materials: Array[ShaderMaterial] = []

	func _ready() -> void:
		_sync_motion(Preferences.ui_motion())
		Preferences.events.ui_motion_changed.connect(_sync_motion)

	func _sync_motion(profile: int) -> void:
		for material in materials:
			material.set_shader_parameter("motion_enabled", 0.0 if profile == 0 else 1.0)

static func build(storm: Dictionary) -> Node3D:
	var root := StormRoot.new()
	root.name = "PhysicalSpaceStorm"
	if storm.is_empty(): return root
	var axes := Vector3(storm.region.axes[0], storm.region.axes[1], storm.region.axes[2])
	root.position = Vector3(storm.position[0], storm.position[1], storm.position[2])
	root.rotation.y = float(storm.region.get("angle", 0.0))
	var tint := Color.from_string(storm.visual.color, Color.WHITE)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	var front: bool = storm.generation.get("front", false)
	var art := appearance(storm)
	root.set_meta("storm_appearance", art)
	# Dense sectors can have nine overlapping fronts. One sheet with the same
	# exact engagement boundary replaces three legacy sheets per instance.
	for slice in ([0.0] if front else SLICES):
		# Every cloud sheet fits the matching cross section of the saved ellipsoid.
		var scale_factor := sqrt(1.0 - float(slice) * float(slice))
		var sheet := MeshInstance3D.new()
		sheet.mesh = plane
		sheet.position.y = axes.y * slice
		sheet.scale = Vector3(axes.x * scale_factor, 1.0, axes.z * scale_factor)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = Cloud
		material.render_priority = -10
		material.set_shader_parameter("storm_color", tint)
		material.set_shader_parameter("phase", storm.visual.phase)
		material.set_shader_parameter("cloud_plate", PLATES[art.profile])
		material.set_shader_parameter("shape_profile", art.profile)
		material.set_shader_parameter("pattern_angle", art.angle)
		material.set_shader_parameter("pattern_offset", art.offset)
		material.set_shader_parameter("pattern_flip", art.flip)
		material.set_shader_parameter("drift_amount", art.drift)
		root.materials.append(material)
		material.set_shader_parameter("density", float(storm.intensity) * (0.60 if front else (0.36 if slice == 0.0 else 0.30)))
		if front: material.set_shader_parameter("front_strength", 1.0)
		material.set_shader_parameter("layer", float(slice))
		sheet.material_override = material
		root.add_child(sheet)
	root.add_child(_boundary(axes, tint, front))
	return root

static func _boundary(axes: Vector3, tint: Color, front: bool) -> MeshInstance3D:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(BOUNDARY_SEGMENTS + 1):
		var angle := TAU * i / BOUNDARY_SEGMENTS
		var at := Vector3(cos(angle) * axes.x, 0.035, sin(angle) * axes.z)
		var accent := pow(0.5 + 0.5 * cos(angle * 12.0), 3.0)
		var ink := Color(tint, lerpf(0.075, 0.40 if front else 0.33, accent))
		mesh.surface_set_color(ink)
		mesh.surface_add_vertex(Vector3(at.x * 0.984, at.y, at.z * 0.984))
		mesh.surface_set_color(Color(ink, ink.a * 0.52))
		mesh.surface_add_vertex(at)
	mesh.surface_end()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	var ring := MeshInstance3D.new()
	ring.name = "EngagementBoundary"
	ring.mesh = mesh
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring

static func legend(storm: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "StormLegend"
	panel.z_index = 12
	var style := StyleBoxFlat.new()
	style.bg_color = Color("111c2b")
	style.set_corner_radius_all(5)
	style.set_content_margin_all(4)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var modifier := Storms.modifier_id(storm.configuration.subtype)
	var button := Button.new()
	button.text = "%s · %s" % [Modifiers.NAMES[modifier], Modifiers.storm_family(modifier).capitalize()]
	button.tooltip_text = Modifiers.description(modifier)
	button.add_theme_color_override("font_color", Color.from_string(storm.visual.color, Color.WHITE).lightened(0.32))
	button.custom_minimum_size.y = 40
	column.add_child(button)
	var detail := Label.new()
	detail.text = "Effects ×2\n%d rounds · Both ships\nCard costs unchanged" % Modifiers.ACTIVE_ROUNDS
	detail.hide()
	column.add_child(detail)
	button.pressed.connect(func():
		detail.visible = not detail.visible
		panel.size.y = 0.0)
	return panel
