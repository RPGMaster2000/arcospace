// Based on: https://www.reddit.com/r/godot/comments/gqhy3g/procedural_planet_generator_based_on_planetarium/
shader_type spatial;
render_mode cull_back;
#include "res://shaders/star_system_lighting.gdshaderinc"

uniform float emit : hint_range(0, 16) = 0.0;
uniform vec4 color_1 : source_color = vec4(0.17, 0.55, 1.0, 1.0);
uniform float color_1_treshold : hint_range(0, 1) = 0.54;
uniform float color_1_roughness : hint_range(0, 1) = 0.1;
uniform bool color_1_emit = false;
uniform vec4 color_2 : source_color = vec4(1.0, 0.94, 0.76, 1.0);
uniform float color_2_treshold : hint_range(0, 1) = 0.56;
uniform vec4 color_3 : source_color = vec4(0.34, 0.74, 0.5, 1.0);
uniform float color_3_treshold : hint_range(0, 1) = 0.6;
uniform vec4 color_4 : source_color = vec4(0.27, 0.62, 0.42, 1.0);
uniform float color_4_treshold : hint_range(0, 1) = 0.7;
uniform vec4 color_5 : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float color_5_treshold : hint_range(0, 1) = 1.0;
uniform bool noise_gaseous = false;
uniform float noise_gaseous_speed : hint_range(0, 0.1) = 0.0025;
uniform vec3 noise_offset = vec3(0.0);
uniform float noise_scale : hint_range(1, 10) = 1.0;
uniform sampler2D noise : hint_default_black, repeat_enable;

varying vec3 triplanar_power_normal;
varying vec3 triplanar_pos;

const float triplanar_sharpness = 0.5;

vec2 rotate_position(vec2 position) {
	if (noise_gaseous) {
		position = fract(position + TIME * 2.5 * noise_gaseous_speed / 10.0);
	}
	return position;
}

vec4 triplanar_texture(sampler2D p_sampler, vec3 p_weights, vec3 p_triplanar_pos) {
	vec4 samp = vec4(0.0);
	samp += texture(p_sampler, rotate_position(p_triplanar_pos.xy)) * p_weights.z;
	samp += texture(p_sampler, rotate_position(p_triplanar_pos.xz)) * p_weights.y;
	samp += texture(p_sampler, rotate_position(p_triplanar_pos.zy * vec2(-1.0, 1.0))) * p_weights.x;
	return samp;
}

void vertex() {
	triplanar_power_normal = pow(abs(NORMAL), vec3(triplanar_sharpness));
	triplanar_power_normal /= dot(triplanar_power_normal, vec3(1.0));
	triplanar_pos = VERTEX * vec3(noise_scale, noise_scale, noise_scale);
	triplanar_pos *= vec3(1.0, -1.0, 1.0);
	triplanar_pos += noise_offset;
}

// Arcospace map calibration; defaults preserve the upstream material response.
uniform float minimum_roughness = 0.0;
uniform float specular_strength = 0.5;
uniform float rim_fill = 0.0;
uniform float surface_detail = 0.0;
uniform float palette_blend = 0.0;
// Starfront map lighting; other scenes keep the authored response.
uniform float starfront_crescent = 0.0;
uniform float starfront_fill_gain = 1.0;
uniform vec3 starfront_fill_tint = vec3(0.365, 0.615, 1.0);
void fragment() {
	vec3 triplanar_pos_clone = triplanar_pos;
	if (noise_gaseous) {
		triplanar_pos_clone = vec3(triplanar_pos.x * sin(0.1), triplanar_pos.y, triplanar_pos.z * sin(0.1));
	}
	vec4 color = triplanar_texture(noise, triplanar_power_normal, triplanar_pos_clone);
	float detail = 0.5;
	if (surface_detail > 0.0) {
		detail = triplanar_texture(noise, triplanar_power_normal, triplanar_pos_clone * 4.7 + vec3(0.37)).r;
	}
	float roughness = surface_detail > 0.0 ? 0.85 : 0.0;
	float d = max(max(color.r, color.g), color.b);
	if (d < color_1_treshold) {
		color = color_1;
		roughness = color_1_roughness;
		if (color_1_emit) {
			EMISSION = color_1.rgb;
		}
	}
	else if (d < color_2_treshold) {
		color = color_2;
	}
	else if (d < color_3_treshold) {
		color = color_3;
	}
	else if (d < color_4_treshold) {
		color = color_4;
	}
	else if (d < color_5_treshold) {
		color = color_5;
	}
	if (bool(emit)) {
		EMISSION = color.rgb * emit;
	}
	if (palette_blend > 0.0) {
		vec3 palette = mix(color_1.rgb, color_2.rgb, smoothstep(color_1_treshold - palette_blend, color_1_treshold + palette_blend, d));
		palette = mix(palette, color_3.rgb, smoothstep(color_2_treshold - palette_blend, color_2_treshold + palette_blend, d));
		palette = mix(palette, color_4.rgb, smoothstep(color_3_treshold - palette_blend, color_3_treshold + palette_blend, d));
		palette = mix(palette, color_5.rgb, smoothstep(color_4_treshold - palette_blend, color_4_treshold + palette_blend, d));
		color.rgb = palette;
	}
	ALBEDO = color.rgb * (1.0 + (detail - 0.5) * surface_detail);
	ROUGHNESS = max(roughness,minimum_roughness);
	SPECULAR = specular_strength;
	if (stellar_lighting_enabled) {
		vec2 response = stellar_response(NORMAL, VIEW, VERTEX, VIEW_MATRIX);
		ALBEDO *= stellar_surface_gain(response.x, float(noise_gaseous));
		AO = mix(stellar_dark_fill, 1.0, response.x);
		AO_LIGHT_AFFECT = 0.0;
		RIM = stellar_rim_intensity * response.y;
		RIM_TINT = 0.65;
		if (orbital_crescent) {
			// Lava and other emissive palettes remain identifiable but do not
			// lift the entire night hemisphere. Highlight the sunward limb.
			EMISSION *= mix(0.038, 0.28, response.x);
			EMISSION += color.rgb * (0.006 + 0.065 * response.x);
			EMISSION += mix(color.rgb, orbital_sun_tint, 0.72) * pow(response.y, 1.8) * 0.48;
		} else if (starfront_crescent > 0.0) {
			vec3 n = normalize(NORMAL);
			vec3 toward_star = normalize((VIEW_MATRIX * vec4(stellar_position, 1.0)).xyz - VERTEX);
			vec3 fill_dir = normalize(mat3(VIEW_MATRIX) * vec3(0.72, 0.60, -0.52));
			float facing = max(dot(n, normalize(VIEW)), 0.0);
			float day = smoothstep(-0.07, 0.63, dot(n, toward_star));
			float grazing = pow(1.0 - facing, 3.9);
			float blue_fill = smoothstep(-0.12, 0.86, dot(n, fill_dir));
			ALBEDO *= mix(0.48, 1.19, day);
			EMISSION *= mix(0.15, 0.67, day);
			vec3 cool_fill = (vec3(0.04, 0.09, 0.122) * starfront_fill_tint / vec3(1.04, 1.0, 1.0)) * blue_fill * mix(0.72, 0.16, day);
			vec3 cold_rim = (0.24 * starfront_fill_tint) * grazing * blue_fill;
			vec3 hot_rim = vec3(0.27, 0.15, 0.062) * grazing * day;
			vec3 bounce = color.rgb * (0.45 * starfront_fill_tint)
				* (0.32 + 0.68 * max(0.0, dot(n, fill_dir))) * (1.0 - day);
			EMISSION += ((cool_fill + cold_rim + bounce) * starfront_fill_gain + hot_rim) * starfront_crescent;
		}
	} else {
		EMISSION += vec3(0.06,0.11,0.17)*pow(1.0-max(dot(normalize(NORMAL),normalize(VIEW)),0.0),3.0)*rim_fill;
	}
	ALBEDO *= planet_exposure;
	EMISSION *= planet_exposure;
}
