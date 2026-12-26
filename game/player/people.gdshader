shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled, sss_mode_skin;
// The bought people of the street (player/people.gd). Same light and same dyes as character.gdshader, so both casts can
// stand side by side, without the crew's prints and patches: cheaper, and the sculpt brings its own cloth and pores.
// Their faces move here: offsets for blinking, smiling, an open mouth and raised brows lie in CUSTOM0..3, measured along
// normal, tangent and binormal, which the skeleton has already turned. No blend shapes, no extra pass.
// Some of them ride with the Razorbacks (player/crew.gd): then `gang` cuts the top in two colours and prints the boar.
#define PERSON
#include "res://look/shaders/sight.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D alt_tex : source_color, filter_linear_mipmap_anisotropic; // a fighter's second set of clothes, same pieces
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D zone_tex : hint_default_black, filter_linear_mipmap; // red skin, green top, blue trousers, green+blue hair
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic; // relief of skin (ba)
uniform vec3 zone_mean = vec3(0.1); // average linear brightness of top, trousers, hair: a dye replaces that average
uniform float lift = 0.05;
uniform float key = 0.24;

instance uniform vec4 top_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 legs_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 hair_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 skin_tone : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 edge : source_color = vec4(0.62, 0.74, 1.0, 0.2);
instance uniform float beat = 0.0;
instance uniform vec4 mood = vec4(0.0); // smile, open mouth, brows, lids (all 0 .. 1)
instance uniform vec2 gaze = vec2(0.0); // to his left, up: 1 is 25 degrees
instance uniform vec4 under : source_color = vec4(0.05, 0.05, 0.06, 1.0); // what covers bare arms, chest and legs in this weather
instance uniform vec4 cover = vec4(0.0); // sleeves down to (0.8 is the wrist), chest, legs, sheen
// Below 0 in x: a fighter, never dyed. -x are the neon marks of his gang (People.SIGN) in the colour `second`, z: his second clothes
instance uniform vec4 gang = vec4(0.0); // how the top is cut (Crew.PANELS ..), marks (Crew.PRINT_BACK ..), 1 = leather, 1 = pink paint over the eyes, below 0: a head for somebody else's coat, whose neck ends at this height
instance uniform vec4 second : source_color = vec4(0.1, 0.1, 0.1, 1.0);
uniform float eye_y = 1.6; // height of his eyes
uniform vec3 print_at = vec3(1.3, 0.18, 0.0); // height, half its size, depth of the middle of the chest
uniform sampler2D boar_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
const vec3 CREW = vec3(1.0, 0.027, 0.246); // the Razorbacks' pink

varying vec3 at;
varying vec4 marks;
varying float wet;
varying vec3 world_normal;

// The marks of a fighter by where on his resting body the point lies (People.SIGN): x paint, y lamp.
vec2 sign_at(int bits, vec3 p, vec4 m, float cloth, float rag) {
	float torso = step(m.r, 0.004) * step(m.b, 0.004) * step(m.g, 0.35);
	// a narrow light round the arm, not a strip of tape
	float lamp = step(0.19, m.r) * step(m.r, 0.213) * ((bits & 16) != 0 ? 1.0 : (bits & 1) != 0 ? step(p.x, 0.0) : 0.0);
	vec2 q = vec2(p.x, p.y - print_at.x);
	float paint = 0.0;
	float ragged = (rag - 0.5) * 0.035;
	if ((bits & 2) != 0) { paint = max(paint, torso * smoothstep(0.034, 0.02, abs(q.y + 0.02 - q.x * 0.95 + ragged)) * step(-0.3, q.y) * step(q.y, 0.2)); }
	if ((bits & 64) != 0) {
		float bar = torso * step(abs(q.x), 0.15);
		if ((bits & 512) != 0) { lamp = max(lamp, bar * smoothstep(0.014, 0.01, abs(q.y - 0.085))); }
		else { paint = max(paint, bar * smoothstep(0.028, 0.016, abs(q.y - 0.075 + ragged))); }
	}
	if ((bits & 32) != 0) { paint = max(paint, step(0.44, m.b) * step(m.b, 0.5) * step(0.0, p.x)); }
	if ((bits & 4) != 0 && p.z > print_at.z) {
		vec2 b = q / (print_at.y * 1.6) * vec2(1.42, 1.0);
		if (max(abs(b.x), abs(b.y)) < 1.0) { paint = max(paint, torso * texture(boar_tex, b * vec2(0.5, -0.5) + 0.5).r); }
	}
	paint *= cloth * smoothstep(0.42, 0.62, rag); // dry brush: the cloth shows through
	lamp *= cloth;
	if ((bits & 8) != 0 && m.g > 0.6 && p.z < 0.0) { // lit eyes, or the visor
		lamp = max(lamp, smoothstep(0.011, 0.006, abs(p.y - eye_y)) * smoothstep(0.07, 0.058, abs(p.x)) * smoothstep(0.008, 0.016, abs(p.x)));
	}
	return vec2(paint, lamp);
}

// Smooth noise, 0..1: stretched along one side it runs like dirty water.
float grime_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + 1.0, vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// The same cuts as in character.gdshader.
float cut(int kind, vec2 p) {
	float wide = abs(p.x);
	if (kind == 1) { return smoothstep(0.052, 0.055, wide) * smoothstep(0.215, 0.212, wide) * smoothstep(0.085, 0.082, p.y); }
	if (kind == 4) { return step(p.x, 0.0); }
	if (kind == 5) { return smoothstep(-0.002, 0.002, p.y - 0.035); }
	if (kind == 7) { return smoothstep(0.2, 0.196, wide) * smoothstep(0.125, 0.121, p.y) * smoothstep(-0.265, -0.261, p.y); }
	if (kind == 8) { return smoothstep(0.11, 0.107, abs(p.y - p.x * 0.75)); }
	return 0.0;
}

void vertex() {
	marks = COLOR;
	at = vec3(CUSTOM1.w, CUSTOM2.w, CUSTOM3.w);
	wet = CUSTOM0.w;
	float every = 3.1 + fract(beat * 0.37) * 1.9;
	float turn = (TIME + beat * 7.3) / every;
	float t = fract(turn) * every - fract(sin(floor(turn) * 12.99 + beat) * 437.5) * (every - 0.4);
	float shut = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.12, 0.28, t));
	vec3 d = CUSTOM0.xyz * max(shut, mood.w) + CUSTOM1.xyz * mood.x + CUSTOM2.xyz * mood.y + CUSTOM3.xyz * mood.z;
	VERTEX += NORMAL * d.x + TANGENT * d.y + BINORMAL * d.z;
	// a sleeve lies on the arm, not in it
	float worn = max(step(0.004, marks.r) * smoothstep(cover.x + 0.01, cover.x - 0.01, marks.r), step(0.004, marks.b) * cover.z * 0.4);
	VERTEX += NORMAL * 0.005 * worn * textureLod(zone_tex, UV, 2.0).r * step(0.01, cover.x + cover.z);
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_person(VERTEX, FRAGCOORD.xy)) { discard; }
	if (gang.w < 0.0 && at.y < -gang.w + 0.45 * at.z) { discard; }
	vec2 on = UV + vec2(-gaze.x, gaze.y) * 0.0095 * wet; // the picture of the eye slides over the ball
	bool fighter = gang.x < -0.5;
	vec3 base = fighter && gang.z > 0.5 ? texture(alt_tex, on).rgb : texture(albedo_tex, on).rgb;
	vec3 zone = texture(zone_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float light = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float hair = zone.g * zone.b;
	float top = zone.g * (1.0 - zone.b);
	float legs = zone.b * (1.0 - zone.g);
	float skin = zone.r * (1.0 - wet);
	// a fighter's cloth takes the gang's colour and keeps its own folds and weave, then gets dirt, worn edges and rain
	float worn_shine = 0.0;
	if (fighter && top_tint.a > 0.0) {
		// the maker's mask leaves some faces out of the skin: on the front of a head, up to the brow, flesh stays as it is
		float flesh_like = step(0.55, marks.g) * step(at.z, 0.0) * step(at.y, eye_y + 0.055) * smoothstep(1.3, 1.55, base.r / max(base.b, 0.004)) * smoothstep(0.03, 0.06, light);
		float cloth_here = (1.0 - zone.r) * (1.0 - wet) * (1.0 - zone.g * zone.b) * (1.0 - flesh_like);
		bool low = marks.b > 0.004;
		vec3 dress = (low ? legs_tint.rgb : top_tint.rgb) * clamp(pow(light / 0.07, 0.6), 0.3, 2.3);
		// grime runs down him: long thin streaks, thickest from the knees to the ankles, at the hems and on the cuffs
		float round_ = atan(at.x, at.z + 0.001);
		float runs = grime_noise(vec2(round_ * 11.0, at.y * 3.5)) * 0.65 + grime_noise(vec2(round_ * 29.0, at.y * 8.0)) * 0.35;
		float where = max(smoothstep(0.62, 0.08, at.y), 0.7 * smoothstep(0.62, 0.52, at.y) * smoothstep(0.34, 0.5, at.y));
		where = max(where, smoothstep(0.55, 0.76, marks.r));
		where = max(where, 0.6 * smoothstep(0.2, 0.0, abs(at.y - print_at.x * 0.7)) * step(marks.r, 0.004));
		float grime = where * smoothstep(0.3, 0.75, runs + 0.2 * where);
		dress = mix(dress, vec3(0.028, 0.019, 0.013) * (0.6 + light * 3.0), grime * 0.75);
		float rubbed = smoothstep(0.55, 0.85, grime_noise(vec2(round_ * 6.0, at.y * 2.2) + 7.0)) * (1.0 - grime);
		dress = mix(dress, vec3(0.11, 0.075, 0.05) * (0.5 + light * 4.0), rubbed * 0.18);
		base = mix(base, dress, cloth_here);
		worn_shine = cloth_here * (1.0 - grime) * (low ? 0.35 : 0.75);
	}
	base = gang.x > 0.5 || fighter ? base : top_tint.a > 0.0 && top_tint.a < 0.6 ? mix(base, base * top_tint.rgb * 1.6, top) : mix(base, top_tint.rgb * clamp(light / zone_mean.x, 0.08, 2.0), top * top_tint.a);
	float leather = 0.0;
	if (gang.x > 0.5) {
		int bits = int(gang.y + 0.5);
		vec2 p = vec2(at.x, at.y - print_at.x);
		vec3 dress = mix(top_tint.rgb, second.rgb, cut(int(gang.x + 0.5), p));
		float fold = clamp(light / zone_mean.x, 0.25, 1.7);
		vec4 fine = texture(grain_tex, vec2(at.x + marks.a, at.y) * 5.0);
		float rubbed = smoothstep(0.55, 0.68, fine.r * 0.55 + fine.b * 0.4 + 0.09 * sin(at.x * 47.0 + 2.0 * sin(at.y * 31.0)) * sin(at.y * 53.0));
		dress *= mix(0.65, 1.0, smoothstep(-0.32, -0.05, p.y)); // dirt gathers low
		dress = mix(dress, vec3(dot(dress, vec3(0.33))) * 0.55 + 0.006, rubbed * 0.6);
		if ((bits & 2) != 0 && marks.r > 0.02 && at.x < 0.0) { dress = CREW * 0.42; }
		base = mix(base, dress * fold, top * 0.96);
		bool back = at.z > print_at.z;
		if ((back ? (bits & 16) : (bits & 32)) != 0 && marks.r < 0.004) {
			vec2 q = (p + vec2(0.0, (bits & 256) != 0 ? 0.03 : 0.0)) / (print_at.y * ((bits & 256) != 0 ? 1.65 : 1.0)) * vec2(back ? 1.42 : -1.42, 1.0);
			if (max(abs(q.x), abs(q.y)) < 1.0) {
				float ink = texture(boar_tex, q * vec2(0.5, -0.5) + 0.5).r * top * (0.9 - 0.7 * rubbed);
				base = mix(base, ((bits & 512) != 0 ? vec3(0.42, 0.36, 0.27) : CREW * 0.5) * (0.55 + 0.45 * fold), ink);
			}
		}
		if (gang.w > 0.5 && marks.g > 0.6 && at.z < 0.0) { // smeared on with two fingers: ragged, thin in places
			float h = at.y - eye_y + 0.0025 * sin(at.x * 230.0) + 0.0015 * sin(at.x * 610.0 + 1.0);
			float band = smoothstep(0.019, 0.014, abs(h + 0.002)) * smoothstep(0.078, 0.066, abs(at.x));
			band *= skin * (0.62 + 0.38 * smoothstep(0.4, 0.6, fine.r)) * 0.9;
			base = mix(base, CREW * 0.42 * (0.5 + light * 3.0), band);
		}
		leather = gang.z * top * (1.0 - 0.6 * rubbed);
	}
	vec2 mark = vec2(0.0);
	if (fighter) {
		int bits = int(-gang.x + 0.5);
		float rag = texture(grain_tex, vec2(at.x + at.z, at.y) * 7.0).r;
		mark = sign_at(bits, at, marks, (1.0 - zone.r) * (1.0 - wet) * (1.0 - zone.g * zone.b), rag);
		base = mix(base, second.rgb * 0.3 * clamp(0.4 + light * 5.0, 0.4, 1.3), mark.x * 0.9);
		base = mix(base, second.rgb * 0.4, mark.y);
		float flesh_here = zone.r * (1.0 - wet);
		if ((bits & 256) != 0 && marks.r > 0.03 && marks.r < 0.7) { // blackwork down the arm
			vec4 ink = texture(grain_tex, vec2(marks.r * 2.0 + at.z, at.x + at.y) * 3.0);
			float line = smoothstep(0.1, 0.04, abs(fract(marks.r * 9.0 + ink.r * 1.7) - 0.5) - 0.12);
			base = mix(base, base * vec3(0.16, 0.22, 0.26), flesh_here * line * step(0.42, ink.b + 0.1));
		}
		if ((bits & 128) != 0 && marks.g > 0.6 && at.z < 0.0) {
			float h = at.y - eye_y + 0.004 * sin(at.x * 230.0) + 0.002 * sin(at.x * 610.0 + 1.0);
			base = mix(base, CREW * 0.4 * (0.4 + light * 3.0), flesh_here * smoothstep(0.022, 0.014, abs(h)) * smoothstep(0.075, 0.06, abs(at.x)) * (0.55 + 0.45 * rag));
		}
	}
	base = mix(base, legs_tint.rgb * clamp(light / zone_mean.y, 0.08, 2.6), fighter ? 0.0 : legs * legs_tint.a);
	base = mix(base, hair_tint.rgb * clamp(light / zone_mean.z, 0.08, 2.4), hair * hair_tint.a);
	base = mix(base, base * skin_tone.rgb, skin);
	// a jersey under the dress and tights below it: it rains here
	float on_arm = step(0.004, marks.r) * smoothstep(cover.x + 0.004, cover.x - 0.004, marks.r);
	float on_leg = step(0.004, marks.b) * cover.z;
	float on_chest = step(marks.r, 0.004) * step(marks.b, 0.004) * smoothstep(0.62, 0.55, marks.g) * cover.y;
	float jersey = skin * clamp(on_arm + on_leg + on_chest, 0.0, 1.0);
	float rib = 0.9 + 0.1 * sin((marks.r * 260.0 + marks.g * 40.0) * step(marks.b, 0.004));
	base = mix(base, under.rgb * rib * (1.0 - 0.45 * smoothstep(cover.x - 0.03, cover.x - 0.024, marks.r) * on_arm), jersey);
	skin *= 1.0 - jersey;
	orm = mix(orm, vec3(orm.r, mix(0.85, 0.5, cover.w), 0.0), jersey);

	vec3 relief = texture(normal_tex, UV).rgb;
	relief.xy = mix(relief.xy, vec2(0.5), jersey * 0.6);
	float pore = 0.0;
	if (VERTEX.z > -3.0) {
		vec4 g = texture(grain_tex, UV * vec2(1.0, 1.5) * 9.0) - 0.5;
		float near = smoothstep(3.0, 1.0, -VERTEX.z);
		relief.xy += g.ba * skin * 0.09 * near;
		pore = (abs(g.b) + abs(g.a)) * skin * near;
	}
	NORMAL_MAP = relief;
	float cloth = (1.0 - skin) * (1.0 - orm.b) * (1.0 - wet) * (1.0 - hair);
	float up = smoothstep(0.35, 0.9, normalize(world_normal).y);
	float rough = mix(orm.g, clamp(orm.g + pore * 0.3, 0.34, 0.75), skin);
	rough = max(rough, 0.5 * max(hair, cloth));
	// one wears a shell that shines in the rain, the next a knit that does not: a jacket is never the same stuff as his face
	rough = mix(rough, fighter ? rough : mix(0.34, 0.92, fract(beat * 0.618)), top * cloth * 0.7);
	rough = mix(rough, 0.5, leather);
	rough = mix(rough, 0.3, worn_shine * (0.4 + 0.6 * up)); // wet leather and wet folds catch the neon
	rough = mix(rough, 0.06, wet);
	ROUGHNESS = rough * (1.0 - 0.24 * up * cloth);
	METALLIC = orm.b * (1.0 - wet);
	SPECULAR = mix(mix(0.45, 0.4, skin), 0.75, wet);
	float far = smoothstep(3.0, 11.0, length(VERTEX));
	float face = skin * (1.0 - far); // near the lens a face gets the light a photographer would give it
	// the fighters' relief is creased deep enough as it was made: near the lens at full strength their trousers look like foil
	NORMAL_MAP_DEPTH = fighter ? mix(0.55, 0.45, far) : 1.0 + 0.35 * (1.0 - far);
	AO = mix(1.0, orm.r, mix(0.7, 1.0, face));
	AO_LIGHT_AFFECT = mix(0.35, 0.7, face);
	SSS_STRENGTH = skin * 0.5;
	RIM = cloth * smoothstep(0.35, 0.8, orm.g) * 0.3;
	RIM_TINT = 0.6;
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0) * (0.55 + 0.45 * up);
	float block = mix(mix(1.0, mix(mix(1.0, 1.25, top), 0.75, legs), far), mix(1.0, 1.35, far), skin);
	ALBEDO = base * block / max(1.0, dot(base * block, vec3(0.2126, 0.7152, 0.0722)) / mix(0.24, 0.36, skin)); // white cloth in a dark street, not a lamp
	vec3 n = normalize(NORMAL);
	float wrap = clamp(dot(n, vec3(-0.46, 0.66, 0.59)) * 0.75 + 0.25, 0.0, 1.0);
	float side = wrap * wrap * key * mix(0.55, 1.35, far) * (1.0 - 0.6 * orm.b);
	rim *= mix(1.0, 1.9, far) * (0.45 + 0.75 * smoothstep(-0.4, 0.7, n.y + 0.35 * abs(n.x)));
	float pale = 1.0 - 0.75 * smoothstep(0.12, 0.3, dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))) * (1.0 - skin);
	EMISSION = ALBEDO * (lift + side) * pale * orm.r;
	// soft from above and one side, red where the skin turns away from it, dark in the folds, and a little oil on brow, nose and cheek
	const vec3 LAMP = vec3(-0.49, 0.62, 0.61);
	float lit = smoothstep(-0.3, 0.95, dot(n, LAMP));
	vec3 flesh = mix(vec3(0.5, 0.13, 0.07), vec3(1.0, 0.96, 0.9), smoothstep(0.02, 0.6, lit)) * lit;
	float hollow = orm.r * orm.r;
	float shine = pow(max(dot(n, normalize(LAMP + VIEW)), 0.0), 26.0) * (1.0 - orm.g * 0.7);
	EMISSION = mix(EMISSION, (ALBEDO * (lift * 0.35 + flesh * key * 1.25) + vec3(0.9, 0.95, 1.0) * shine * 0.035) * hollow, face);
	EMISSION += wet * (1.0 - far) * pow(max(dot(n, normalize(vec3(-0.35, 0.75, 0.56) + VIEW)), 0.0), 220.0) * 0.55; // light in the eye
	EMISSION += edge.rgb * rim * edge.a * pale * (1.0 - wet);
	EMISSION += second.rgb * (mark.y * 1.6 + mark.x * 0.03); // the lamps say whose he is from across the yard, the paint does close up
	if (fighter) { // dark cloth on a dark street: its outline is drawn by light, not by brighter cloth
		EMISSION += mix(edge.rgb, second.rgb, 0.35) * pow(1.0 - facing, 2.0) * (0.45 + 0.55 * up) * 0.42 * (1.0 - skin) * (1.0 - wet);
		EMISSION += ALBEDO * side * 0.6 * orm.r; // and the soft light from the side that shows its folds
	}
}
