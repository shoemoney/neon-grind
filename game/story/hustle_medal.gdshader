shader_type spatial;
// One disc of the wall. INSTANCE_CUSTOM: x = sign (0-23), y = metal (0 empty socket, 1 bronze, 2 silver, 3 gold).
// The sheet holds the normal in RG, dirt in B and the raised parts in A.
render_mode cull_back;
uniform sampler2D sheet : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec2 cell;
varying flat float metal;

void vertex() {
	cell = vec2(mod(INSTANCE_CUSTOM.x, 6.0), floor(INSTANCE_CUSTOM.x / 6.0));
	metal = INSTANCE_CUSTOM.y;
	if (metal < 0.5) {
		VERTEX.z *= 0.12; // nothing in it
	}
}

void fragment() {
	vec4 s = texture(sheet, (cell + clamp(UV, 0.004, 0.996)) / vec2(6.0, 4.0));
	vec2 n = s.rg * 2.0 - 1.0;
	float up = -n.y; // the lamps hang over the board
	if (UV2.x < 0.5) { // the edge of the disc
		s = vec4(0.5, 0.5, 1.0, 0.0);
		n = vec2(0.0);
		up = 0.2;
	}
	vec3 tint = vec3(0.017, 0.021, 0.032);
	if (metal > 2.5) tint = vec3(1.0, 0.56, 0.08);
	else if (metal > 1.5) tint = vec3(0.40, 0.50, 0.66);
	else if (metal > 0.5) tint = vec3(0.42, 0.145, 0.045);
	float earned = step(0.5, metal);
	vec2 at = UV * 2.0 - 1.0;
	float r = length(at);
	float shade = mix(1.0, smoothstep(0.95, 0.55, r + at.y * -0.12), 1.0 - earned); // a hole is darkest under its upper rim
	float field = mix(0.3, 1.0, s.a); // the sign is polished, the field is not
	ALBEDO = tint * mix(shade, field * s.b, earned);
	METALLIC = 0.6 * earned;
	ROUGHNESS = mix(0.85, mix(0.5, 0.24, s.a), earned);
	SPECULAR = 0.5;
	NORMAL = normalize(TANGENT * n.x * 1.5 - BINORMAL * n.y * 1.5 + NORMAL * max(0.2, sqrt(max(0.0, 1.0 - dot(n, n)))));
	// what the lamps over the board put on it, for a night with nothing bright to mirror
	float sheen = 0.03 + 0.55 * max(up, 0.0) + 0.2 * s.a - 0.12 * max(-up, 0.0) + 0.14 * (0.5 - UV.y);
	EMISSION = tint * mix(max(up, 0.0) * 2.0 + 0.3 * s.a, max(sheen, 0.0) * s.b * 0.8, earned);
}
