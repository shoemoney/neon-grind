shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float energy = 2.5;
void fragment() {
	float across = 1.0 - abs(UV.y - 0.5) * 2.0;
	vec3 c = mix(COLOR.rgb, vec3(1.0), pow(across, 4.0) * 0.6);
	ALBEDO = c * energy;
	ALPHA = pow(across, 1.4) * COLOR.a;
}
