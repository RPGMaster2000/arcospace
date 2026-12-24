extends RefCounted

const Storms = preload("res://scripts/expedition/storm_regions.gd")
const Modifiers = preload("res://scripts/combat_modifier.gd")
const Cloud = preload("res://shaders/space_storm.gdshader")
const Preferences = preload("res://scripts/ui/menu_preferences.gd")
# Existing original Arcospace art, independently selected from the flow shape.
const PLATES = [
	preload("res://assets/background/starfront_clouds/silver-dawn.webp"),
	preload("res://assets/background/starfront_clouds/aquamarine-tide.webp"),
	preload("res://assets/background/starfront_clouds/amethyst-veil.webp"),
]
const SLICES = [-0.54, 0.0, 0.52]
const SHAPE_COUNT = 6

static func primary(instances: Array) -> Dictionary:
	for item in instances:
		if item.get("type") != Storms.TYPE or not Storms.valid(item): continue
		if Storms.valid_visual(item.get("visual"), item.configuration.subtype): return item
	return {}

# Read-only cosmetic stream deliberately separate from strategic RNG and saves.
static func appearance(storm: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%s:storm-art-v3" % [storm.id, storm.generation.seed])
	return {"profile":rng.randi_range(0, SHAPE_COUNT-1),
		"plate":rng.randi_range(0, PLATES.size()-1),
		"angle":rng.randf_range(0.0, TAU), "offset":Vector2(rng.randf_range(-0.035, 0.035), rng.randf_range(-0.035, 0.035)),
		"flip":1.0 if rng.randf() < 0.5 else -1.0,
		"drift":rng.randf_range(0.08, 0.16) if rng.randf() < 0.35 else 0.0}

# Three genuinely different cloud volumes within the same saved region.
# The middle keeps the approved seeded silhouette; upper/lower wisps use
# different artwork, scale, phase and direction without touching gameplay.
static func layer_appearance(art: Dictionary, tier: int) -> Dictionary:
	var plate := posmod(int(art.plate) + tier, PLATES.size())
	var handedness: float = art.flip
	return {
		"plate": plate,
		"veil": (plate + 1) % PLATES.size(),
		"fog": (plate + 2) % PLATES.size(),
		"angle": float(art.angle) + tier * handedness * 0.46,
		"offset": art.offset + Vector2(tier * handedness * 0.075, tier * -0.058),
		"flip": handedness if tier == 0 else -handedness,
		"scale": 1.0 + tier * 0.14,
		"phase_offset": tier * 1.35,
	}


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
	# Dense sectors can have nine overlapping fronts. No geometric outline;
	# each sheet fades naturally inside the unchanged authoritative region.
	for slice in ([0.0] if front else SLICES):
		var tier := 0 if front else int(signf(float(slice)))
		var detail := layer_appearance(art, tier)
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
		material.set_shader_parameter("phase", float(storm.visual.phase) + detail.phase_offset)
		material.set_shader_parameter("cloud_plate", PLATES[detail.plate])
		material.set_shader_parameter("veil_plate", PLATES[detail.veil])
		material.set_shader_parameter("fog_plate", PLATES[detail.fog])
		material.set_shader_parameter("pattern_scale", detail.scale)
		material.set_shader_parameter("shape_profile", art.profile)
		# Mobile samples source-colour textures in linear space; calibrate cloud
		# density only, not the global environment or hazard geometry.
		material.set_shader_parameter("mobile_lift", 1.0 if RenderingServer.get_current_rendering_method() == "mobile" else 0.0)
		material.set_shader_parameter("pattern_angle", detail.angle)
		material.set_shader_parameter("pattern_offset", detail.offset)
		material.set_shader_parameter("pattern_flip", detail.flip)
		material.set_shader_parameter("drift_amount", art.drift)
		root.materials.append(material)
		material.set_shader_parameter("density", float(storm.intensity) * (0.60 if front else (0.36 if slice == 0.0 else 0.30)))
		if front: material.set_shader_parameter("front_strength", 1.0)
		material.set_shader_parameter("layer", float(slice))
		sheet.material_override = material
		root.add_child(sheet)
	return root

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
