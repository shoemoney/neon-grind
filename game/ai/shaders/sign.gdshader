// Over the head of whoever is about to strike: a ring that closes, in gold, means turn it aside; a cross, in red, means be
// somewhere else. Two shapes, so nobody has to tell gold from red in a yard full of lamps.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
instance uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.35, 1.0);
instance uniform float progress = 0.0;
instance uniform float cross_ = 0.0;

void vertex() {
	// faces the lens and keeps its size on the screen from five metres on
	float far = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float size = 0.5 * clamp(far / 5.0, 0.8, 2.6);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= size;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float soft = max(fwidth(p.x), 0.004) * 1.2;
	float r = length(p);
	float shape;
	if (cross_ > 0.5) {
		vec2 q = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		vec2 b = abs(q);
		shape = min(max(b.x - 0.72, b.y - 0.17), max(b.y - 0.72, b.x - 0.17));
	} else {
		float want = mix(0.78, 0.3, progress);
		shape = min(abs(r - want) - 0.085, r - 0.1);
	}
	float ink = 1.0 - smoothstep(-soft, soft, shape);
	float back = 1.0 - smoothstep(-soft, soft, shape - 0.09);
	ALBEDO = mix(vec3(0.01, 0.0, 0.01), tint.rgb * mix(0.9, 1.5, progress), ink);
	// The cross has a dark round plate of its own: in front of a lit sign it was one more hot shape in the word.
	float plate = cross_ > 0.5 ? 1.0 - smoothstep(-soft, soft, r - 0.97) : 0.0;
	ALPHA = max(ink, max(back * 0.75, plate * 0.82));
}
