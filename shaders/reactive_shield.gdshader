shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 surface_center;
uniform vec3 surface_radius = vec3(1.0);
uniform vec3 contact = vec3(1.0, 0.0, 0.0);
uniform vec3 tangent = vec3(0.0, 1.0, 0.0);
uniform vec3 bitangent = vec3(0.0, 0.0, 1.0);
uniform vec4 tint : source_color = vec4(0.28, 0.74, 1.0, 1.0);
uniform float extent = 0.45;
uniform float age = 0.0;
uniform float intensity = 1.0;
uniform bool compact = false;

void vertex() {
	vec2 p = (UV * 2.0 - 1.0) * extent;
	VERTEX = surface_center + normalize(contact + tangent * p.x + bitangent * p.y) * surface_radius * 1.008;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 1.0) { discard; }
	float edge = 1.0 - smoothstep(0.60, 1.0, r);
	float life = (1.0 - age) * (1.0 - age);
	float core = 1.0 - smoothstep(0.0, 0.135 + age * 0.03, r);
	float ring = 1.0 - smoothstep(0.028, 0.13, abs(r - (0.13 + age * 0.81)));
	float spokes = 0.0;
	if (!compact) {
		float theta = atan(p.y, p.x + 0.00001);
		float rays = max(0.0, cos(theta * 9.0 + r * 2.5));
		rays *= rays * rays;
		spokes = rays * (0.55 + 0.45 * cos(theta * 5.0)) * (1.0 - smoothstep(0.15, 0.9, r));
	}
	float surface = edge * (0.075 + ring * 0.56 + spokes * 0.72);
	ALBEDO = mix(tint.rgb * (0.86 + intensity * 0.48), vec3(2.4, 2.6, 2.8), core);
	ALPHA = clamp((core * 1.4 + surface) * life * intensity, 0.0, 1.0);
}
