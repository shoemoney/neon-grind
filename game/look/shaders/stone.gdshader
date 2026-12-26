shader_type spatial;
// Concrete, stone tiles and brick that never open up: one text, see light.gdshaderinc.
#include "res://look/shaders/common.gdshaderinc"
#include "res://look/shaders/detail.gdshaderinc"
#include "res://look/shaders/wet.gdshaderinc"
#include "res://look/shaders/ground.gdshaderinc"
uniform int kind = 0; // 0 slab, 1 brick
uniform vec3 base_color : source_color = vec3(0.23, 0.23, 0.25);
uniform sampler2D agg_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // stone grain at board height
uniform float tile_size = 0.0; // > 0: stone tiles with grout joints
uniform float wet = 0.5;
uniform float wear = 1.0;
uniform vec3 brick_a : source_color = vec3(0.3, 0.11, 0.08);
uniform vec3 brick_b : source_color = vec3(0.16, 0.07, 0.07);
#include "res://look/shaders/brick.gdshaderinc"
#include "res://look/shaders/vert.gdshaderinc"

void fragment() {
	if (kind == 0) {
		// Concrete (poured, board lines, tie holes) and large stone plaza tiles.
		vec3 n = normalize(wnrm);
		vec2 uv; vec3 t; vec3 b;
		dom_axis(wpos, n, uv, t, b);
		float floor_k = smoothstep(0.7, 0.95, n.y);
		vec4 big = texture(noise_tex, uv * 0.047 + 0.11);
		vec4 mid = texture(noise_tex, uv * 0.23);
		vec4 soft = texture(soft_tex, uv * 0.31);
		vec3 col = base_color * (0.72 + big.r * 0.35 + soft.b * 0.3 - 0.1);
		col *= 0.93 + mid.b * 0.14;
		vec2 nx = (soft.rg * 2.0 - 1.0) * 0.22;
		float rough = 0.72;
		vec2 fw = fwidth(uv);
		float joint = 0.0;
		if (tile_size > 0.0) {
			vec2 g = uv / tile_size;
			g.x += 0.5 * mod(floor(g.y), 2.0);
			vec3 h = hash32(floor(g));
			vec2 d = (abs(fract(g) - 0.5) - 0.5) * tile_size;
			joint = max(aa_line(d.x, 0.012, fw.x), aa_line(d.y, 0.012, fw.y));
			col *= 0.8 + h.x * 0.38;
			col = mix(col, col * vec3(0.9, 0.95, 1.1), h.y);
			col += vec3(0.05) * smoothstep(0.78, 0.95, mid.g) * soft.b;
			nx += (h.yz - 0.5) * 0.02;
			rough = 0.55 + h.z * 0.15;
		} else {
			// form lines every 1.2 m and tie holes on walls, saw cuts on floors
			float ly = (fract(uv.y / mix(1.2, 3.0, floor_k)) - 0.5) * mix(1.2, 3.0, floor_k);
			float lx = (fract(uv.x / mix(2.4, 3.0, floor_k)) - 0.5) * mix(2.4, 3.0, floor_k);
			joint = max(aa_line(ly, 0.008, fw.y), aa_line(lx, 0.008, fw.x));
			vec2 hp = vec2((fract(uv.x / 1.2) - 0.5) * 1.2, (fract(uv.y / 1.2 + 0.5) - 0.5) * 1.2);
			float hole = (1.0 - smoothstep(0.022, 0.03 + fw.x, length(hp))) * (1.0 - floor_k) * wear;
			col *= 1.0 - hole * 0.7;
		}
		// stains, drips on walls and wheel scuffs on floors
		float stain = smoothstep(0.55, 0.85, texture(noise_tex, uv * 0.13 + 0.7).g);
		col *= 1.0 - stain * 0.3 * wear;
		float drip = texture(noise_tex, vec2(uv.x * 0.55, uv.y * 0.035)).g;
		col *= 1.0 - smoothstep(0.5, 0.8, drip) * 0.4 * (1.0 - floor_k) * wear;
		float scuff = smoothstep(0.66, 0.86, texture(noise_tex, vec2(uv.x * 0.07 + uv.y * 0.03, uv.y * 0.9)).g) * smoothstep(0.5, 0.7, big.g);
		col = mix(col, col * 0.4, scuff * floor_k * wear);
		col *= 1.0 - joint * 0.6;
		float dist = length(wpos - CAMERA_POSITION_WORLD);
		float near = 1.0 - smoothstep(5.0, 16.0, dist);
		Dirt dirt = street_dirt(uv);
		float grit = texture(noise_tex, uv * 1.9).b;
		col *= 1.0 + (grit - 0.5) * 0.5 * near;
		col *= 1.0 - dirt.marks * 0.55 * floor_k * wear;
		col = mix(col, vec3(0.018, 0.016, 0.018), dirt.gum * 0.8 * floor_k * wear);
		col = mix(col, vec3(0.42, 0.41, 0.38), dirt.fleck * 0.3 * wear);
		col *= 1.0 - dirt.crack * 0.65 * wear;
		nx += (texture(soft_tex, uv * 3.7).rg - 0.5) * 0.45 * near;
		if (near > 0.0) {
			vec4 grain = texture(agg_tex, uv * 1.15);
			vec4 chip = texture(agg_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 3.3);
			nx += ((grain.rg - 0.5) * 0.2 + (chip.rg - 0.5) * 0.12) * near;
			col *= 1.0 + ((grain.b - 0.5) * 0.35 + (chip.b - 0.5) * 0.25) * near;
		}
		rough = mix(rough, 0.22, max(dirt.gum, dirt.marks * 0.7) * floor_k);
		// wet film: darker, glossier, pooling in patches
		float dry = dry_ground(wpos, n);
		float here = wet * soak(wpos) * (1.0 - dry);
		float film = smoothstep(0.48, 0.68, big.r * 0.7 + mid.r * 0.3) * floor_k * here;
		// small tiles are polished granite, big ones honed stone, everything else matte concrete
		float polish = tile_size > 0.0 ? (tile_size < 1.0 ? 1.0 : 0.62) : 0.12;
		col *= mix(0.68, 1.0, smoothstep(0.12, 0.6, polish)); // poured concrete stays below the rider in value
		col *= 1.0 - here * mix(0.42, 0.08, polish) - film * (1.0 - polish) * 0.25;
		rough = mix(rough, mix(0.52, 0.12, polish), here * 0.8 * mix(0.5, 1.0, floor_k));
		rough = mix(rough, mix(0.2, 0.05, polish), smoothstep(0.0, 0.6, film));
		nx *= 1.0 - film * 0.9;
		// pooled water is pushed towards a mirror so neon streaks across the stone
		float mirror = clamp((film * 0.9 + polish * polish * 0.18 * floor_k) * polish, 0.0, 0.68);
		col *= 1.0 + 0.3 * dry;
		mirror *= 1.0 - dry;
		rough = mix(rough, 0.8, dry);
		// real puddles with a damp margin: near mirrors against the matte stone around them
		float level_k = smoothstep(0.93, 0.995, n.y) * smoothstep(0.25, 0.5, here);
		float kerb = kerb_water(wpos, n) * (1.0 - dry);
		vec2 pool = pooling(uv, here * 0.82 + kerb * 0.8) * max(level_k, smoothstep(0.0, 0.3, kerb));
		nx = mix(nx, swell(uv) + rain_rings(uv, dist) * 0.24, pool.x);
		nx += rain_rings(uv, dist) * (0.1 * pool.y + 0.05 * film * polish * smoothstep(0.97, 0.995, n.y)) * (1.0 - pool.x); // drops ring in the damp film too
		rough = mix(rough + (mid.g - 0.5) * 0.22 * floor_k, min(rough, 0.2), pool.y);
		rough = mix(max(rough, 0.2 * film), 0.13, sqrt(pool.x)); // smooth before it mirrors: the other way round every puddle wore a pale outline
		col *= 1.0 - pool.y * 0.3;
		mirror = mix(mirror * (1.0 - pool.y * 0.6), 0.8, pool.x * pool.x);
		joint *= 1.0 - pool.x;
		ALBEDO = mix(col, vec3(0.2, 0.21, 0.24), mirror);
		ALBEDO *= 1.0 - 2.4 * pool.x * (1.0 - pool.x); // half mirror, half stone is brighter than either: without this every puddle has a pale rim
		METALLIC = mirror;
		AO = 1.0;
		EMISSION = col * city_spill(wpos) * floor_k * 0.45 * (1.0 - mirror);
		ROUGHNESS = clamp(rough + joint * 0.2, 0.03, 1.0);
		SPECULAR = 0.45;
		vec3 wn = bump(n, t, b, nx);
		if (wpos.x < -108.0) {
			EMISSION += col * bank_light(wpos, wn);
		}
		float shine = max(max(pool.x * 1.55, pool.y * 0.85), 0.58 + 0.35 * film) * smoothstep(0.93, 0.995, n.y) * smoothstep(0.15, 0.35, wet) * (1.0 - 0.9 * dry);
		shine = mix(shine, min(shine, 0.7), fight_ground(wpos));
		ALBEDO *= 1.0 - 0.3 * min(shine, 1.0);
		vec2 broken = (texture(noise_tex, wpos.xz * 0.61 + 0.2).rg - 0.47) * 2.2 * max(pool.y, film) * (1.0 - pool.x);
		EMISSION += sign_smear(wpos, CAMERA_POSITION_WORLD, nx + broken) * shine * 2.0 * (1.0 - joint * 0.85);
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else {
		vec3 n = normalize(wnrm);
		vec2 uv; vec3 t; vec3 b;
		dom_axis(wpos, n, uv, t, b);
		vec3 col; vec2 nx; float rough;
		brick_surface(uv, fwidth(uv), brick_a, brick_b, col, nx, rough);
		float dist = length(wpos - CAMERA_POSITION_WORLD);
		float floor_k = smoothstep(0.93, 0.995, n.y);
		float dry = dry_ground(wpos, n);
		vec2 pool = pooling(uv, 0.6 + kerb_water(wpos, n) * 0.8) * floor_k * (1.0 - dry);
		nx = mix(nx * (1.0 - 0.6 * floor_k), swell(uv) + rain_rings(uv, dist) * 0.16, pool.x);
		rough = mix(mix(rough, rough * 0.6, floor_k), 0.17, pool.y);
		rough = mix(rough, 0.04, pool.x);
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(1.15, 0.98, 1.0), floor_k * 0.55); // paving, not a red wall lying down
		col *= 1.0 - pool.y * 0.3;
		float mirror = max(pool.x * 0.8, pool.y * 0.25);
		ALBEDO = mix(col, vec3(0.2, 0.21, 0.24), mirror);
		METALLIC = mirror;
		AO = 1.0;
		EMISSION = col * city_spill(wpos) * floor_k * 0.55 * (1.0 - mirror);
		SPECULAR = 0.5;
		ROUGHNESS = mix(rough, 0.85, dry);
		float shine = max(max(pool.x * 1.55, pool.y * 0.85), 0.55) * floor_k * (1.0 - 0.9 * dry);
		shine = mix(shine, min(shine, 0.7), fight_ground(wpos));
		ALBEDO *= 1.0 - 0.22 * min(shine, 1.0);
		EMISSION += sign_smear(wpos, CAMERA_POSITION_WORLD, nx) * shine * 2.6;
		NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
	}
	float stage = fight_ground(wpos) * step(0.95, normalize(wnrm).y); // the flat he is fought on sits a step down
	// greyer and darker than anybody on it, more so while they are at it: the men are the colour in the picture
	ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.55, 0.15))), 0.3 * stage) * (1.0 - (0.2 + 0.1 * (1.0 - mirror_kept()) / 0.55) * stage);
	EMISSION = mix(EMISSION, vec3(dot(EMISSION, vec3(0.3, 0.55, 0.15))), 0.3 * stage) * (1.0 - 0.15 * stage);
	float edge = arena_edge(wpos);
	ALBEDO *= mix(vec3(1.0), vec3(0.42, 0.48, 0.66), edge);
	EMISSION *= mix(vec3(1.0), vec3(0.3, 0.4, 0.62), edge);
	float held = contact_dark(wpos, normalize(wnrm));
	if (held > 0.0) { // under a wheel or a sole: no light of its own, no mirror
		ALBEDO *= 1.0 - held * 0.75;
		EMISSION *= 1.0 - held * 0.92;
		METALLIC *= 1.0 - held;
		SPECULAR *= 1.0 - held * 0.85;
		ROUGHNESS = mix(ROUGHNESS, 0.95, held);
		AO = 1.0 - held * 0.7;
	}
}
