// Map-only adaptation of QZForge Projectile VFX and Smooth Portal 1.1.0 (CC0).
// Orb billboard and polar noise, with the portal's soft annular silhouette.
// https://qzforge.itch.io/godot-3d-complete-projectiles-vfx-pack
// https://qzforge.itch.io/godot-3d-portals-vfx-pack
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float motion_rate = 1.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
}

uniform float poi_contrast = 0.0;
vec3 poi_grade(vec3 rgb) {
	float peak = max(rgb.r, max(rgb.g, rgb.b));
	float gain = mix(0.86, 1.22, smoothstep(0.28, 0.80, peak));
	return rgb * mix(1.0, gain, poi_contrast);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p = mat2(vec2(0.96, -0.28), vec2(0.28, 0.96)) * p;
	p.y *= 1.18;
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	float a = angle / TAU;
	float t = TIME * motion_rate * 0.12;
	float noise = texture(noise_tex, vec2(a * 2.0 + r * 0.5 + t * 0.1, r * 0.7 + t * 0.15)).r;
	float flow = texture(noise_tex, vec2(a * 3.0 + r * 0.8 - t * 0.12, r * 2.1 + t * 0.3)).r;
	float edge = r - 0.68 + (noise - 0.5) * 0.19 + sin(angle * 3.0 + 1.2) * 0.035;
	float width = 0.038 + flow * 0.032;
	float rim = exp(-edge * edge / (width * width));
	float halo = 0.35 * exp(-abs(edge) / 0.09);
	float inside = 1.0 - smoothstep(-0.02, 0.045, edge);
	float folds = smoothstep(0.4, 0.83, flow) * exp(-abs(edge + 0.09) / 0.10) * inside;
	float cyan = smoothstep(0.38, 0.75, noise + 0.15 * sin(angle * 2.0 - 0.6));
	vec3 violet = vec3(0.57, 0.25, 0.92);
	vec3 blue = vec3(0.16, 0.73, 0.94);
	vec3 ink = mix(violet, blue, cyan);
	ALBEDO = vec3(0.008, 0.005, 0.018) + ink * (rim * 0.86 + halo * 0.36 + folds * 0.42);
	ALPHA = clamp(inside * 0.96 + rim * 0.86 + halo * 0.7, 0.0, 1.0)
		* (1.0 - smoothstep(0.88, 1.0, length(UV * 2.0 - 1.0)));

	ALBEDO = poi_grade(ALBEDO);
}
