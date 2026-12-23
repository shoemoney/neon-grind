shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Low: without the roughness of the ground, which that tier does not draw.
#include "glint.gdshaderinc"
