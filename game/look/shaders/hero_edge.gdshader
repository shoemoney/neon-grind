shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// Thin cyan silhouette edge so the hero never merges with a dark wall.
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform float strength = 0.45;

void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = color * f * strength;
}
