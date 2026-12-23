// The man who was just hit: the light of the blow runs along his edges for two or three frames, warm like its sparks.
// His clothes keep their colour: light on all of him turned dark cloth grey.
shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never, fog_disabled;
// same slot as in hull.gdshader: the body's own shader fills them from 0
instance uniform float hull_hit : instance_index(15) = 0.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	ALBEDO = vec3(1.0, 0.74, 0.46) * hull_hit * 0.6 * edge;
}
