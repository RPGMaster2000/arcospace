// Adapted for ARCOspace from QZForge (CC0). See STAGE10B.md.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
// Smooth trail ribbon.

uniform sampler2D noise_tex : filter_linear, repeat_enable;
// How much noise eats the ribbon away as it ages.
uniform float erosion : hint_range(0.0, 1.0) = 0.6;
// How much the ribbon narrows towards its end.
uniform float taper : hint_range(0.0, 1.0) = 0.85;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
// Where on the color ramp the newest part starts (0 = the pale core).
uniform float tint : hint_range(0.0, 1.0) = 0.0;
uniform float gain : hint_range(0.0, 6.0) = 1.8;
uniform vec3 col_core : source_color = vec3(1.0, 0.97, 0.82);
uniform vec3 col_yellow : source_color = vec3(1.0, 0.86, 0.42);
uniform vec3 col_orange : source_color = vec3(1.0, 0.64, 0.14);
uniform vec3 col_red : source_color = vec3(0.82, 0.38, 0.08);
uniform vec3 col_deep : source_color = vec3(0.4, 0.15, 0.04);
varying float axial_age;

void vertex() {
    axial_age = clamp(0.5 - VERTEX.y, 0.0, 1.0);
    VERTEX.xz *= 1.0 - axial_age * taper;
}

vec3 ramp(float t) {
    vec3 c = mix(col_core, col_yellow, smoothstep(0.0, 0.3, t));
    c = mix(c, col_orange, smoothstep(0.25, 0.55, t));
    c = mix(c, col_red, smoothstep(0.5, 0.8, t));
    return mix(c, col_deep, smoothstep(0.75, 1.0, t));
}

void fragment() {
    float age = axial_age;
    float x = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
    float n = texture(noise_tex, vec2(age * 0.75 - TIME * 0.8, UV.x * 0.5)).r;
    float cut = age * erosion;
    float eaten = smoothstep(cut - 0.15, cut + 0.15, n + (1.0 - x) * 0.25);
    float a = (1.0 - smoothstep(0.20, 1.0, x)) * pow(1.0 - age, 2.0) * mix(1.0, eaten, clamp(age * 3.0, 0.0, 1.0));
    a *= smoothstep(0.0, 0.13, age);
    ALBEDO = ramp(clamp(tint + age * 0.75 + x * 0.3, 0.0, 1.0)) * gain;
    ALPHA = a * opacity;
}
