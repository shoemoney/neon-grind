shader_type particles;
// Grind sparks: ballistic with drag, one cheap bounce off a floor plane.
uniform float floor_y = 0.0;
uniform float speed = 7.0;
uniform float spread = 0.7;
uniform vec3 direction = vec3(0.0, 0.5, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.9, 0.7, 1.0);
uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.1, 1.0);

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return float((w >> 22u) ^ w) / 4294967295.0;
}

void start() {
	uint s = NUMBER * 1973u + RANDOM_SEED + uint(TIME * 1000.0);
	vec3 r = vec3(rnd(s), rnd(s), rnd(s)) * 2.0 - 1.0;
	vec3 d = normalize(mat3(EMISSION_TRANSFORM) * direction + r * spread);
	VELOCITY = d * speed * (0.35 + rnd(s));
	TRANSFORM[3].xyz = EMISSION_TRANSFORM[3].xyz;
	CUSTOM = vec4(0.0, 0.45 + rnd(s) * 0.55, rnd(s), 0.0);
	COLOR = hot;
}

void process() {
	CUSTOM.x += DELTA / (LIFETIME * CUSTOM.y);
	VELOCITY.y -= 14.0 * DELTA;
	VELOCITY *= 1.0 - 1.1 * DELTA;
	if (TRANSFORM[3].y < floor_y && VELOCITY.y < 0.0) {
		VELOCITY.y *= -0.45;
		VELOCITY.xz *= 0.7;
		TRANSFORM[3].y = floor_y;
	}
	float a = clamp(CUSTOM.x, 0.0, 1.0);
	COLOR = mix(hot, tint, smoothstep(0.05, 0.4, a));
	COLOR.a = 1.0 - smoothstep(0.6, 1.0, a);
	if (a >= 1.0) {
		ACTIVE = false;
	}
}
