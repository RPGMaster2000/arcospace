shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec3 light_direction = vec3(0.52, 0.52, 0.65);
uniform vec4 sea : source_color = vec4(0.085, 0.17, 0.24, 1.0);
uniform vec4 land : source_color = vec4(0.20, 0.24, 0.23, 1.0);
uniform vec4 cloud : source_color = vec4(0.68, 0.76, 0.80, 1.0);
uniform vec4 air : source_color = vec4(0.37, 0.66, 0.85, 1.0);
varying vec3 local_position;

void vertex() {
	local_position = normalize(VERTEX);
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.13, 0.23, 0.37));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 p = normalize(local_position);
	vec3 light = normalize(mat3(VIEW_MATRIX) * light_direction);
	float facing = max(dot(NORMAL, VIEW), 0.0);
	float day = smoothstep(-0.18, 0.76, dot(NORMAL, light));
	float edge = pow(1.0 - facing, 3.6);
	vec3 drift = vec3(TIME * 0.009, 0.0, 0.0);
	float terrain = noise(p * 4.0) * 0.58 + noise(p * 11.0) * 0.29 + noise(p * 32.0) * 0.13;
	vec3 ground = mix(sea.rgb, land.rgb, smoothstep(0.43, 0.60, terrain));
	float fine = noise(p * 49.0);
	ground *= 0.83 + 0.24 * fine;
	float swirls = noise(p * vec3(9.0, 19.0, 9.0) + drift + vec3(terrain * 2.1));
	float vapor = smoothstep(0.45, 0.77, swirls * 0.60 + noise(p * 41.0 - drift) * 0.30 + noise(p * 98.0 + drift) * 0.10);
	vec3 daylight = mix(ground, cloud.rgb * 0.66, vapor * 0.78);
	ALBEDO = daylight * (0.061 + day * 0.92) + air.rgb * edge * (0.065 + day * 0.79);
}
