shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
// Flat ring that widens over the particle's life, lit by whatever lamp it lands under.
uniform float strength = 0.22;
uniform float thickness = 0.22;
uniform vec2 near = vec2(0.6, 2.2); // fades out towards the lens
uniform float glow = 1.0; // share that shows without light (effects of the rider keep all of it)
void fragment() {
	float life = clamp(1.0 - COLOR.a, 0.0, 1.0);
	float r = length(UV - 0.5) * 2.0;
	float ring = smoothstep(thickness, 0.0, abs(r - 0.2 - life * 0.7));
	ALBEDO = COLOR.rgb * (1.0 - glow);
	EMISSION = COLOR.rgb * glow;
	ALPHA = ring * COLOR.a * COLOR.a * strength * smoothstep(near.x, near.y, -VERTEX.z);
}
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? 0.25 : 1.0);
}
