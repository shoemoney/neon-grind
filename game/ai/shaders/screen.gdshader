shader_type spatial;
render_mode unshaded, shadows_disabled;
// One of Voss's screens: the broadcast, in scan lines, with the odd tear.
uniform sampler2D feed : source_color, filter_linear;

void fragment() {
	vec2 uv = UV;
	float band = step(0.985, fract(uv.y * 3.0 - TIME * 0.31));
	uv.x += band * 0.012;
	vec3 c = texture(feed, uv).rgb;
	float line = 0.82 + 0.18 * sin(uv.y * 540.0);
	float edge = 1.0 - 0.45 * pow(length((UV - 0.5) * vec2(1.6, 1.8)), 4.0);
	ALBEDO = c * line * clamp(edge, 0.0, 1.0) * 1.65 + vec3(0.012, 0.006, 0.014) + band * 0.04;
}
