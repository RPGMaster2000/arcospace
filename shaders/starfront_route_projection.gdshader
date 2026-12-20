shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform float reveal = 0.0;
uniform float consumed = 0.0;
uniform float motion = 1.0;

void fragment() {
	float edge = abs(UV.y * 2.0 - 1.0);
	float core = pow(1.0 - edge, 4.0);
	float glow = pow(1.0 - edge, 2.2);
	float wave = 0.5 + 0.5 * cos(UV.x * 1.2 - TIME * 2.4);
	float pulse = pow(wave, 3.0) * motion;
	float front = 1.0 - smoothstep(reveal, reveal + 0.18, UV.x);
	float tail = smoothstep(consumed - 0.12, consumed + 0.05, UV.x);
	ALBEDO = vec3(0.10, 0.78, 1.0);
	ALPHA = front * tail * clamp(core * 0.38 + glow * (0.12 + pulse * 0.24), 0.0, 1.0);
}
