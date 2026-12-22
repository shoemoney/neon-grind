// Cut-away, the last resort: when a surface really hides the rider, a small soft hole opens around him.
// Look feeds his view-space position every frame, and a radius only while he is hidden.
uniform vec4 sight_a = vec4(0.0); // xyz view-space target, w hole radius at the rider in metres (0 = off)

// A cone from the lens to him, so the hole keeps its size on screen however close the surface is.
float in_hole(vec3 p, vec4 target) {
	if (target.w <= 0.0 || p.z > -0.02) {
		return 0.0;
	}
	vec2 off = p.xy * (target.z / p.z) - target.xy;
	float behind = smoothstep(target.z + 0.5, target.z + 1.1, p.z);
	return (1.0 - smoothstep(0.35, 1.0, length(off * vec2(1.0, 0.66)) / target.w)) * behind;
}
float screen_door(vec2 frag) {
	return fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
}
// For people: thinner in front of the rider but never gone, since he may be about to swing; and gone
// where a shoulder or a back is pressed against the lens. Off for any material Look does not feed.
uniform float sight_people = 0.0; // the same hole, whether or not a wall hides him
bool cut_person(vec3 p, vec2 frag) {
	if (sight_people <= 0.0) {
		return false;
	}
	float lens = smoothstep(1.5, 0.8, length(p)) * 0.96;
	return max(in_hole(p, vec4(sight_a.xyz, sight_people)) * 0.7, lens) > screen_door(frag);
}
// 1 where this pixel must go.
bool cut_away(vec3 p, vec2 frag) {
	return in_hole(p, sight_a) * 0.85 > screen_door(frag);
}
