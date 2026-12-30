shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;
uniform float opacity = 0.55;
uniform vec3 reference_origin;
uniform mat3 reference_basis;
uniform float parallax = 0.8;
uniform float near_depth = 5.0;
uniform float depth_span = 4.0;
// Space battles share the soft dust silhouette but use fixed arena positions.
// Starfront's existing camera-relative wrapping remains the default.
uniform bool world_anchored = false;
// Only the battle director adjusts this bounded presentation gain.
uniform float world_size_gain = 1.0;
varying float brightness;
varying float depth_fade;
void vertex() {
 brightness = 1.0;
 if (world_anchored) {
  vec3 center = (VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.0)).xyz;
  float depth = -center.z;
  // Fade near the lens and bound apparent size, including camera flybys.
  depth_fade = smoothstep(2.5,7.0,depth);
  brightness = INSTANCE_CUSTOM.y;
  VERTEX = center + vec3(VERTEX.xy*(2.0*INSTANCE_CUSTOM.x)*world_size_gain*clamp(depth/9.0,0.0,1.0),0.0);
 } else {
 // Evaluate against the SAME camera matrix as the rendered scene, not last frame's
 // CPU sky transform. Deterministic wrapping keeps points nearby during long pans.
 vec3 displacement = transpose(reference_basis)*(CAMERA_POSITION_WORLD-reference_origin)*parallax;
 vec3 seed_position = MODEL_MATRIX[3].xyz;
 vec2 plane = mod(seed_position.xy-displacement.xy+vec2(12.0,6.0),vec2(24.0,12.0))-vec2(12.0,6.0);
 // Broad, deterministic depth cells prevent the previous 4-unit repeat
 // whenever the camera dollies. Recycled points vanish before either seam.
 float depth = mod(-seed_position.z+displacement.z-near_depth,depth_span);
 depth_fade = smoothstep(0.0,0.5,depth)*(1.0-smoothstep(3.5,4.0,depth));
 float size_gain = 1.0;
 if (depth_span > 4.0) {
 depth_fade = smoothstep(0.0,2.0,depth)*(1.0-smoothstep(depth_span-5.0,depth_span,depth));
 // Fade only at lateral wrap seams, avoiding teleporting points now that
 // the far field can fit the whole tile in the view.
 vec2 side_fade = 1.0-smoothstep(vec2(10.0,5.0),vec2(12.0,6.0),abs(plane));
 depth_fade *= side_fade.x*side_fade.y;
 size_gain = sqrt(1.0+depth/near_depth);
 }
 vec3 center = CAMERA_POSITION_WORLD+reference_basis*vec3(plane,-near_depth-depth);
 VERTEX = (VIEW_MATRIX*vec4(center,1.0)).xyz+vec3(VERTEX.xy*size_gain,0.0);
 }
}
void fragment() {
 vec2 p = UV*2.0-1.0;
 float radius = length(p);
 float aa = max(fwidth(radius),0.08);
 ALBEDO = vec3(1.0);
 ALPHA = opacity*depth_fade*brightness*(1.0-smoothstep(0.45-aa,0.65+aa,radius));
}
