shader_type spatial;
render_mode cull_back;
#include "res://shaders/star_system_lighting.gdshaderinc"

// The licensed equirectangular image replaces the expensive triplanar
// procedural palette, while retaining the authored world-relative lighting.
uniform sampler2D surface_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_emission : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform bool detail = false;
uniform bool has_normal = false;
uniform bool has_orm = false;
uniform bool has_emission = false;
uniform bool gas = false;
uniform float starfront_crescent = 0.0;
uniform float starfront_fill_gain = 1.0;
uniform float planet_bounce_gain = 1.0;
uniform vec3 starfront_fill_tint = vec3(0.365, 0.615, 1.0);
uniform vec3 atmosphere_tint : source_color = vec3(0.28, 0.55, 0.95);

void fragment() {
	vec3 color = texture(surface_color, UV).rgb;
	float gray = dot(color, vec3(0.2126, 0.7152, 0.0722));
	vec3 pigment = max(mix(vec3(gray), color, 1.055), vec3(0.0));
	ALBEDO = pigment;
	AO = 1.0;
	EMISSION = vec3(0.0);
	ROUGHNESS = gas ? 0.83 : 0.72;
	SPECULAR = gas ? 0.17 : 0.27;
	if (detail && has_normal) {
		NORMAL_MAP = texture(surface_normal, UV).rgb;
		NORMAL_MAP_DEPTH = gas ? 0.10 : 0.34;
	}
	if (detail && has_orm) {
		vec3 orm = texture(surface_orm, UV).rgb;
		ROUGHNESS = clamp(orm.g, gas ? 0.65 : 0.23, 0.94);
		AO = mix(0.72, 1.0, orm.r);
	}
	if (stellar_lighting_enabled) {
		vec3 n = normalize(NORMAL);
		vec3 toward_star = normalize((VIEW_MATRIX * vec4(stellar_position, 1.0)).xyz - VERTEX);
		float day = smoothstep(-0.09, 0.62, dot(n, toward_star));
		float edge = pow(1.0 - max(dot(n, normalize(VIEW)), 0.0), 3.8);
		vec3 fill_dir = normalize(mat3(VIEW_MATRIX) * vec3(0.72,0.60,-0.52));
		float fill = smoothstep(-0.12,0.86,dot(n,fill_dir));
		vec2 response = stellar_response(NORMAL, VIEW, VERTEX, VIEW_MATRIX);
		ALBEDO *= stellar_surface_gain(response.x, float(gas));
		AO *= mix(stellar_dark_fill, 1.0, response.x);
		AO_LIGHT_AFFECT = 0.0;
		RIM = stellar_rim_intensity * response.y;
		RIM_TINT = 0.65;
		if (orbital_crescent) {
			// Detailed owner skins can have extensive emission maps (e.g.
			// city/colony worlds). Keep their identity but not a luminous disk.
			EMISSION += pigment * (0.008 + 0.075 * response.x);
			EMISSION += mix(atmosphere_tint, orbital_sun_tint, 0.52)
				* edge * (0.012 + 0.53 * response.x);
			if (has_emission) {
				EMISSION += texture(surface_emission, UV).rgb * mix(0.045, 0.012, response.x);
			}
		} else {
			float stylized = detail ? 0.55 : starfront_crescent;
			ALBEDO *= mix(1.0, mix(0.56, 1.15, day), stylized);
			vec3 bounce = pigment * (0.32 * starfront_fill_tint) * (0.30 + 0.70 * fill) * (1.0 - day);
			vec3 limb = atmosphere_tint * edge * (0.05 + 0.16 * day);
			EMISSION += (bounce * planet_bounce_gain + limb) * (detail ? 0.8 : starfront_fill_gain * stylized);
			if (has_emission) {
				EMISSION += texture(surface_emission, UV).rgb * mix(0.85, 0.13, day);
			}
		}
	}
	ALBEDO *= planet_exposure;
	EMISSION *= planet_exposure;
}
