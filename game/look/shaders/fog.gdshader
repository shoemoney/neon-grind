shader_type fog;
// Ground-hugging haze that thins with height, drifting in patches.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float density = 0.02;
uniform float falloff = 0.22;
uniform vec3 color : source_color = vec3(0.45, 0.5, 0.75);
uniform vec3 glow : source_color = vec3(0.0, 0.0, 0.0);

void fog() {
	float patchy = texture(noise_tex, WORLD_POSITION.xz * 0.012 + TIME * vec2(0.006, 0.002)).r;
	float h = exp(-max(WORLD_POSITION.y, 0.0) * falloff);
	DENSITY = density * h * (0.35 + patchy * 1.3);
	ALBEDO = color;
	EMISSION = glow * density * h;
}
