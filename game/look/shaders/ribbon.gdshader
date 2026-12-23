shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float energy = 2.5;
uniform float core = 0.6; // how white the middle burns
uniform float pulse = 0.0; // > 0: light running along the ribbon (UV.x in metres)
void fragment() {
	float across = 1.0 - abs(UV.y - 0.5) * 2.0;
	vec3 c = mix(COLOR.rgb, vec3(1.0), pow(across, 4.0) * core);
	float run = mix(1.0, 0.35 + 1.4 * pow(0.5 + 0.5 * sin(UV.x * 1.6 - TIME * 7.0), 4.0), pulse);
	ALBEDO = c * energy * run;
	ALPHA = pow(across, 1.4) * COLOR.a * smoothstep(1.0, 2.8, -VERTEX.z); // never a tube in the lens
}
