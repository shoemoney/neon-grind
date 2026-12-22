shader_type canvas_item;
// The company card, lit over the live city: the letters are windows onto the neon first, then tubes of their own.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D sign_tex : repeat_disable, filter_linear;
uniform float veil = 1.0; // how far the city is held down behind it
uniform float power = 0.0; // light in the tubes
uniform float fill = 0.0; // 0 the city through the letters, 1 their own colour
uniform float aspect = 1.778;
uniform float open = 1.0; // 0: nothing behind it yet but black

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 s = texture(sign_tex, uv);
	// its light in the wet air
	float near = 0.0;
	float far = 0.0;
	for (int i = 0; i < 16; i++) {
		float a = float(i) * 2.399963;
		vec2 d = vec2(cos(a) / aspect, sin(a));
		near += texture(sign_tex, uv + d * (0.004 + 0.0011 * float(i))).a;
		far += texture(sign_tex, uv + d * (0.02 + 0.0062 * float(i))).a;
	}
	near /= 16.0;
	far /= 16.0;
	vec3 city = textureLod(screen, uv, veil * 1.6).rgb * mix(1.0, 0.30, veil) * open;
	city *= 1.0 - 0.35 * veil * smoothstep(0.25, 0.75, length((uv - 0.5) * vec2(1.0, 0.8)));
	vec3 blue = vec3(0.05, 0.55, 1.0);
	vec3 c = city + blue * (near * 0.34 + far * 0.30) * power;
	vec3 through = textureLod(screen, uv, 2.5).rgb * 2.4 * open + blue * 0.10;
	vec3 lit = mix(through * power, s.rgb * (0.12 + 1.02 * power), fill);
	c = mix(c, lit, s.a * clamp(veil * 1.5, 0.0, 1.0));
	COLOR = vec4(c, 1.0);
}
