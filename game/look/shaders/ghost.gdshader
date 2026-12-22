shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// A time slice of the rider: a crisp outline of where he was a moment ago.
uniform vec3 color : source_color = vec3(0.15, 0.72, 1.0);
uniform float life = 1.0; // 1 fresh, 0 gone
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: a slice never lies over him

void fragment() {
	float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.4);
	float line = smoothstep(0.16, 0.5, edge); // a drawn line, not a glow
	float clear = 1.0;
	if (hero.w > 0.0 && VERTEX.z > hero.z - 0.3) {
		vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
		clear = smoothstep(0.3, 0.6, length(off * vec2(1.0, 0.72)) / hero.w);
	}
	ALBEDO = color * (line * 0.26 + 0.012) * life * clear;
}
