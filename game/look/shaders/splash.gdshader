shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Flat ring that widens over the particle's life.
uniform float strength = 0.22;
uniform float thickness = 0.22;
void fragment() {
	float life = clamp(1.0 - COLOR.a, 0.0, 1.0);
	float r = length(UV - 0.5) * 2.0;
	float ring = smoothstep(thickness, 0.0, abs(r - 0.2 - life * 0.7));
	ALBEDO = COLOR.rgb;
	ALPHA = ring * COLOR.a * COLOR.a * strength * smoothstep(0.6, 2.2, -VERTEX.z);
}
