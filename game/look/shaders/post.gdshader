shader_type canvas_item;
// One full screen pass: radial speed blur, chromatic aberration, overclock, damage, vignette, grain.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float speed = 0.0;
uniform float boost = 0.0;
uniform float punch = 0.0; // two-frame impact flash
uniform vec3 shadow_tone = vec3(1.0); // district colour script, split between darks and lights
uniform vec3 high_tone = vec3(1.0);
uniform vec3 shadow_floor = vec3(0.026, 0.034, 0.062); // nothing is ever pure black
uniform float overclock = 0.0;
uniform float damage = 0.0;
uniform float chase = 0.0;
uniform float vignette = 0.55;
uniform float grain = 0.035;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - 0.5;
	float r2 = dot(dir, dir);
	float ca = boost * 0.0028 + overclock * 0.006 + damage * 0.012;
	vec2 off = dir * ca * (0.3 + r2 * 3.0);
	vec3 col = vec3(texture(screen_tex, uv - off).r, texture(screen_tex, uv).g, texture(screen_tex, uv + off).b);
	float blur = max(speed - 0.5, 0.0) * 0.06 + overclock * 0.012;
	if (blur > 0.001) {
		float mask = smoothstep(0.03, 0.3, r2);
		if (mask > 0.0) {
			vec3 acc = col;
			float jit = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
			for (int i = 0; i < 6; i++) {
				acc += texture(screen_tex, uv - dir * blur * (float(i) + jit) / 6.0).rgb;
			}
			col = mix(col, acc / 7.0, mask);
		}
	}
	if (overclock > 0.001) {
		float l = luma(col);
		vec2 px = SCREEN_PIXEL_SIZE * 1.5;
		float gx = luma(texture(screen_tex, uv + vec2(px.x, 0.0)).rgb) - luma(texture(screen_tex, uv - vec2(px.x, 0.0)).rgb);
		float gy = luma(texture(screen_tex, uv + vec2(0.0, px.y)).rgb) - luma(texture(screen_tex, uv - vec2(0.0, px.y)).rgb);
		float edge = smoothstep(0.05, 0.35, abs(gx) + abs(gy));
		vec3 grade = mix(vec3(l), col, 0.18) * vec3(0.68, 0.86, 1.12);
		grade = mix(grade, col, smoothstep(0.3, 0.6, col.b - col.r)); // hero blue survives
		grade += vec3(0.1, 0.75, 1.0) * edge * 0.42;
		float pulse = 0.5 + 0.5 * sin(TIME * 6.0 - length(dir) * 14.0);
		grade += vec3(0.0, 0.12, 0.3) * pulse * smoothstep(0.08, 0.45, r2);
		col = mix(col, grade, overclock);
	}
	// colour script: tint darks and lights separately, then lift the deepest values to a cool floor
	float l1 = luma(col);
	col *= mix(shadow_tone, high_tone, smoothstep(0.06, 0.6, l1));
	col += shadow_floor * (1.0 - smoothstep(0.0, 0.24, l1));
	if (punch > 0.001) {
		col = mix(col, max((col - 0.32) * 1.7 + 0.36, vec3(0.0)) + 0.06, punch);
	}
	float l2 = luma(col);
	col *= 1.0 - smoothstep(0.1, 0.62, r2) * vignette;
	float beat = sin(TIME * 5.0);
	vec3 police = dir.x < 0.0 ? vec3(0.5, 0.02, 0.03) * max(beat, 0.0) : vec3(0.02, 0.07, 0.55) * max(-beat, 0.0);
	col += police * chase * smoothstep(0.16, 0.45, r2) * 0.22;
	col = mix(col, vec3(0.75, 0.02, 0.02), damage * smoothstep(0.1, 0.48, r2) * 0.7);
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME * 13.0) * 97.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain * (1.0 - l2 * 0.6);
	COLOR = vec4(col, 1.0);
}
