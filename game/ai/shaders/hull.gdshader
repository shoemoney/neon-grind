// Enemy outline: the body drawn again, pushed out along its normals, back faces only. Thin and in the
// colour of what it means (gold: parry him, red: dodge him, blue: yours to hit), white for a moment on
// whoever was just hit. Only the man attacking and the man in reach wear it (gangster.gd _light). The tint's alpha is its
// weight: 1 a hairline, up to 2.5 for whoever is on his way to hit.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, blend_mix, depth_draw_never;
// the slots are shared with the body's own shader, which fills them from 0: stay at the far end
instance uniform vec4 hull_tint : source_color, instance_index(14) = vec4(1.0, 0.2, 0.5, 1.0);
instance uniform float hull_hit : instance_index(15) = 0.0;

void vertex() {
	// a constant width on screen, so roles still read across a yard
	float far = clamp(length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz), 2.0, 30.0);
	VERTEX += NORMAL * far * mix(0.0013 * hull_tint.a, 0.0026, hull_hit);
	// slid half a metre back along the line of sight: the body itself hides all but the silhouette
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 + 0.5 / far;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	ALBEDO = mix(hull_tint.rgb * mix(0.95, 1.5, clamp(hull_tint.a - 1.0, 0.0, 1.0)), vec3(1.3), hull_hit * hull_hit);
	ALPHA = 1.0;
}
