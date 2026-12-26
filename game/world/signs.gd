class_name Signs
extends RefCounted
## Materials, lettering and signage. Everything is emitted into a MeshKit so signs batch by material.

const LOOK := "res://look/look.gd"
const Plain := preload("res://look/plain.gd")
const Tags := preload("res://world/tags.gd")
const ADS := "res://assets/tex/ads/"
const CITY_TEX := "res://assets/tex/city/"
const STREET := "res://assets/models/street/street_props"
const LOGO_NEON := "res://assets/tex/ads/logo_neon.png"
const FONT_BIG := "res://assets/fonts/BlackOpsOne-Regular.ttf"
const FONT := "res://assets/fonts/ChakraPetch-Bold.ttf"
const BLUE := Color("19b5ff")
const MAGENTA := Color("ff2e88")
const AMBER := Color("ffb020")
const TEAL := Color("2effd0")
const RED := Color("ff3040")
const WHITE := Color("eaf4ff")
const NEONS: Array[Color] = [BLUE, MAGENTA, AMBER, TEAL, RED, WHITE]
const NEON_IDS: PackedStringArray = ["neon_blue", "neon_magenta", "neon_amber", "neon_teal", "neon_red", "neon_white"]

## Varied tower skins. COLOR: r = style, g = window scale, b = seed, a = share of lit windows.
const SHADER_TOWER := """
shader_type spatial;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	int style = int(COLOR.r * 8.0 + 0.5);
	float k = 0.5 + COLOR.g * 2.0;
	float seed = COLOR.b * 37.0;
	float lit_share = COLOR.a;
	vec2 uv = vec2(dot(wp.xz, vec2(-wn.z, wn.x)), wp.y);
	vec2 cell = vec2(2.6, 3.6) * k;
	vec4 win = vec4(0.18, 0.82, 0.25, 0.8);
	vec3 wall = vec3(0.07, 0.072, 0.09);
	float rough = 0.55;
	float metal = 0.1;
	if (style == 0) { cell = vec2(5.5 * k, 3.6); win = vec4(0.0, 1.0, 0.45, 0.82); wall = vec3(0.045, 0.055, 0.075); rough = 0.25; metal = 0.5; }
	else if (style == 1) { cell = vec2(2.0 * k, 11.0 * k); win = vec4(0.36, 0.64, 0.06, 0.94); wall = vec3(0.11, 0.1, 0.11); }
	else if (style == 2) { cell = vec2(2.2, 2.9) * k; win = vec4(0.27, 0.73, 0.3, 0.72); wall = vec3(0.13, 0.09, 0.085); }
	else if (style == 3) { cell = vec2(9.0 * k, 7.0 * k); win = vec4(0.05, 0.6, 0.48, 0.53); wall = vec3(0.025, 0.027, 0.04); rough = 0.35; metal = 0.35; }
	else if (style == 4) { cell = vec2(1.6 * k, 4.2); win = vec4(0.1, 0.9, 0.08, 0.86); wall = vec3(0.012, 0.011, 0.012); rough = 0.16; metal = 0.6; }
	else if (style == 5) { cell = vec2(4.2 * k, 5.0); win = vec4(0.3, 0.7, 0.4, 0.66); wall = vec3(0.14, 0.055, 0.03); rough = 0.65; }
	vec2 g = uv / cell + vec2(seed, 0.0);
	vec2 id = floor(g);
	vec2 f = fract(g);
	vec2 fw = fwidth(g);
	float m = smoothstep(win.x - fw.x, win.x + fw.x, f.x) * (1.0 - smoothstep(win.y - fw.x, win.y + fw.x, f.x))
			* smoothstep(win.z - fw.y, win.z + fw.y, f.y) * (1.0 - smoothstep(win.w - fw.y, win.w + fw.y, f.y));
	float avg = (win.y - win.x) * (win.w - win.z);
	float far = smoothstep(0.3, 0.8, max(fw.x, fw.y));
	// whole rooms, and mostly on floors somebody is using
	float room = h(vec2(floor((id.x + h(vec2(id.y, seed)) * 4.0) / 4.0), id.y + seed));
	float used = step(h(vec2(id.y, seed + 5.0)), lit_share);
	float lit = used * step(room, 0.7) + (1.0 - used) * step(room, 0.04);
	float power = mix(lit * (0.5 + 0.6 * h(vec2(floor(id.x / 4.0), id.y) + seed)), lit_share * 0.55, far);
	float tone = h(vec2(floor(id.y / 6.0), seed + 3.0));
	vec3 tint = tone < 0.45 ? vec3(1.0, 0.62, 0.28) : (tone < 0.75 ? vec3(0.4, 0.72, 1.0) : vec3(1.0, 0.82, 0.62));
	if (h(id + seed + 9.0) > 0.93) tint = vec3(1.0, 0.2, 0.6);
	if (style == 4) tint = vec3(1.0, 0.7, 0.3);
	if (style == 5) tint = vec3(1.0, 0.45, 0.12);
	float cover = mix(m, avg, far);
	// calm down the storeys that sit right behind the skate lines
	float low = mix(0.22, 1.0, smoothstep(7.0, 16.0, wp.y));
	float side = step(abs(wn.y), 0.5);
	vec3 col = wall * (0.85 + 0.3 * h(vec2(floor(uv.x / 7.0), seed)));
	col *= 1.0 - 0.35 * step(f.y, 0.06) * (1.0 - far);
	if (style == 4) {
		float trim = max(step(f.x, 0.06), step(f.y, 0.04)) * (1.0 - far);
		col = mix(col, vec3(0.8, 0.55, 0.2), trim);
		metal = mix(metal, 1.0, trim);
	}
	if (style == 5) col *= 0.75 + 0.25 * step(0.5, fract(uv.x * 1.6)) * (1.0 - far) + 0.12 * far;
	ALBEDO = mix(col, vec3(0.02, 0.03, 0.05), cover * side);
	ROUGHNESS = mix(rough, 0.08, cover * side);
	METALLIC = metal;
	vec2 wf = (f - win.xz) / max(win.yw - win.xz, vec2(0.01));
	float bars = 1.0 - 0.75 * (1.0 - far) * max(step(abs(fract(wf.x * 3.0) - 0.5), 0.05), step(abs(wf.y - 0.7), 0.03));
	float room_fade = mix(0.3 + 0.9 * smoothstep(0.0, 1.0, wf.y) * (0.6 + 0.4 * h(floor(vec2(wf.x * 3.0, id.y)) + id)), 0.8, far);
	vec3 e = tint * power * cover * room_fade * bars * 0.95 * low;
	if (style == 3) e += vec3(0.1, 0.5, 0.9) * step(0.985, fract(uv.x / (cell.x * 2.0) + seed)) * 0.6 * low;
	EMISSION = e * side;
}
"""

const NOISE := """
float h21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
"""

## Everything far away that keeps its own haze, so the silhouette survives the city fog.
enum Far { LAND, BEAM, WORKS }
const SHADER_FAR := """
shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://look/shaders/knee.gdshaderinc"
uniform int kind = 0;
uniform float hush = 0.0;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float shade = abs(dot(wn, normalize(vec3(0.5, 0.35, 0.79))));
	if (kind == 0) {
		// distant landmarks. COLOR.a = window dots
		vec3 col = base * (0.55 + 0.45 * shade) * (0.75 + 0.5 * smoothstep(20.0, 220.0, wp.y));
		// a real curtain wall from afar: floors in use, rooms lit in runs, piers every six bays, dark plant floors
		vec2 uv = vec2(dot(wp.xz, vec2(-wn.z, wn.x)), wp.y) / vec2(1.9, 3.4);
		float side = step(abs(wn.y), 0.5);
		vec2 id = floor(uv);
		float pier = step(fract(uv.x / 6.0), 0.16);
		float plant = step(fract(uv.y / 14.0), 0.075);
		float used = h(vec2(id.y, floor(uv.x / 48.0)));
		float run = h(vec2(floor(uv.x / 3.0 + used * 7.0), id.y));
		// how it is glazed goes by the building: runs of rooms, bright ribbons right round a floor, tall slots, or single windows
		float own = h(floor(COLOR.rg * 61.0) + floor(COLOR.b * 61.0));
		vec2 hold = vec2(step(0.14, fract(uv.x)), step(0.34, fract(uv.y)) * step(fract(uv.y), 0.88));
		if (own > 0.75) { run = h(vec2(floor(uv.x / 11.0), id.y)); hold.x = 1.0; hold.y = step(0.5, fract(uv.y)) * step(fract(uv.y), 0.86); }
		else if (own > 0.5) { run = h(vec2(id.x, floor(uv.y / 4.0 + used))); hold = vec2(step(0.55, fract(uv.x)), step(0.06, fract(uv.y / 4.0))); }
		else if (own > 0.25) { run = h(id + 3.0); hold = vec2(step(0.3, fract(uv.x)) * step(fract(uv.x), 0.72), step(0.4, fract(uv.y)) * step(fract(uv.y), 0.8)); }
		// lights out over whole parts of the front
		used *= step(0.3, h(floor(uv / vec2(13.0, 9.0) + used)));
		float lit = step(1.0 - COLOR.a * (used > 0.72 ? 1.25 : 0.12), run) * hold.x * hold.y;
		lit *= (1.0 - pier) * (1.0 - plant) * side * step(0.001, COLOR.a);
		vec3 lamp = mix(vec3(1.0, 0.62, 0.3), vec3(0.45, 0.7, 1.0), step(0.62, h(vec2(id.y, 3.0))));
		col *= 1.0 + side * step(0.001, COLOR.a) * (pier * 0.7 - plant * 0.55 - 0.25 * step(fract(uv.y), 0.3) * (1.0 - pier));
		col += lamp * lit * 0.24 * (0.4 + 0.6 * fract(uv.y));
		vec3 haze = vec3(0.035, 0.022, 0.07);
		ALBEDO = mix(col, haze, 0.18 + 0.3 * (1.0 - smoothstep(10.0, 90.0, wp.y)));
		float back = hush * smoothstep(55.0, 85.0, wp.x) * smoothstep(-55.0, -85.0, wp.z);
		// behind the throne its gold goes out and turns to cold steel: Voss is the only gold up there
		ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.3, 0.55, 0.15)) * vec3(0.75, 0.9, 1.3), back) * (1.0 - 0.95 * back);
	} else if (kind == 1) {
		ALBEDO = calm(base * COLOR.a * 4.0, length(VERTEX)) * (1.0 - hush * smoothstep(55.0, 85.0, wp.x) * smoothstep(-55.0, -85.0, wp.z));
	} else {
		// cranes and containers round the Yard: plain paint up close, sunk in the haze by the time you stand in the plaza,
		// so each district keeps its own horizon
		vec3 col = base * (0.5 + 0.5 * shade);
		col = mix(vec3(dot(col, vec3(0.3, 0.5, 0.2))), col, 0.72) * 0.6;
		ALBEDO = mix(col, vec3(0.016, 0.012, 0.036), 0.94 * smoothstep(100.0, 165.0, length(VERTEX)));
	}
}
"""

## Everything that glows by itself and fogs like the street around it.
enum Lamp { GLOW, LINE, LIFT, BEACON, HOVER, LCD }
const SHADER_LAMP := """
shader_type spatial;
render_mode unshaded;
#include "res://look/shaders/knee.gdshaderinc"
uniform int kind = 0;
uniform float reach = 0.0;
uniform float hush = 0.0;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex2 : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wp;
varying vec3 tone;
float h(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tone = COLOR.rgb;
	if (kind == 1) {
		// bars and dots of the parts. Never thinner than a pixel and a half: a line that would break into crawling
		// dots far away is drawn that wide and as much dimmer
		if (reach > 0.0) {
			// street clutter leaves one by one, by its own distance, not a whole cell at a time
			VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
		}
		vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		// only through a lens: SDFGI and the shadow maps draw this with a flat camera of their own, where this sum does not
		// hold and blew the bars up without end. On a Mac that froze the game for good (High quality, every launch).
		float px = PROJECTION_MATRIX[3][3] < 0.5 ? length(at) * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) : 0.0;
		vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
		vec3 grow = max(vec3(1.0), vec3(px * 1.5) / max(size, vec3(1e-3)));
		VERTEX *= grow;
		tone *= 1.0 / max(grow.x, max(grow.y, grow.z)) * (1.0 - hush * smoothstep(55.0, 85.0, MODEL_MATRIX[3].x) * smoothstep(-55.0, -85.0, MODEL_MATRIX[3].z));
	} else if (kind == 2) {
		// lift cars: UV.x = travel in metres, UV.y = phase
		VERTEX.y += (1.0 - abs(fract(TIME * 2.2 / max(UV.x, 1.0) + UV.y) * 2.0 - 1.0)) * UV.x;
	} else if (kind == 4) {
		// things that fly a lane. INSTANCE_CUSTOM: r = lane length, g = speed, b = start offset, a = tone.
		// COLOR.a: 0 painted hull (rgb), otherwise a light of that strength
		float run = mod(TIME * INSTANCE_CUSTOM.g + INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.r);
		VERTEX.y += sin(TIME * 0.8 + INSTANCE_CUSTOM.b) * 0.25;
		// hull shaded as if lit by the street below and the sky above
		float under = clamp(-NORMAL.y, 0.0, 1.0);
		float over = clamp(NORMAL.y, 0.0, 1.0);
		vec3 hull = COLOR.rgb * (0.35 + 0.5 * over + 0.25 * abs(NORMAL.x)) * mix(vec3(1.0), vec3(1.5, 0.7, 0.75), INSTANCE_CUSTOM.a) + vec3(0.02, 0.05, 0.09) * under;
		tone = COLOR.a > 0.01 ? COLOR.rgb * COLOR.a * 4.0 : hull;
		VERTEX.x += run;
	}
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	if (kind == 0) {
		float dist = length(VERTEX);
		// a tired tube here and there: long steady spells, then a stutter
		float stutter = 0.0;
		if (wp.y > 2.7 && dist < 80.0) {
			vec3 cell = floor(wp / vec3(4.5, 1.6, 4.5));
			float who = h(cell);
			if (who > 0.955) {
				stutter = step(0.55, h(vec3(floor(TIME * 0.45 + who * 9.0), cell.xz))) * step(0.42, h(vec3(floor(TIME * 19.0), cell.zx)));
			}
		}
		ALBEDO = calm(paint * COLOR.a * 4.0, dist) * (1.0 - 0.85 * stutter);
	} else if (kind == 1 || kind == 4) {
		ALBEDO = tone;
	} else if (kind == 2) {
		ALBEDO = paint * 2.2;
	} else if (kind == 3) {
		float phase = fract(TIME * 0.6 + floor(wp.x / 3.0) * 0.137 + floor(wp.z / 3.0) * 0.291);
		ALBEDO = paint * (phase < 0.25 ? 6.0 : 0.15);
	} else {
		// big LED walls: the advert drifts, tears and re-syncs; two adverts trade places every seven seconds behind a slow wipe
		float cycle = fract(TIME / 14.0);
		float second = smoothstep(0.45, 0.5, cycle) - smoothstep(0.95, 1.0, cycle);
		float swap = step(UV.x + (UV.y - 0.5) * 0.2, second * 1.3 - 0.15 + step(0.999, second));
		vec2 uv = UV;
		float t = floor(TIME * 9.0);
		float burst = step(0.86, h2(vec2(floor(TIME * 0.7), 3.0)));
		float row = floor(uv.y * 18.0);
		uv.x += (h2(vec2(row, t)) - 0.5) * 0.16 * step(0.72, h2(vec2(t, row))) * burst;
		float phase = fract(TIME * 0.05);
		uv = (uv - 0.5) * (1.0 - 0.07 * sin(phase * 6.2832)) + 0.5;
		uv.x += 0.02 * sin(TIME * 0.23);
		vec2 off = vec2(0.006 * burst, 0.0);
		vec3 first = vec3(texture(tex, uv + off).r, texture(tex, uv).g, texture(tex, uv - off).b);
		vec3 next = vec3(texture(tex2, uv + off).r, texture(tex2, uv).g, texture(tex2, uv - off).b);
		vec3 c = mix(first, next, swap);
		vec2 led = fract(UV * vec2(150.0, 84.0)) - 0.5;
		float dots = mix(1.0 - smoothstep(0.3, 0.55, length(led)), 0.75, smoothstep(0.3, 0.9, fwidth(UV.x) * 150.0));
		float wipe = smoothstep(0.03, 0.0, abs(UV.y - fract(TIME * 0.21))) * 0.5;
		ALBEDO = c * dots * 1.55 + wipe * vec3(0.2, 0.5, 0.9);
	}
}
"""

## Everything the city adds as light, in one shader: the engine translates each text for seconds at the first launch,
## so shapes with the same render modes share one and pick by kind.
enum Add { SPOT, TRAIL, POOL, CONE, FLAME, STREAM, HOLO }
const SHADER_ADD := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled; // fog on an additive surface is added light: it drew every far lamp cone as a pale tent
uniform int kind = 0;
uniform vec3 tint : source_color;
uniform sampler2D tex : source_color, filter_linear_mipmap;
varying vec3 wp;
varying vec3 tone;
varying float seed;
%s
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tone = vec3(0.0);
	seed = 0.0;
	if (kind == 1) {
		// INSTANCE_CUSTOM as for Lamp.HOVER
		VERTEX.x += mod(TIME * INSTANCE_CUSTOM.g + INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.r);
		tone = COLOR.rgb * COLOR.a;
	} else if (kind == 4) {
		seed = floor(wp.x * 0.05) + floor(wp.z * 0.05) * 7.0;
	}
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	if (kind == 0) {
		// searchlights into the cloud. UV.y 0 at the far end
		float a = UV.y * UV.y * pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
		ALBEDO = tint * a * 0.22;
	} else if (kind == 1) {
		// head and tail light streaks behind the flying lanes. UV.x 0 at the car, 1 at the tip; UV.y across
		float across = max(0.0, 1.0 - abs(UV.y - 0.5) * 2.0);
		ALBEDO = tone * pow(1.0 - UV.x, 2.0) * across * across;
	} else if (kind == 2) {
		float a = max(0.0, 1.0 - length(UV - 0.5) * 2.0);
		a *= a;
		// wet stone takes light in patches: dry islands, bright films, dark joints
		if (a < 0.006) { discard; }
		float film = vnoise(wp.xz * 1.4);
		vec2 slab = abs(fract(wp.xz / vec2(1.21, 1.3)) - 0.5);
		float near = 1.0 - smoothstep(18.0, 40.0, length(VERTEX));
		a *= mix(0.8, 0.25 + 1.25 * smoothstep(0.25, 0.75, film), 0.85);
		a *= 1.0 - 0.5 * near * step(0.488, max(slab.x, slab.y));
		ALBEDO = paint * COLOR.a * a;
	} else if (kind == 3) {
		// soft shaft: brightest under the lamp head, silhouette melts away, gone when near or far
		float a = pow(1.0 - UV.y, 2.0) * smoothstep(0.0, 0.15, 1.0 - UV.y) * 0.45;
		a *= pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 3.5);
		a *= smoothstep(3.0, 9.0, length(VERTEX)) * (1.0 - smoothstep(16.0, 38.0, length(VERTEX)));
		ALBEDO = paint * COLOR.a * a;
	} else if (kind == 4) {
		// a gas flare burning in the wind, on a card. UV.y 1 at the burner
		float h = 1.0 - UV.y;
		float t = TIME * 2.4 + seed;
		float n = vnoise(vec2(UV.x * 3.0 + seed, h * 3.2 - t));
		float fine = vnoise(vec2(UV.x * 9.0, h * 8.0 - t * 1.9));
		float x = UV.x - 0.5 + (n - 0.5) * 0.55 * h;
		float wide = 0.05 + 0.3 * smoothstep(0.0, 0.3, h) * pow(max(0.0, 1.0 - h), 0.6);
		float body = 1.0 - smoothstep(0.35, 1.0, abs(x) / wide);
		body *= 1.0 - smoothstep(0.5, 0.95, h + (fine - 0.5) * 0.7);
		body *= smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x) * smoothstep(0.0, 0.03, h);
		vec3 hot = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.62, 0.2), body * (1.0 - h * 0.8));
		ALBEDO = hot * body * COLOR.a * 2.0 * (1.0 - 0.85 * smoothstep(100.0, 165.0, length(VERTEX)));
	} else if (kind == 5) {
		// traffic crawling along a far road
		float x = UV.x * 9.0 - TIME * 0.35;
		float car = smoothstep(0.55, 1.0, fract(x)) * step(0.4, fract(sin(floor(x) * 91.7) * 4375.5));
		float core = pow(max(0.0, 1.0 - abs(UV.y - 0.5) * 2.0), 3.0);
		ALBEDO = paint * car * core * 2.6;
	} else {
		vec4 t = texture(tex, UV);
		float scan = 0.6 + 0.4 * step(0.45, fract(wp.y * 3.2 - TIME * 1.7));
		float flick = 0.9 + 0.1 * sin(TIME * 23.0) * sin(TIME * 7.3);
		// a sign for people far away: it thins out before it can stand between the rider and the line
		ALBEDO = t.rgb * t.a * scan * flick * 1.25 * smoothstep(14.0, 40.0, length(VERTEX));
	}
}
"""

## Layers of assets/tex/city/walls_*.webp, in the order tools/walls.py packs them.
const WALLS: PackedStringArray = ["brick", "whitebrick", "darkbrick", "rust", "ribbed", "concrete", "damaged", "plaster", "iron", "oldiron", "sheet", "plate", "shutter", "marble", "tile", "stone"]

## Every painted surface. COLOR.a = 1: plain panel; otherwise (layer + 0.5) / 32 picks a wall material from the arrays
## and the colour tints it. Rain streaks, rust bloom and a wet foot at street level go over both.
const SHADER_WALL := """
shader_type spatial;
uniform sampler2DArray walls_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray walls_n : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
varying vec3 wn;
const float SPAN[16] = float[](2.0, 2.5, 1.6, 3.0, 4.0, 3.2, 3.2, 3.4, 2.0, 2.2, 2.6, 3.4, 2.4, 3.2, 1.3, 4.5);
%s
uniform float reach = 0.0;
void vertex() {
	if (reach > 0.0) {
		// street clutter leaves one by one, by its own distance, not a whole cell at a time
		VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float flat_ = step(0.7, abs(wn.y));
	vec3 side = normalize(vec3(wn.z, 0.0, -wn.x) + vec3(1e-5, 0.0, 0.0));
	vec2 uv = mix(vec2(dot(wp, side), wp.y), wp.xz, flat_);
	float grain = vnoise(uv * 5.0);
	float streak = smoothstep(0.52, 0.85, vnoise(vec2(uv.x * 2.4, uv.y * 0.16))) * (1.0 - flat_);
	float wet = max(1.0 - smoothstep(0.3, 3.0, wp.y), flat_) * smoothstep(0.35, 0.75, vnoise(uv * 0.9));
	vec3 col;
	METALLIC = 0.1;
	if (COLOR.a < 0.9) {
		int layer = int(COLOR.a * 32.0);
		vec3 q = vec3(uv.x, -uv.y, 0.0) / SPAN[layer];
		q.z = float(layer);
		vec3 tex = texture(walls_d, q).rgb;
		vec3 nr = texture(walls_n, q).rgb;
		// tint x levelled photo; the biggest scale of variation hides the repeat
		col = base * tex * 2.5 * (0.72 + 0.56 * vnoise(uv * 0.21 + 3.0));
		col *= 1.0 - streak * 0.45;
		if (flat_ > 0.5 && length(VERTEX) < 60.0 && (wp.y < 0.4 || abs(wp.y - 6.0) < 0.05)) {
			// pavement: every slab its own age, dark joints, a crack here and there, stains and old gum
			vec2 g = uv / vec2(1.21, 1.3);
			g.x += 0.5 * mod(floor(g.y), 2.0);
			vec2 id = floor(g);
			vec2 f = abs(fract(g) - 0.5);
			float close = 1.0 - smoothstep(14.0, 38.0, length(VERTEX));
			float age = h21(id + 3.0);
			col *= 0.62 + 0.7 * age;
			col = mix(col, col * vec3(1.12, 1.0, 0.82), step(0.7, h21(id + 9.0)));
			float crack = close > 0.0 ? smoothstep(0.02, 0.0, abs(vnoise(uv * 1.7 + 11.0) - 0.5)) * step(0.55, h21(id + 5.0)) : 0.0;
			col *= 1.0 - close * (0.7 * step(0.487, max(f.x, f.y)) + 0.6 * crack);
			float stain = smoothstep(0.56, 0.78, vnoise(uv * 0.55 + 20.0) * 0.7 + grain * 0.3);
			col *= 1.0 - 0.62 * stain;
			vec2 spot = fract(uv * 1.35) - 0.5;
			vec2 where_ = vec2(h21(floor(uv * 1.35)), h21(floor(uv * 1.35) + 4.0)) - 0.5;
			col *= 1.0 - close * 0.5 * (1.0 - smoothstep(0.03, 0.05, length(spot - where_ * 0.7))) * step(0.6, h21(floor(uv * 1.35) + 8.0));
			wet = max(wet, stain * 0.9);
		}
		vec2 n = nr.xy * 2.0 - 1.0;
		vec3 b = mix(vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, -1.0), flat_);
		vec3 t = mix(side, vec3(1.0, 0.0, 0.0), flat_);
		float near = 1.0 - smoothstep(30.0, 90.0, length(VERTEX));
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + (t * n.x + b * n.y) * 1.1 * near), 0.0)).xyz);
		float polish = layer == 13 ? 0.35 : (layer == 14 ? 0.55 : 1.0);
		ROUGHNESS = mix(clamp(nr.z * polish, 0.12, 0.95), 0.14, wet * 0.7);
		METALLIC = (layer >= 8 && layer <= 12) || layer == 3 ? 0.35 : 0.05;
	} else {
		float panel = h21(floor(uv / vec2(2.6, 3.3)) + floor(wp.xz / 17.0));
		float rust = smoothstep(0.66, 0.82, vnoise(uv * 0.23 + 7.0)) * vnoise(uv * 2.0);
		col = base * (0.8 + panel * 0.42) * (0.9 + grain * 0.2);
		col *= 1.0 - streak * 0.5;
		col = mix(col, vec3(0.07, 0.025, 0.01), rust * 0.55);
		col *= 1.0 - 0.28 * smoothstep(0.045, 0.0, abs(fract(uv.y / 3.3) - 0.02)) * (1.0 - flat_);
		ROUGHNESS = mix(0.78 - panel * 0.25, 0.14, wet);
	}
	ALBEDO = col * (1.0 - wet * 0.3);
}
"""

## A shop behind glass, ray cast into the rooms tools/rooms.py renders. COLOR rgb = tint, a = (room + 0.5) / 32.
## The room is a box 4.2 m deep; counters and people sit on a card 1.35 m in, so both slide past the frame as you ride by.
const SHADER_ROOM := """
shader_type spatial;
render_mode cull_back, specular_disabled; // a street lamp a metre from the pane burnt a white sun into it
uniform sampler2DArray back : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray front : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 wp;
varying flat vec3 axis_x;
varying flat vec3 axis_y;
varying flat vec3 axis_z;
varying flat vec2 size;
const vec3 ROOM = vec3(4.8, 3.0, 4.2);
const float EYE = 4.0;
varying flat vec3 centre;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	axis_x = MODEL_MATRIX[0].xyz / size.x;
	axis_y = MODEL_MATRIX[1].xyz / size.y;
	axis_z = normalize(MODEL_MATRIX[2].xyz);
	centre = MODEL_MATRIX[3].xyz;
}
vec2 project(vec3 q) {
	vec2 c = (q.xy - ROOM.xy * 0.5) * EYE / (EYE + q.z);
	return clamp(vec2(c.x / ROOM.x + 0.5, 0.5 - c.y / ROOM.y), vec2(0.002), vec2(0.998));
}
void fragment() {
	// room units: the opening always shows the full height, wide panes stretch the room a little, narrow ones crop it
	float k = size.y / ROOM.y;
	float wide = max(k, size.x / ROOM.x);
	vec3 scale = vec3(1.0 / wide, 1.0 / k, 1.0 / k);
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * size;
	vec3 v = wp - CAMERA_POSITION_WORLD;
	vec3 d = vec3(dot(v, axis_x), dot(v, axis_y), -dot(v, axis_z)) * scale;
	d = mix(vec3(1e-4), d, step(vec3(1e-4), abs(d)));
	vec3 o = vec3(p * scale.xy + ROOM.xy * 0.5, 0.0);
	vec3 t = (step(vec3(0.0), d) * ROOM - o) / d;
	vec3 q = o + d * min(t.x, min(t.y, t.z));
	float layer = floor(COLOR.a * 32.0);
	vec2 dx = dFdx(UV) * vec2(size.x * scale.x / ROOM.x, 1.0);
	vec2 dy = dFdy(UV) * vec2(size.x * scale.x / ROOM.x, 1.0);
	vec3 col = textureGrad(back, vec3(project(q), layer), dx, dy).rgb;
	// somebody crosses the back of the shop now and then
	float who = fract(sin(dot(floor(centre.xz * 0.7), vec2(12.98, 78.23))) * 4375.5);
	vec3 b = o + d * (2.7 / d.z);
	float path = mod(TIME * (0.5 + 0.3 * who) + who * 17.0, 13.0) - 4.0;
	path = who > 0.5 ? path : ROOM.x - path;
	vec2 m = vec2(b.x - path, b.y);
	float step_ = sin(TIME * 5.5 + who * 9.0);
	float man = 1.0 - smoothstep(0.1, 0.13, length(m - vec2(0.0, 1.62)));
	man = max(man, (1.0 - smoothstep(0.17, 0.2, abs(m.x))) * step(0.85, m.y) * step(m.y, 1.47));
	man = max(man, (1.0 - smoothstep(0.06, 0.09, min(abs(m.x - step_ * 0.22 * (0.9 - m.y)), abs(m.x + step_ * 0.22 * (0.9 - m.y))))) * step(m.y, 0.9));
	if (d.z > 0.0 && b.x > 0.0 && b.x < ROOM.x && b.y > 0.0) {
		col = mix(col, col * 0.16 + vec3(0.012, 0.012, 0.018), man);
	}
	vec3 c = o + d * (1.35 / d.z);
	c.x += sin(TIME * 1.1 + who * 20.0) * 0.03 * smoothstep(0.9, 1.7, c.y);
	if (d.z > 0.0 && c.x > 0.0 && c.x < ROOM.x && c.y > 0.0 && c.y < ROOM.y) {
		vec4 f = textureGrad(front, vec3(project(c), layer), dx, dy);
		col = mix(col, f.rgb, smoothstep(0.35, 0.65, f.a));
	}
	float sheen = smoothstep(0.8, 1.0, fract((p.x + p.y * 0.6) / 2.9));
	ALBEDO = vec3(0.01, 0.014, 0.02);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	float buzz = 1.0 - 0.7 * step(0.86, who) * step(0.62, fract(sin(floor(TIME * 13.0) * 12.9 + who * 50.0) * 437.5)) * step(0.5, fract(TIME * 0.13 + who * 3.0));
	EMISSION = col * COLOR.rgb * buzz + sheen * vec3(0.012, 0.018, 0.03);
}
"""

## Leaf clusters on cards, swaying. COLOR = tint.
const SHADER_LEAF := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic;
uniform float reach = 0.0;
varying flat float tone;
void vertex() {
	if (reach > 0.0) {
		// street clutter leaves one by one, by its own distance, not a whole cell at a time
		VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	}
	vec3 at = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.3 + at.x * 0.7 + at.z) * 0.035 + sin(TIME * 3.1 + at.z * 2.0) * 0.012;
	VERTEX.xy += vec2(sway, sway * 0.4) * (UV.y < 0.5 ? 1.0 : 0.4);
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.15, 1.0, 0.1, 0.0)).xyz);
	tone = 0.62 + 0.6 * fract(sin(dot(at.xz + at.y, vec2(12.9898, 78.233))) * 43758.5453);
}
void fragment() {
	vec4 t = texture(card, UV);
	// a card stands for a ball of leaves: it is lit as one, bright on the crown side, dark underneath and in the middle
	vec2 at = UV * 2.0 - 1.0;
	NORMAL = normalize(vec3(at.x, -at.y, 0.0) * 0.9 + vec3(0.0, 0.0, 0.55) + NORMAL * 0.5);
	t.rgb *= tone * (0.62 + 0.85 * smoothstep(0.0, 1.0, length(at)));
	// night foliage: muted, darker towards the inside of the clump
	ALBEDO = mix(vec3(dot(t.rgb, vec3(0.3, 0.6, 0.1))), t.rgb, 1.0) * pow(COLOR.rgb, vec3(2.2)) * (0.45 + 0.75 * (1.0 - UV.y));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.45;
	BACKLIGHT = t.rgb * 0.08;
}
"""

## Where the rider has been (city_life.gd). gust(p): how hard the air he moved hits p, 0..1.
const WAKE := """
uniform vec4 wake[10];
float gust(vec3 p, float reach) {
	float g = 0.0;
	for (int i = 0; i < 10; i++) {
		g = max(g, wake[i].w * smoothstep(reach, reach * 0.2, distance(p, wake[i].xyz)));
	}
	return min(g, 1.0);
}
"""

## Light things that move in the air, seen from both sides.
enum Flutter { CLOTH, PAPER, BIRD }
const SHADER_FLUTTER := """
shader_type spatial;
render_mode cull_disabled;
uniform int kind = 0;
varying vec3 wp;
varying float shade; // cloth: how hard it blows, paper and birds: how pale
%s
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (kind == 0) {
		// cloth hung from its top edge: awnings, tarpaulins, washing. UV.y 0 where it is fixed, 1 at the free edge
		float along = wp.x + wp.z;
		shade = gust(wp, 5.5);
		float idle = sin(TIME * 1.7 + along * 0.9) * 0.05 + sin(TIME * 3.3 + along * 2.3) * 0.02;
		float hit = shade * (0.3 + 0.24 * sin(TIME * 17.0 + along * 2.6));
		vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 push = (n * 0.55 + vec3(0.0, 0.8, 0.0)) * (idle + hit) * UV.y * UV.y;
		VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
	} else if (kind == 1) {
		// litter. Lies on the pavement until somebody rides by, then lifts, tumbles and settles where it was
		vec3 at = MODEL_MATRIX[3].xyz;
		float seed = fract(at.x * 7.13 + at.z * 3.71);
		float g = gust(at, 3.4);
		float lift = g * (0.5 + 1.3 * seed);
		float a = TIME * (5.0 + seed * 6.0) + seed * 40.0;
		float turn = g * a;
		vec3 v = VERTEX;
		v.y += abs(v.x) * (0.12 + 0.5 * g * (0.5 + 0.5 * sin(a * 2.0)));
		float size = length(MODEL_MATRIX[0].xyz);
		v.xz *= size;
		v.y *= size;
		v.yz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * v.yz;
		float away = distance(at + vec3(0.0, lift, 0.0), CAMERA_POSITION_WORLD);
		float near = (1.0 - smoothstep(55.0, 70.0, away)) * smoothstep(1.4, 3.2, away);
		vec3 flat_x = MODEL_MATRIX[0].xyz / size;
		vec3 flat_z = normalize(MODEL_MATRIX[2].xyz);
		VERTEX = inverse(mat3(MODEL_MATRIX)) * ((flat_x * v.x + vec3(0.0, v.y, 0.0) + flat_z * v.z) * near + vec3(sin(a) * g * 0.7, lift + 0.12 * g * sin(a * 1.7), cos(a * 0.8) * g * 0.7));
		shade = 0.75 + 0.25 * sin(turn);
	} else {
		// pigeons. INSTANCE_CUSTOM: r = how hard it flaps, 0 sitting; g = phase
		float flap = INSTANCE_CUSTOM.r;
		float out_ = UV.x;
		float beat = sin(TIME * 27.0 + INSTANCE_CUSTOM.g * 40.0);
		if (flap < 0.01) {
			VERTEX.x *= mix(1.0, 0.25, step(0.01, out_));
			VERTEX.y += 0.02 * max(0.0, sin(TIME * 3.0 + INSTANCE_CUSTOM.g * 60.0)) * step(VERTEX.z, -0.1);
		} else {
			VERTEX.y += out_ * out_ * 0.3 * mix(0.35, beat, flap);
		}
		shade = 0.35 + 0.65 * fract(INSTANCE_CUSTOM.g * 7.0);
	}
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	if (kind == 0) {
		float fold = 0.8 + 0.2 * sin((wp.x + wp.z) * 7.0 + UV.y * 2.0 + shade * 4.0 * sin(TIME * 9.0));
		ALBEDO = paint * fold * (1.0 - 0.3 * UV.y);
		ROUGHNESS = 0.85;
		BACKLIGHT = ALBEDO * 0.6;
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
	} else if (kind == 1) {
		float print_ = step(0.12, UV.x) * step(UV.x, 0.88) * step(0.45, fract(UV.y * 17.0)) * step(UV.y, 0.72) * step(0.3, fract(floor(UV.y * 17.0) * 0.377 + UV.x * 1.7));
		ALBEDO = paint * shade * (1.0 - 0.2 * print_) * 0.7;
		ROUGHNESS = 0.9;
		BACKLIGHT = ALBEDO * 0.4;
	} else {
		ALBEDO = mix(vec3(0.1, 0.11, 0.14), vec3(0.5, 0.52, 0.56), shade) * (1.0 - UV.x * 0.4);
		EMISSION = ALBEDO * 0.1;
		ROUGHNESS = 0.7;
	}
}
"""

## Rain water that lies or runs: near mirrors with a crawl of their own.
enum Wet { GUTTER, PUDDLE }
const SHADER_WET := """
shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform int kind = 0;
varying vec3 wp;
%s
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (kind == 0) {
		// running along the kerb. UV.y runs across: 0 at the kerb. COLOR.a = 1 along x, 0 along z
		vec2 p = COLOR.a > 0.5 ? wp.xz : wp.zx;
		float a = vnoise(vec2(p.x * 2.2 - TIME * 0.9, p.y * 9.0));
		float b = vnoise(vec2(p.x * 5.0 - TIME * 1.7, p.y * 15.0 + 4.0));
		vec2 slope = vec2(a - 0.5, b - 0.5) * 0.5;
		NORMAL = normalize((VIEW_MATRIX * vec4(COLOR.a > 0.5 ? vec3(slope.x, 1.0, slope.y) : vec3(slope.y, 1.0, slope.x), 0.0)).xyz);
		ALBEDO = vec3(0.006, 0.009, 0.014) + vec3(0.05, 0.06, 0.075) * smoothstep(0.72, 0.95, a * b * 2.0);
		ROUGHNESS = 0.05;
		SPECULAR = 0.8;
		float reach = 0.35 + 0.65 * smoothstep(0.3, 0.7, vnoise(vec2(p.x * 0.35, 3.0)));
		ALPHA = 0.88 * (1.0 - smoothstep(reach - 0.3, reach, UV.y));
	} else {
		vec2 c = UV * 2.0 - 1.0;
		float shore = 1.0 - length(c) + (vnoise(wp.xz * 1.3) - 0.5) * 0.8 + (vnoise(wp.xz * 4.0) - 0.5) * 0.22;
		shore *= smoothstep(1.0, 0.86, max(abs(c.x), abs(c.y)));
		vec2 cell = floor(wp.xz * 2.4);
		vec2 at = fract(wp.xz * 2.4) - 0.5;
		float age = fract(TIME * 0.9 + h21(cell));
		float ring = sin((length(at) - age * 0.5) * 42.0) * smoothstep(0.09, 0.0, abs(length(at) - age * 0.5)) * (1.0 - age) * step(0.45, h21(cell + floor(TIME * 0.9 + h21(cell))));
		vec2 out_ = normalize(at + 1e-4) * ring * 0.16;
		// his wheels cut a wave that runs to the shore
		float cut = gust(vec3(wp.x, wake[0].y, wp.z), 3.2);
		float swell = (vnoise(wp.xz * 5.0 - TIME * vec2(2.3, 3.1)) + vnoise(wp.xz * 11.0 + TIME * 4.0) - 1.0) * cut;
		out_ += vec2(swell, (vnoise(wp.xz * 6.0 + TIME * 3.0) - 0.5) * cut) * 0.35;
		NORMAL = normalize((VIEW_MATRIX * vec4(out_.x, 1.0, out_.y, 0.0)).xyz);
		ALBEDO = vec3(0.012, 0.016, 0.02);
		ROUGHNESS = 0.03;
		SPECULAR = 0.9;
		// screen reflections skip see-through surfaces: stand in for the lit sky
		float graze = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
		EMISSION = vec3(0.05, 0.11, 0.13) * graze * (0.6 + 0.8 * vnoise(vec2(wp.x * 1.5, wp.z * 0.5))) + vec3(0.05, 0.07, 0.075) * smoothstep(0.25, 0.7, swell);
		ALPHA = smoothstep(0.24, 0.42, shore) * 0.86;
	}
}
"""

enum Veil { STEAM, DRIP, SHADE } ## kinds of look/shaders/veil.gdshaderinc

## Water coming down a face: torn sheets, brightest at the lip. UV.y 0 at the lip, 1 at the foot.
const SHADER_FALL := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_disabled;
varying vec3 wp;
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float u = UV.x * 9.0 + floor(wp.z * 0.2 + wp.x * 0.1);
	float y = UV.y * 26.0;
	float sheet = vnoise(vec2(u * 1.7, y * 0.16 - TIME * 1.5));
	float thread = vnoise(vec2(u * 9.0, y * 0.35 - TIME * 3.4));
	float white = smoothstep(0.45, 0.95, sheet * 0.6 + thread * 0.6) * (0.35 + 0.65 * UV.y);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = tint * 0.25 + vec3(0.25, 0.32, 0.31) * white;
	EMISSION = tint * COLOR.a * (exp(-UV.y * 5.0) + white * 0.3);
	ROUGHNESS = 0.3;
	ALPHA = clamp(0.25 + white * 0.8 + exp(-UV.y * 6.0) * 0.4, 0.0, 1.0) * smoothstep(0.0, 0.05, UV.x) * smoothstep(1.0, 0.95, UV.x);
}
"""

## A window pane with a room behind it. COLOR rgb = lamp tint, a = how lit (0 = dark glass).
const SHADER_PANE := """
shader_type spatial;
varying vec3 wp;
varying flat vec3 axis_x;
varying flat vec3 axis_y;
varying flat vec3 axis_z;
varying flat vec2 size;
varying flat float seed;
%s
uniform float reach = 0.0;
void vertex() {
	if (reach > 0.0) {
		// street clutter leaves one by one, by its own distance, not a whole cell at a time
		VERTEX *= 1.0 - smoothstep(reach * 0.8, reach, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	}
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	axis_x = MODEL_MATRIX[0].xyz / size.x;
	axis_y = MODEL_MATRIX[1].xyz / size.y;
	axis_z = normalize(MODEL_MATRIX[2].xyz);
	seed = h21(MODEL_MATRIX[3].xz * 0.37 + MODEL_MATRIX[3].y * 1.31);
}
void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * size;
	float px = max(fwidth(p.x), fwidth(p.y));
	float detail = 1.0 - smoothstep(0.05, 0.22, px);
	float edge = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
	float cols = max(1.0, floor(size.x / 0.95 + 0.5));
	float cw = size.x / cols;
	float mull = min(abs(fract(p.x / cw + 0.5) - 0.5) * cw, abs(p.y - size.y * 0.72));
	float frame = max(1.0 - smoothstep(0.07, 0.07 + px, edge), (1.0 - smoothstep(0.028, 0.028 + px, mull)) * detail);

	// the room, ray cast behind the glass
	vec3 v = wp - CAMERA_POSITION_WORLD;
	vec3 d = vec3(dot(v, axis_x), dot(v, axis_y), -dot(v, axis_z));
	d = sign(d) * max(abs(d), vec3(1e-4));
	vec3 room = vec3(size.x * 1.15, size.y * 1.1, 2.2 + seed * 1.8);
	vec3 o = vec3(p + vec2(size.x * 0.075, size.y * 0.05), 0.0);
	vec3 t = (vec3(d.x > 0.0 ? room.x : 0.0, d.y > 0.0 ? room.y : 0.0, room.z) - o) / d;
	float k = min(t.x, min(t.y, t.z));
	vec3 q = o + d * k;
	float shade;
	if (k == t.z) {
		vec2 f = q.xy / room.xy;
		shade = 0.5 + 0.35 * f.y;
		shade *= 1.0 - 0.75 * step(abs(f.x - 0.18 - seed * 0.55), 0.14) * step(f.y, 0.3 + fract(seed * 7.0) * 0.25);
		shade *= 1.0 - 0.5 * step(abs(f.x - 0.82 + seed * 0.4), 0.06) * step(f.y, 0.72);
		shade += 0.45 * step(abs(f.x - fract(seed * 13.0)), 0.09) * step(abs(f.y - 0.66), 0.08);
	} else if (k == t.y) {
		shade = d.y > 0.0 ? 0.4 + 2.4 * step(abs(q.x / room.x - 0.5), 0.18) * step(abs(q.z / room.z - 0.45), 0.14) : 0.17;
	} else {
		shade = 0.36 * (1.0 - 0.5 * q.z / room.z);
	}
	shade = mix(0.5, shade, detail);

	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float lit = COLOR.a;
	vec3 inside = tint * shade;
	// curtains from the sides, or slatted blinds from the top
	float u = p.x / size.x;
	float h = p.y / size.y;
	float kind = fract(seed * 5.3);
	if (kind < 0.45) {
		float open_ = 0.08 + 0.3 * fract(seed * 17.0);
		float drape = max(step(u, open_), step(1.0 - open_ * fract(seed * 29.0 + 0.4) * 1.3, u));
		float folds = 0.65 + 0.35 * sin(p.x * 34.0 + seed * 9.0) * detail;
		vec3 cloth = mix(vec3(0.5, 0.12, 0.2), vec3(0.12, 0.3, 0.45), step(0.5, fract(seed * 3.7)));
		cloth = mix(cloth, vec3(0.65, 0.55, 0.38), step(0.7, fract(seed * 11.0)));
		inside = mix(inside, tint * cloth * folds * (0.45 + 0.3 * h), drape);
	} else if (kind < 0.7) {
		float drop = 1.0 - fract(seed * 23.0) * 0.8;
		float slat = mix(0.55, 0.25 + 0.6 * smoothstep(0.2, 0.8, fract(p.y / 0.13)), detail);
		inside = mix(inside, tint * slat * 0.6, step(drop, h));
	}
	float tiny = smoothstep(0.12, 0.35, px);
	frame = mix(frame, 0.35, tiny);
	inside = mix(inside, tint * 0.38, tiny);
	vec3 glow = inside * lit * 1.15 * (0.55 + 0.45 * smoothstep(0.0, 1.0, mix(h, 0.5, tiny)));
	float sheen = smoothstep(0.75, 1.0, fract((p.x + p.y * 0.6) / 3.7 + seed));
	vec3 glass = vec3(0.012, 0.018, 0.03);
	ALBEDO = mix(glass + sheen * vec3(0.015, 0.025, 0.04), vec3(0.05, 0.052, 0.062), frame);
	ROUGHNESS = mix(0.07, 0.55, frame);
	METALLIC = mix(0.45, 0.3, frame);
	float dim = step(lit, 0.01);
	EMISSION = (glow + dim * vec3(0.004, 0.008, 0.018) * shade * (1.0 + sheen * 3.0)) * (1.0 - frame);
}
"""

## Facades of the massing (city_massing.gd). UV = bays, storeys. COLOR rgb = wall, a = (language + share of lit rooms) / 8.
## Five ways to make a window, one per district: 0 curtain wall, 1 shutters, 2 slots, 3 portholes, 4 fins.
## Openings are cut back into the wall and the rooms behind them are ray cast, so both move as you ride past.
const SHADER_FACE := """
shader_type spatial;
uniform float hush = 0.0;
varying vec3 wp;
varying vec3 wn;
%s
const vec2 BAY[5] = vec2[](vec2(1.7, 3.9), vec2(3.0, 3.4), vec2(4.0, 4.4), vec2(3.6, 3.6), vec2(1.5, 4.0));
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float box(vec2 p, vec4 r, vec2 w) {
	vec2 a = smoothstep(r.xy - w, r.xy + w, p) * (1.0 - smoothstep(r.zw - w, r.zw + w, p));
	return a.x * a.y;
}
void fragment() {
	int lang = int(COLOR.a * 8.0);
	float share = fract(COLOR.a * 8.0);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float dist = length(VERTEX);
	float streak = smoothstep(0.5, 0.9, vnoise(vec2(UV.x * 3.1, wp.y * 0.09)));
	if (abs(wn.y) > 0.8 || lang > 4) {
		ALBEDO = base * 0.45;
		ROUGHNESS = 0.6;
	} else {
		vec2 bay = BAY[lang];
		vec2 id = floor(UV);
		vec2 f = fract(UV);
		vec2 w = clamp(fwidth(UV), vec2(0.004), vec2(0.5));
		float detail = 1.0 - smoothstep(0.1, 0.4, max(w.x, w.y));
		w *= 0.7;
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
		vec3 up = cross(wn, t);
		vec3 v = wp - CAMERA_POSITION_WORLD;
		vec3 d = vec3(dot(v, t) / bay.x, dot(v, up) / bay.y, max(-dot(v, wn), 0.02));
		vec2 slide = clamp(d.xy / d.z, vec2(-2.5), vec2(2.5));
		vec4 r = vec4(h21(id + 0.5), h21(id + 7.3), h21(id * 1.7 + 3.1), h21(id.yx + 11.9));
		float hole = 0.0;   // the opening on the face
		float deep = 0.0;   // the same opening one reveal further in
		float on = 0.0;     // this room is lit
		vec3 wall = base;
		vec3 trim = vec3(0.0);
		vec3 lamp = vec3(1.0, 0.8, 0.55);
		float cut = 0.3;
		float span = 1.0;   // bays one room covers
		float own = h21(floor(base.rg * 900.0) + floor(base.b * 900.0) * 3.0); // the same all over one building
		float metal = 0.05;
		float rough = 0.7;
		if (lang == 0) {
			// curtain wall: glass from edge to edge, thin mullions, whole zones of a floor in use, plant floors dark
			cut = 0.14;
			float plant = step(0.93, h21(vec2(id.y, 2.0)));
			// four ways to glaze an office, one to a building: sheet glass, ribbons round the floors, slots up the front, wide frames
			vec4 o = own < 0.3 ? vec4(0.05, 0.2, 0.97, 1.02) : own < 0.55 ? vec4(-1.0, 0.44, 2.0, 0.9) : own < 0.8 ? vec4(0.3, -1.0, 0.76, 2.0) : vec4(0.1, 0.16, 0.9, 0.84);
			hole = box(f, o, w) * (1.0 - plant);
			deep = box(f + slide * cut * detail, o, w);
			float zone = vnoise(vec2(id.x * 0.16 + id.y * 3.7, id.y * 0.61));
			on = step(1.0 - share * 0.75, zone) * step(0.14, h21(vec2(id.y, floor(id.x / 14.0)) + 4.0));
			lamp = mix(vec3(0.62, 0.84, 1.0), vec3(1.0, 0.86, 0.66), step(0.72, h21(vec2(id.y, floor(id.x / 9.0)))));
			span = 3.0;
			wall = mix(base, base * 0.45, plant * step(0.5, fract(f.y * 9.0)));
			metal = 0.5;
			rough = 0.25;
		} else if (lang == 1) {
			// punched windows, no two alike, each with its pair of louvred shutters
			float half_w = 0.13 + 0.08 * r.x;
			float mid = 0.5 + (r.y - 0.5) * 0.16;
			vec4 o = vec4(mid - half_w, 0.2 + 0.1 * r.z, mid + half_w, 0.74 + 0.12 * r.w);
			cut = 0.28;
			float shut = step(0.68, r.w);
			float there = step(0.12, r.z);
			hole = box(f, o, w) * there * (1.0 - shut);
			deep = box(f + slide * cut * detail, o, w);
			// two bays by six storeys are one household: windows, a loggia behind railings, or the blind side of a stair
			float col2 = floor(id.x / 2.0);
			float kind = h21(vec2(col2, floor((id.y + 5.0 * h21(vec2(col2, 2.0))) / 6.0)) + 17.0);
			float loggia = step(kind, 0.24);
			there *= step(kind, 0.86);
			hole *= step(kind, 0.86);
			if (loggia > 0.5) {
				o = vec4(0.04, 0.1, 0.96, 0.92);
				cut = 0.5;
				shut = 0.0;
				there = 1.0;
				float bars = step(f.y, 0.4) * max(step(0.355, f.y), mix(0.4, step(0.66, fract(f.x * 16.0)), detail));
				hole = box(f, o, w) * (1.0 - bars);
				deep = box(f + slide * cut * detail, o, w);
			}
			float home = floor(id.x / 2.0) + floor(id.y / 5.0) * 7.0;
			// whole stretches of a house are asleep, others are up
			float up_ = smoothstep(0.3, 0.7, vnoise(vec2(floor(id.x / 4.0) * 1.7 + 0.3, floor(id.y / 3.0) * 0.83)));
			on = step(1.0 - share * (0.2 + 1.2 * up_), mix(r.x, vnoise(vec2(home * 0.73, id.y * 0.41)), 0.62) + 0.1) * mix(1.0, 0.7, loggia);
			float panel = floor(id.x / 2.0 + floor(id.y / 3.0) * 1.37);
			float pick = h21(vec2(panel, 5.0));
			wall = base * (pick < 0.3 ? vec3(1.0) : pick < 0.5 ? vec3(0.45, 0.95, 0.85) : pick < 0.72 ? vec3(1.35, 1.1, 0.6) : pick < 0.86 ? vec3(0.6, 0.5, 0.62) : vec3(1.25, 0.75, 0.6));
			vec3 leaf = pick < 0.5 ? vec3(0.03, 0.12, 0.1) : vec3(0.16, 0.03, 0.025);
			float louvre = mix(0.7, 0.45 + 0.55 * step(0.4, fract(f.y * 22.0)), detail);
			float leaves = max(box(f, vec4(o.x - half_w - 0.02, o.y, o.x - 0.02, o.w), w), box(f, vec4(o.z + 0.02, o.y, o.z + half_w + 0.02, o.w), w));
			leaves = max(leaves * (1.0 - shut), box(f, o, w) * shut) * there * (1.0 - loggia);
			wall = mix(wall, leaf * louvre * 1.6, leaves);
			wall *= 1.0 - 0.55 * box(f, vec4(o.x - 0.04, o.y - 0.09, o.z + 0.04, o.y - 0.02), w);
			if (kind > 0.86) {
				// blind side: old render coming off the bricks, a pipe down it, sometimes a painted panel
				float bare = smoothstep(0.5, 0.62, vnoise(UV * vec2(1.3, 0.8) + 40.0));
				vec2 br = vec2(UV.x * bay.x / 0.5 + 0.5 * mod(floor(wp.y / 0.18), 2.0), wp.y / 0.18);
				float mortar = max(step(0.9, fract(br.x)), step(0.8, fract(br.y))) * detail;
				wall = mix(wall * 0.85, base * vec3(0.9, 0.6, 0.5) * (1.0 - 0.45 * mortar), bare);
				wall *= 1.0 - 0.5 * box(vec2(fract(UV.x * 0.5) * 2.0, f.y), vec4(0.94, -1.0, 1.04, 2.0), w);
			}
			wall = mix(wall, base * 0.35, step(f.y, 0.05) * detail);
			lamp = r.z < 0.42 ? vec3(1.0, 0.56, 0.24) : r.z < 0.7 ? vec3(1.0, 0.76, 0.42) : r.z < 0.84 ? vec3(1.0, 0.3, 0.42) : vec3(0.42, 0.7, 1.0) * (0.75 + 0.25 * sin(TIME * (3.0 + 4.0 * r.x) + r.y * 30.0));
		} else if (lang == 2) {
			// long slots deep in cast concrete; whole storeys stay blind
			float fl = h21(vec2(id.y, 1.0));
			float seg = floor((UV.x + fl * 9.0) / 5.0);
			float s = fract((UV.x + fl * 9.0) / 5.0) * 5.0;
			float there = step(0.38, fl) * step(h21(vec2(seg, id.y)), 0.66);
			vec4 o = vec4(0.25, 0.5, 4.75, 0.76);
			cut = 0.95;
			hole = box(vec2(s, f.y), o, w) * there;
			deep = box(vec2(s, f.y) + slide * cut * detail, o, w);
			on = step(1.0 - share, h21(vec2(seg + 3.0, id.y)));
			lamp = h21(vec2(seg, id.y + 9.0)) < 0.75 ? vec3(0.62, 1.0, 0.8) : vec3(1.0, 0.8, 0.5);
			span = 5.0;
			wall *= 0.82 + 0.3 * h21(vec2(floor(UV.x / 2.0), id.y));
			wall *= 1.0 - 0.35 * detail * step(fract(f.y * 7.0), 0.1);
			wall *= 1.0 - 0.5 * step(f.y, 0.025);
			float vent = step(0.9, r.x) * (1.0 - there) * box(f, vec4(0.2, 0.3, 0.8, 0.8), w);
			wall *= 1.0 - vent * (0.35 + 0.5 * step(0.5, fract(f.x * 9.0)));
			streak = max(streak, smoothstep(0.3, 0.9, vnoise(vec2(UV.x * 5.0, 1.0))) * there * step(f.y, 0.5) * (f.y + 0.3));
		} else if (lang == 3) {
			// bolted portholes in tin sheets, no two sheets the same rust; now and then a long control room
			float strip = step(0.9, h21(vec2(id.y, 4.0)));
			vec2 c = (f - 0.5) * bay;
			float rad = 0.72 + 0.35 * step(0.7, r.y);
			float col3 = floor(id.x / 3.0);
			float hall = h21(vec2(col3, floor((id.y + 4.0 * h21(vec2(col3, 6.0))) / 4.0)) + 31.0);
			float there = step(r.x, 0.75) * step(hall, 0.3);
			float works = step(0.3, hall) * step(hall, 0.68) * (1.0 - strip); // tall glazing of a machine hall, in small panes
			float e = max(w.x * bay.x, w.y * bay.y);
			vec2 q = c + slide * bay * 0.35 * detail;
			vec4 o = vec4(0.04, 0.3, 0.96, 0.72);
			cut = 0.35;
			hole = mix((1.0 - smoothstep(rad - e, rad + e, length(c))) * there, box(f, o, w), strip);
			deep = mix(1.0 - smoothstep(rad - e, rad + e, length(q)), box(f + slide * cut * detail, o, w), strip);
			on = step(1.0 - share, r.z);
			if (works > 0.5) {
				o = vec4(0.09, 0.12, 0.91, 0.9);
				vec2 g = fract((f - o.xy) / (o.zw - o.xy) * vec2(4.0, 5.0));
				float muntin = mix(0.22, max(step(g.x, 0.1), step(g.y, 0.12)), detail);
				hole = box(f, o, w) * (1.0 - muntin);
				deep = box(f + slide * cut * detail, o, w);
				on = step(1.0 - share * 0.8, h21(vec2(col3, id.y) + 3.0)) * step(0.16, r.y); // a hall is lit from end to end, or not at all
			}
			lamp = r.w < 0.6 ? vec3(1.0, 0.5, 0.16) : r.w < 0.8 ? vec3(1.0, 0.24, 0.5) : vec3(1.0, 0.74, 0.4);
			float k = h21(floor(vec2(id.x / 2.0, id.y)) + 2.2);
			wall = base * (k < 0.35 ? vec3(1.0) : k < 0.6 ? vec3(0.5, 0.52, 0.55) : k < 0.82 ? vec3(1.5, 0.95, 0.5) : vec3(0.65, 0.4, 0.5));
			wall *= mix(0.85, 0.65 + 0.45 * smoothstep(0.1, 0.9, abs(fract(f.x * 9.0) - 0.5) * 2.0), detail);
			wall *= 1.0 - 0.5 * step(f.y, 0.04);
			float ring = there * (1.0 - strip) * smoothstep(rad + 0.26 + e, rad + 0.26 - e, length(c));
			wall = mix(wall, vec3(0.09, 0.06, 0.045) * (1.0 + 1.2 * step(0.7, cos(atan(c.y, c.x) * 8.0)) * detail), ring);
			metal = 0.35;
			rough = 0.6;
		} else {
			// narrow glass running up between gilded fins, five storeys at a time
			float tall = 5.0;
			float y = UV.y / tall + 0.13;
			vec4 o = vec4(0.3, 0.05 / tall * 5.0, 0.86, 0.94);
			cut = 0.5;
			vec2 g = vec2(f.x, fract(y));
			vec2 gw = vec2(w.x, w.y / tall);
			hole = box(g, o, gw);
			deep = box(g + vec2(slide.x, slide.y / tall) * cut * detail, o, gw);
			float col = floor(id.x / 2.0);
			on = step(1.0 - share * 0.8, h21(vec2(col, floor(y)))) * step(0.12, r.z);
			on = max(on, step(0.965, h21(vec2(floor(id.x / 6.0), id.y))));
			lamp = vec3(1.0, 0.78, 0.44);
			float fin = 1.0 - smoothstep(0.13 - w.x, 0.13 + w.x, f.x);
			// every few groups a machine floor: no glass, louvres, a gilt belt above and below
			float plant = step(0.8, h21(vec2(floor(y), floor(id.x / 40.0)) + 8.0));
			on *= 1.0 - plant;
			hole *= 1.0 - plant;
			on *= step(0.22, vnoise(vec2(floor(y) * 3.1, floor(id.x / 8.0) * 0.7))); // and floors nobody rents
			wall = mix(base, vec3(0.62, 0.38, 0.11), fin * mix(0.6, 1.0, detail));
			wall = mix(wall, base * (0.5 + 0.7 * step(0.5, fract(f.y * 5.0)) * detail), plant * (1.0 - fin));
			float belt = 1.0 - smoothstep(0.02, 0.02 + gw.y, min(g.y, 1.0 - g.y));
			wall = mix(wall, vec3(0.5, 0.31, 0.1), belt * 0.8);
			hole *= 1.0 - step(f.y, 0.1) * detail * 0.8;
			metal = mix(0.2, 0.75, fin);
			rough = 0.32;
		}
		// whole blocks of rooms are empty tonight, in patches as big as a dozen flats, more of them in some houses than in others
		on *= step(0.26 + 0.26 * own, vnoise(vec2(id.x / 5.0 + own * 40.0, id.y / 3.5)));
		// blinds: up, half way, down, never the same two in a row
		float drop = max(0.0, fract(r.x * 7.31 + r.w * 3.7) * 1.7 - 0.7) * (lang < 2 ? 1.0 : 0.0);
		float blind = step(1.0 - drop * 0.86, f.y);
		// far off a window is smaller than a pixel: settle on the average instead of sparkling
		vec2 raw = fwidth(UV);
		float blur = smoothstep(0.3, 0.8, max(raw.x / (lang == 2 ? 2.5 : lang == 4 ? 2.0 : 1.0), raw.y / (lang == 4 ? 4.0 : 1.0)));
		const float FILL[5] = float[](0.7, 0.22, 0.11, 0.24, 0.42);
		hole = mix(hole, FILL[lang], blur);
		deep = mix(deep, FILL[lang], blur);
		on = mix(on, share * 0.6, blur);
		float room = 0.55;
		if (hole * on > 0.01 && detail > 0.02) {
			// the room behind, four metres deep
			vec2 in_ = f + slide * cut;
			vec3 far_ = vec3(d.x > 0.0 ? 1.0 : 0.0, d.y > 0.0 ? 1.0 : 0.0, 4.0);
			vec2 k2 = (far_.xy - in_) / (sign(slide) * max(abs(slide), vec2(1e-3)));
			float k = min(4.0, min(max(k2.x * span, 0.0), max(k2.y, 0.0)));
			vec2 hit = in_ + slide * k;
			if (k >= 3.99) {
				room = 0.45 + 0.35 * hit.y;
				room *= 1.0 - 0.7 * step(abs(hit.x - 0.25 - r.x * 0.5), 0.13) * step(hit.y, 0.35 + r.y * 0.3);
				room += 0.5 * step(abs(hit.x - r.z), 0.08) * step(abs(hit.y - 0.64), 0.07);
			} else if (max(k2.y, 0.0) <= k + 1e-3) {
				room = d.y > 0.0 ? 0.42 + 1.5 * step(abs(fract(hit.x * 1.0) - 0.5), 0.2) * step(abs(k - 1.8), 0.6) : 0.16;
			} else {
				room = 0.34;
			}
			room = mix(0.55, room, detail);
			room = mix(room, 0.2 + 0.08 * step(0.35, fract(f.y * 26.0)) * detail, blind); // lit from behind, thin lines of light between the slats
		}
		float level = lang == 1 ? 0.22 + 1.0 * r.y * r.y : 0.65 + 0.5 * r.w;
		vec3 light = lamp * lamp * room * on * level * 1.25;
		vec3 glass = vec3(0.012, 0.018, 0.03);
		float reveal = hole * (1.0 - deep) * detail;
		float pane = hole - reveal;
		float low = mix(0.4, 1.0, smoothstep(5.0, 16.0, wp.y));
		wall *= (1.0 - streak * 0.45) * (0.85 + 0.3 * vnoise(UV * 0.31));
		ALBEDO = mix(wall, wall * 0.35 + lamp * on * 0.02, reveal);
		ALBEDO = mix(ALBEDO, glass, pane);
		ROUGHNESS = mix(rough, 0.1, pane);
		METALLIC = mix(metal, 0.45, pane);
		EMISSION = light * pane * low + lamp * lamp * on * reveal * 0.09 * low;
		float quiet = hush * smoothstep(55.0, 85.0, wp.x) * smoothstep(-55.0, -85.0, wp.z);
		EMISSION *= 1.0 - quiet;
		ALBEDO *= 1.0 - quiet * 0.5;
	}
}
"""

const SHADER_SKYLINE := """
shader_type spatial;
render_mode unshaded, cull_disabled; // fogged like the towers in front, or it shows between them as black panels
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float x = UV.x * 7.0;
	float col = floor(x);
	float top = 0.25 + 0.7 * h(vec2(col, 1.0)) * h(vec2(col, 2.0) + 0.3) + 0.05;
	float up = 1.0 - UV.y;
	float fx = fract(x) - 0.5;
	float kind = h(vec2(col, 4.0));
	if (kind < 0.22) { top -= abs(fx) * 0.08; }
	else if (kind < 0.36) { top += sqrt(max(0.0, 0.2 - fx * fx)) * 0.16 - 0.04; }
	else if (kind < 0.5) { top += step(abs(fx), 0.09) * 0.06; }
	else if (kind < 0.62) { top -= step(0.0, fx) * 0.09; }
	else if (kind < 0.72) { top -= smoothstep(0.1, 0.46, abs(fx)) * 0.16; } // a cone
	else if (kind < 0.84) { top -= floor(abs(fx) / 0.12) * 0.055; } // steps
	else if (kind < 0.92) { top += step(abs(fx + 0.2), 0.02) * 0.09 + step(abs(fx - 0.15), 0.012) * 0.05; } // aerials
	float broad = 0.3 + 0.17 * h(vec2(col, 17.0));
	if (up > top || abs(fx) > broad) { discard; }
	float glaze = h(vec2(col, 21.0));
	vec2 w = vec2(x * 16.0, up * 70.0);
	vec2 hold = vec2(step(0.3, fract(w.x)), step(0.35, fract(w.y)));
	if (glaze > 0.75) { w = vec2(x * 3.0, up * 58.0); hold = vec2(1.0, step(0.55, fract(w.y))); }
	else if (glaze > 0.5) { w = vec2(x * 21.0, up * 15.0); hold = vec2(step(0.6, fract(w.x)), step(0.1, fract(w.y))); }
	else if (glaze > 0.3) { w = vec2(x * 26.0, up * 110.0); hold = vec2(step(0.45, fract(w.x)), step(0.45, fract(w.y))); }
	float lit = step(0.84, h(floor(w) + col)) * step(0.3, h(vec2(col, 13.0))) * hold.x * hold.y * step(0.38, h(floor(vec2(x * 2.6, up * 9.0)) + 31.0));
	float pick = h(floor(w) * 1.7 + col);
	vec3 wc = pick < 0.35 ? vec3(1.0, 0.5, 0.15) : (pick < 0.6 ? vec3(1.0, 0.75, 0.42) : (pick < 0.85 ? vec3(0.2, 0.6, 0.9) : vec3(0.95, 0.28, 0.55)));
	// haze colour depends on which way you look: magenta south-east, gold north-east, cyan elsewhere
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 haze = vec3(0.04, 0.1, 0.14);
	haze = mix(haze, vec3(0.16, 0.035, 0.1), smoothstep(0.2, 0.8, dot(dir.xz, vec2(0.7, 0.7))));
	haze = mix(haze, vec3(0.16, 0.09, 0.035), smoothstep(0.2, 0.8, dot(dir.xz, vec2(0.7, -0.7))));
	vec3 base = mix(haze * 0.14, vec3(0.002, 0.002, 0.006), up);
	float crown = step(top - 0.006, up) * step(0.6, h(vec2(col, 9.0)));
	ALBEDO = (base + wc * lit * 0.11 + wc * crown * 0.4) * (1.0 - 0.45 * step(0.34, abs(fx)));
}
"""

var kit: MeshKit
var _mats: Dictionary = {}
var _text: Dictionary = {}
var _fonts: Dictionary = {}
var _look: GDScript
var _shaders: Dictionary = {}

static var mute := false ## tests only: builds the city without a single sign, to see whether the architecture carries each district

func _init() -> void:
	if ResourceLoader.exists(LOOK):
		var s: GDScript = load(LOOK)
		if s != null and s.can_instantiate():
			_look = s

func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]

func _veil(kind: Veil) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/veil_mul.gdshader" if kind == Veil.SHADE else "res://look/shaders/veil.gdshader")
	m.set_shader_parameter("kind", kind)
	return m

func _shaded(code: String, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(code)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

## Alpha that tells SHADER_WALL which material to use.
static func wall_code(wall: String) -> float:
	return (WALLS.find(wall) + 0.5) / 32.0

## Tint for a textured MultiMesh part.
static func wall(name_: String, tint: Color) -> Color:
	return Color(tint, wall_code(name_))

## The one material every baked street prop shares.
func street_material() -> StandardMaterial3D:
	if not _mats.has("street"):
		var m := _std(Color(0.8, 0.82, 0.88))
		m.albedo_texture = tex(STREET + "_d.webp")
		m.normal_enabled = true
		m.normal_texture = tex(STREET + "_n.webp")
		m.roughness = 1.0
		m.roughness_texture = tex(STREET + "_m.webp")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.metallic = 0.7
		m.metallic_texture = m.roughness_texture
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		_mats["street"] = Plain.tidy(m)
	return _mats["street"]

func _std(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

func tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null

## Signs, trim and tubes against the edges you can ride: those stay the brightest thing near the rider.
const DECO_GLOW := 0.72

## Folds tinted ids into shared vertex-coloured batches.
func remap(id: String) -> Array:
	var a := id.split(":")
	match a[0]:
		"c":
			return ["vc", Color(a[1])]
		"cloth":
			return ["vcloth", Color(a[1])]
		"g":
			return ["vg", Color(Color(a[1]), float(a[2]) * DECO_GLOW / 4.0)]
		"t":
			return ["vc", Color(Color(a[2]), wall_code(a[1]))]
		"gutter":
			return ["gutter", Color(1, 1, 1, float(a[1]))]
		"shade":
			return ["vshade", Color(1, 1, 1, float(a[1]))]
		"pool", "cone", "fall", "flame":
			return ["v" + a[0], Color(Color(a[1]), float(a[2]))]
		"w":
			return ["vface", Color(Color(a[2]), (int(a[1]) + clampf(float(a[3]), 0.02, 0.97)) / 8.0)]
		"beacon", "stream", "lift":
			return ["v" + a[0], Color(a[1])]
		"f":
			return ["vfac", Color(int(a[1]) / 8.0, (float(a[2]) - 0.5) / 2.0, float(a[3]), float(a[4]))]
		"l":
			return ["vland", Color(Color(a[1]), float(a[2]) if a.size() > 2 else 0.0)]
		"y":
			return ["vworks", Color(a[1])]
		"b":
			return ["vbeam", Color(Color(a[1]), float(a[2]) * DECO_GLOW / 4.0)]
	if id == "metal_dark":
		return ["vc", Color(0.14, 0.15, 0.18)]
	if id == "concrete_dark":
		return ["vc", Color(0.2, 0.205, 0.235)]
	var neon_i := NEON_IDS.find(id)
	if neon_i >= 0:
		return ["vg", Color(NEONS[neon_i], 0.62 * DECO_GLOW)]
	return [id, Color.WHITE]

## Only the big solids cast shadows; everything else would be drawn again for each shadow split.
func is_flat(id: String) -> bool:
	return not (id == "brick" or id.begins_with("facade") or id.begins_with("dim:") or id.begins_with("container"))

## ids: Look ids, "p:<ad>" poster, "skyline" and the batches remap() produces.
## Callers may also pass "c:<hex>" matte, "t:<wall>:<hex>" textured wall, "g:<hex>:<energy>" glow, "shade:<strength>", "pool:<hex>:<power>",
## "cone:<hex>:<power>", "beacon:<hex>", "stream:<hex>".
func material(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var a := id.split(":")
	var m: Material
	match a[0]:
		"p":
			var t := tex(ADS + a[1] + ".png")
			if _look != null and t != null:
				m = _look.call("poster", t, 1.15)
			else:
				var s := _std(Color.WHITE)
				s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				s.albedo_texture = t
				m = s
		"dim":
			# the same skin with most windows dark, for storeys behind the skate lines
			var base := material(a[1])
			if base is ShaderMaterial:
				var d := (base as ShaderMaterial).duplicate() as ShaderMaterial
				d.set_shader_parameter("lights", 0.3)
				d.set_shader_parameter("street_glow", 0.55)
				m = d
			else:
				m = base
		"vfac":
			m = _shaded(SHADER_TOWER, {})
		"vface":
			m = _shaded(SHADER_FACE % NOISE, {})
		"vland":
			m = _shaded(SHADER_FAR, {"kind": Far.LAND})
		"vbeam":
			m = _shaded(SHADER_FAR, {"kind": Far.BEAM})
		"vlift":
			m = _shaded(SHADER_LAMP, {"kind": Lamp.LIFT})
		"lcd":
			m = _shaded(SHADER_LAMP, {"kind": Lamp.LCD, "tex": tex(ADS + a[1] + ".png"), "tex2": tex(ADS + a[a.size() - 1] + ".png")})
		"decal":
			var d := _std(Color(0.85, 0.85, 0.85))
			d.albedo_texture = tex(ADS + String(a[1]).replace("tag_", "tags_") + ".png")
			d.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			d.alpha_scissor_threshold = 0.45
			d.roughness = 0.6
			m = d
		"logofar":
			var lf := _std(Color.WHITE)
			lf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lf.albedo_color = Color(1.1, 1.1, 1.1)
			lf.albedo_texture = tex(LOGO_NEON)
			lf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			lf.disable_fog = true
			m = lf
		"vc":
			m = _shaded(SHADER_WALL % NOISE, {"walls_d": load(CITY_TEX + "walls_d.webp"), "walls_n": load(CITY_TEX + "walls_n.webp")})
		"vg":
			m = _shaded(SHADER_LAMP, {"kind": Lamp.GLOW})
		"vshade":
			m = _veil(Veil.SHADE)
		"puddle":
			m = _shaded(SHADER_WET % [NOISE, WAKE], {"kind": Wet.PUDDLE})
		"vcloth":
			m = _shaded(SHADER_FLUTTER % WAKE, {"kind": Flutter.CLOTH})
		"paper":
			m = _shaded(SHADER_FLUTTER % WAKE, {"kind": Flutter.PAPER})
		"steam":
			m = _veil(Veil.STEAM)
		"bird":
			m = _shaded(SHADER_FLUTTER % WAKE, {"kind": Flutter.BIRD})
		"gutter":
			m = _shaded(SHADER_WET % [NOISE, WAKE], {"kind": Wet.GUTTER})
		"vpool", "vcone":
			m = _shaded(SHADER_ADD % NOISE, {"kind": Add.CONE if a[0] == "vcone" else Add.POOL})
		"vworks":
			m = _shaded(SHADER_FAR, {"kind": Far.WORKS})
		"vflame":
			m = _shaded(SHADER_ADD % NOISE, {"kind": Add.FLAME})
		"vfall":
			m = _shaded(SHADER_FALL % NOISE, {})
		"vbeacon":
			m = _shaded(SHADER_LAMP, {"kind": Lamp.BEACON})
		"vstream":
			m = _shaded(SHADER_ADD % NOISE, {"kind": Add.STREAM})
		"skyline":
			m = _shaded(SHADER_SKYLINE, {})
		_:
			var i := NEON_IDS.find(id)
			if i >= 0:
				if _look != null:
					m = _look.call("neon", NEONS[i], 3.2)
				else:
					var g := _std(NEONS[i])
					g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					m = g
			elif _look != null:
				m = _look.call("mat", id)
			else:
				m = _std(Color(0.15, 0.15, 0.18))
	if m is StandardMaterial3D:
		Plain.tidy(m as StandardMaterial3D, true)
	_mats[id] = m
	return m

## One-draw-per-shape parts: colour comes from the MultiMesh instance.
func part_material(kind: String, small := false) -> Material:
	if not small or kind == "gloss" or kind == "room" or kind == "drip" or kind == "cloth":
		return _part_material(kind)
	var key := "small:" + kind
	if not _mats.has(key):
		var m := _part_material(kind).duplicate() as ShaderMaterial
		m.set_shader_parameter("reach", CLUTTER_REACH)
		_mats[key] = m
	return _mats[key]

const CLUTTER_REACH := 76.0

func _part_material(kind: String) -> Material:
	var key := "part:" + kind
	if not _mats.has(key):
		match kind:
			"glow":
				_mats[key] = _shaded(SHADER_LAMP, {"kind": Lamp.LINE})
			"gloss":
				var m := _std(Color.WHITE, 0.18, 0.75)
				m.vertex_color_use_as_albedo = true
				m.vertex_color_is_srgb = true
				_mats[key] = Plain.tidy(m)
			"win":
				_mats[key] = _shaded(SHADER_PANE % NOISE, {})
			"room":
				_mats[key] = _shaded(SHADER_ROOM, {"back": load(CITY_TEX + "rooms_back.webp"), "front": load(CITY_TEX + "rooms_front.webp")})
			"card":
				_mats[key] = _shaded(SHADER_LEAF, {"card": tex(CITY_TEX + "leaf_card.webp")})
			"cloth":
				_mats[key] = material("vcloth")
			"drip":
				_mats[key] = _veil(Veil.DRIP)
			_:
				_mats[key] = material("vc")
	return _mats[key]

## Turns the lights of Chrome Heights' towers down (0 as built, 1 out), so Voss in all his gold stands clear of them.
func hush(amount: float) -> void:
	for m: Material in _mats.values():
		if m is ShaderMaterial and (m as ShaderMaterial).shader.code.contains("uniform float hush"):
			(m as ShaderMaterial).set_shader_parameter("hush", amount)

func spot_material(color: Color) -> ShaderMaterial:
	return _shaded(SHADER_ADD % NOISE, {"kind": Add.SPOT, "tint": color})

func hover_material() -> ShaderMaterial:
	return _shaded(SHADER_LAMP, {"kind": Lamp.HOVER})

func trail_material() -> ShaderMaterial:
	return _shaded(SHADER_ADD % NOISE, {"kind": Add.TRAIL})

func holo_material() -> ShaderMaterial:
	return _shaded(SHADER_ADD % NOISE, {"kind": Add.HOLO, "tex": tex(ADS + "holo_bowl.png")})

func _text_arrays(text: String, font_path: String) -> Array:
	var key := font_path + "|" + text
	if not _text.has(key):
		if not _fonts.has(font_path):
			_fonts[font_path] = load(font_path)
		var tm := TextMesh.new()
		tm.font = _fonts[font_path]
		tm.text = text
		tm.font_size = 48
		tm.pixel_size = 0.02
		tm.depth = 0.0
		tm.curve_step = 6.0
		tm.line_spacing = -6.0
		var arr := tm.get_mesh_arrays()
		var lo := Vector3(INF, INF, 0)
		var hi := Vector3(-INF, -INF, 0)
		for v: Vector3 in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			lo = lo.min(v)
			hi = hi.max(v)
		_text[key] = [arr, lo, hi]
	return _text[key]

## Lettering centred on frame.origin, facing frame.basis.z. height = glyph block height, shrunk to max_w.
func text(frame: Transform3D, s: String, height: float, mat: String, max_w := 1000.0, font_path := FONT) -> float:
	var t := _text_arrays(s, font_path)
	var lo: Vector3 = t[1]
	var hi: Vector3 = t[2]
	var k := minf(height / maxf(0.01, hi.y - lo.y), max_w / maxf(0.01, hi.x - lo.x))
	var mid := (lo + hi) * 0.5
	if not mute:
		kit.add_arrays(mat, t[0], frame * Transform3D(Basis.from_scale(Vector3(k, k, k)), Vector3(-mid.x * k, -mid.y * k, 0.0)))
	return (hi.x - lo.x) * k

## Textured rectangle centred on frame.origin facing frame.basis.z.
func panel(frame: Transform3D, size: Vector2, mat: String) -> void:
	if mute:
		return
	var x := frame.basis.x * size.x * 0.5
	var y := frame.basis.y * size.y * 0.5
	var o := frame.origin
	var uv := Rect2(0, 0, 1, 1)
	if mat.begins_with("decal:tag_"):
		var crew := mat.substr(10)
		uv = Tags.rect(crew, Tags.pick(crew, o))
	kit.add_quad(mat, o - x - y, o + x - y, o + x + y, o - x + y, false, uv)

## Rectangle outline of glowing tube.
func neon_frame(frame: Transform3D, size: Vector2, mat: String, thick := 0.07) -> void:
	if mute:
		return
	for s: float in [-1.0, 1.0]:
		kit.add_box(mat, frame * Transform3D(Basis.IDENTITY, Vector3(0, s * size.y * 0.5, 0)), Vector3(size.x + thick, thick, thick))
		kit.add_box(mat, frame * Transform3D(Basis.IDENTITY, Vector3(s * size.x * 0.5, 0, 0)), Vector3(thick, size.y, thick))

## Framed LCD poster with a housing. width in metres, height from the image.
func poster(frame: Transform3D, ad: String, width: float, rim := "neon_blue") -> float:
	var t := tex(ADS + ad + ".png")
	var aspect := float(t.get_height()) / t.get_width() if t != null else 0.56
	var size := Vector2(width, width * aspect)
	if mute:
		return size.y
	kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.12)), Vector3(size.x + 0.3, size.y + 0.3, 0.22), 0.05)
	panel(frame, size, "p:" + ad)
	if rim != "":
		neon_frame(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02)), size + Vector2(0.14, 0.14), rim, 0.05)
	return size.y

## Lettered sign box with a neon rim.
func board(frame: Transform3D, s: String, size: Vector2, neon_id: String, font_path := FONT) -> void:
	if mute:
		return
	kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.09)), Vector3(size.x, size.y, 0.16), 0.04)
	text(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.005)), s, size.y * 0.62, neon_id, size.x * 0.86, font_path)
	neon_frame(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0)), size - Vector2(0.14, 0.14), neon_id, 0.035)

## Vertical sign sticking out of a wall. frame sits on the wall, basis.z = wall normal.
func blade(frame: Transform3D, word: String, neon_id: String, letter := 0.55) -> void:
	if mute:
		return
	var h := word.length() * letter * 1.08 + 0.4
	var w := letter * 1.5
	var out := w * 0.5 + 0.3
	kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, out)), Vector3(0.18, h, w), 0.04)
	for y: float in [h * 0.35, -h * 0.35]:
		kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, y, 0.16)), Vector3(0.06, 0.06, 0.34))
	for side: float in [-1.0, 1.0]:
		var face := frame * Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3(side * 0.1, 0, out))
		for i in word.length():
			if word[i] != " ":
				text(face * Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5 - 0.2 - (i + 0.5) * letter * 1.08, 0)), word[i], letter * 0.82, neon_id, w * 0.8)
		neon_frame(face, Vector2(w - 0.08, h - 0.08), neon_id, 0.04)
