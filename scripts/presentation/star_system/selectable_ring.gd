extends MeshInstance3D
## Presentation only. No input areas, collisions, timers or lights.
const ThemeSkin = preload("res://scripts/ui/holographic/skin.gd")

var radius := 1.0
var emphasized := false
var _tactical_material := false

func configure(body_radius: float, color: Color) -> void:
	name = "SelectableRing"
	radius = maxf(0.65, body_radius + 0.24)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.25
	mesh = plane
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/poi_selection_ring.gdshader")
	material.set_shader_parameter("ring_color", color)
	if ThemeSkin.DEFAULT.reticle != null:
		material.set_shader_parameter("ring_image", ThemeSkin.DEFAULT.reticle)
		material.set_shader_parameter("use_ring_image", true)
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func sync(marker: Control, body: Node3D, allow_ring := true) -> void:
	# Commit the final desired visibility once. Modern service leaders replace
	# their rings, including when a marker has an occupied-planet halo.
	var shown: bool = allow_ring and marker.visible and not marker.completed
	if visible != shown: visible = shown
	# World aligned, below the visible surface rather than slicing through it.
	var at := body.position - Vector3.UP * (float(body.get_meta("radius", 0.65)) + 0.08)
	if position != at: position = at
	if marker.tactical and not _tactical_material:
		_tactical_material = true
		material_override.set_shader_parameter("use_ring_image", false)
	var highlight: bool = marker.highlighted()
	if highlight != emphasized:
		emphasized = highlight
		material_override.set_shader_parameter("emphasis", 1.0 if highlight else 0.0)
