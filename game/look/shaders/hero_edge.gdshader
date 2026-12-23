shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// One rim, from the back light's side only: it catches the head, shoulder and arm on that side and leaves
// every other edge to the real lights. A trace of fill keeps black cloth off black ground.
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform vec3 counter : source_color = vec3(1.0, 0.42, 0.22);
uniform float strength = 0.13;
uniform float fill = 0.0;
uniform float around = 0.0; // 1: the whole outline (Overclock)
uniform vec3 fill_color : source_color = vec3(0.62, 0.72, 1.0);

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), mix(4.2, 6.5, clamp(around, 0.0, 1.0))); // round him it is a thin line: drawn as wide as the one-sided rim it turned him into a neon tube
	float side = smoothstep(0.25, 0.95, n.x * 0.8 + n.y * 0.6);
	float key = clamp(dot(n, normalize(vec3(-0.7, 0.55, 0.45))), 0.0, 1.0);
	ALBEDO = (color * mix(side, 1.0, around * 0.8) + counter * smoothstep(0.5, 1.0, -n.x) * 0.12) * edge * strength * mix(1.0, 0.8, clamp(around, 0.0, 1.0)) + fill_color * fill * key;
}
