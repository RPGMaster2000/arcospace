shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// QZForge Character FX v1.1.0 flat ring, adapted to tween-driven age; CC0 owner-confirmed.
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float r_start : hint_range(0.0, 1.0) = 0.15;
uniform float r_end : hint_range(0.0, 1.0) = 1.0;
uniform vec3 col_core : source_color = vec3(0.92, 0.99, 1.0);
uniform vec3 col_yellow : source_color = vec3(0.62, 0.9, 1.0);
uniform vec3 col_orange : source_color = vec3(0.3, 0.65, 0.95);
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    float lc = clamp(age, 0.0, 1.0);
    float e = 1.0 - pow(1.0 - lc, 2.5);
    float R = mix(r_start, r_end, e) * 0.9;
    float wd = mix(0.075, 0.025, e);
    float d = length(p) - R;
    float ring = exp(-d * d / (wd * wd)) + 0.25 * exp(-abs(d) / (wd * 4.0));
    float inner = 0.18 * (1.0 - smoothstep(0.0, R, length(p))) * (1.0 - e);
    vec3 c = mix(col_core, col_orange, smoothstep(0.0, 0.8, lc));
    ALBEDO = mix(c, col_yellow, 0.3) * 1.8;
    ALPHA = clamp(ring + inner, 0.0, 1.0) * (1.0 - smoothstep(0.2, 1.0, lc)) * (1.0 - smoothstep(0.8, 1.0, length(p)));
}
