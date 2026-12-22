class_name Signs
extends RefCounted
## Materials, lettering and signage. Everything is emitted into a MeshKit so signs batch by material.

const LOOK := "res://look/look.gd"
const ADS := "res://assets/tex/ads/"
const CITY_TEX := "res://assets/tex/city/"
const STREET := "res://assets/models/street/street_props"
const LOGO := "res://assets/tex/logo.png"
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

## Distant landmarks: their own haze so the silhouette survives the city fog. a = window dots.
const SHADER_LAND := """
shader_type spatial;
render_mode unshaded, fog_disabled;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float shade = 0.55 + 0.45 * abs(dot(wn, normalize(vec3(0.5, 0.35, 0.79))));
	vec3 col = base * shade * (0.75 + 0.5 * smoothstep(20.0, 220.0, wp.y));
	// a real curtain wall from afar: floors in use, rooms lit in runs, piers every six bays, dark plant floors
	vec2 uv = vec2(dot(wp.xz, vec2(-wn.z, wn.x)), wp.y) / vec2(1.9, 3.4);
	float side = step(abs(wn.y), 0.5);
	vec2 id = floor(uv);
	float pier = step(fract(uv.x / 6.0), 0.16);
	float plant = step(fract(uv.y / 14.0), 0.075);
	float used = h(vec2(id.y, floor(uv.x / 48.0)));
	float run = h(vec2(floor(uv.x / 3.0 + used * 7.0), id.y));
	float lit = step(1.0 - COLOR.a * (used > 0.72 ? 1.25 : 0.12), run) * step(0.14, fract(uv.x)) * step(0.34, fract(uv.y)) * step(fract(uv.y), 0.88);
	lit *= (1.0 - pier) * (1.0 - plant) * side * step(0.001, COLOR.a);
	vec3 lamp = mix(vec3(1.0, 0.62, 0.3), vec3(0.45, 0.7, 1.0), step(0.62, h(vec2(id.y, 3.0))));
	col *= 1.0 + side * step(0.001, COLOR.a) * (pier * 0.7 - plant * 0.55 - 0.25 * step(fract(uv.y), 0.3) * (1.0 - pier));
	col += lamp * lit * 0.24 * (0.4 + 0.6 * fract(uv.y));
	vec3 haze = vec3(0.035, 0.022, 0.07);
	ALBEDO = mix(col, haze, 0.18 + 0.3 * (1.0 - smoothstep(10.0, 90.0, wp.y)));
}
"""

const SHADER_BEAM := """
shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://look/shaders/knee.gdshaderinc"
void fragment() { ALBEDO = calm(pow(COLOR.rgb, vec3(2.2)) * COLOR.a * 4.0, length(VERTEX)); }
"""

## Lift cars: UV.x = travel in metres, UV.y = phase.
const SHADER_LIFT := """
shader_type spatial;
render_mode unshaded;
void vertex() { VERTEX.y += (1.0 - abs(fract(TIME * 2.2 / max(UV.x, 1.0) + UV.y) * 2.0 - 1.0)) * UV.x; }
void fragment() { ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 2.2; }
"""

## Big LED walls: the advert drifts, tears and re-syncs.
const SHADER_LCD := """
shader_type spatial;
render_mode unshaded;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex2 : source_color, filter_linear_mipmap, repeat_enable;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	// two adverts trade places every seven seconds behind a slow wipe
	float cycle = fract(TIME / 14.0);
	float second = smoothstep(0.45, 0.5, cycle) - smoothstep(0.95, 1.0, cycle);
	float swap = step(UV.x + (UV.y - 0.5) * 0.2, second * 1.3 - 0.15 + step(0.999, second));
	vec2 uv = UV;
	float t = floor(TIME * 9.0);
	float burst = step(0.86, h(vec2(floor(TIME * 0.7), 3.0)));
	float row = floor(uv.y * 18.0);
	uv.x += (h(vec2(row, t)) - 0.5) * 0.16 * step(0.72, h(vec2(t, row))) * burst;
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
"""

## Searchlights into the cloud. UV.y 0 at the far end.
const SHADER_SPOT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform vec3 tint : source_color;
void fragment() {
	float a = UV.y * UV.y * pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	ALBEDO = tint * a * 0.22;
}
"""

## Things that fly a lane. INSTANCE_CUSTOM: r = lane length, g = speed, b = start offset, a = tone.
## COLOR.a: 0 painted hull (rgb), otherwise a light of that strength.
const SHADER_HOVER := """
shader_type spatial;
render_mode unshaded;
varying vec3 tone;
void vertex() {
	float run = mod(TIME * INSTANCE_CUSTOM.g + INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.r);
	VERTEX.y += sin(TIME * 0.8 + INSTANCE_CUSTOM.b) * 0.25;
	// hull shaded as if lit by the street below and the sky above
	float under = clamp(-NORMAL.y, 0.0, 1.0);
	float over = clamp(NORMAL.y, 0.0, 1.0);
	vec3 hull = COLOR.rgb * (0.35 + 0.5 * over + 0.25 * abs(NORMAL.x)) * mix(vec3(1.0), vec3(1.5, 0.7, 0.75), INSTANCE_CUSTOM.a) + vec3(0.02, 0.05, 0.09) * under;
	tone = COLOR.a > 0.01 ? COLOR.rgb * COLOR.a * 4.0 : hull;
	VERTEX.x += run;
}
void fragment() { ALBEDO = tone; }
"""

## Head and tail light streaks behind the same lanes. UV.x 0 at the car, 1 at the tip; UV.y across.
const SHADER_TRAIL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying vec3 tone;
void vertex() {
	VERTEX.x += mod(TIME * INSTANCE_CUSTOM.g + INSTANCE_CUSTOM.b, INSTANCE_CUSTOM.r);
	tone = COLOR.rgb * COLOR.a;
}
void fragment() {
	float across = max(0.0, 1.0 - abs(UV.y - 0.5) * 2.0);
	ALBEDO = tone * pow(1.0 - UV.x, 2.0) * across * across;
}
"""

const NOISE := """
float h21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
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
void vertex() {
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
render_mode cull_back;
uniform sampler2DArray back : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray front : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 wp;
varying flat vec3 axis_x;
varying flat vec3 axis_y;
varying flat vec3 axis_z;
varying flat vec2 size;
const vec3 ROOM = vec3(4.8, 3.0, 4.2);
const float EYE = 4.0;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	axis_x = MODEL_MATRIX[0].xyz / size.x;
	axis_y = MODEL_MATRIX[1].xyz / size.y;
	axis_z = normalize(MODEL_MATRIX[2].xyz);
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
	vec3 c = o + d * (1.35 / d.z);
	if (d.z > 0.0 && c.x > 0.0 && c.x < ROOM.x && c.y > 0.0 && c.y < ROOM.y) {
		vec4 f = textureGrad(front, vec3(project(c), layer), dx, dy);
		col = mix(col, f.rgb, smoothstep(0.35, 0.65, f.a));
	}
	float sheen = smoothstep(0.8, 1.0, fract((p.x + p.y * 0.6) / 2.9));
	ALBEDO = vec3(0.01, 0.014, 0.02);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = col * COLOR.rgb + sheen * vec3(0.012, 0.018, 0.03);
}
"""

## Leaf clusters on cards, swaying. COLOR = tint.
const SHADER_LEAF := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D card : source_color, filter_linear_mipmap_anisotropic;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.3 + at.x * 0.7 + at.z) * 0.035 + sin(TIME * 3.1 + at.z * 2.0) * 0.012;
	VERTEX.xy += vec2(sway, sway * 0.4) * (UV.y < 0.5 ? 1.0 : 0.4);
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.15, 1.0, 0.1, 0.0)).xyz);
}
void fragment() {
	vec4 t = texture(card, UV);
	// night foliage: muted, darker towards the inside of the clump
	ALBEDO = mix(vec3(dot(t.rgb, vec3(0.3, 0.6, 0.1))), t.rgb, 1.0) * pow(COLOR.rgb, vec3(2.2)) * (0.45 + 0.75 * (1.0 - UV.y));
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.45;
	BACKLIGHT = t.rgb * 0.08;
}
"""

## Running water in the gutter: near mirror with a slow crawl along the kerb.
const SHADER_GUTTER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never;
varying vec3 wp;
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// UV.y runs across: 0 at the kerb. COLOR.a = 1 along x, 0 along z
	vec2 p = COLOR.a > 0.5 ? wp.xz : wp.zx;
	float a = vnoise(vec2(p.x * 2.2 - TIME * 0.9, p.y * 9.0));
	float b = vnoise(vec2(p.x * 5.0 - TIME * 1.7, p.y * 15.0 + 4.0));
	vec2 slope = vec2(a - 0.5, b - 0.5) * 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(COLOR.a > 0.5 ? vec3(slope.x, 1.0, slope.y) : vec3(slope.y, 1.0, slope.x), 0.0)).xyz);
	ALBEDO = vec3(0.006, 0.009, 0.014) + vec3(0.05, 0.06, 0.075) * smoothstep(0.72, 0.95, a * b * 2.0);
	ROUGHNESS = 0.05;
	METALLIC = 0.0;
	SPECULAR = 0.8;
	float reach = 0.35 + 0.65 * smoothstep(0.3, 0.7, vnoise(vec2(p.x * 0.35, 3.0)));
	ALPHA = 0.88 * (1.0 - smoothstep(reach - 0.3, reach, UV.y));
}
"""

## Soft dark patch under anything standing on the pavement. COLOR.a = strength.
const SHADER_SHADE := """
shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled;
void fragment() {
	vec2 q = abs(UV - 0.5) * 2.0;
	float a = (1.0 - smoothstep(0.35, 1.0, q.x)) * (1.0 - smoothstep(0.35, 1.0, q.y));
	ALBEDO = vec3(1.0 - a * COLOR.a);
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
void vertex() {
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
	vec3 glow = inside * lit * 1.15 * (0.55 + 0.45 * smoothstep(0.0, 1.0, h));
	float sheen = smoothstep(0.75, 1.0, fract((p.x + p.y * 0.6) / 3.7 + seed));
	vec3 glass = vec3(0.012, 0.018, 0.03);
	ALBEDO = mix(glass + sheen * vec3(0.015, 0.025, 0.04), vec3(0.05, 0.052, 0.062), frame);
	ROUGHNESS = mix(0.07, 0.55, frame);
	METALLIC = mix(0.45, 0.3, frame);
	float dim = step(lit, 0.01);
	EMISSION = (glow + dim * vec3(0.004, 0.008, 0.018) * shade * (1.0 + sheen * 3.0)) * (1.0 - frame);
}
"""

## Grime laid over a wall: streaks falling from a sill, rust, condensate. COLOR rgb = stain, a = strength.
const SHADER_DRIP := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;
varying vec3 wp;
%s
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float run = vnoise(vec2((wp.x + wp.z) * 9.0, floor(wp.y / 7.0)));
	float fall = 1.0 - UV.y;
	float a = smoothstep(0.35, 0.8, run) * smoothstep(1.0 - run, 1.0, fall + 0.15) * smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * 0.35;
	ALPHA = a * COLOR.a * (1.0 - smoothstep(30.0, 70.0, length(VERTEX)));
}
"""

const SHADER_GLOW := """
shader_type spatial;
render_mode unshaded;
#include "res://look/shaders/knee.gdshaderinc"
void fragment() { ALBEDO = calm(pow(COLOR.rgb, vec3(2.2)) * COLOR.a * 4.0, length(VERTEX)); }
"""

const SHADER_POOL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform bool cone = false;
void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float power = COLOR.a;
	float a;
	if (cone) {
		// soft shaft: brightest under the lamp head, silhouette melts away, gone when near or far
		a = pow(1.0 - UV.y, 2.0) * smoothstep(0.0, 0.15, 1.0 - UV.y) * 0.45;
		a *= pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 3.5);
		a *= smoothstep(3.0, 9.0, length(VERTEX)) * (1.0 - smoothstep(16.0, 38.0, length(VERTEX)));
	} else {
		a = max(0.0, 1.0 - length(UV - 0.5) * 2.0);
		a *= a;
	}
	ALBEDO = tint * power * a;
}
"""

const SHADER_BEACON := """
shader_type spatial;
render_mode unshaded;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float phase = fract(TIME * 0.6 + floor(wp.x / 3.0) * 0.137 + floor(wp.z / 3.0) * 0.291);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (phase < 0.25 ? 6.0 : 0.15);
}
"""

const SHADER_STREAM := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
void fragment() {
	float x = UV.x * 9.0 - TIME * 0.35;
	float car = smoothstep(0.55, 1.0, fract(x)) * step(0.4, fract(sin(floor(x) * 91.7) * 4375.5));
	float core = pow(max(0.0, 1.0 - abs(UV.y - 0.5) * 2.0), 3.0);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * car * core * 2.6;
}
"""

const SHADER_SKYLINE := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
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
	if (up > top || abs(fx) > 0.46) { discard; }
	vec2 w = vec2(x * 16.0, up * 70.0);
	float lit = step(0.84, h(floor(w) + col)) * step(0.3, h(vec2(col, 13.0))) * step(0.3, fract(w.x)) * step(0.35, fract(w.y));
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

const SHADER_HOLO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(tex, UV);
	float scan = 0.6 + 0.4 * step(0.45, fract(wp.y * 3.2 - TIME * 1.7));
	float flick = 0.9 + 0.1 * sin(TIME * 23.0) * sin(TIME * 7.3);
	// a sign for people far away: it thins out before it can stand between the rider and the line
	ALBEDO = t.rgb * t.a * scan * flick * 1.25 * smoothstep(14.0, 40.0, length(VERTEX));
}
"""

var kit: MeshKit
var _mats: Dictionary = {}
var _text: Dictionary = {}
var _fonts: Dictionary = {}
var _look: GDScript
var _shaders: Dictionary = {}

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
		_mats["street"] = m
	return _mats["street"]

func _std(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

func tex(path: String) -> Texture2D:
	return load(path) if ResourceLoader.exists(path) else null

## Folds tinted ids into shared vertex-coloured batches.
func remap(id: String) -> Array:
	var a := id.split(":")
	match a[0]:
		"c":
			return ["vc", Color(a[1])]
		"g":
			return ["vg", Color(Color(a[1]), float(a[2]) / 4.0)]
		"t":
			return ["vc", Color(Color(a[2]), wall_code(a[1]))]
		"gutter":
			return ["gutter", Color(1, 1, 1, float(a[1]))]
		"shade":
			return ["vshade", Color(1, 1, 1, float(a[1]))]
		"pool", "cone":
			return ["v" + a[0], Color(Color(a[1]), float(a[2]))]
		"beacon", "stream", "lift":
			return ["v" + a[0], Color(a[1])]
		"f":
			return ["vfac", Color(int(a[1]) / 8.0, (float(a[2]) - 0.5) / 2.0, float(a[3]), float(a[4]))]
		"l":
			return ["vland", Color(Color(a[1]), float(a[2]) if a.size() > 2 else 0.0)]
		"b":
			return ["vbeam", Color(Color(a[1]), float(a[2]) / 4.0)]
	if id == "metal_dark":
		return ["vc", Color(0.14, 0.15, 0.18)]
	if id == "concrete_dark":
		return ["vc", Color(0.2, 0.205, 0.235)]
	var neon_i := NEON_IDS.find(id)
	if neon_i >= 0:
		return ["vg", Color(NEONS[neon_i], 0.62)]
	return [id, Color.WHITE]

## Only the big solids cast shadows; everything else would be drawn again for each shadow split.
func is_flat(id: String) -> bool:
	return not (id == "brick" or id.begins_with("facade") or id.begins_with("dim:") or id.begins_with("container"))

## ids: Look ids, "p:<ad>" poster, "logo:<energy>", "skyline" and the batches remap() produces.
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
		"vland":
			m = _shaded(SHADER_LAND, {})
		"vbeam":
			m = _shaded(SHADER_BEAM, {})
		"vlift":
			m = _shaded(SHADER_LIFT, {})
		"lcd":
			m = _shaded(SHADER_LCD, {"tex": tex(ADS + a[1] + ".png"), "tex2": tex(ADS + a[a.size() - 1] + ".png")})
		"decal":
			var d := _std(Color(0.85, 0.85, 0.85))
			d.albedo_texture = tex(ADS + a[1] + ".png")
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
			m = _shaded(SHADER_GLOW, {})
		"logo":
			var s := _std(Color.WHITE)
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.albedo_color = Color(1, 1, 1) * float(a[1])
			s.albedo_texture = tex(LOGO if float(a[1]) < 0.5 else LOGO_NEON)
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			s.alpha_scissor_threshold = 0.5
			m = s
		"vshade":
			m = _shaded(SHADER_SHADE, {})
		"gutter":
			m = _shaded(SHADER_GUTTER % NOISE, {})
		"vpool", "vcone":
			m = _shaded(SHADER_POOL, {"cone": a[0] == "vcone"})
		"vbeacon":
			m = _shaded(SHADER_BEACON, {})
		"vstream":
			m = _shaded(SHADER_STREAM, {})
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
	_mats[id] = m
	return m

## One-draw-per-shape parts: colour comes from the MultiMesh instance.
func part_material(kind: String) -> Material:
	var key := "part:" + kind
	if not _mats.has(key):
		match kind:
			"glow":
				var g := _std(Color.WHITE)
				g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				g.vertex_color_use_as_albedo = true
				_mats[key] = g
			"gloss":
				var m := _std(Color.WHITE, 0.18, 0.75)
				m.vertex_color_use_as_albedo = true
				m.vertex_color_is_srgb = true
				_mats[key] = m
			"win":
				_mats[key] = _shaded(SHADER_PANE % NOISE, {})
			"room":
				_mats[key] = _shaded(SHADER_ROOM, {"back": load(CITY_TEX + "rooms_back.webp"), "front": load(CITY_TEX + "rooms_front.webp")})
			"card":
				_mats[key] = _shaded(SHADER_LEAF, {"card": tex(CITY_TEX + "leaf_card.webp")})
			"drip":
				_mats[key] = _shaded(SHADER_DRIP % NOISE, {})
			_:
				_mats[key] = material("vc")
	return _mats[key]

func spot_material(color: Color) -> ShaderMaterial:
	return _shaded(SHADER_SPOT, {"tint": color})

func hover_material() -> ShaderMaterial:
	return _shaded(SHADER_HOVER, {})

func trail_material() -> ShaderMaterial:
	return _shaded(SHADER_TRAIL, {})

func holo_material() -> ShaderMaterial:
	return _shaded(SHADER_HOLO, {"tex": tex(LOGO_NEON)})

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
	kit.add_arrays(mat, t[0], frame * Transform3D(Basis.from_scale(Vector3(k, k, k)), Vector3(-mid.x * k, -mid.y * k, 0.0)))
	return (hi.x - lo.x) * k

## Textured rectangle centred on frame.origin facing frame.basis.z.
func panel(frame: Transform3D, size: Vector2, mat: String) -> void:
	var x := frame.basis.x * size.x * 0.5
	var y := frame.basis.y * size.y * 0.5
	var o := frame.origin
	kit.add_quad(mat, o - x - y, o + x - y, o + x + y, o - x + y)

## Rectangle outline of glowing tube.
func neon_frame(frame: Transform3D, size: Vector2, mat: String, thick := 0.07) -> void:
	for s: float in [-1.0, 1.0]:
		kit.add_box(mat, frame * Transform3D(Basis.IDENTITY, Vector3(0, s * size.y * 0.5, 0)), Vector3(size.x + thick, thick, thick))
		kit.add_box(mat, frame * Transform3D(Basis.IDENTITY, Vector3(s * size.x * 0.5, 0, 0)), Vector3(thick, size.y, thick))

## Framed LCD poster with a housing. width in metres, height from the image.
func poster(frame: Transform3D, ad: String, width: float, rim := "neon_blue") -> float:
	var t := tex(ADS + ad + ".png")
	var aspect := float(t.get_height()) / t.get_width() if t != null else 0.56
	var size := Vector2(width, width * aspect)
	kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.12)), Vector3(size.x + 0.3, size.y + 0.3, 0.22), 0.05)
	panel(frame, size, "p:" + ad)
	if rim != "":
		neon_frame(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.02)), size + Vector2(0.14, 0.14), rim, 0.05)
	return size.y

## Lettered sign box with a neon rim.
func board(frame: Transform3D, s: String, size: Vector2, neon_id: String, font_path := FONT) -> void:
	kit.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.09)), Vector3(size.x, size.y, 0.16), 0.04)
	text(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.005)), s, size.y * 0.62, neon_id, size.x * 0.86, font_path)
	neon_frame(frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0)), size - Vector2(0.14, 0.14), neon_id, 0.035)

## Vertical sign sticking out of a wall. frame sits on the wall, basis.z = wall normal.
func blade(frame: Transform3D, word: String, neon_id: String, letter := 0.55) -> void:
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
