shader_type canvas_item;
// One colour at a time: everything loses its own, except what is near the one that is allowed.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float drain = 0.0; // how much colour goes
uniform vec3 tint = vec3(1.0); // what the grey leans to
uniform vec3 only = vec3(0.1, 0.71, 1.0); // the one that stays
uniform float narrow = 0.75; // how near it has to be, as a cosine
uniform float hard = 0.0; // contrast on top
uniform float edge = 0.0; // darker corners

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 way = c - vec3(l);
	vec3 want = only - vec3(dot(only, vec3(0.299, 0.587, 0.114)));
	float near = dot(way, want) / max(length(way) * length(want), 0.0005);
	float stays = smoothstep(narrow - 0.25, narrow + 0.15, near) * smoothstep(0.02, 0.10, length(way));
	c = mix(c, l * tint, drain * (1.0 - stays));
	c = mix(c, c * c * (3.0 - 2.0 * c), hard);
	vec2 d = (SCREEN_UV - 0.5) * vec2(1.0, 0.85);
	c *= 1.0 - edge * smoothstep(0.32, 0.72, length(d));
	COLOR = vec4(c, 1.0);
}
