// Cut-away, the last resort: when a surface really hides the rider, a small soft hole opens around him.
// Look feeds his view-space position every frame, and a radius only while he is hidden.
uniform vec4 sight_a = vec4(0.0); // xyz view-space target, w hole radius at the rider in metres (0 = off)

// A cone from the lens to him, so the hole keeps its size on screen however close the surface is.
float in_hole(vec3 p, vec4 target) {
	if (target.w <= 0.0 || p.z > -0.02) {
		return 0.0;
	}
	vec2 off = p.xy * (target.z / p.z) - target.xy;
	float behind = smoothstep(target.z + 0.35, target.z + 0.75, p.z);
	return (1.0 - smoothstep(0.35, 1.0, length(off * vec2(1.0, 0.66)) / target.w)) * behind;
}
float screen_door(vec2 frag) {
	return fract(52.9829189 * fract(dot(floor(frag), vec2(0.06711056, 0.00583715))));
}
// For people: gone where a shoulder or a back is pressed against the lens, cut off clean like by the near plane. Never
// thinned: a man half in dots is a dot pattern that gets looked at. Off for any material Look does not feed.
uniform float sight_people = 0.0; // above 0 for a material Look feeds
#ifdef PERSON
// How far the whole body is gone (ai/actor.gd _fade, handed on by look/characters.gd). Never by transparency: a
// see-through body shows its own back, its inside and every spike on it at once.
instance uniform float melt : instance_index(13) = 0.0;
#endif
bool cut_person(vec3 p, vec2 frag) {
	float gone = 0.0;
#ifdef PERSON
	gone = melt;
#endif
	if (sight_people > 0.0 && length(p) < 1.1) {
		return true;
	}
	// melt only ever passes through on its way (look/characters.gd, under 0.1 s), and the pattern moves with it: every
	// frame other pixels, so that the eye sees him thin out and not a grid
	return gone > screen_door(frag + floor(gone * 61.0) * 5.588238);
}
// 1 where this pixel must go.
bool cut_away(vec3 p, vec2 frag) {
	return in_hole(p, sight_a) * 0.85 > screen_door(frag);
}
