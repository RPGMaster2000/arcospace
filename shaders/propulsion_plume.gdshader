shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 exhaust_color : source_color = vec4(0.25, 0.65, 1.0, 1.0);
uniform float power = 0.12;
uniform float glow = 1.0;
uniform float aperture_gain = 1.0;
uniform float pulse = 0.14;
uniform float flow = 0.8;
uniform bool compact = false;
varying float axial;

void vertex() {
	VERTEX.y += 0.5;
	axial = clamp(VERTEX.y, 0.0, 1.0);
}

void fragment() {
	float incidence = max(0.0, dot(normalize(NORMAL), normalize(VIEW)));
	float axis = smoothstep(0.0, 0.82, incidence);
	float root = 1.0 - smoothstep(0.02, 0.21 + power * 0.12, axial);
	float envelope = (1.0 - smoothstep(0.035, 0.96, axial)) * smoothstep(0.0, 0.045, axial);
	float band = 1.0;
	if (!compact) {
		float phase = axial * (32.0 + power * 18.0) - TIME * flow * 14.0;
		band += pulse * (sin(phase) * 0.65 + sin(phase * 2.13 + UV.x * 6.283) * 0.35);
	}
	vec3 hot = mix(exhaust_color.rgb, vec3(0.86, 0.95, 1.0), root * axis * (0.23 + power * 0.42));
	if (UV.y < -0.5) {
		float radius = length(vec2(UV.x, UV.y + 2.0));
		float flame = 1.0 - smoothstep(0.18, 0.9, radius);
		float lip = 1.0 - smoothstep(0.03, 0.13, abs(radius - (0.63 + 0.13 * power)));
		ALBEDO = mix(exhaust_color.rgb * 1.25, vec3(1.38, 1.53, 1.6), flame);
		ALPHA = clamp((flame * (0.62 + power * 0.38) + lip * 0.25) * aperture_gain * (0.55 + power), 0.0, 0.95);
	} else {
		ALBEDO = hot * (0.86 + root * (0.78 + 0.58 * power)) * band;
		ALPHA = envelope * (0.06 * glow + axis * (0.24 + 0.44 * power)) * smoothstep(0.0, 0.26, power);
	}
}
