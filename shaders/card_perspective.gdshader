shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;

uniform vec2 card_origin;
uniform vec2 card_x = vec2(1.0, 0.0);
uniform vec2 card_y = vec2(0.0, 1.0);
uniform vec2 card_size = vec2(198.0, 294.0);
uniform vec2 lean = vec2(0.0, 1.0);
// All resting hand cards share the same vanishing point in canvas space.
uniform float hinge_x = 99.0;

void vertex() {
	mat2 card_basis = mat2(card_x, card_y);
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 local = inverse(card_basis) * (world - card_origin);
	float height_from_hinge = card_size.y - local.y;
	float depth = 1.0 + lean.x * height_from_hinge / card_size.y;
	vec2 projected = vec2(
		hinge_x + (local.x - hinge_x) / depth,
		card_size.y - height_from_hinge * lean.y / depth);
	VERTEX = card_origin + card_basis * projected;
}
