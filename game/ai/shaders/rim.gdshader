// Archetype rim outline: a hard coloured edge plus a little lift so bodies stay out of the dark.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = tint.rgb * (smoothstep(0.45, 0.85, f) * 2.2 + 0.07);
	ALPHA = 1.0;
}
