extends Node3D
## Persistent cosmetic weather. Owned by the battlefield, never by combat feedback.
const FLAKE := preload("res://third_party/combat_vfx/qzforge/weather_flake.gdshader")
const NOISE := preload("res://third_party/combat_vfx/qzforge/noise.png")

func configure(palette: Dictionary) -> void:
	var count := 0
	var tint := Color.WHITE
	var drift := Vector3(1, -1, 0.3)
	var speed := 2.0
	var size := 0.22
	var opacity := 0.85
	var glow := 0.2
	match palette.decoration:
		"ice":
			count = 220
			tint = Color("e2f5ff")
			drift = Vector3(0.65, -1, 0.25)
		"dune":
			count = 180
			tint = Color("e4b779")
			drift = Vector3(1, -0.25, 0.3)
			speed = 5.0
			size = 0.27
			opacity = 0.65
		"lava":
			count = 150
			tint = Color("ff9856")
			drift = Vector3(0.6, 1, 0.25)
			speed = 1.8
			glow = 1.2
		"vegetation":
			count = 100
			tint = Color("dceab4")
			drift = Vector3(0.8, -0.35, 0.2)
			speed = 1.3
		"crystal":
			count = 110
			tint = Color("9ceee4")
			drift = Vector3(0.6, 0.5, 0.2)
			speed = 1.1
			glow = 0.65
		_:
			# Airless crater preset has no atmospheric precipitation.
			return
	var particles := CPUParticles3D.new()
	particles.name = "AmbientWeather"
	particles.emitting = false
	particles.amount = count
	particles.lifetime = 5.0
	particles.preprocess = 5.0
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(25, 3.0, 18)
	particles.position = Vector3(0, 4.0, 0)
	particles.direction = drift.normalized()
	particles.spread = 12.0
	particles.gravity = Vector3.ZERO
	particles.initial_velocity_min = speed * 0.65
	particles.initial_velocity_max = speed
	particles.scale_amount_min = 0.65
	particles.scale_amount_max = 1.35
	var age := Gradient.new()
	age.colors = PackedColorArray([Color.BLACK, Color.WHITE])
	particles.color_ramp = age
	var material := ShaderMaterial.new()
	material.shader = FLAKE
	material.set_shader_parameter("noise_tex", NOISE)
	material.set_shader_parameter("col_core", tint.lightened(0.35))
	material.set_shader_parameter("col_yellow", tint)
	material.set_shader_parameter("opacity", opacity)
	material.set_shader_parameter("glow", glow)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = material
	particles.mesh = quad
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.emitting = true
