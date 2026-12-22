shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Soft tapered streak for rain and sparks (the particle system aligns Y to velocity).
uniform float energy = 1.0;
uniform float near_fade = 1.5;
void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float y = sin(UV.y * 3.14159);
	ALBEDO = COLOR.rgb * energy;
	ALPHA = x * y * COLOR.a * smoothstep(0.3, near_fade, -VERTEX.z);
}
