shader_type sky;
render_mode disable_fog;
#include "res://shaders/opening_sky_field.gdshaderinc"

void sky() {
	COLOR = AT_CUBEMAP_PASS ? navy.rgb : opening_sky_color(EYEDIR, SCREEN_UV);
}
