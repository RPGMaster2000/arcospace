shader_type canvas_item;
render_mode unshaded;

// Evaluated once into a small texture; the live Starfront renderer is parked.
// A circular aperture gives bright stars and suns a soft bokeh-like falloff.
void fragment() {
	vec2 tap = max(TEXTURE_PIXEL_SIZE * 11.0, vec2(0.018, 0.032));
	vec3 color = texture(TEXTURE, UV).rgb * 0.18;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 0.5235988;
		float radius = (i % 2 == 0) ? 1.0 : 0.48;
		vec2 offset = vec2(cos(angle), sin(angle)) * tap * radius;
		color += texture(TEXTURE, clamp(UV + offset, vec2(0.0), vec2(1.0))).rgb * (0.82 / 12.0);
	}
	COLOR = vec4(mix(color * 0.54, vec3(0.027, 0.053, 0.084), 0.22), 1.0);
}
