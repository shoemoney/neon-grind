// The path of a swing: a hairline that runs along where the board went and is gone.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
instance uniform vec4 tint : source_color = vec4(0.1, 0.7, 1.0, 1.0);
instance uniform float age = 0.0;
instance uniform float thick = 0.16;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// 0 at the start of the sweep (behind one shoulder), 1 at its end; straight ahead is 0.5
	float a = (atan(p.x, -p.y) / 2.2) * 0.5 + 0.5;
	float head = min(1.0, age * 2.2);
	float tail = max(0.12, age * 2.2 - 0.45); // short: a third of the way round at any moment
	float along = (a - tail) / max(0.001, head - tail);
	float in_arc = step(0.0, along) * step(along, 1.0);
	float w = thick * pow(along, 0.7) * (1.0 - smoothstep(0.92, 1.0, along));
	float d = abs(length(p) - (0.93 - thick * 0.5));
	float body = step(d, w * 0.5) * in_arc;
	float core = step(d, w * 0.18) * in_arc;
	ALBEDO = mix(tint.rgb * 1.1, vec3(1.5), core);
	ALPHA = body * (1.0 - smoothstep(0.3, 0.85, age)) * 0.6 * smoothstep(0.8, 2.4, -VERTEX.z); // a hint of the path; gone at the lens
}
