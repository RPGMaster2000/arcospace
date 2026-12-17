shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 ring_color : source_color = vec4(1.0,0.41,0.47,1.0);
void fragment() {
 vec2 p = (UV - vec2(0.5))*2.0;
 float r = length(p);
 float angle = atan(p.y,p.x+0.000001);
 float d = abs(r-0.84);
 float aa = max(fwidth(r),0.001);
 float line = 1.0-smoothstep(aa*0.35,aa*1.35,d);
 float segment = 1.0-smoothstep(0.45,0.65,abs(sin(angle*2.0)));
 float bright = (1.0-smoothstep(aa*0.8,aa*2.0,d))*segment;
 float ticks = (1.0-smoothstep(aa,aa*2.0,min(abs(p.x),abs(p.y))))*smoothstep(0.87,0.89,r)*(1.0-smoothstep(0.94,0.96,r));
 ALBEDO = ring_color.rgb;
 ALPHA = clamp(line*0.35+bright*0.85+ticks*0.7,0.0,1.0)*ring_color.a;
}
