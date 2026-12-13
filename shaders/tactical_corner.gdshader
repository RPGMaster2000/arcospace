shader_type canvas_item;
render_mode unshaded;

uniform vec4 shade : source_color;
uniform bool mirrored = false;

void fragment() {
	float across = mirrored ? 1.0 - UV.x : UV.x;
	float down = UV.y;
	float coverage = (1.0 - smoothstep(0.50, 1.0, across))
		* (1.0 - smoothstep(0.38, 1.0, down));
	COLOR = vec4(shade.rgb, shade.a * coverage);
}
