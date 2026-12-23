// Thin hexagon shield: invisible until struck, then a shimmer that dies away.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled; // added light: fog on it would show as a pale shape
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.25, 1.0);
instance uniform float hit = 0.0;

float hex_edge(vec2 p) {
	const vec2 k = vec2(1.0, 1.7320508);
	vec2 a = mod(p, k) - k * 0.5;
	vec2 b = mod(p - k * 0.5, k) - k * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return 0.5 - max(dot(g, k * 0.5), g.x);
}

void fragment() {
	float line = smoothstep(0.06, 0.0, hex_edge(UV * vec2(22.0, 12.0)));
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sweep = 0.6 + 0.4 * sin(UV.y * 24.0 - TIME * 14.0);
	ALBEDO = tint.rgb * line * (0.35 + f * 1.4) * sweep * hit;
	ALPHA = 1.0;
}
