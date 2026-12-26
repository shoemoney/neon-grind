shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;
#include "common.gdshaderinc"
#include "detail.gdshaderinc"
#include "wet.gdshaderinc"
#include "ground.gdshaderinc"
uniform sampler2D agg_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float puddle_amount = 0.8;
uniform float rain = 1.0;
#include "vert.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	vec4 big = texture(noise_tex, uv * 0.021);
	vec4 mid = texture(noise_tex, uv * 0.093 + 0.37);
	vec4 agg = texture(agg_tex, uv * 0.55);
	float flatness = smoothstep(0.85, 0.99, n.y);
	// gutters and random low spots hold water
	float level = big.r * 0.72 + mid.g * 0.28;
	float flood = 0.74 - puddle_amount * 0.3 * soak(wpos);
	float puddle = smoothstep(-0.02, 0.13, level - flood) * flatness;
	float damp = smoothstep(-0.16, 0.02, level - flood) * flatness;
	// along a kerb or the foot of a ramp it stands; on the dried patches it does not
	float kerb = kerb_water(wpos, n);
	float dry = dry_ground(wpos, n);
	puddle = max(puddle, smoothstep(0.2, 0.5, kerb) * flatness) * (1.0 - smoothstep(0.0, 0.6, dry));
	damp = max(max(damp, smoothstep(0.02, 0.25, kerb) * flatness), puddle) * (1.0 - dry);
	// patched tarmac
	float patch_m = step(0.66, texture(noise_tex, floor(uv / 3.7) * 0.131 + 0.5).g) * step(0.5, mid.r);
	vec3 col = vec3(0.07, 0.068, 0.07) * (0.65 + agg.b * 0.9) * (0.8 + mid.g * 0.4);
	col += vec3(0.05) * step(0.86, mid.b) * agg.b;
	col *= 1.0 - patch_m * 0.45;
	// cracks and tar seams
	float crack = smoothstep(0.15, 0.7, texture(noise_tex, uv * 0.11).a);
	float wob = (mid.r - 0.5) * 0.9 + (texture(noise_tex, uv * 0.6).g - 0.5) * 0.12;
	float sx = (fract((uv.x + wob) / 7.3 + 0.21) - 0.5) * 7.3;
	float sy = (fract((uv.y + wob) / 11.9) - 0.5) * 11.9;
	float seam = max(aa_line(sx, 0.022, fwidth(uv.x)), aa_line(sy, 0.022, fwidth(uv.y)) * step(0.5, big.g));
	col *= 1.0 - crack * 0.7;
	col = mix(col, vec3(0.008), seam);
	col = mix(col, col * 0.7, damp);
	col = mix(col, col * 1.9 + 0.008, dry);
	Dirt dirt = street_dirt(uv);
	float near = 1.0 - smoothstep(5.0, 16.0, dist);
	col *= 1.0 - dirt.marks * 0.62;
	col = mix(col, vec3(0.012, 0.011, 0.012), dirt.gum * 0.85);
	col = mix(col, vec3(0.3, 0.29, 0.26), dirt.fleck * 0.45 * (1.0 - puddle));
	col *= 1.0 - dirt.crack * 0.75;

	float fade = 1.0 - smoothstep(14.0, 55.0, dist);
	vec2 nx = (agg.rg * 2.0 - 1.0) * 0.55 * fade;
	nx *= (1.0 - puddle) * (1.0 - seam * 0.8);
	nx += (texture(agg_tex, uv * 2.3).rg - 0.5) * 0.7 * near * (1.0 - puddle) * (1.0 - dirt.gum);
	if (rain > 0.0 && dist < 34.0 && damp > 0.0) {
		float k = (1.0 - smoothstep(16.0, 34.0, dist)) * rain * smoothstep(0.97, 0.995, n.y); // rings lie on still water only
		vec2 r = ripple(uv * 5.3, TIME, 0.0) + ripple(uv * 4.4 + 0.5, TIME * 1.13, 19.0) + ripple(uv * 3.7 + 0.25, TIME * 0.87, 41.0);
		nx += r * k * (puddle * 0.28 + damp * 0.11);
	}
	// slow standing-water wobble
	nx += (texture(soft_tex, uv * 0.13).rg - 0.5) * 0.035 * puddle;
	// long thin swells smear reflections into streaks
	nx += (texture(soft_tex, uv * vec2(0.9, 0.35) + TIME * 0.015).rg - 0.5) * 0.15 * damp;

	// standing water mirrors the neon far more than real water would: that is the look
	ALBEDO = mix(mix(col, vec3(0.24, 0.24, 0.27), damp * 0.5), vec3(0.2, 0.21, 0.24), puddle);
	EMISSION = (col * 0.7 + 0.004) * city_spill(wpos) * flatness * (1.0 - puddle * 0.7);
	ALBEDO *= 1.0 - 2.4 * puddle * (1.0 - puddle); // no pale rim, see slab.gdshader
	float rough = mix(0.45 - agg.b * 0.2, 0.15 + agg.b * 0.13, damp);
	rough = mix(rough, 0.17, seam * 0.7);
	rough = mix(rough, 0.16, max(dirt.gum, dirt.marks * 0.6));
	// broken up by the rain: a clean mirror cut the coloured walls behind into flat tiles on the street
	ROUGHNESS = mix(rough, 0.068, puddle); // from about 0.15 up the engine drops the reflection and the street goes grey
	ROUGHNESS = mix(ROUGHNESS, 0.86, dry);
	SPECULAR = mix(0.4, 0.6, damp) * (1.0 - 0.6 * dry);
	AO = 1.0; // written so that a contact shadow (a decal) can take it down
	METALLIC = max(puddle * 0.92, damp * 0.45);
	vec3 wn = bump(n, t, b, nx);
	float shine = max(puddle * 1.5, max(damp * 0.75, 0.46)) * flatness * (1.0 - 0.9 * dry);
	shine = mix(shine, min(shine, 0.7), fight_ground(wpos));
	ALBEDO *= 1.0 - 0.2 * min(shine, 1.0);
	// standing water gives the signs back whole; the damp round it breaks them up
	vec2 broken = (texture(noise_tex, wpos.xz * 0.61 + 0.2).rg - 0.47) * 2.2 * damp * (1.0 - puddle);
	EMISSION += sign_smear(wpos, CAMERA_POSITION_WORLD, nx + broken) * shine * 1.6 * (1.0 - seam * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	float stage = fight_ground(wpos) * step(0.95, normalize(wnrm).y); // the flat he is fought on sits a step down
	// greyer and darker than anybody on it, more so while they are at it: the men are the colour in the picture
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.55, 0.15))), 0.3 * stage) * (1.0 - (0.2 + 0.1 * (1.0 - mirror_kept()) / 0.55) * stage);
	EMISSION = mix(EMISSION, vec3(dot(EMISSION, vec3(0.3, 0.55, 0.15))), 0.3 * stage) * (1.0 - 0.15 * stage);
	float edge = arena_edge(wpos);
	ALBEDO *= mix(vec3(1.0), vec3(0.42, 0.48, 0.66), edge);
	EMISSION *= mix(vec3(1.0), vec3(0.3, 0.4, 0.62), edge);
	float held = contact_dark(wpos, n);
	if (held > 0.0) {
		ALBEDO *= 1.0 - held * 0.75;
		EMISSION *= 1.0 - held * 0.92;
		METALLIC *= 1.0 - held;
		SPECULAR *= 1.0 - held * 0.85;
		ROUGHNESS = mix(ROUGHNESS, 0.95, held);
		AO = 1.0 - held * 0.7;
	}
}
