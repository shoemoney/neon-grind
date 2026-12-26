// Value hierarchy for background emitters: they calm down with distance and roll off softly at the
// top, so the brightest pixels stay with the hero, the line being ridden, enemies and pickups.
vec3 calm(vec3 c, float dist) {
	c *= mix(1.0, 0.44, smoothstep(10.0, 55.0, dist));
	float peak = max(c.r, max(c.g, c.b));
	return peak > 1.3 ? c * (1.3 + (peak - 1.3) / (1.0 + (peak - 1.3) * 0.9)) / peak : c;
}
