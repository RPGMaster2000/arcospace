shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D source_texture : source_color, hint_default_white;
uniform bool use_texture = false;
// Opt-in map accent: sample a localized angular window of an existing panorama.
// Defaults preserve every existing layer and encounter material.
uniform bool panorama_patch = false;
// 0: existing art, 1: raw PNG alpha, 2: cloud silhouette from a CC0 tile.
uniform int cutout_mode = 0;
uniform float patch_extent = 0.48;
uniform float panorama_gain = 0.48;
// Optional map-only chroma grade. Zero preserves existing materials.
uniform float panorama_grade = 0.0;
// Starfront only: sculpt cloud islands without a new layer or draw pass.
uniform bool classic_space = false;
uniform bool galaxy = false;
// Optional map-only profiles: nebula, galaxy, dust lane, remnant, quasar.
uniform int phenomenon = 0;
uniform bool billboard = false;
// Enabled only for map sky decorations; encounter nebulae stay in world space.
uniform bool camera_relative = false;
uniform vec3 sky_direction = vec3(0.0,0.0,-1.0);
uniform vec3 reference_origin;
uniform float sky_parallax = 0.0;
uniform vec4 tint : source_color = vec4(0.3,0.4,0.7,1.0);
uniform float opacity = 0.2;
uniform float foreground_protection = 0.0;
uniform float rotation = 0.0;
uniform float variation = 0.0;
float hash2(vec2 p) {return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash2(i),hash2(i+vec2(1,0)),f.x),mix(hash2(i+vec2(0,1)),hash2(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
 if (camera_relative && !panorama_patch) {
  vec3 center = CAMERA_POSITION_WORLD+sky_direction*55.0-(CAMERA_POSITION_WORLD-reference_origin)*sky_parallax;
  MODELVIEW_MATRIX = VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],vec4(center,1.0));
 } else if (billboard) MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
 if (panorama_patch) MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0,0.0,0.0,0.0),vec4(0.0,1.0,0.0,0.0),vec4(0.0,0.0,1.0,0.0),vec4(CAMERA_POSITION_WORLD,1.0));
 POSITION = PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.0);
 if (camera_relative) {
  // A small opt-in far-plane inset avoids precision loss on transparent
  // angular caps. World geometry still occludes them with normal depth tests.
  POSITION.z = (CLIP_SPACE_FAR + (panorama_patch ? 0.00001 : 0.0))*POSITION.w;
 }
}
uniform float poi_contrast = 0.0;
vec3 poi_grade(vec3 rgb) {
	float peak = max(rgb.r, max(rgb.g, rgb.b));
	float gain = mix(0.86, 1.22, smoothstep(0.28, 0.80, peak));
	return rgb * mix(1.0, gain, poi_contrast);
}

void fragment() {
 vec2 p = UV - 0.5;
 p = mat2(vec2(cos(rotation),-sin(rotation)),vec2(sin(rotation),cos(rotation))) * p;
 float edge = 1.0-smoothstep(0.25,0.5,length(p));
 float cloud = noise(p*5.0+variation)*0.6+noise(p*11.0+variation)*0.3+noise(p*23.0+variation)*0.1;
 float r = length(p*vec2(1.0,2.2));
 float arms = 0.55+0.45*sin(atan(p.y*2.2,p.x)*2.0-r*25.0);
 float alpha = galaxy ? (exp(-r*11.0)*0.7+exp(-r*7.0)*arms*0.5) : cloud*edge;
 if (classic_space && phenomenon == 0 && !galaxy && !use_texture) {
  alpha = smoothstep(0.38,0.84,cloud) * edge;
 }
 if (phenomenon == 2) alpha = cloud * exp(-abs(p.y + sin(p.x*9.0+variation)*0.045)*16.0) * edge;
 if (phenomenon == 3) alpha = exp(-pow((length(p)-0.28)*27.0,2.0)) * (0.35+cloud*0.65) * edge;
 if (phenomenon == 4) {
  float core = exp(-length(p)*95.0);
  float disc = exp(-length(p*vec2(1.0,5.0))*18.0)*0.5;
  float jets = exp(-abs(p.x)*180.0)*exp(-abs(p.y)*7.0)*0.7;
  alpha = core+disc+jets;
 }
 vec4 image = texture(source_texture,p+0.5);
 ALBEDO = tint.rgb * (use_texture ? image.rgb : vec3(1.0));
 float corridor = 1.0-smoothstep(0.55,1.15,length((SCREEN_UV-vec2(0.5,0.48))/vec2(0.42,0.36)));
 ALPHA = opacity * (use_texture ? image.a : alpha) * edge * (1.0-corridor*foreground_protection);
 if (cutout_mode == 1) {
  ALPHA = opacity * image.a;
 } else if (cutout_mode == 2) {
  float ribbon = abs(p.y + sin(p.x*7.0 + variation)*0.10 + sin(p.x*17.0)*0.034);
  float taper = 1.0 - smoothstep(0.24, 0.49, abs(p.x));
  float silhouette = taper * (1.0 - smoothstep(0.06, 0.27, ribbon + (cloud-0.5)*0.15));
  float signal = max(image.r, max(image.g, image.b));
  vec3 copper = vec3(signal, signal*0.49, signal*0.30);
  ALBEDO = tint.rgb * mix(image.rgb, copper, 0.42) * 1.35;
  ALPHA = opacity * image.a * silhouette * smoothstep(0.035, 0.28, signal);
 }
 if (panorama_patch) {
  vec2 panorama_uv = UV;
  vec2 dx = dFdx(panorama_uv), dy = dFdy(panorama_uv);
  dx.x -= round(dx.x); dy.x -= round(dy.x);
  vec3 source = textureGrad(source_texture,vec2(fract(panorama_uv.x),clamp(panorama_uv.y,0.001,0.999)),dx,dy).rgb;
  float mask = 1.0-smoothstep(patch_extent*0.45,patch_extent,length(UV2));
  float luminance = dot(source, vec3(0.2126,0.7152,0.0722));
  vec3 chroma = max(vec3(0.0), mix(vec3(luminance),source,1.0+0.38*panorama_grade));
  float dark_floor = mix(1.0, mix(0.62,1.0,smoothstep(0.025,0.24,luminance)),panorama_grade);
  if (classic_space) {
   float perceptual = OUTPUT_IS_SRGB ? luminance : pow(max(luminance, 0.0), 1.0/2.2);
   dark_floor *= smoothstep(0.045, 0.22, perceptual);
  }
  ALBEDO = chroma * panorama_gain * dark_floor;
  ALPHA = opacity * mask * (1.0-corridor*foreground_protection);
 }

	ALBEDO = poi_grade(ALBEDO);
}
