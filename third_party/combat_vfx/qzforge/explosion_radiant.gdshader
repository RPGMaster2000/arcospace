// Adapted for ARCOspace from QZForge (CC0). See STAGE10B.md.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec3 col_core : source_color = vec3(1.0, 0.98, 0.85);
uniform vec3 col_yellow : source_color = vec3(1.0, 0.88, 0.35);
uniform vec3 col_orange : source_color = vec3(1.0, 0.55, 0.15);
uniform vec3 col_red : source_color = vec3(0.78, 0.20, 0.12);
uniform vec3 col_deep : source_color = vec3(0.28, 0.10, 0.10);
// Puff, spike, ember, streak, flash.
uniform int profile = 0;
uniform float power = 2.0;
uniform float stretch = 0.0;
uniform int rays = 8;
uniform float sharpness = 5.0;
uniform float body = 0.28;
uniform float halo = 0.0;
uniform float spin = 0.0;
uniform float shot_seed = 0.5;

uniform float age : hint_range(0.0, 1.0) = 0.0;
varying flat float seed;
varying vec2 along_screen;
varying float foreshorten;

void vertex() {
    seed = fract(shot_seed + float(INSTANCE_ID) * 0.618034);
    vec3 axis = normalize(MODEL_MATRIX[1].xyz);
    vec3 axis_view = mat3(VIEW_MATRIX) * axis;
    foreshorten = length(axis_view.xy);
    along_screen = foreshorten > 0.001 ? axis_view.xy / foreshorten : vec2(0.0, 1.0);
    vec3 across = INV_VIEW_MATRIX[0].xyz;
    vec3 up = INV_VIEW_MATRIX[1].xyz;
    vec3 normal = INV_VIEW_MATRIX[2].xyz;
    if (profile == 1) {
        vec3 cross_axis = cross(axis, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
        across = dot(cross_axis, cross_axis) > 0.00001 ? normalize(cross_axis) : across;
        up = axis;
        normal = cross(across, up);
    }
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
        vec4(across * length(MODEL_MATRIX[0].xyz), 0.0),
        vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
        vec4(normal * length(MODEL_MATRIX[2].xyz), 0.0),
        MODEL_MATRIX[3]);
}

void fragment() {
    vec2 uv = UV * 2.0 - 1.0;
    float r = length(uv);
    float alpha;
    float heat;
    if (profile == 2 || profile == 3) {
        vec2 p = vec2(uv.x, -uv.y) * 0.5;
        float t = dot(p, along_screen);
        float crosswise = dot(p, vec2(-along_screen.y, along_screen.x));
        float reach = stretch * foreshorten * (1.0 - age * 0.69);
        float tail = clamp(-t / max(reach, 0.001), 0.0, 1.0);
        float d = length(vec2(crosswise, t + clamp(-t, 0.0, reach)));
        float width = mix(0.022, 0.052, seed) * (1.0 - 0.37 * age);
        float core = 1.0 - smoothstep(width, width + max(0.003, fwidth(d) * 0.66), d);
        float glow = exp(-d * d / max(width * width * 5.0, 0.0001)) * 0.28;
        alpha = min(core + glow, 1.0) * mix(1.0, 0.17, tail) * (1.0 - smoothstep(0.33, 1.0, age));
        heat = 1.0 - clamp(age * 0.72 + tail * 0.47, 0.0, 1.0);
    } else if (profile == 1) {
        float t = 1.0 - UV.y;
        float n = texture(turbulence, vec2(uv.x * 0.48 + seed, t * 0.94 - age * 0.63)).r;
        float reach = mix(0.48, 1.0, smoothstep(0.0, 0.22, age));
        float width = 0.08 + pow(1.0 - t, 0.73) * (0.53 + n * 0.29);
        float d = abs(uv.x - (n - 0.5) * t * 0.6) / width;
        alpha = (1.0 - smoothstep(0.48, 1.13, d)) * smoothstep(0.0, 0.065, t)
            * (1.0 - smoothstep(reach * 0.58, reach, t)) * (1.0 - smoothstep(0.22, 1.0, age));
        heat = clamp(1.21 - d * 0.65 - t * 0.51 - age * 0.56, 0.0, 1.0);
    } else if (profile == 4) {
        float angle = atan(uv.y, uv.x + 0.00001) + seed * TAU + spin * age * 3.0;
        float lobes = pow(0.5 + 0.5 * cos(float(rays) * angle), max(1.0, sharpness * 0.65));
        float radius = mix(0.46, 0.95, smoothstep(0.0, 0.23, age)) * (1.0 - age * 0.32);
        float d = r / (radius * mix(body, 0.96, lobes));
        float rim_distance = (r - mix(0.24, 0.87, age)) * 22.0;
        float rim = exp(-rim_distance * rim_distance) * halo * 0.38;
        float veil = exp(-r * r * 7.0) * 0.21;
        alpha = min(1.0, (1.0 - smoothstep(0.53, 1.02, d)) + rim + veil)
            * (1.0 - smoothstep(0.06, 1.0, age)) * (1.0 - smoothstep(0.82, 1.0, r));
        heat = clamp(1.17 - d * 0.58 - age * 0.50, 0.0, 1.0);
    } else {
        vec2 drift = vec2(seed * 5.25, seed * 2.6 - age * 0.34);
        float coarse = texture(turbulence, uv * 0.40 + drift).r;
        float fine = texture(turbulence, uv * 1.64 - drift * 0.53).r;
        float breakup = (coarse * 0.71 + fine * 0.29 - 0.45) * 0.93;
        float radius = mix(0.70, 0.25, age) + breakup;
        float d = r / max(radius, 0.075);
        alpha = (1.0 - smoothstep(0.49, 1.13, d)) * (1.0 - smoothstep(0.25, 1.0, age))
            * (1.0 - smoothstep(0.81, 1.0, r));
        heat = clamp(1.16 - d * 0.68 - age * 0.83 + breakup * 0.46, 0.0, 1.0);
    }

    vec3 color = mix(col_deep, col_red, smoothstep(0.02, 0.34, heat));
    color = mix(color, col_orange, smoothstep(0.20, 0.57, heat));
    color = mix(color, col_yellow, smoothstep(0.46, 0.80, heat));
    color = mix(color, col_core, smoothstep(0.70, 1.0, heat));
    ALBEDO = color * power * (0.46 + 0.88 * heat);
    ALPHA = alpha * smoothstep(0.04, 0.30, -VERTEX.z);
}
