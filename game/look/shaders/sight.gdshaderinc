// Cut-away: whatever stands in the corridor between the lens and the rider (or the enemy he is fighting)
// dissolves through a screen-door pattern. Look feeds both points every frame, in view space.
uniform vec4 sight_a = vec4(0.0); // xyz view-space target, w corridor radius (0 = off)
uniform vec4 sight_b = vec4(0.0);

float in_corridor(vec3 p, vec4 target) {
	if (target.w <= 0.0) {
		return 0.0;
	}
	float reach = length(target.xyz);
	vec3 dir = target.xyz / reach;
	float along = dot(p, dir);
	float off = length((p - dir * along) * vec3(1.0, 0.62, 1.0)); // taller than wide: head to board
	return smoothstep(target.w * 1.7, target.w, off) * smoothstep(reach - 0.6, reach - 1.3, along);
}
float screen_door(vec2 frag) {
	return fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
}
// For people: thinner in front of the rider but never gone, since he may be about to swing; and gone
// where a shoulder or a back is pressed against the lens. Off for any material Look does not feed.
bool cut_person(vec3 p, vec2 frag) {
	if (sight_a.w <= 0.0) {
		return false;
	}
	float lens = smoothstep(1.9, 0.9, length(p)) * 0.96;
	return max(in_corridor(p, sight_a) * 0.72, lens) > screen_door(frag);
}
// 1 where this pixel must go.
bool cut_away(vec3 p, vec2 frag) {
	float k = max(in_corridor(p, sight_a), in_corridor(p, sight_b)) * 0.88;
	return k > screen_door(frag);
}
