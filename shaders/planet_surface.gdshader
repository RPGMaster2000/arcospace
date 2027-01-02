shader_type spatial;
#include "res://shaders/star_system_lighting.gdshaderinc"
// Low-frequency bands and continents on an opaque, normally lit sphere.
uniform vec4 ocean_color : source_color = vec4(0.025, 0.07, 0.12, 1.0);
uniform vec4 land_color : source_color = vec4(0.10, 0.17, 0.20, 1.0);
uniform vec4 rim_color : source_color = vec4(0.10, 0.23, 0.32, 1.0);
uniform float surface_scale : hint_range(1.0, 20.0) = 7.0;
uniform float rim_intensity : hint_range(0.0, 0.3) = 0.09;
uniform float ambient_visibility : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float pattern = sin(UV.x * surface_scale * 6.28 + sin(UV.y * 23.0) * 2.0) * sin(UV.y * 31.0 + sin(UV.x * 17.0));
	ALBEDO = mix(ocean_color.rgb, land_color.rgb, smoothstep(-0.1, 0.6, pattern));
	AO = ambient_visibility;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (stellar_lighting_enabled) {
		vec2 response = stellar_response(NORMAL, VIEW, VERTEX, VIEW_MATRIX);
		ALBEDO *= stellar_surface_gain(response.x, 0.0);
		AO *= mix(stellar_dark_fill, 1.0, response.x);
		RIM = stellar_rim_intensity * response.y;
		RIM_TINT = 0.65;
		if (orbital_crescent) {
			EMISSION += mix(rim_color.rgb, orbital_sun_tint, 0.65) * pow(response.y, 1.8) * 0.48;
		}
	} else {
		EMISSION = rim_color.rgb * pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0) * rim_intensity;
	}
	ALBEDO *= planet_exposure;
	EMISSION *= planet_exposure;
}
