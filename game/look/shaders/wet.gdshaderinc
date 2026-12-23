// Standing water shared by every floor. Needs common.gdshaderinc first.

// Expanding rings from raindrops: one drop per grid cell at a random phase.
vec2 ripple(vec2 p, float t, float seed) {
	vec2 c = floor(p);
	vec3 h = hash32(c + seed);
	vec2 d = fract(p) - 0.5 - (h.xy - 0.5) * 0.5;
	float ph = fract(t * (0.9 + h.z * 0.5) + h.z * 7.0);
	float r = length(d);
	float x = (r - ph * 0.45) * 38.0;
	float w = sin(x) * exp(-x * x * 0.12) * (1.0 - ph) * (1.0 - ph);
	return d / max(r, 0.02) * w;
}
vec2 rain_rings(vec2 uv, float dist) {
	if (dist > 30.0) {
		return vec2(0.0);
	}
	float k = 1.0 - smoothstep(12.0, 30.0, dist);
	return (ripple(uv * 5.3, TIME, 0.0) + ripple(uv * 4.4 + 0.5, TIME * 1.13, 19.0) + ripple(uv * 3.7 + 0.25, TIME * 0.87, 41.0)) * k;
}
// How much of the rain stays lying where: the drain is under water, the plaza drains, the yard's concrete drinks it, and
// at Chrome Heights somebody is paid to wipe. The areas are those of world/city.gd.
float soak(vec3 p) {
	float east = smoothstep(50.0, 56.0, p.x);
	float inner = mix(0.9, 0.7, smoothstep(-62.0, -70.0, p.z)); // plaza, Neon Row
	float outer = mix(0.4, 0.62, smoothstep(-3.0, 3.0, p.z)); // Chrome Heights, Razorback Yard
	return mix(mix(inner, outer, east), 1.1, smoothstep(-69.0, -75.0, p.x));
}
// Light on the long walls of the Cut: cool under each lamp of the rim (every 25.5 m, world/parks/patched.gd), and between two
// lamps the glow of a sign on the other side, teal, violet or blue. Worked out here because it only ever meets this concrete:
// the same light from real lamps cost a quarter of a millisecond.
vec3 bank_light(vec3 p, vec3 nrm) {
	float side = p.x > -125.0 ? 1.0 : -1.0;
	float out_ = abs(p.x + 125.0);
	if (out_ < 5.0 || out_ > 16.0 || p.y > 1.2 || abs(p.z) > 156.0) {
		return vec3(0.0);
	}
	float open = smoothstep(9.0, 14.0, abs(abs(p.z) - 60.0)); // the bridges have tubes of their own
	float bay = (p.z + 141.0) / 25.5;
	float k = round(bay);
	vec3 l = vec3(-125.0 + side * 10.4, -0.9, k * 25.5 - 141.0) - p;
	float far = length(l);
	vec3 sum = vec3(0.7, 0.86, 1.0) * 3.0 * max(dot(nrm, l / far), 0.0) * pow(max(1.0 - far / 9.0, 0.0), 1.3);
	k = floor(bay);
	l = vec3(-125.0 + side * 9.2, -2.6, (k + 0.5) * 25.5 - 141.0) - p;
	far = length(l);
	float which = mod(k + (side > 0.0 ? 1.0 : 0.0), 3.0);
	vec3 tint = which < 0.5 ? vec3(0.2, 0.85, 0.8) : (which < 1.5 ? vec3(0.62, 0.3, 1.0) : vec3(0.18, 0.5, 1.0));
	sum += tint * 3.2 * max(dot(nrm, l / far), 0.0) * pow(max(1.0 - far / 9.5, 0.0), 1.3);
	return sum * open;
}
// x: open water, y: damp margin around it. amount 0..1 is how much of the floor is flooded.
vec2 pooling(vec2 uv, float amount) {
	float level = texture(noise_tex, uv * 0.027 + 0.41).r * 0.66 + texture(noise_tex, uv * 0.11 + 0.17).g * 0.34;
	float edge = 0.76 - amount * 0.3;
	return vec2(smoothstep(-0.025, 0.055, level - edge), smoothstep(-0.13, 0.015, level - edge));
}
// Slow swell that smears a mirror into the long vertical streaks of a wet street.
vec2 swell(vec2 uv) {
	return (texture(soft_tex, uv * vec2(0.9, 0.35) + TIME * 0.015).rg - 0.5) * 0.12 + (texture(soft_tex, uv * 0.13).rg - 0.5) * 0.03;
}

// Mirror images of the nearest signs (look/mirror.gd): where the ray thrown back by the water passes one. Rain pulls
// them out along the line of sight. Row 0: middle and size, row 1: light.
uniform sampler2D signs_tex : hint_default_black, filter_nearest, repeat_disable;
vec3 sign_streaks(vec3 p, vec3 nrm, vec3 eye) {
	vec3 v = normalize(p - eye);
	vec3 r = reflect(v, nrm);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		vec4 s = texelFetch(signs_tex, ivec2(i, 0), 0);
		vec3 l = s.xyz - p;
		float along = dot(l, r);
		if (s.w <= 0.0 || along <= 0.0) {
			continue;
		}
		vec3 off = l - r * along;
		off.y *= 0.3;
		sum += texelFetch(signs_tex, ivec2(i, 1), 0).rgb * exp(-dot(off, off) / (s.w * s.w));
	}
	float skim = 1.0 - clamp(-dot(v, nrm), 0.0, 1.0);
	return sum * (0.32 + 0.68 * skim * skim * skim);
}
