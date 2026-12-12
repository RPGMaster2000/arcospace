// QZForge, Projectile VFX 1.1.0 (CC0). Depth sampling removed for ARCOspace.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// Smooth head of a projectile, or a flash: a bright middle in a soft halo, with churning noise and an optional
// star of rays.

uniform sampler2D noise_tex : filter_linear, repeat_enable;
// Size of the solid middle, as a part of the quad.
uniform float core : hint_range(0.05, 0.8) = 0.3;
// How much noise churns the edge and throws wisps off it.
uniform float swirl : hint_range(0.0, 1.0) = 0.5;
uniform float spin = 1.5;
// Star of rays through the middle (a flash).
uniform float rays : hint_range(0.0, 1.0) = 0.0;
// 1 = dark middle inside a bright rim.
uniform float hollow : hint_range(0.0, 1.0) = 0.0;
uniform float gain : hint_range(0.0, 6.0) = 2.0;
uniform vec3 col_core : source_color = vec3(1.0, 0.97, 0.82);
uniform vec3 col_yellow : source_color = vec3(1.0, 0.86, 0.42);
uniform vec3 col_orange : source_color = vec3(1.0, 0.64, 0.14);
uniform vec3 col_red : source_color = vec3(0.82, 0.38, 0.08);
uniform vec3 col_deep : source_color = vec3(0.4, 0.15, 0.04);
uniform float fade = 1.0;
uniform float shot_seed = 0.0;

vec3 ramp(float t) {
    vec3 c = mix(col_core, col_yellow, smoothstep(0.0, 0.3, t));
    c = mix(c, col_orange, smoothstep(0.25, 0.55, t));
    c = mix(c, col_red, smoothstep(0.5, 0.8, t));
    return mix(c, col_deep, smoothstep(0.75, 1.0, t));
}

void vertex() {
    MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
            vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
            vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
            vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
            vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float d = length(p);
    float a = atan(p.y, p.x + 0.00001);
    float t = TIME * spin;
    float n = texture(noise_tex, vec2(a / TAU * 2.0 + d * 0.5 + t * 0.12 + shot_seed, d * 0.8 - t * 0.4)).r;
    float r = d + (n - 0.5) * swirl * 0.55;
    float body = 1.0 - smoothstep(core, core + 0.2, r);
    float halo = pow(max(1.0 - d, 0.0), 2.2) * 0.7;
    float wisps = swirl * smoothstep(0.52, 0.85, n) * (1.0 - smoothstep(core, 0.95, d));
    float star = rays * pow(abs(cos(a * 3.0 + shot_seed * 6.28)), 24.0) * (1.0 - smoothstep(0.1, 1.0, d));
    float dark = hollow * (1.0 - smoothstep(core * 0.45, core * 0.95, r));
    vec3 c = ramp(clamp(mix(r * 0.95, abs(r - core) * 1.6 + 0.15, hollow), 0.0, 1.0));
    ALBEDO = c * gain * (1.0 - dark);
    ALPHA = clamp(body + halo + wisps + star, 0.0, 1.0) * (1.0 - dark * 0.9) * (1.0 - smoothstep(0.85, 1.0, d)) * fade;
}
