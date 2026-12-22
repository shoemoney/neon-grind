shader_type spatial;
// light.gdshader drawn over everything (impact stars). Depth test is no part of the translated text: same text.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
#include "light.gdshaderinc"
