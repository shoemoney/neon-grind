shader_type spatial;
// Whole building skins on world position: windows with parallax rooms, ground floor shops, grime.
// style: 0 glass curtain wall, 1 concrete brutalist, 2 old brick, 3 corporate black and gold.
#include "common.gdshaderinc"
uniform int style = 0;
uniform float lights = 1.0;
uniform float street_glow = 1.0; // coloured light spilling up the walls from the street
#include "brick.gdshaderinc"
#include "vert.gdshaderinc"

vec3 room_tint(float h) {
	if (h < 0.2) return vec3(1.0, 0.5, 0.16);
	if (h < 0.42) return vec3(1.0, 0.68, 0.34);
	if (h < 0.56) return vec3(1.0, 0.84, 0.58);
	if (h < 0.74) return vec3(0.45, 0.76, 1.0);
	if (h < 0.86) return vec3(1.0, 0.22, 0.62);
	if (h < 0.93) return vec3(0.2, 0.95, 0.85);
	return vec3(0.85, 0.88, 0.95);
}

// Box room of size (w, h, depth) entered at p through the window plane; returns a shade per surface.
vec3 room(vec2 p, vec2 size, vec3 dir, vec3 rnd) {
	float depth = 2.2 + rnd.z * 2.0;
	vec3 o = vec3(p, 0.0);
	dir = sign(dir) * max(abs(dir), vec3(1e-4));
	vec3 tt = (vec3(dir.x > 0.0 ? size.x : 0.0, dir.y > 0.0 ? size.y : 0.0, depth) - o) / dir;
	float k = min(tt.x, min(tt.y, tt.z));
	vec3 q = o + dir * k;
	float d = clamp(q.z / depth, 0.0, 1.0);
	float s;
	if (k == tt.z) { // back wall with furniture silhouettes and a doorway
		s = 0.55;
		vec2 f = q.xy / size;
		s *= 1.0 - 0.7 * step(abs(f.x - 0.2 - rnd.x * 0.6), 0.16) * step(f.y, 0.22 + rnd.y * 0.25);
		s *= 1.0 - 0.45 * step(abs(f.x - 0.8 + rnd.y * 0.5), 0.07) * step(f.y, 0.7);
		s += 0.6 * step(abs(f.x - rnd.z), 0.09) * step(abs(f.y - 0.62), 0.07);
		s *= 0.65 + 0.6 * f.y;
		s *= 1.0 - 0.55 * step(fract(f.y * 4.0 + rnd.x), 0.28) * step(f.y, 0.7) * step(0.3, fract(q.x * 0.6 + rnd.y)) * step(3.8, size.x);
	} else if (k == tt.y) {
		if (dir.y > 0.0) { // ceiling with lamp panel
			vec2 c = vec2(q.x / size.x - 0.5, q.z / depth - 0.5);
			s = 0.5 + 2.2 * step(abs(c.x), 0.22) * step(abs(c.y), 0.14);
		} else {
			s = 0.22;
		}
	} else {
		s = 0.38 * (1.0 - d * 0.4);
	}
	return vec3(s);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec2 fw = fwidth(uv);
	vec3 col; vec2 nx = vec2(0.0); float rough; float metal = 0.0; float spec = 0.45;
	vec3 emit = vec3(0.0);
	vec4 big = texture(noise_tex, uv * 0.061);
	vec4 soft = texture(soft_tex, uv * 0.37);
	if (abs(n.y) > 0.6) { // roof: wet tar and gravel
		col = vec3(0.03, 0.032, 0.04) * (0.6 + big.r + texture(noise_tex, uv * 0.7).b * 0.5);
		float pool = smoothstep(0.55, 0.65, big.g);
		rough = mix(0.6, 0.06, pool);
		nx = (soft.rg - 0.5) * 0.3 * (1.0 - pool);
	} else {
		vec2 cell = vec2(1.7, 3.5); vec4 win = vec4(0.03, 0.97, 0.16, 0.97); // x0 x1 y0 y1
		float lit_ratio = 0.28;
		if (style == 1) { cell = vec2(3.0, 3.4); win = vec4(0.2, 0.8, 0.34, 0.76); lit_ratio = 0.33; }
		else if (style == 2) { cell = vec2(2.4, 3.2); win = vec4(0.22, 0.78, 0.24, 0.82); lit_ratio = 0.35; }
		else if (style == 3) { cell = vec2(1.4, 4.0); win = vec4(0.1, 0.9, 0.04, 0.9); lit_ratio = 0.27; }
		float face = floor(dot(wpos, n) * 0.37 + 0.173) + dot(floor(n * 1.3 + 0.5), vec3(17.0, 0.0, 41.0));
		// every frontage gets its own proportions, stone colour, occupancy and lamp temperature
		vec3 bld = hash32(vec2(face, 7.7));
		vec3 bld2 = hash32(vec2(face, 19.3));
		cell.x *= 0.75 + bld.x * 0.8;
		cell.y *= 0.9 + bld.y * 0.22;
		win.xy = clamp(win.xy + vec2(1.0, -1.0) * (bld.z - 0.5) * 0.16, vec2(0.02), vec2(0.98));
		if (style != 0) win.zw += vec2((bld2.x - 0.5) * 0.14, (bld2.y - 0.5) * 0.14);
		lit_ratio *= bld2.z < 0.35 ? 0.3 : 0.6 + bld2.x * 0.6;
		bool shop = wpos.y < 4.2 && style != 3;
		if (shop) { cell = vec2(4.0, 4.05); win = vec4(0.08, 0.92, 0.06, 0.72); lit_ratio = 0.36; }
		vec2 g = vec2(uv.x, wpos.y - (shop ? 0.15 : 0.0)) / cell;
		vec2 id = floor(g);
		vec2 f = fract(g);
		vec2 gw = fw / cell;
		vec3 rnd = hash32(id + vec2(face * 7.13, face * 3.71));
		vec3 rnd2 = hash32(id * 1.7 + vec2(31.0 + face, 5.0));
		// lit offices come in horizontal runs on glass towers
		float run = style == 0 ? hash12(vec2(floor((id.x + rnd2.y) / 4.0), id.y + face)) : rnd.x;
		float lit = step(run, lit_ratio) * lights;
		float px = max(gw.x, gw.y);
		float wm = aa_step(win.x, f.x, gw.x) * aa_step(-win.y, -f.x, gw.x) * aa_step(win.z, f.y, gw.y) * aa_step(-win.w, -f.y, gw.y);
		float area = (win.y - win.x) * (win.w - win.z);
		wm = mix(wm, area, smoothstep(0.25, 0.7, px));

		// wall
		if (style == 0) {
			col = vec3(0.085, 0.09, 0.11) * (0.8 + rnd2.z * 0.4); rough = 0.22; metal = 0.5;
			float spandrel = 1.0 - aa_step(0.13, f.y, gw.y);
			col = mix(col, vec3(0.05, 0.055, 0.07), spandrel * (1.0 - smoothstep(0.2, 0.6, px)));
		} else if (style == 1) {
			col = vec3(0.23, 0.215, 0.21) * (0.7 + big.r * 0.5 + soft.b * 0.3);
			rough = 0.6;
			nx = (soft.rg * 2.0 - 1.0) * 0.3;
			float band = aa_line((f.y - 0.06) * cell.y, 0.2, fw.y);
			col = mix(col, col * 1.5, band);
			nx.y += aa_line((f.y - 0.01) * cell.y, 0.07, fw.y) * -0.8 + aa_line((f.y - 0.13) * cell.y, 0.06, fw.y) * 0.7;
			col *= 1.0 - 0.35 * aa_line((fract(wpos.y / 0.85) - 0.5) * 0.85, 0.008, fw.y);
			col *= 1.0 - 0.6 * aa_line((f.x - 0.5) * cell.x - cell.x * 0.5, 0.012, fw.x);
		} else if (style == 2) {
			float r2;
			brick_surface(uv, fw, vec3(0.36, 0.14, 0.09), vec3(0.2, 0.1, 0.08), col, nx, r2);
			rough = r2;
		} else {
			col = vec3(0.012, 0.012, 0.015); rough = 0.14; metal = 0.6;
			float fin = aa_line((f.x - 0.5) * cell.x - cell.x * 0.5, 0.07, fw.x) + aa_line((f.x - 0.5) * cell.x + cell.x * 0.5, 0.07, fw.x);
			float band = aa_line((f.y - 0.96) * cell.y, 0.06, fw.y);
			float gm = max(clamp(fin, 0.0, 1.0), band);
			col = mix(col, vec3(0.75, 0.52, 0.2), gm);
			metal = mix(metal, 1.0, gm); rough = mix(rough, 0.24, gm);
			nx.x += sign(f.x - 0.5) * -fin * 0.4;
			wm *= 1.0 - gm;
		}
		vec3 stone = bld.y < 0.3 ? vec3(0.62, 0.7, 0.86) : (bld.y < 0.55 ? vec3(1.08, 0.94, 0.8) : (bld.y < 0.75 ? vec3(0.55) : vec3(1.0)));
		if (style != 3) col *= stone;
		// streaked grime under sills, rain darkening near the ground
		float streak = smoothstep(0.5, 0.82, texture(noise_tex, vec2(uv.x * 0.62, wpos.y * 0.028 + face * 0.1)).g);
		col *= 1.0 - streak * (style == 0 ? 0.25 : 0.55);
		rough = mix(rough, 0.18, smoothstep(0.45, 0.75, big.g) * 0.7);
		col *= 0.55 + 0.45 * smoothstep(0.0, 2.5, wpos.y);

		// frames and mullions
		vec2 wf = (f - win.xz) / max(win.yw - win.xz, vec2(0.01)); // 0..1 inside the window
		vec2 wsize = (win.yw - win.xz) * cell;
		float frame = max(aa_line(min(wf.x, 1.0 - wf.x) * wsize.x, 0.06, fw.x), aa_line(min(wf.y, 1.0 - wf.y) * wsize.y, 0.06, fw.y));
		if (style == 2 && !shop) frame = max(frame, max(aa_line((wf.x - 0.5) * wsize.x, 0.035, fw.x), aa_line((wf.y - 0.62) * wsize.y, 0.035, fw.y)));
		if (shop) frame = max(frame, aa_line((fract(wf.x * 3.0) - 0.5) * wsize.x / 3.0 - wsize.x / 6.0, 0.035, fw.x));
		frame *= 1.0 - smoothstep(0.08, 0.3, px);
		if (!shop && (style == 1 || style == 2)) { // light stone sill and lintel
			float sill = aa_line((f.y - win.z + 0.035) * cell.y, 0.09, fw.y) * aa_step(win.x - 0.04, f.x, gw.x) * aa_step(-win.y - 0.04, -f.x, gw.x);
			float lintel = aa_line((f.y - win.w - 0.04) * cell.y, 0.1, fw.y) * aa_step(win.x - 0.04, f.x, gw.x) * aa_step(-win.y - 0.04, -f.x, gw.x);
			col = mix(col, vec3(0.19, 0.18, 0.19) * (0.6 + soft.b), max(sill, lintel));
			nx.y += sill * 0.5 - lintel * 0.3;
		}

		if (wm > 0.001) {
			vec3 tint = room_tint(rnd.y);
			if (style == 3) tint = rnd.y < 0.8 ? vec3(1.0, 0.7, 0.32) : vec3(0.8, 0.85, 1.0);
			float power = lit * (0.45 + rnd.z * rnd.z * 1.5) * (style == 3 ? 0.65 : 1.0);
			if (shop) power = lit * (0.6 + rnd.z * 0.7);
			else power *= mix(0.55, 1.0, smoothstep(5.0, 18.0, wpos.y)); // keep the wall behind the lines quiet
			tint = mix(tint, bld.x < 0.6 ? vec3(1.0, 0.74, 0.46) : vec3(0.62, 0.78, 1.0), 0.45);
			if (rnd2.x > 0.965) power *= 0.55 + 0.45 * step(0.25, hash12(vec2(floor(TIME * 7.0), id.x + id.y * 13.0)));
			// interior mapping, faded to its average once a window is only a few pixels
			float detail = 1.0 - smoothstep(0.12, 0.34, px);
			vec3 inside = vec3(0.5);
			if (detail > 0.0) {
				vec3 v = wpos - CAMERA_POSITION_WORLD;
				vec3 dir = vec3(dot(v, t), dot(v, b), dot(v, -n));
				inside = mix(inside, room(f * cell, cell, dir, rnd2), detail);
			}
			vec3 e = tint * inside * power;
			if (lit < 0.5) e = vec3(0.012, 0.016, 0.035) * inside * lights;
			// blinds pulled down from the top
			float bh = (style == 3 || shop) ? 0.0 : step(0.45, rnd2.y) * rnd2.z * 0.85;
			float blind = aa_step(1.0 - bh, wf.y, fw.y / wsize.y) * detail;
			float slat = mix(0.55 + 0.45 * aa_line(fract(wf.y * wsize.y / 0.11) - 0.5, 0.28, fw.y / 0.11), 0.8, smoothstep(0.02, 0.06, fw.y));
			e = mix(e, tint * power * 0.38 * slat, blind);
			vec3 gcol = vec3(0.012, 0.015, 0.024) + vec3(0.02, 0.014, 0.03) * smoothstep(0.4, 0.8, texture(noise_tex, uv * 0.09 + 0.3).r);
			if (shop && lit < 0.5) { // rolled steel shutter
				float rib = fract(wpos.y / 0.14);
				float ribk = 1.0 - smoothstep(0.02, 0.06, fw.y);
				gcol = vec3(0.07, 0.075, 0.09) * (0.6 + soft.b) * (1.0 - streak * 0.5);
				gcol *= 1.0 - smoothstep(0.55, 0.8, texture(noise_tex, uv * 0.21).g) * 0.6;
				nx = vec2(0.0, (rib - 0.5) * 0.8 * ribk);
				e = vec3(0.0);
				metal = 0.6; rough = 0.35;
			}
			float m = wm * (1.0 - frame);
			col = mix(col, gcol, m);
			if (!(shop && lit < 0.5)) {
				rough = mix(rough, 0.07, m); metal = mix(metal, 0.0, m); spec = mix(spec, 0.8, m);
				nx = mix(nx, (rnd2.xy - 0.5) * 0.02, m);
			}
			emit = e * m * 1.35;
		}
		col = mix(col, vec3(0.02, 0.022, 0.028) + (style == 3 ? vec3(0.05, 0.03, 0.01) : vec3(0.0)), frame * wm);
		nx += sign(wf - 0.5) * frame * wm * -0.25;
		if (shop) { // sign strip above the shopfronts
			float strip = aa_step(0.8, f.y, gw.y) * aa_step(-0.87, -f.y, gw.y) * aa_step(0.1, f.x, gw.x) * aa_step(-0.9, -f.x, gw.x);
			if (rnd2.y > 0.6) emit += room_tint(fract(rnd2.z * 3.7)) * strip * lights * 1.3;
			col *= 1.0 - 0.5 * aa_line((f.y - 0.96) * cell.y, 0.14, fw.y);
		}
	}
	if (abs(n.y) <= 0.6) {
		float h = max(wpos.y, 0.0);
		emit += (col + 0.012) * city_spill(wpos) * street_glow * (exp(-h * 0.16) * 0.9 + 0.14);
	}
	// three depth planes: crisp foreground, a dimmer midground, then towers lifted into pale haze
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float mid = smoothstep(28.0, 75.0, dist);
	float far = smoothstep(85.0, 210.0, dist);
	vec3 haze = city_spill(wpos * vec3(1.0, 0.0, 1.0));
	haze = mix(haze, vec3(dot(haze, vec3(0.33))), 0.45);
	emit /= 1.0 + max(max(emit.r, max(emit.g, emit.b)) - 0.9, 0.0); // soft knee
	emit *= 1.0 - mid * 0.35 - far * 0.45;
	emit += haze * (mid * 0.012 + far * (0.055 + 0.05 * exp(-max(wpos.y, 0.0) * 0.04)));
	col *= 1.0 - far * 0.6;
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emit;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
