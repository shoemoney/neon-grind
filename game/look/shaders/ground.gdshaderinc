// What every surface you ride knows about what stands on it and where the water lies. Needs common.gdshaderinc first.
// Both pictures are filled by look/mirror.gd.

// Row 0: middle of one person and how far his shade reaches (0 ends the list). Rows 1 and 2: his feet, or the two
// trucks of the rider's board; row 3: the body over them. xyz in the world, w how much of it there is.
uniform sampler2D contacts_tex : hint_default_black, filter_nearest, repeat_disable;
// r: how strongly water stands along a kerb or the foot of a ramp, g: the height of that ground.
uniform sampler2D kerb_tex : hint_default_black, filter_linear, repeat_disable;
const vec2 KERB_FROM = vec2(-170.0, -175.0);
const vec2 KERB_SIZE = vec2(344.0, 350.0);

// The east of town, Razorback Yard and Chrome Heights, is where the brawls are: there the street stays a ground for people.
// Only the street: the terraces up the Heights are dark stone already, and dimmed like the Yard they went black.
float fight_ground(vec3 p) {
	return smoothstep(50.0, 58.0, p.x) * (1.0 - smoothstep(3.0, 5.0, p.y));
}
// How much of its mirror the floor keeps: look/mirror.gd takes some away while there is a fight.
float mirror_kept() {
	return 1.0 - texelFetch(contacts_tex, ivec2(0, 4), 0).r;
}
// One round patch of shade lying in the surface itself, so it follows a ramp as well as a floor.
float contact_spot(vec3 d, vec3 n, float radius, float thin, float thick) {
	float h = dot(d, n);
	return (1.0 - smoothstep(radius * 0.3, radius, length(d - n * h))) * (1.0 - smoothstep(thin, thick, abs(h)));
}
float contact_dark(vec3 p, vec3 n) {
	float lit = 1.0;
	for (int i = 0; i < 12; i++) {
		vec4 who = texelFetch(contacts_tex, ivec2(i, 0), 0);
		if (who.w <= 0.0) {
			break;
		}
		vec3 to = p - who.xyz;
		if (dot(to, to) > who.w * who.w) {
			continue;
		}
		vec4 a = texelFetch(contacts_tex, ivec2(i, 1), 0);
		vec4 b = texelFetch(contacts_tex, ivec2(i, 2), 0);
		vec4 body = texelFetch(contacts_tex, ivec2(i, 3), 0);
		float under;
		if (i == 0) { // the rider: a board is long, so the shade runs from truck to truck
			vec3 ab = b.xyz - a.xyz;
			vec3 near = a.xyz + ab * clamp(dot(p - a.xyz, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
			under = max(contact_spot(p - near, n, 0.3, 0.06, 0.4) * 0.8 * a.w, max(contact_spot(p - a.xyz, n, 0.17, 0.05, 0.3) * a.w, contact_spot(p - b.xyz, n, 0.17, 0.05, 0.3) * b.w));
		} else {
			under = max(contact_spot(p - a.xyz, n, 0.27, 0.07, 0.35) * a.w, contact_spot(p - b.xyz, n, 0.27, 0.07, 0.35) * b.w);
		}
		lit *= (1.0 - under * 0.85) * (1.0 - contact_spot(p - body.xyz, n, 0.72, 0.2, 0.95) * mix(0.6, 0.75, fight_ground(p)) * body.w);
	}
	return 1.0 - lit;
}
// Water gathered against a kerb or a ramp foot, broken into its own pools. Level ground at that height only.
float kerb_water(vec3 p, vec3 n) {
	vec2 k = textureLod(kerb_tex, (p.xz - KERB_FROM) / KERB_SIZE, 0.0).rg;
	if (k.r <= 0.0 || n.y < 0.95 || abs(p.y - k.g) > 0.2) {
		return 0.0;
	}
	return k.r * smoothstep(0.3, 0.62, texture(noise_tex, p.xz * 0.31 + 0.77).g);
}

// Where the ground has dried, 0..1: patches a few metres across that stay matt, and what is skated (look/dry_lines.gd:
// r how dry, g the height). Level ground only; the drain is in its own downpour.
uniform sampler2D dry_tex : hint_default_black, filter_linear, repeat_disable;
float dry_ground(vec3 p, vec3 n) {
	if (n.y < 0.93 || p.x < -100.0) {
		return 0.0;
	}
	float field = texture(noise_tex, p.xz * 0.029 + 0.43).r * 0.74 + texture(noise_tex, p.xz * 0.057 + 0.11).g * 0.26;
	float patch_ = smoothstep(0.575, 0.645, field);
	vec2 lane = textureLod(dry_tex, (p.xz - KERB_FROM) / KERB_SIZE, 0.0).rg;
	float worn = lane.r * (1.0 - step(0.3, abs(p.y - lane.g))) * smoothstep(0.3, 0.55, texture(noise_tex, p.xz * 0.13 + 0.61).g);
	return max(patch_, worn * 0.9);
}
// The ring Voss is fought in stays lit, and its edge falls away cold and deep, so he and the rider stand out of it.
float arena_edge(vec3 p) {
	return smoothstep(7.0, 18.0, length(p.xz - vec2(98.0, -138.0))) * smoothstep(5.2, 5.8, p.y) * step(70.0, p.x) * step(p.z, -100.0);
}

// The city lying in the wet floor: look/mirror.gd paints it, compass across and steepness down. jog: what the water and
// the stone do to the ray, rings, swell and grain, so the smear breaks as a real one does.
uniform sampler2D smear_tex : hint_default_black, filter_linear, repeat_enable;
vec3 sign_smear(vec3 p, vec3 eye, vec2 jog) {
	vec3 d = p - eye;
	float flat_ = length(d.xz);
	if (d.y > -0.05 || flat_ < 0.3) {
		return vec3(0.0);
	}
	float t = -d.y / flat_;
	// short strokes across the run of the streak: the wet stone takes it up unevenly, stronger here, gone there
	// metres apart no two are alike: the texture of the floor bends each its own way and lets some run strong, some hardly
	vec3 odd = vec3(texture(noise_tex, p.xz * 0.071 + 0.31).r, texture(noise_tex, p.xz * 0.113 + 0.77).g, texture(noise_tex, p.xz * 0.043 + 0.9).r) - 0.47;
	float grain = texture(noise_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p.xz * 0.53 + odd.xy * 2.3).g * 0.65 + texture(noise_tex, p.xz * 0.27 + 0.57).r * 0.35;
	vec2 uv = vec2(atan(d.x, d.z) / 6.283185 + 0.5 + jog.x * 0.016 + (grain - 0.5) * 0.008 + odd.x * 0.018, clamp(t / (t + 0.3) + jog.y * 0.06 + (grain - 0.5) * 0.045 + odd.y * 0.09, 0.01, 0.99));
	vec3 c = textureLod(smear_tex, uv, 0.0).rgb;
	float brawl = fight_ground(p);
	// there the water film is finer and more even: coarse grain went to black blotches under the lens of a fight
	float fine = texture(noise_tex, p.xz * 2.1 + 0.41).g;
	c *= (0.65 + c * 0.6) * mix(0.42 + 1.45 * smoothstep(0.32, 0.68, grain), 0.86 + 0.34 * smoothstep(0.25, 0.75, fine), brawl);
	// the drops break it across
	c *= mix(0.78 + 0.44 * smoothstep(0.35, 0.65, texture(noise_tex, vec2(p.x * 0.09 + p.z * 0.13, (p.z - p.x) * 1.9)).b), 1.0, brawl);
	c *= mix(clamp(1.22 + odd.z * 2.8, 0.55, 1.9), 1.0, brawl);
	c /= 1.0 + c * 0.5;
	if (brawl < 1.0) {
		// streaks, not sheets: the faint skirts fall away, and the peak is held under white by its own loudest colour, so
		// cyan stays cyan and the rider stays the first thing seen
		vec3 keen = c * c / (c + 0.5);
		keen *= 0.36 / (0.36 + max(keen.r, max(keen.g, keen.b)) * 0.9);
		c = mix(keen, c, brawl);
	}
	if (brawl > 0.0) {
		// narrow and dark: the faint skirts go, the hearts stay at half; and pink is the gang's colour, so most of it turns amber
		float pink = clamp((c.b - c.g) * 4.0 / max(c.r, 1e-3), 0.0, 1.0) * clamp((c.r - c.g) * 2.0 / max(c.r, 1e-3), 0.0, 1.0);
		vec3 warm = mix(c, dot(c, vec3(0.5, 0.4, 0.1)) * vec3(1.25, 0.95, 0.6), pink * 0.7);
		c = mix(c, warm * warm / (warm + 0.16) * 0.8, brawl);
	}
	return c * mirror_kept();
}
