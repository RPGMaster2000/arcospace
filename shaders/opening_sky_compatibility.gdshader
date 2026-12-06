shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/opening_sky_field.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy, CLIP_SPACE_FAR + 0.00001, 1.0);
}

void fragment() {
	vec4 ray = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 direction = normalize(mat3(INV_VIEW_MATRIX) * ray.xyz);
	ALBEDO = opening_sky_color(direction, SCREEN_UV);
}
