shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scripts/prototypes/planetary_cutaway.gdshaderinc"

uniform sampler2D original_albedo : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_color : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color=vec4(0.52,0.57,0.59,1.0);
uniform float weather=0.28;
uniform float metal=0.34;
uniform float rough=0.77;
uniform float detail_scale=0.56;
uniform float concrete=0.0;
uniform vec4 foundation_side : source_color=vec4(0.5,0.5,0.5,1.0);
uniform float foundation_blend=0.0;
uniform float foundation_edge_blend=0.0;
uniform vec2 foundation_half_extent=vec2(1.0);
uniform sampler2D foundation_ground : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 foundation_ground_tint=vec3(1.0);
uniform float foundation_ground_scale=0.21;
varying vec3 world_pos;
varying vec3 world_n;
varying vec3 local_pos;

void vertex() {
	local_pos=VERTEX;
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 n=normalize(world_n);
	vec3 w=pow(abs(n),vec3(5.0));
	w/=max(w.x+w.y+w.z,0.0001);
	// Preserve the original atlas; project the existing CC0 PBR steel or stone
	// details in world space so different prefab scales get consistent wear.
	vec3 base=mix(base_color.rgb,foundation_side.rgb,foundation_blend*(1.0-smoothstep(0.0,0.75,n.y)));
	vec3 atlas=texture(original_albedo,UV).rgb*base;
	vec3 p=world_pos*detail_scale;
	vec3 d=texture(detail_color,p.zy).rgb*w.x
		+texture(detail_color,p.xz).rgb*w.y
		+texture(detail_color,p.xy).rgb*w.z;
	vec3 orm=texture(detail_orm,p.zy).rgb*w.x
		+texture(detail_orm,p.xz).rgb*w.y
		+texture(detail_orm,p.xy).rgb*w.z;
	vec2 nx=texture(detail_normal,p.zy).rg*2.0-1.0;
	vec2 ny=texture(detail_normal,p.xz).rg*2.0-1.0;
	vec2 nz=texture(detail_normal,p.xy).rg*2.0-1.0;
	vec3 bump=vec3(0,nx.y,nx.x)*w.x+vec3(ny.x,0,ny.y)*w.y+vec3(nz.x,nz.y,0)*w.z;
	bump-=n*dot(n,bump);
	float exposure=dot(d,vec3(0.2126,0.7152,0.0722));
	float wear=mix(0.88,1.12,clamp(exposure*2.0,0.0,1.0));
	float streak=0.96+0.04*sin(world_pos.x*0.49+world_pos.z*0.73);
	ALBEDO=atlas*mix(vec3(1.0),d*0.72+vec3(0.45),weather)*wear*streak;
	if (foundation_edge_blend > 0.0 && n.y > 0.75) {
		float edge=min(foundation_half_extent.x-abs(local_pos.x),foundation_half_extent.y-abs(local_pos.z));
		float breakup=0.08*sin(world_pos.x*1.7+world_pos.z*1.3);
		float blend=(1.0-smoothstep(0.0,0.9,edge+breakup))*foundation_edge_blend;
		vec3 soil=texture(foundation_ground,world_pos.xz*foundation_ground_scale).rgb*foundation_ground_tint;
		ALBEDO=mix(ALBEDO,soil,blend);
	}
	NORMAL=normalize((VIEW_MATRIX*vec4(normalize(n+bump*mix(0.22,0.37,concrete)),0.0)).xyz);
	ROUGHNESS=mix(clamp(rough*0.75+orm.g*0.25,0.52,0.94),0.94,concrete);
	METALLIC=mix(clamp(metal*0.85+orm.b*0.15,0.0,0.55),0.0,concrete);
	// Existing authored AO channel plus a subtle bottom/side grounding
	// gradient on the static panel. No extra texture, passes or geometry.
	float lower=1.0-smoothstep(-0.45,0.32,local_pos.y);
	float facing=1.0-clamp(n.y,0.0,1.0);
	float contact=lower*facing;
	ALBEDO*=1.0-0.13*contact;
	AO=clamp(mix(1.0,orm.r,0.60*(1.0-concrete))*(1.0-0.23*contact),0.55,1.0);
	AO_LIGHT_AFFECT=0.24;
	SPECULAR=mix(0.39,0.19,concrete);
	if (planetary_cutaway_discard(world_pos, FRAGCOORD.xy)) { discard; }
}
