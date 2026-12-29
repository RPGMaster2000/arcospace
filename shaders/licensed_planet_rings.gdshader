shader_type spatial;
render_mode cull_disabled, depth_draw_never, unshaded;
uniform sampler2D ring_image : source_color, filter_linear_mipmap, repeat_disable;
uniform float inner_radius = 31.0;
uniform float outer_radius = 44.0;
uniform vec3 stellar_position;
varying float radial;
void vertex() {
	radial = clamp((length(VERTEX.xz) - inner_radius) / max(outer_radius - inner_radius, 0.001), 0.0, 1.0);
}
void fragment() {
	vec4 band = texture(ring_image, vec2(radial, 0.5));
	vec3 sun = normalize((VIEW_MATRIX * vec4(stellar_position,1.0)).xyz - VERTEX);
	float light = 0.58 + 0.42 * abs(dot(normalize(NORMAL), sun));
	ALBEDO = band.rgb * light;
	ALPHA = band.a * 0.86;
}
