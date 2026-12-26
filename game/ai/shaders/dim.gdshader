// The men who wait their turn: the body drawn once more, multiplied down a step, so that whoever is coming for the skater
// stands out against them (gangster.gd _light). A step and no more: at a quarter of their light they were black cut-outs,
// and the one who was hit turned into a pale statue when it came off.
shader_type spatial;
render_mode unshaded, blend_mul, cull_back, shadows_disabled, depth_draw_never, fog_disabled;
// shared with hull.gdshader, which this one never meets on the same body
instance uniform float hull_hit : instance_index(15) = 0.0;
instance uniform float hull_dim : instance_index(12) = 0.0; // people.gdshader fills 0 to 11, sight.gdshaderinc has 13

void fragment() {
	ALBEDO = mix(vec3(1.0), vec3(0.7, 0.72, 0.8), hull_dim * (1.0 - hull_hit));
}
