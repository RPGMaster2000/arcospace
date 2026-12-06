shader_type spatial;
render_mode diffuse_burley;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 deck = world_position.xz;
	vec2 tile = fract(deck * vec2(0.31, 0.26) + 0.5);
	vec2 seam_distance = min(tile, 1.0 - tile);
	float seam = smoothstep(0.002, 0.012, min(seam_distance.x, seam_distance.y));
	vec2 grain_id = floor(deck * 37.0);
	float grain = fract(sin(dot(grain_id, vec2(41.8, 71.9))) * 5163.44);
	float wear = sin(deck.x * 2.13 + sin(deck.y * 1.1) * 2.0) * sin(deck.y * 1.9);
	vec3 steel = OUTPUT_IS_SRGB ? vec3(0.19, 0.23, 0.26) : vec3(0.030, 0.043, 0.055);
	ALBEDO = steel * mix(0.49, 1.0, seam) * (0.90 + 0.16 * grain + 0.07 * wear);
	ROUGHNESS = 0.64 + 0.13 * grain;
	METALLIC = 0.25;
}
