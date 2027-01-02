// Opt-in map calibration. Defaults leave all other scenes/material users intact.
uniform bool stellar_lighting_enabled = false;
uniform vec3 stellar_position = vec3(0.0);
uniform float stellar_dark_fill = 0.72;
uniform float stellar_contrast = 1.18;
uniform float stellar_rim_intensity = 0.12;
// Independent planet-only exposure, opt-in by the modern Starfront map.
uniform float planet_exposure = 1.0;
// Only orbital battle instances opt in. Normal chart, dossier and other
// scenes retain their authored day/night treatment.
uniform bool orbital_crescent = false;
uniform vec3 orbital_sun_tint : source_color = vec3(1.0, 0.89, 0.75);
// Fragment NORMAL, VIEW and VERTEX are in view space. Move only the star into
// that space: rotating a body or panning the camera cannot rotate its daylight.
vec2 stellar_response(vec3 normal, vec3 view, vec3 vertex, mat4 view_matrix) {
	vec3 star = (view_matrix * vec4(stellar_position, 1.0)).xyz;
	vec3 direction = normalize(star - vertex);
	float elevation = dot(normalize(normal), direction);
	float sunward = orbital_crescent
		? smoothstep(-0.015, 0.26, elevation)
		: smoothstep(-0.12, 0.35, elevation);
	float edge = pow(1.0 - max(dot(normalize(normal), normalize(view)), 0.0), 2.0);
	return vec2(sunward, edge * sunward);
}

// Preserve hue/texture variation. The existing point light still determines
// irradiance; this modest response lift is restricted to sun-facing surfaces.
float stellar_surface_gain(float sunward, float softness) {
	if (orbital_crescent) {
		// Native fill/reflections must not illuminate the back of a planet
		// like a nearby ship. The key light still provides the direct irradiance.
		return mix(0.045, mix(1.22, 1.13, softness), sunward);
	}
	return mix(1.0 / stellar_contrast, mix(1.10, 1.06, softness), sunward);
}
