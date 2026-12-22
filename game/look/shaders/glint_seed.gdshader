shader_type particles;
// Short lines of light on the wet ground beside and behind the board. They lie still on the street and he
// rides past them; the faster he goes, the longer they are. The node sits on the ground, +Z back along his path.
uniform float reach = 0.6; // length of a line, metres
uniform float strength = 0.0; // taken at birth, so nothing already lying there blinks

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return float((w >> 22u) ^ w) / 4294967295.0;
}

void start() {
	uint s = NUMBER * 1973u + RANDOM_SEED + uint(TIME * 1000.0);
	float side = rnd(s) < 0.5 ? -1.0 : 1.0;
	float out_by = rnd(s);
	vec3 at = vec3(side * (0.36 + 1.5 * out_by * sqrt(out_by)), 0.012, mix(-1.3, 1.9, rnd(s))); // never under the board
	mat3 b = mat3(EMISSION_TRANSFORM);
	TRANSFORM = EMISSION_TRANSFORM;
	TRANSFORM[3].xyz = (EMISSION_TRANSFORM * vec4(at, 1.0)).xyz;
	TRANSFORM[0].xyz = b[0] * mix(0.014, 0.04, rnd(s));
	TRANSFORM[2].xyz = b[2] * reach * mix(0.55, 1.3, rnd(s));
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(0.0, 0.6 + 0.4 * rnd(s), strength * mix(0.35, 1.0, rnd(s)) * (1.0 - 0.45 * out_by), 0.0);
	COLOR = vec4(1.0, 1.0, 1.0, 0.0);
}

void process() {
	CUSTOM.x += DELTA / (LIFETIME * CUSTOM.y);
	float a = clamp(CUSTOM.x, 0.0, 1.0);
	COLOR.a = smoothstep(0.0, 0.18, a) * (1.0 - smoothstep(0.4, 1.0, a)) * CUSTOM.z;
	if (a >= 1.0) {
		ACTIVE = false;
	}
}
