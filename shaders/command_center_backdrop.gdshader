shader_type canvas_item;
render_mode unshaded;

uniform sampler2D snapshot : filter_linear, repeat_disable;
uniform bool has_snapshot = false;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float edge = smoothstep(0.1, 1.3, length(centered * vec2(0.74, 0.9)));
	vec3 ink = mix(vec3(0.04, 0.10, 0.15), vec3(0.018, 0.04, 0.066), edge);
	vec3 backdrop = has_snapshot ? texture(snapshot, UV).rgb : vec3(0.021, 0.057, 0.081);
	COLOR = vec4(mix(backdrop, ink, mix(0.79, 0.93, edge)), 1.0);
}
