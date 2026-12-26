shader_type spatial;
render_mode cull_back;
// Polished chrome at night. A mirror alone is black here: the street has too little to show in it. So the plates carry
// their reflections with them: long bands that follow the limb, black street to white sky, a pink sign along one edge
// and a cyan one along the other. blaster.gd gives every point the way its limb runs, as the tangent. The lamps only
// add a glint with a ceiling on it: a metal under real lamps burnt white at a metre.

uniform float ceiling = 0.64;
uniform float far_glow = 0.2; ///< how much over the ceiling it may stand from far off ///< nothing the plates show by themselves is brighter than this

float band(float d, float from, float to, float soft) {
	return smoothstep(from - soft, from + soft, d) * (1.0 - smoothstep(to - soft, to + soft, d));
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 r = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	float up = r.y;
	float round_ = atan(r.x, r.z);
	// where across the limb this is, as the eye has it: -1 one edge, 1 the other. It wavers with what it mirrors.
	vec3 across = normalize(cross(normalize(TANGENT), VIEW));
	float d = dot(n, across) + 0.07 * sin(round_ * 3.0) + 0.09 * up;
	vec3 seen = vec3(0.008, 0.012, 0.024);
	seen += vec3(0.3, 0.025, 0.18) * band(d, -1.4, -0.78, 0.07);
	// the sky, rising out of the dark to a hard line
	seen = mix(seen, mix(vec3(0.02, 0.035, 0.08), vec3(0.55, 0.68, 0.88), smoothstep(-0.34, -0.14, d)), band(d, -0.4, -0.12, 0.02));
	// the roofs under it, and their glow
	seen += vec3(0.008, 0.014, 0.035) * band(d, 0.16, 0.34, 0.07);
	seen += vec3(0.72, 0.8, 0.95) * band(d, 0.33, 0.41, 0.02);
	seen += vec3(0.04, 0.06, 0.12) * band(d, 0.42, 0.6, 0.02);
	seen += vec3(0.012, 0.32, 0.56) * band(d, 0.8, 1.4, 0.05);
	seen += vec3(0.4, 0.45, 0.55) * smoothstep(0.55, 0.95, up) * 0.6;
	// from the chase camera the arm is a few pixels wide and the bands average out to grey: there it is simply silver,
	// with its dark side toward the edge
	float far = smoothstep(2.7, 4.0, length(VERTEX));
	vec3 silver = mix(seen, vec3(0.6, 0.72, 0.9), band(d, -0.66, 0.66, 0.1));
	seen = mix(seen, silver, far);
	float light_ = 0.72 + 0.32 * smoothstep(-0.4, 0.6, up);
	ALBEDO = COLOR.rgb * 0.04;
	METALLIC = 0.0;
	ROUGHNESS = 0.22;
	SPECULAR = 0.15;
	EMISSION = min(seen * light_ * COLOR.rgb * (1.15 + far * 0.3), vec3(ceiling + far * far_glow));
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT = min(DIFFUSE_LIGHT + LIGHT_COLOR * ATTENUATION * facing / PI, vec3(1.3));
	float glint = pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 60.0);
	SPECULAR_LIGHT = min(SPECULAR_LIGHT + LIGHT_COLOR * ATTENUATION * glint * 0.07, vec3(0.14));
}
