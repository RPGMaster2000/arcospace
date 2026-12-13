shader_type spatial;
render_mode unshaded, cull_back, blend_add, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.20, 0.62, 1.0, 1.0);
uniform float phase = 0.0;
uniform float intensity = 0.5;
varying float longitudinal;

void vertex() {
	longitudinal = VERTEX.x * 0.78 + VERTEX.y * 0.34;
}

void fragment() {
	float line_height = mix(-0.91, 0.91, phase);
	float distance_to_line = longitudinal - line_height;
	float leading_edge = 1.0 - smoothstep(0.008, 0.055, abs(distance_to_line));
	float echo = 1.0 - smoothstep(0.018, 0.13, abs(distance_to_line + 0.06));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.75);
	float envelope = sin(PI * phase);
	ALBEDO = tint.rgb * 1.42;
	ALPHA = (leading_edge * 0.60 + echo * 0.20) * rim * envelope * intensity;
}
