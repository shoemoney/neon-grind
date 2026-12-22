shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// A falling drop: faint on its own, catching the colour of whatever lamp or sign is near it.
uniform float energy = 1.0;
uniform float near_fade = 3.5;

void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float y = sin(UV.y * 3.14159) * mix(0.35, 1.0, UV.y);
	ALBEDO = COLOR.rgb * 1.6;
	EMISSION = COLOR.rgb * 0.16 * energy;
	ALPHA = x * y * COLOR.a * smoothstep(0.3, near_fade, -VERTEX.z);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.35;
}
