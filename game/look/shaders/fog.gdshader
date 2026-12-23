shader_type fog;
// Ground-hugging haze that thins with height, drifting in patches.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float density = 0.02;
uniform float falloff = 0.22;
uniform vec3 color : source_color = vec3(0.45, 0.5, 0.75);
uniform vec3 glow : source_color = vec3(0.0, 0.0, 0.0);

uniform float rain = 0.0; // the far rain: no drops, only sheets of it that come down through the haze
uniform vec3 eye = vec3(0.0);
uniform float clear = 0.0; // metres of clean air in front of the lens, so people at fighting distance keep their contrast

void fog() {
	float patchy = texture(noise_tex, WORLD_POSITION.xz * 0.012 + TIME * vec2(0.006, 0.002)).r;
	float h = exp(-max(WORLD_POSITION.y, 0.0) * falloff);
	DENSITY = density * h * (0.35 + patchy * 1.3);
	float open = clear > 0.0 ? smoothstep(clear * 0.75, clear * 2.0, distance(WORLD_POSITION, eye)) : 1.0;
	if (rain > 0.0) {
		float sheet = texture(noise_tex, vec2(dot(WORLD_POSITION.xz, vec2(0.021, 0.017)) + TIME * 0.02, WORLD_POSITION.y * 0.03 + TIME * 0.16)).g;
		DENSITY *= 1.0 + rain * (smoothstep(0.3, 0.75, sheet) * 1.6 - 0.8); // as much haze as before, but it moves
	}
	DENSITY *= open;
	ALBEDO = color;
	EMISSION = glow * density * h * open;
}
