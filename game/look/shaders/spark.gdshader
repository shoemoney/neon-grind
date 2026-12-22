shader_type particles;
// Grind sparks: thin ballistic chips that stretch with their speed, arc under gravity, bounce once
// or twice and cool from orange-gold to red.
uniform float floor_y = 0.0;
uniform float speed = 4.6;
uniform float spread = 0.75;
uniform vec3 direction = vec3(0.0, 0.55, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.82, 0.42, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.44, 0.06, 1.0);
uniform vec4 ember : source_color = vec4(0.75, 0.08, 0.02, 1.0);

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return float((w >> 22u) ^ w) / 4294967295.0;
}

void start() {
	uint s = NUMBER * 1973u + RANDOM_SEED + uint(TIME * 1000.0);
	vec3 r = vec3(rnd(s), rnd(s), rnd(s)) * 2.0 - 1.0;
	vec3 d = normalize(mat3(EMISSION_TRANSFORM) * direction + r * spread);
	float pace = rnd(s);
	VELOCITY = d * speed * (0.25 + pace * pace * 1.3);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz + r * 0.035;
	// x age, y lifetime share, z width, w brightness (a handful burn much hotter)
	CUSTOM = vec4(0.0, 0.35 + rnd(s) * 0.65, 0.7 + rnd(s) * 0.6, rnd(s) > 0.93 ? 2.6 : 0.75 + rnd(s) * 0.4);
	COLOR = hot;
}

void process() {
	CUSTOM.x += DELTA / (LIFETIME * CUSTOM.y);
	VELOCITY.y -= 13.0 * DELTA;
	VELOCITY *= 1.0 - 1.3 * DELTA;
	if (TRANSFORM[3].y < floor_y && VELOCITY.y < 0.0) {
		VELOCITY.y *= -0.5;
		VELOCITY.xz *= 0.7;
		TRANSFORM[3].y = floor_y;
	}
	float a = clamp(CUSTOM.x, 0.0, 1.0);
	float stretch = clamp(length(VELOCITY) * 0.022, 0.012, 0.13);
	TRANSFORM[0] = vec4(CUSTOM.z, 0.0, 0.0, 0.0);
	TRANSFORM[1] = vec4(0.0, stretch, 0.0, 0.0);
	TRANSFORM[2] = vec4(0.0, 0.0, 1.0, 0.0);
	vec3 c = mix(hot.rgb, tint.rgb, smoothstep(0.05, 0.35, a));
	c = mix(c, ember.rgb, smoothstep(0.4, 0.85, a));
	COLOR = vec4(c * CUSTOM.w, 1.0 - smoothstep(0.65, 1.0, a));
	if (a >= 1.0) {
		ACTIVE = false;
	}
}
