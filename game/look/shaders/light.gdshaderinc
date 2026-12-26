// Everything Look adds as light: rain streaks and sparks, ribbons, light under signs, time slices, rims, impact stars.
// One text for all of them, because the engine translates each text for seconds at the first launch; `kind` picks.
// Defaults per kind: Look.LIGHTS. The rider's outline kinds were made for front faces only and draw nothing on back ones.
uniform int kind = 0;
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform float energy = 1.0;
uniform float strength = 0.11;
uniform float near_fade = 1.5;
uniform float core = 0.6; // ribbon: how white the middle burns
uniform float pulse = 0.0; // ribbon, > 0: light running along it (UV.x in metres)
uniform float roll = 0.0;
uniform float fade = 1.0;
uniform float life = 1.0; // slice: 1 fresh, 0 gone
uniform vec4 hero = vec4(0.0); // slice: view-space centre and radius of the rider, it never lies over him
uniform vec3 counter : source_color = vec3(1.0, 0.42, 0.22);
uniform float fill = 0.0;
uniform float around = 0.0; // rim, 1: the whole outline (Overclock)
uniform vec3 fill_color : source_color = vec3(0.62, 0.72, 1.0);

void vertex() {
	if (kind == 5) {
		float s = length(MODEL_MATRIX[0].xyz);
		mat4 rot = mat4(vec4(cos(roll), sin(roll), 0.0, 0.0), vec4(-sin(roll), cos(roll), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]) * rot;
	}
}

void fragment() {
	ALPHA = 1.0;
	if (kind == 0) {
		// soft tapered streak for rain and sparks (the particle system aligns Y to velocity)
		float x = 1.0 - abs(UV.x - 0.5) * 2.0;
		float y = sin(UV.y * 3.14159);
		ALBEDO = COLOR.rgb * energy;
		ALPHA = x * y * COLOR.a * smoothstep(0.3, near_fade, -VERTEX.z);
	} else if (kind == 1) {
		float across = 1.0 - abs(UV.y - 0.5) * 2.0;
		vec3 c = mix(COLOR.rgb, vec3(1.0), pow(across, 4.0) * core);
		float run = mix(1.0, 0.35 + 1.4 * pow(0.5 + 0.5 * sin(UV.x * 1.6 - TIME * 7.0), 4.0), pulse);
		ALBEDO = c * energy * run;
		ALPHA = pow(across, 1.4) * COLOR.a * smoothstep(1.0, 2.8, -VERTEX.z); // never a tube in the lens
	} else if (kind == 2) {
		// rain-lit glow spilling from a big sign, soft on every edge and gone when the camera is close
		float across = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
		float along = pow(1.0 - UV.y, 1.6) * smoothstep(0.0, 0.08, UV.y);
		float dist = length(VERTEX);
		float facing = abs(dot(NORMAL, VIEW));
		ALBEDO = color * strength * across * along * smoothstep(5.0, 16.0, dist) * smoothstep(0.1, 0.5, facing);
	} else if (kind == 3) {
		// a time slice of the rider: a crisp outline of where he was a moment ago
		float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.4);
		float line = smoothstep(0.16, 0.5, edge); // a drawn line, not a glow
		float clear = 1.0;
		if (hero.w > 0.0 && VERTEX.z > hero.z - 0.3) {
			vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
			clear = smoothstep(0.3, 0.6, length(off * vec2(1.0, 0.72)) / hero.w);
		}
		ALBEDO = FRONT_FACING ? color * (line * 0.26 + 0.012) * life * clear : vec3(0.0);
	} else if (kind == 4) {
		// one rim, from the back light's side only: it catches the head, shoulder and arm on that side and leaves
		// every other edge to the real lights. A trace of fill keeps black cloth off black ground
		vec3 n = normalize(NORMAL);
		// all round him it is a thin line. How small he is on screen: 0 at the skating lens, 1 across a yard. There every
		// fold is a few pixels, and a line of the same share of him lies on all of them and turns the black jacket white,
		// so it draws in to the silhouette and steps back
		float ring = clamp(around, 0.0, 1.0);
		float far = ring * (1.0 - smoothstep(0.24, 0.52, PROJECTION_MATRIX[1][1] / max(-VERTEX.z, 0.1)));
		float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), mix(mix(3.6, 6.5, ring), 13.0, far)) * mix(1.0, 0.6, far);
		float side = smoothstep(0.25, 0.95, n.x * 0.8 + n.y * 0.6);
		float key = clamp(dot(n, normalize(vec3(-0.7, 0.55, 0.45))), 0.0, 1.0);
		vec3 lit = (color * mix(side, 1.0, around * 0.7) + counter * smoothstep(0.5, 1.0, -n.x) * 0.12) * edge * strength + fill_color * fill * key;
		ALBEDO = FRONT_FACING ? lit : vec3(0.0);
	} else if (kind == 5) {
		// impact star: a hot core with long points, billboarded, random roll per burst
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float points = pow(max(0.0, 1.0 - abs(p.x) * 9.0), 2.0) * (1.0 - abs(p.y)) + pow(max(0.0, 1.0 - abs(p.y) * 9.0), 2.0) * (1.0 - abs(p.x));
		vec2 q = mat2(vec2(0.707, 0.707), vec2(-0.707, 0.707)) * p;
		points += 0.6 * (pow(max(0.0, 1.0 - abs(q.x) * 11.0), 2.0) * max(0.0, 1.0 - abs(q.y) * 1.7) + pow(max(0.0, 1.0 - abs(q.y) * 11.0), 2.0) * max(0.0, 1.0 - abs(q.x) * 1.7));
		float middle = pow(max(0.0, 1.0 - r * 3.2), 2.0);
		ALBEDO = color * (points * 1.5 + middle * 2.0) * fade * smoothstep(0.6, 2.2, -VERTEX.z);
	} else {
		// plain rim round a body: `near_fade` is how narrow
		float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), near_fade);
		ALBEDO = FRONT_FACING ? color * edge * strength : vec3(0.0);
	}
}
