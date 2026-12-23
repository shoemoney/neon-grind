shader_type spatial;
// A drop of water close to the lens: the whole city in it, upside down, and it trembles.
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_always;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float bend = 0.46; // how much of the picture it holds
uniform vec3 rim : source_color = vec3(0.30, 0.68, 1.0);
uniform float shine = 1.0;
uniform float shake = 0.0; // how far it trembles, in radii
uniform float at_time = 0.0;
varying vec3 mid;

void vertex() {
	float tail = 1.0 - 0.16 * VERTEX.y - 0.10 * VERTEX.y * VERTEX.y * step(0.0, VERTEX.y); // it hangs from its own top
	VERTEX.xz *= tail;
	float wave = sin(at_time * 11.0 + VERTEX.y * 3.0) * 0.6 + sin(at_time * 17.0 - VERTEX.x * 4.0) * 0.4;
	VERTEX += NORMAL * wave * shake * (0.4 + 0.6 * abs(VERTEX.y));
	mid = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec4 c = PROJECTION_MATRIX * vec4(mid, 1.0);
	vec2 at = c.xy / c.w * 0.5 + 0.5;
	at.y = 1.0 - at.y;
	float edge = pow(1.0 - clamp(n.z, 0.0, 1.0), 4.0);
	vec2 off = vec2(-n.x * 0.62, n.y) * bend * (0.75 + 0.5 * dot(n.xy, n.xy));
	vec2 look = clamp(at + off, vec2(0.02, 0.14), vec2(0.98, 0.86));
	vec3 world = vec3(textureLod(screen, look + off * 0.012, 1.0).r, textureLod(screen, look, 1.0).g, textureLod(screen, look - off * 0.012, 1.0).b);
	float glint = smoothstep(0.975, 0.997, dot(n, normalize(vec3(-0.42, 0.66, 0.62))));
	float below = smoothstep(0.80, 0.99, dot(n, normalize(vec3(0.30, -0.80, 0.42)))) * 0.35;
	ALBEDO = world * 1.7 * (1.0 - edge * 0.9) + rim * (edge * 0.45 + below) * shine + vec3(0.9, 0.96, 1.0) * glint * 2.2 * shine;
	ALPHA = 1.0;
}
