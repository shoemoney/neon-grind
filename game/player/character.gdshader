shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, sss_mode_skin;
// Everybody but the hero. One material per sculpt; who a person is (clothes, hair, skin, crew colour)
// comes in as instance uniforms, so a street of strangers costs no extra materials.
// zones: red skin, green top, blue trousers, green+blue hair.
#define PERSON
#include "res://look/shaders/sight.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D emit_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D zone_tex : hint_default_black, filter_linear_mipmap;
// average linear brightness of top, trousers and hair in the texture: a tint replaces that average
uniform vec3 zone_mean = vec3(0.1);
uniform float glow_energy = 1.3;
// a floor under black cloth so a figure still reads against a night street
uniform float lift = 0.05;
// a key light of his own, high on the camera's left: a night street leaves people one flat dark shape, and a
// face, a jacket and a pair of legs only separate where light falls off across them
uniform float key = 0.24;

instance uniform vec4 top_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 legs_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 hair_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 skin_tone : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 edge : source_color = vec4(0.62, 0.74, 1.0, 0.2);
// everybody blinks, in the shader alone: the alpha of zone_tex holds how high a texel lies in the open eye (0 .. 0.8)
uniform vec3 lid_colour : source_color = vec3(0.4);
uniform float blinks = 0.0; // 1 on, -1 holds the lids shut (tests/shot_face.gd)
instance uniform float beat = 0.0; // his own rhythm
instance uniform vec4 glow_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);

// People put together from parts (player/crew.gd). tools/crew.py wrote into the vertex colour: how far down the arm (0 none
// .. 1), 1 on the head, how far down the leg, depth + 0.5; and into the second UV the place seen from the front in metres.
uniform float marked = 0.0;
uniform float skin_mean = 0.15;
uniform vec3 flesh_colour = vec3(0.14, 0.066, 0.044); // the mean of his arms, for shins that were trousers
uniform vec4 print_at = vec4(1.3, 0.18, 0.0, 0.0); // height, half its size, depth of the middle of the chest
uniform sampler2D boar_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain_tex : hint_default_white, filter_linear_mipmap_anisotropic; // relief of cloth (rg) and of skin (ba)
uniform float grain = 0.0;
instance uniform vec4 garb = vec4(0.0); // weave (-1 on a head of its own), sleeve length, marks (bits), 1 = without his own head
instance uniform vec4 second : source_color = vec4(0.1, 0.1, 0.1, 1.0);
const vec3 CREW = vec3(1.0, 0.027, 0.246); // the Razorbacks' pink

varying vec3 world_normal;
varying flat float shut;
varying vec4 marks;
varying vec2 place;

bool mark(int bit) {
	return (int(garb.z + 0.5) & bit) != 0;
}

// The cloth of the top in two colours; `a` is what he would wear plain.
vec3 weave(int kind, vec3 a, vec2 p) {
	vec3 b = second.rgb;
	float wide = abs(p.x);
	if (kind == 1) { // a leather jacket with panels let in at both sides of the zip
		float in_ = smoothstep(0.052, 0.055, wide) * smoothstep(0.215, 0.212, wide) * smoothstep(0.085, 0.082, p.y - print_at.x);
		float seam = smoothstep(0.004, 0.0015, min(abs(wide - 0.054), abs(p.y - print_at.x - 0.083)));
		return mix(mix(a, b, in_), a * 0.3, seam);
	}
	if (kind == 2) { return mix(a, b, smoothstep(0.46, 0.5, abs(fract(p.y * 9.0) - 0.5) * 2.0)); }
	if (kind == 3) {
		vec2 l = abs(fract(p * 11.0) - 0.5) * 2.0;
		vec2 fine = step(0.9, abs(fract(p * 11.0 + 0.25) - 0.5) * 2.0);
		vec3 c = mix(a, b, (step(0.55, l.x) + step(0.55, l.y)) * 0.5);
		return mix(c, a * 0.25, max(fine.x, fine.y) * 0.6);
	}
	if (kind == 4) { return p.x > 0.0 ? a : b; }
	if (kind == 5) { return mix(a, b, smoothstep(0.002, -0.002, print_at.x + 0.035 - p.y)); }
	if (kind == 7) { // a vest over the jacket: shoulders and sleeves stay dark
		float in_ = smoothstep(0.2, 0.196, wide) * smoothstep(0.125, 0.121, p.y - print_at.x) * smoothstep(-0.265, -0.261, p.y - print_at.x);
		return mix(a, b, in_ * smoothstep(0.004, 0.008, wide));
	}
	if (kind == 8) { // a broad sash of colour across chest and back
		float d = p.y - print_at.x - p.x * 0.75;
		return mix(a, b, smoothstep(0.11, 0.107, abs(d)));
	}
	return a;
}

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	float every = 3.1 + fract(beat * 0.37) * 1.9;
	float turn = (TIME + beat * 7.3) / every;
	float t = fract(turn) * every - fract(sin(floor(turn) * 12.99 + beat) * 437.5) * (every - 0.4);
	marks = marked > 0.5 ? COLOR : vec4(0.0, 0.0, 0.0, 0.5);
	place = UV2;
	if (garb.y > 0.0 && marks.r > 0.004 && !mark(1)) { // a sleeve lies on the arm, not in it
		VERTEX += NORMAL * 0.006 * textureLod(zone_tex, UV, 2.0).r * smoothstep(garb.y + 0.01, garb.y - 0.01, marks.r);
	}
	if (mark(1024) && marks.b > 0.505 && marks.g < 0.5) { // a shin inside a trouser leg
		vec3 z = textureLod(zone_tex, UV, 2.0).rgb;
		VERTEX -= NORMAL * 0.016 * z.b * (1.0 - z.g);
	}
	shut = blinks < 0.0 ? 1.0 : blinks * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.12, 0.28, t));
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_person(VERTEX, FRAGCOORD.xy)) { discard; } // look/: off unless Look feeds this material
	if (garb.w > 0.5 && marks.g > 0.5) { discard; }
	vec3 base = texture(albedo_tex, UV).rgb;
	vec4 zones = texture(zone_tex, UV);
	vec3 zone = zones.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float lid = shut > 0.0 ? step(zones.a, 0.92) * smoothstep(0.84 * (1.0 - shut), 0.84 * (1.0 - shut) + 0.06, zones.a + 0.05) : 0.0;
	base = mix(base, lid_colour * mix(1.0, 0.72, smoothstep(0.25, 0.0, zones.a)), lid);
	zone = mix(zone, vec3(1.0, 0.0, 0.0), lid);
	orm = mix(orm, vec3(1.0, 0.6, 0.0), lid);
	float light = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float hair = zone.g * zone.b;
	float top = zone.g * (1.0 - zone.b);
	float legs = zone.b * (1.0 - zone.g);
	float bare_leg = 0.0;
	if (mark(1024) && marks.g < 0.5) {
		bare_leg = legs * smoothstep(0.505, 0.51, marks.b);
		float hem = legs * smoothstep(0.485, 0.488, marks.b) * (1.0 - bare_leg);
		float ink = mark(1) ? smoothstep(0.1, 0.3, sin(marks.b * 70.0 + 2.2 * sin(place.y * 37.0) + 2.0 * sin(marks.a * 43.0))) : 0.0;
		base = mix(base, flesh_colour * mix(1.0, clamp(light / zone_mean.y, 0.5, 1.5), 0.35) * mix(vec3(1.0), vec3(0.2, 0.24, 0.3), ink * 0.9), bare_leg);
		base *= 1.0 - 0.4 * hem;
		legs -= bare_leg;
		zone = mix(zone, vec3(1.0, 0.0, 0.0), bare_leg);
		orm = mix(orm, vec3(1.0, 0.58, 0.0), bare_leg);
	}
	float leather = 0.0;
	float rubbed = 0.0;
	if (garb.x > 0.5) {
		int kind = int(garb.x + 0.5);
		leather = kind == 6 || kind == 1 || kind >= 7 ? top : 0.0;
		float fold = clamp(light / zone_mean.x, 0.3, 1.9);
		vec3 dress = weave(kind, top_tint.rgb, place);
		if (leather > 0.0 && garb.z > 0.5) { // years of street on it: rubbed patches, dirt that gathers low
			float a = sin(place.x * 47.0 + 2.1 * sin(place.y * 31.0 + marks.a * 23.0)) * sin(place.y * 53.0 + 1.9 * sin(place.x * 37.0 + marks.a * 41.0));
			float b = sin(place.x * 17.0 + 3.0 * sin(place.y * 13.0)) * sin(place.y * 19.0 + marks.a * 11.0);
			vec4 fine = texture(grain_tex, vec2(place.x + marks.a, place.y) * 5.0); // sharp: scuffs and cracks, not clouds
			rubbed = smoothstep(0.52, 0.66, fine.r * 0.5 + fine.b * 0.35 + (a + b) * 0.09 + 0.08);
			dress *= 1.0 - 0.3 * smoothstep(0.05, 0.75, a * 0.6 + b * 0.6);
			dress = mix(dress, vec3(dot(dress, vec3(0.33))) * 0.55 + 0.006, rubbed * 0.75);
			dress *= mix(0.62, 1.0, smoothstep(-0.32, -0.05, place.y - print_at.x));
			fold = pow(fold, 1.45);
		} else {
			fold = pow(fold, 1.25); // cloth keeps its shadows, dyed or not
		}
		base = mix(base, dress * fold, top * 0.96);
		top = 0.0;
	}
	base = mix(base, top_tint.rgb * clamp(light / zone_mean.x, 0.12, 2.2), top * top_tint.a);
	base = mix(base, legs_tint.rgb * clamp(light / zone_mean.y, 0.12, 2.2), legs * legs_tint.a);
	base = mix(base, hair_tint.rgb * clamp(light / zone_mean.z, 0.1, 2.0), hair * hair_tint.a);
	base = mix(base, base * skin_tone.rgb, zone.r);
	base *= garb.x < -0.5 ? 1.0 - marks.b : 1.0; // a head of its own: the shadow of the jaw on the neck
	if (garb.z > 0.5 || garb.y > 0.0) {
		float shade = clamp(light / skin_mean, 0.45, 1.6);
		float arm = marks.r;
		if (arm > 0.004) {
			float sleeve = zone.r * smoothstep(garb.y + 0.004, garb.y - 0.004, arm);
			if (mark(1)) { // tattoos: bent bands and thorns, thinning out toward the hand
				float ring = sin(arm * 62.0 + 2.4 * sin(place.y * 41.0) + 1.8 * sin(marks.a * 47.0));
				float ink = smoothstep(0.05, 0.25, ring - smoothstep(0.55, 0.85, arm) * 0.9) * smoothstep(0.86, 0.8, arm);
				base = mix(base, base * vec3(0.16, 0.2, 0.26), ink * zone.r * 0.92);
			} else if (garb.y > 0.0) {
				vec3 c = mark(2) && place.x < 0.0 ? CREW * 0.5 : second.rgb;
				c *= 0.75 + 0.5 * shade * (0.8 + 0.2 * sin(arm * 90.0 + 5.0 * sin(marks.a * 30.0 + place.y * 20.0)));
				c *= mix(1.0, 0.45, smoothstep(garb.y - 0.03, garb.y - 0.024, arm));
				base = mix(base, c, sleeve);
				zone.r *= 1.0 - sleeve;
				orm = mix(orm, vec3(1.0, 0.9, 0.0), sleeve);
			}
			if (mark(2) && place.x < 0.0 && arm < 0.74) { // one sleeve in the crew's colour
				float dyed = max(zone.g * (1.0 - zone.b), 1.0 - smoothstep(0.0, 0.2, zone.r + zone.g + zone.b)) * smoothstep(0.02, 0.03, arm);
				base = mix(base, CREW * 0.46 * clamp(0.35 + light / zone_mean.x * 0.65, 0.3, 1.5), dyed);
			}
			if (mark(4)) {
				float glove = zone.r * smoothstep(0.765, 0.772, arm);
				base = mix(base, vec3(0.018, 0.017, 0.019) * shade, glove);
				zone.r *= 1.0 - glove;
				orm = mix(orm, vec3(1.0, 0.5, 0.0), glove);
			}
			if (mark(8) && place.x < 0.0) {
				float band = smoothstep(0.155, 0.16, arm) * smoothstep(0.235, 0.23, arm);
				base = mix(base, CREW * 0.55 * (0.7 + 0.3 * sin(arm * 420.0)), band);
				zone.r *= 1.0 - band;
				orm = mix(orm, vec3(1.0, 0.8, 0.0), band);
			}
		}
		if (mark(64) && marks.b < 0.86 && marks.g < 0.5) { // whatever is white on him (piping, stripes) is pink, the rest of the trimmings black, and a stripe runs down the trousers
			float bare = 1.0 - smoothstep(0.1, 0.3, zone.r + zone.g + zone.b);
			float line = marks.b > 0.02 ? smoothstep(0.024, 0.021, abs(marks.a - 0.5 - print_at.z)) * smoothstep(0.1, 0.11, abs(place.x)) * zone.b : 0.0;
			float white = smoothstep(0.2, 0.35, light);
			base = mix(base, mix(vec3(0.02), CREW * 0.34 * clamp(light * 1.6, 0.35, 1.0), white), bare);
			base = mix(base, CREW * 0.34, line);
		}
		if (arm <= 0.004 && mark(48)) {
			bool back = marks.a - 0.5 > print_at.z;
			vec2 at = (place - vec2(0.0, print_at.x - (mark(256) ? 0.03 : 0.0))) / (print_at.y * (mark(256) ? 1.65 : 1.0)) * vec2(back ? 1.42 : -1.42, 1.0);
			if (max(abs(at.x), abs(at.y)) < 1.0 && (back ? mark(16) : mark(32))) {
				float ink = texture(boar_tex, at * vec2(0.5, -0.5) + 0.5).r * zone.g;
				vec3 paint = mark(512) ? vec3(0.42, 0.36, 0.27) : CREW * 0.5; // bone on pink cloth
				base = mix(base, paint * (0.55 + 0.45 * clamp(light / zone_mean.x, 0.0, 1.5)), ink * (0.9 - 0.8 * rubbed)); // print that has cracked
			}
		}
		if (mark(128) && place.x > 0.0) {
			float band = smoothstep(0.42, 0.425, marks.b) * smoothstep(0.5, 0.495, marks.b);
			base = mix(base, CREW * 0.5 * (0.72 + 0.28 * sin(marks.b * 330.0 + marks.a * 25.0)), band);
			orm = mix(orm, vec3(1.0, 0.85, 0.0), band);
		}
	}
	if (garb.z > 0.5 && marks.g < 0.5) { // a tracksuit's teal edging is nobody's colour here
		base = mix(base, vec3(0.3 * min(base.r, min(base.g, base.b)) + 0.012), smoothstep(1.5, 2.0, base.g / max(base.r, 0.004)) * smoothstep(0.7, 0.85, base.g / max(base.b, 0.004)) * (1.0 - zone.r));
	}
	float cloth = (1.0 - zone.r) * (1.0 - orm.b);
	vec3 relief = texture(normal_tex, UV).rgb;
	relief = mix(relief, vec3(0.5, 0.5, 1.0), bare_leg * 0.75);
	float pore = 0.0;
	if (grain > 0.5 && VERTEX.z > -4.5) { // cloth has a weave and skin has pores, and they shine differently
		bool strip = UV.y < 0.3334; // the head has a finer part of the picture
		vec4 g = texture(grain_tex, UV * vec2(1.0, 1.5) * (strip ? 7.0 : 15.0)) - 0.5;
		float near = smoothstep(4.5, 1.6, -VERTEX.z);
		base *= 1.0 - (abs(g.b) + abs(g.a)) * zone.r * 0.35 * near;
		relief.xy += (g.rg * cloth * (1.0 - leather) * 0.16 + g.ba * zone.r * 0.21) * near;
		pore = (abs(g.b) + abs(g.a)) * zone.r * near;
	}
	NORMAL_MAP = relief;
	// rain sits on shoulders, heads and thighs
	float up = smoothstep(0.35, 0.9, normalize(world_normal).y);
	float rough = mix(orm.g, max(orm.g, 0.74), cloth * (1.0 - leather)); // woven cloth is dull, skin is oily, leather is waxed
	rough = mix(rough, clamp(orm.g * 0.92 + pore * 0.5, 0.42, 0.74), zone.r);
	rough = mix(rough, clamp(orm.g * 0.78, 0.46, 0.62) + 0.2 * rubbed, leather);
	ROUGHNESS = rough * (1.0 - 0.24 * up * cloth);
	METALLIC = orm.b;
	SPECULAR = mix(0.5, 0.38, zone.r);
	SSS_STRENGTH = zone.r * 0.35;
	// fibres catch light at grazing angles; skin and metal do not
	RIM = cloth * smoothstep(0.35, 0.8, orm.g) * 0.45;
	RIM_TINT = 0.6;
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0) * (0.55 + 0.45 * up);
	// far off a person is three blocks: a face, a jacket, a pair of legs. Push them apart as he shrinks
	float far = smoothstep(3.0, 11.0, length(VERTEX));
	float flesh = zone.r;
	float block = mix(1.0, mix(mix(1.0, 1.3, top), 0.62, legs), far);
	block = mix(block, mix(1.0, 1.45, far), flesh);
	ALBEDO = base * block / max(1.0, dot(base * block, vec3(0.2126, 0.7152, 0.0722)) / 0.3); // white cloth in a dark street, not a lamp
	vec3 n = normalize(NORMAL);
	float wrap = clamp(dot(n, vec3(-0.46, 0.66, 0.59)) * 0.75 + 0.25, 0.0, 1.0);
	float side = wrap * wrap * key * mix(0.55, 1.35, far) * (1.0 - 0.6 * orm.b);
	// the edge light comes from behind and above: strong on the shoulders and hat, thin down the legs
	rim *= mix(1.0, 1.9, far) * (0.45 + 0.75 * smoothstep(-0.4, 0.7, n.y + 0.35 * abs(n.x)));
	vec3 glow = texture(emit_tex, UV).rgb;
	glow = mix(glow, glow_tint.rgb * max(glow.r, max(glow.g, glow.b)), glow_tint.a);
	// pale cloth has light enough of its own: the borrowed key and edge light would make it a lantern
	float pale = 1.0 - 0.75 * smoothstep(0.12, 0.3, dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))) * (1.0 - flesh);
	EMISSION = glow * glow_energy + ALBEDO * (lift + side) * pale + edge.rgb * rim * edge.a * pale;
}
