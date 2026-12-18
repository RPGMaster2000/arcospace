shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;
// Writes ALPHA so ground marks do not paint over it.

uniform sampler2D noise_tex : filter_linear, repeat_enable;

uniform int mode : hint_range(1, 2) = 2;
uniform float height = 1.0;
// 1 = the piece tumbles, 0 = it keeps its orientation (a splinter aimed along its flight)
uniform float tumble : hint_range(0.0, 1.0) = 1.0;
// How fast the piece turns over its life, in radians.
uniform float spin = 6.0;
// 1 = the piece shrinks in the last part of its life, 0 = it keeps its size.
uniform float shrink : hint_range(0.0, 1.0) = 1.0;

uniform vec3 col_core : source_color = vec3(0.96, 0.92, 0.84);
uniform vec3 col_yellow : source_color = vec3(0.84, 0.74, 0.6);
uniform vec3 col_orange : source_color = vec3(0.68, 0.56, 0.42);
uniform vec3 col_red : source_color = vec3(0.5, 0.4, 0.3);
uniform vec3 col_deep : source_color = vec3(0.26, 0.2, 0.15);

mat2 rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(vec2(c, s), vec2(-s, c));
}

void vertex() {
    float life = clamp(COLOR.r, 0.0, 1.0);
    float seed = fract(texelFetch(noise_tex, ivec2(INSTANCE_ID & 127, (INSTANCE_ID >> 7) & 127), 0).g);
    float seed2 = fract(seed * 7.31);
    vec3 v = VERTEX;
    if (mode == 1) {
        float t = VERTEX.y / height + 0.5;  // 0 = bottom, 1 = top of the mesh
        v.xz *= 1.0 - abs(2.0 * t - 1.0);
    } else {
        // a different lump on every vertex (the same position always gets the same lump, so the seams stay closed)
        ivec2 ip = ivec2(int(floor(VERTEX.x * 97.0 + VERTEX.y * 57.0)) & 127, int(floor(VERTEX.z * 89.0 + VERTEX.y * 41.0)) & 127);
        v *= 0.7 + 0.6 * texelFetch(noise_tex, ip, 0).g;
    }
    v *= 1.0 - 0.5 * shrink * smoothstep(0.6, 1.0, life);
    v.xz = rot2(seed * 6.2832 + tumble * life * spin * (seed2 - 0.5) * 2.0) * v.xz;
    v.yz = rot2(tumble * (seed2 * 6.2832 + life * spin * (seed - 0.5) * 2.0)) * v.yz;
    VERTEX = v;
}

void fragment() {
    vec3 nv = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));  // the flat face normal, in view space
    if (dot(nv, VIEW) < 0.0) {
        nv = -nv;
    }
    vec3 nw = normalize((INV_VIEW_MATRIX * vec4(nv, 0.0)).xyz);
    float l = dot(nw, normalize(vec3(-0.45, 0.75, 0.5))) * 0.5 + 0.5;
    vec3 c = mix(col_deep, col_red, smoothstep(0.05, 0.35, l));
    c = mix(c, col_orange, smoothstep(0.3, 0.65, l));
    ALBEDO = mix(c, col_yellow, smoothstep(0.6, 0.95, l));
    ALPHA = 1.0;
}
