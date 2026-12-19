shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float softness : hint_range(0.0, 1.0) = 0.0;
uniform bool sweep = false;
uniform bool returning = false;
uniform float direction = 1.0;

void fragment() {
	vec3 frame = vec3(0.035, 0.080, 0.11);
	if (!returning) {
		frame = texture(TEXTURE, UV).rgb;
		if (softness > 0.0) {
			vec2 tap = TEXTURE_PIXEL_SIZE * 3.0;
			vec3 neighbors = texture(TEXTURE, UV + vec2(tap.x, tap.y)).rgb
				+ texture(TEXTURE, UV - vec2(tap.x, tap.y)).rgb;
			frame = mix(frame, neighbors * 0.5, softness * 0.72) * (1.0 - softness * 0.20);
		}
	}
	float alpha = 1.0 - progress;
	if (sweep) {
		float x = direction > 0.0 ? UV.x : 1.0 - UV.x;
		float coordinate = 0.8 * x + 0.2 * (1.0 - UV.y);
		float edge = mix(-0.15, 1.15, progress);
		alpha = smoothstep(edge - 0.06, edge + 0.06, coordinate);
		float rim = 1.0 - smoothstep(0.0, 0.025, abs(coordinate - edge));
		vec3 light = returning ? vec3(0.21, 0.46, 0.56) : vec3(0.97, 0.64, 0.32);
		frame = mix(frame, light, rim * (returning ? 0.27 : 0.77));
		alpha = max(alpha, rim * (returning ? 0.32 : 0.70));
	}
	COLOR = vec4(frame, alpha * (returning ? 0.30 : 1.0));
}
