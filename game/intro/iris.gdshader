shader_type spatial;
// The neon he sees, on his own eye: bars of light that slide over the ball and stay inside the iris.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
uniform float lit = 0.0;
uniform float run = 0.0; // how far they have slid
uniform vec3 one : source_color = vec3(0.10, 0.71, 1.0);
uniform vec3 two : source_color = vec3(1.0, 0.24, 0.52);
uniform vec3 three : source_color = vec3(1.0, 0.72, 0.30);

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float inside = smoothstep(1.0, 0.82, r) * smoothstep(0.30, 0.40, r) + 0.35 * smoothstep(0.34, 0.2, r);
	vec2 q = p * (1.0 + 0.55 * r * r); // it is a ball
	vec3 c = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		float x = fract(k * 0.37 + run * (0.16 + 0.05 * k)) * 3.0 - 1.5;
		float high = 0.25 + 0.5 * fract(k * 0.61);
		float bar = smoothstep(0.11, 0.03, abs(q.x - x)) * smoothstep(high, high - 0.12, abs(q.y - 0.35 + 0.3 * fract(k * 0.77)));
		c += bar * (i % 3 == 0 ? one : (i % 3 == 1 ? two : three));
	}
	float skyline = smoothstep(0.03, 0.0, abs(q.y + 0.28 + 0.05 * sin(q.x * 9.0 + run))) * 0.6;
	c += one * skyline;
	ALBEDO = c * inside * lit * 2.2;
}
