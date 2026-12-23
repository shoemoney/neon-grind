shader_type spatial;
// Light running down the side of a rail. UV.x is metres along it.
render_mode unshaded, cull_disabled;
uniform vec3 tint : source_color = vec3(0.1, 0.71, 1.0);

void fragment() {
	float far = smoothstep(0.1, 0.5, fwidth(UV.x));
	float run = fract(UV.x / 3.2 - TIME * 1.6 + abs(UV.y - 0.5) * 0.22); // arrowheads
	float head = smoothstep(0.55, 0.95, run) * (1.0 - smoothstep(0.96, 1.0, run));
	head = mix(head, 0.28, far);
	ALBEDO = tint * 0.6 + mix(tint, vec3(1.0), 0.7) * head * 1.7;
}
