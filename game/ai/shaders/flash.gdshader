// The man who was just hit: his own body lights up for a few frames, strongest along its edges, so the blow
// is seen on him and not on a line drawn round him.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never, fog_disabled;
// same slot as in hull.gdshader: the body's own shader fills them from 0
instance uniform float hull_hit : instance_index(15) = 0.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	ALBEDO = vec3(0.95, 0.98, 1.0) * hull_hit * mix(0.04, 0.6, edge);
}
