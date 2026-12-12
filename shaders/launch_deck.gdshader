shader_type spatial;
render_mode diffuse_burley;
varying vec3 world_position;
uniform bool service_lanes = false;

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
	if (service_lanes) {
		float bay_x = abs(mod(deck.x + 5.8, 11.6) - 5.8);
		float lane = 1.0 - smoothstep(0.060, 0.085, abs(bay_x - 4.71));
		float gates = smoothstep(0.45, 0.56, fract((deck.y + 6.2) * 0.54));
		lane *= gates * (1.0 - smoothstep(5.5, 6.0, abs(deck.y + 1.0)));
		float pool = exp(-dot(vec2((bay_x - 4.0) * 0.75, (deck.y + 2.0) * 0.35),
			vec2((bay_x - 4.0) * 0.75, (deck.y + 2.0) * 0.35)));
		ALBEDO = mix(ALBEDO, vec3(0.28, 0.17, 0.072), lane * 0.87);
		EMISSION = vec3(0.060, 0.030, 0.012) * pool * seam;
		ROUGHNESS -= 0.20 * pool;
	}
}
