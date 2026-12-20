shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform sampler2D energy_texture : source_color, repeat_enable;
uniform float reveal = 0.0;
uniform float consumed = 0.0;
uniform float motion = 1.0;

void fragment() {
	float edge = abs(UV.y * 2.0 - 1.0);
	float core = pow(1.0 - edge, 4.0);
	float glow = pow(1.0 - edge, 2.2);
	float energy = texture(energy_texture, vec2(fract(UV.x * 0.70 - TIME * motion * 0.7), UV.y)).a;
	float front = 1.0 - smoothstep(reveal, reveal + 0.18, UV.x);
	float tail = smoothstep(consumed - 0.12, consumed + 0.05, UV.x);
	ALBEDO = vec3(0.10, 0.78, 1.0);
	float accent = smoothstep(0.35, 0.8, energy) * glow;
	ALPHA = front * tail * clamp(core * 0.95 + glow * 0.42 + accent * 0.7, 0.0, 1.0);
}
