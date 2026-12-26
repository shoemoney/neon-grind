shader_type canvas_item;
// One full screen pass: radial speed blur, chromatic aberration, overclock, damage, vignette, grain.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float speed = 0.0;
uniform float smear = 1.0; // share of the radial blur, from speed and from blows
uniform vec4 people[8]; // on screen: middle, half width and height; 0 = nobody
uniform float boost = 0.0;
uniform float punch = 0.0; // two-frame impact flash
uniform vec3 shadow_tone = vec3(1.0); // district colour script, split between darks and lights
uniform vec3 high_tone = vec3(1.0);
uniform vec3 shadow_floor = vec3(0.006, 0.008, 0.016); // a trace of night in the blacks
uniform vec4 hero = vec4(0.0); // screen uv of the rider, reach in screen heights, aspect
uniform float midtones = 0.06;
uniform float depth_k = 0.24; // how hard darks and lights are pulled apart
uniform float protect = 0.3; // how hard bright effects are held down, most of all around the rider
uniform float overclock = 0.0;
uniform float kick = 0.0; // the first third of a second of Overclock
uniform float damage = 0.0;
uniform float strobe = 1.0; // 0: nothing on screen pulses (reduce flashes setting)
uniform float chase = 0.0;
uniform float vignette = 0.55;
uniform float grain = 0.035;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - 0.5;
	float r2 = dot(dir, dir);
	float ca = boost * 0.0028 + overclock * 0.0012 + kick * 0.012 + damage * 0.012;
	vec2 off = dir * ca * (0.3 + r2 * 3.0);
	vec3 col = vec3(texture(screen_tex, uv - off).r, texture(screen_tex, uv).g, texture(screen_tex, uv + off).b);
	float blur = (max(speed - 0.5, 0.0) * 0.03 + kick * 0.09) * smear; // (half of what it was flat out: the coping must read)
	if (blur > 0.001) {
		float mask = smoothstep(0.03, 0.3, r2);
		for (int i = 0; i < 8; i++) { // people stay sharp, and the air round them
			vec2 off = (uv - people[i].xy) / max(people[i].zw, vec2(0.0001));
			mask *= people[i].z > 0.0 ? smoothstep(0.75, 1.5, length(off)) : 1.0;
		}
		if (mask > 0.0) {
			vec3 acc = col;
			float jit = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
			for (int i = 0; i < 6; i++) {
				acc += texture(screen_tex, uv - dir * blur * (float(i) + jit) / 6.0).rgb;
			}
			col = mix(col, acc / 7.0, mask);
		}
	}
	if (overclock > 0.001 || kick > 0.001) {
		float l = luma(col);
		vec2 px = SCREEN_PIXEL_SIZE * 1.5;
		float gx = luma(texture(screen_tex, uv + vec2(px.x, 0.0)).rgb) - luma(texture(screen_tex, uv - vec2(px.x, 0.0)).rgb);
		float gy = luma(texture(screen_tex, uv + vec2(0.0, px.y)).rgb) - luma(texture(screen_tex, uv - vec2(0.0, px.y)).rgb);
		float edge = smoothstep(0.05, 0.35, abs(gx) + abs(gy));
		// the outline belongs to the rider; the world gets it only for the length of the entry punch
		float body = hero.w > 0.0 ? 1.0 - smoothstep(hero.z * 0.6, hero.z * 1.4, length((uv - hero.xy) * vec2(hero.w * 1.2, 1.0))) : 0.0;
		// attack warnings: gold can be parried, red has to be dodged. Gold loses most of its distance
		// from white in the tonemapper, so it is found by hue; skin is redder
		float spread = col.r - col.b;
		float warn = smoothstep(0.28, 0.5, spread) * smoothstep(0.4, 0.65, col.r);
		float gold = smoothstep(0.2, 0.34, spread) * smoothstep(0.58, 0.72, (col.g - col.b) / max(spread, 0.01)) * smoothstep(0.6, 0.78, col.r);
		warn = max(warn, gold);
		warn *= hero.w > 0.0 ? 1.0 - smoothstep(0.42, 0.75, length((uv - hero.xy) * vec2(hero.w, 1.0) * vec2(0.8, 1.0))) : 0.0;
		warn *= smoothstep(hero.y - 0.32, hero.y - 0.12, uv.y);
		vec3 kept = mix(col, vec3(1.0, 0.74, 0.12) * max(col.r, 0.85), gold);
		// what stays for its whole length: the scene in its own colours, a breath cooler in the darks,
		// quieter towards the edges of the frame
		vec3 hold = col * mix(vec3(0.94, 1.0, 1.08), vec3(1.0), smoothstep(0.08, 0.4, l));
		hold *= 1.0 - 0.3 * smoothstep(0.12, 0.45, r2);
		hold += vec3(0.08, 0.55, 0.8) * edge * body * 0.22 * (1.0 - warn);
		col = mix(col, mix(hold, kept, warn), overclock);
		// the entry punch: a third of a second of cold steel and lit outlines
		vec3 cold = mix(vec3(l), col, 0.15) * vec3(0.62, 0.86, 1.2);
		cold += vec3(0.1, 0.75, 1.0) * edge * mix(0.35, 0.7, body);
		cold += vec3(0.0, 0.2, 0.45) * smoothstep(0.05, 0.4, r2);
		col = mix(col, mix(cold, kept, warn), kick);
	}
	// colour script: tint darks and lights separately, then lift the deepest values to a cool floor
	float l1 = luma(col);
	col *= mix(shadow_tone, high_tone, smoothstep(0.06, 0.6, l1));
	col += shadow_floor * (1.0 - smoothstep(0.0, 0.24, l1));
	// lift the midtones by scaling, never by adding: hue and black point stay where they are
	float l3 = luma(col);
	col *= 1.0 + midtones * smoothstep(0.02, 0.16, l3) * (1.0 - smoothstep(0.3, 0.7, l3));
	// pull darks and lights apart around a low pivot, on brightness only so hues stay put
	float l5 = luma(col);
	float curve = l5 < 0.22 ? l5 * mix(1.0, l5 / 0.22, depth_k) : l5 + (l5 - 0.22) * (0.9 - l5) * depth_k * 0.9;
	col *= max(curve, 0.0) / max(l5, 0.001);
	if (hero.w > 0.0) {
		// dodge the rider and his ground, burn the skyline above him a touch
		vec2 to = (uv - hero.xy) * vec2(hero.w, 1.0);
		float pool = 1.0 - smoothstep(hero.z * 0.5, hero.z * 1.9, length(to * vec2(1.25, 1.0)));
		float sky = smoothstep(0.05, 0.55, hero.y - uv.y) * (1.0 - pool);
		col *= (1.0 + 0.16 * pool) * (1.0 - (0.1 + 0.4 * protect) * sky);
		float lc = luma(col);
		col = mix(col, mix(vec3(lc), col, 0.86), sky); // and calmer in colour
	}
	// stacked additive light has a ceiling: past the knee highlights are compressed, twice as hard next to the rider
	float near_hero = hero.w > 0.0 ? 1.0 - smoothstep(hero.z * 0.9, hero.z * 3.2, length((uv - hero.xy) * vec2(hero.w, 1.0))) : 0.0;
	float hold = protect * (0.45 + 0.55 * near_hero);
	float top = max(col.r, max(col.g, col.b));
	float l4 = luma(col);
	float knee = 0.5;
	if (l4 > knee) {
		float target = knee + (l4 - knee) * (1.0 - 0.75 * hold);
		vec3 squeezed = col * target / l4;
		// give back the hue the tonemapper burnt out
		col = mix(squeezed, vec3(target) + (squeezed - vec3(target)) * 1.5, hold * smoothstep(0.02, 0.3, top - min(col.r, min(col.g, col.b))));
		col = max(col, vec3(0.0));
	}
	if (punch > 0.001) {
		col = mix(col, max((col - 0.32) * 1.7 + 0.36, vec3(0.0)) + 0.06, punch);
	}
	float l2 = luma(col);
	col *= 1.0 - smoothstep(0.1, 0.62, r2) * vignette;
	float beat = sin(TIME * 5.0);
	vec3 police = dir.x < 0.0 ? vec3(0.5, 0.02, 0.03) * mix(0.3, max(beat, 0.0), strobe) : vec3(0.02, 0.07, 0.55) * mix(0.3, max(-beat, 0.0), strobe);
	col += police * chase * smoothstep(0.16, 0.45, r2) * 0.22;
	col = mix(col, vec3(0.75, 0.02, 0.02), damage * smoothstep(0.12, 0.48, r2) * 0.5);
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME * 13.0) * 97.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain * (1.0 - l2 * 0.6);
	COLOR = vec4(col, 1.0);
}
