shader_type canvas_item;
render_mode unshaded;

// Evaluated once into a small texture; the live Starfront renderer is parked.
void fragment() {
	vec2 tap = TEXTURE_PIXEL_SIZE * 5.0;
	vec3 color = texture(TEXTURE, UV).rgb * 0.32;
	color += texture(TEXTURE, UV + vec2(tap.x, 0.0)).rgb * 0.17;
	color += texture(TEXTURE, UV - vec2(tap.x, 0.0)).rgb * 0.17;
	color += texture(TEXTURE, UV + vec2(0.0, tap.y)).rgb * 0.17;
	color += texture(TEXTURE, UV - vec2(0.0, tap.y)).rgb * 0.17;
	COLOR = vec4(mix(color * 0.40, vec3(0.027, 0.053, 0.084), 0.24), 1.0);
}
