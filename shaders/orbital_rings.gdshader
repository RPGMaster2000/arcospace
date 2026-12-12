shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

varying vec3 ring_vertex;

void vertex() {
	ring_vertex = VERTEX;
}

void fragment() {
	float radius = length(ring_vertex.xz);
	float rim = smoothstep(30.8, 32.6, radius) * (1.0 - smoothstep(41.8, 44.0, radius));
	float gap = 1.0 - (smoothstep(36.2, 36.7, radius) * (1.0 - smoothstep(37.0, 37.6, radius)));
	float bands = 0.72 + sin(radius * 4.1) * 0.13 + sin(radius * 11.6) * 0.07;
	float lit = smoothstep(-26.0, 18.0, ring_vertex.x);
	ALBEDO = mix(vec3(0.105, 0.14, 0.21), vec3(0.69, 0.47, 0.24), lit) * bands;
	ALPHA = rim * gap * 0.71;
}
