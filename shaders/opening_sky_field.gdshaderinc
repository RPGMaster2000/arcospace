uniform vec4 navy : source_color = vec4(0.009, 0.018, 0.046, 1.0);
uniform vec4 nebula : source_color = vec4(0.10, 0.17, 0.34, 1.0);
uniform vec4 sunlight : source_color = vec4(0.72, 0.85, 1.0, 1.0);
uniform vec4 starlight : source_color = vec4(0.63, 0.75, 0.95, 1.0);

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.13787));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float nebula_noise(vec2 position) {
	vec2 cell = floor(position);
	vec2 blend = fract(position);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(hash(cell), hash(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + 1.0), blend.x), blend.y);
}

vec3 opening_sky_color(vec3 at, vec2 screen_uv) {
	vec2 uv = vec2(atan(at.x, -at.z), asin(clamp(at.y, -1.0, 1.0)));
	vec2 field = uv * 3.3 + vec2(33.0, 17.0);
	float wisps = nebula_noise(field) * 0.64 + nebula_noise(field * 2.6) * 0.36;
	vec2 grid = uv * 94.0;
	vec2 tile = floor(grid);
	float seed = hash(tile);
	vec2 jitter = vec2(seed, hash(tile + 5.2)) * 0.56 + 0.22;
	float kind = hash(tile + vec2(3.9, 7.8));
	float size = mix(0.100, 0.230, pow(kind, 2.5));
	float star = (1.0 - smoothstep(size * 0.37, size, length(fract(grid) - jitter))) * step(0.89, seed);
	float angle = distance(at, normalize(vec3(34.0, 6.8, -93.0)));
	float sun_haze = exp(-angle * 23.0) * 0.13;
	float sun_core = 1.0 - smoothstep(0.013, 0.0155, angle);
	vec3 sky_color = navy.rgb + nebula.rgb * pow(wisps, 2.0) * 0.62 + starlight.rgb * star * (0.11 + 0.42 * pow(kind, 2.5));
	sky_color += sunlight.rgb * (sun_haze + sun_core * 0.84) + vec3(sun_core * 0.18);
	// Sub-LSB dither is limited to this dark sky and never affects interface text.
	float dither = (hash(floor(screen_uv * vec2(2191.0, 1207.0))) - 0.5) * 0.00038;
	return max(sky_color + dither, vec3(0.0));
}
