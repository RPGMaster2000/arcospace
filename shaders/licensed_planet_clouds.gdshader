shader_type spatial;
render_mode cull_back, depth_draw_never;
#include "res://shaders/star_system_lighting.gdshaderinc"

uniform sampler2D cloud_image : source_color, filter_linear_mipmap, repeat_enable;
uniform bool detail = false;

void fragment() {
	vec4 cloud = texture(cloud_image, UV);
	ALBEDO = cloud.rgb * 0.95;
	ROUGHNESS = 0.92;
	SPECULAR = 0.12;
	if (stellar_lighting_enabled) {
		vec2 response = stellar_response(NORMAL, VIEW, VERTEX, VIEW_MATRIX);
		ALBEDO *= stellar_surface_gain(response.x, 1.0);
		AO = mix(stellar_dark_fill, 1.0, response.x);
		AO_LIGHT_AFFECT = 0.0;
		EMISSION = orbital_crescent ? cloud.rgb * 0.018 * response.x : cloud.rgb * (detail ? 0.045 : 0.025) * (1.0 - response.x);
	}
	ALPHA = cloud.a * (detail ? 0.83 : 0.78);
	ALBEDO *= planet_exposure;
}
