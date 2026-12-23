// The men who wait their turn: the body drawn once more, multiplied down a step, so that whoever is coming for the skater
// stands out against them (gangster.gd _light).
shader_type spatial;
render_mode unshaded, blend_mul, cull_back, shadows_disabled, depth_draw_never, fog_disabled;
// shared with hull.gdshader, which this one never meets on the same body
instance uniform float hull_hit : instance_index(15) = 0.0;
instance uniform float hull_dim : instance_index(12) = 0.0; // people.gdshader fills 0 to 11, sight.gdshaderinc has 13

void fragment() {
	ALBEDO = mix(vec3(1.0), vec3(0.4, 0.44, 0.56), hull_dim * (1.0 - hull_hit));
}
