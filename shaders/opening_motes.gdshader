shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

void vertex() {
	vec4 at = MODELVIEW_MATRIX[3];
	float phase = dot(MODEL_MATRIX[3].xyz, vec3(0.8, 2.2, 1.1));
	at.xyz += vec3(sin(TIME * 0.30 + phase) * 0.12, sin(TIME * 0.39 + phase) * 0.18, 0.0);
	MODELVIEW_MATRIX = mat4(vec4(1, 0, 0, 0), vec4(0, 1, 0, 0), vec4(0, 0, 1, 0), at);
}

void fragment() {
	float radius = length((UV - vec2(0.5)) * 2.0);
	ALBEDO = vec3(0.49, 0.64, 0.73);
	ALPHA = exp(-radius * radius * 9.0) * (1.0 - smoothstep(0.7, 1.0, radius)) * 0.32;
}
