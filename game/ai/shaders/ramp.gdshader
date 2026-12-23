// Deck of Voss's launch ramps: worn steel tread plate, with chevrons painted up the slope. They glow a
// little at rest and run uphill while the ramp is the way to hurt him (live).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 paint : source_color = vec4(0.1, 0.71, 1.0, 1.0);

instance uniform float live = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// raised lozenges, every other one turned the other way
float tread(vec2 p) {
	vec2 c = p / 0.13;
	vec2 cell = floor(c);
	vec2 f = fract(c) - 0.5;
	float s = mod(cell.x + cell.y, 2.0) < 0.5 ? 1.0 : -1.0;
	f = vec2(f.x + s * f.y, f.y - s * f.x) * 0.7071;
	return 1.0 - smoothstep(0.32, 0.5, length(f * vec2(1.0, 3.4)));
}

void fragment() {
	vec2 p = UV; // metres: x across from the middle, y up the slope
	float near = 1.0 - smoothstep(0.012, 0.05, fwidth(p.x) + fwidth(p.y));
	float h = tread(p);
	float e = 0.008;
	vec2 g = vec2(tread(p + vec2(e, 0)) - h, tread(p + vec2(0, e)) - h) / e * 0.006 * near;
	NORMAL = normalize(NORMAL - TANGENT * g.x - BINORMAL * g.y);
	float grime = noise(p * 2.3) * 0.6 + noise(p * 9.0) * 0.4;
	// wheels have polished two tracks into it
	float track = exp(-pow((abs(p.x) - 0.35) * 4.0, 2.0));
	vec3 steel = mix(vec3(0.07, 0.08, 0.11), vec3(0.17, 0.19, 0.24), grime * 0.6 + h * 0.3 * near + track * 0.35);
	steel = mix(steel, vec3(0.20, 0.10, 0.05), smoothstep(0.62, 0.8, noise(p * 3.7 + 9.0)) * 0.25 * (1.0 - track));
	// four chevrons pointing uphill, and a line down either side
	float y = p.y + abs(p.x) * 0.62 - 0.42;
	float k = y / 0.8;
	vec2 px = max(fwidth(p), vec2(1e-4));
	float kw = max(fwidth(k), 1e-4);
	float f = fract(k);
	float arm = (1.0 - smoothstep(1.12 - px.x, 1.12 + px.x, abs(p.x))) * smoothstep(-kw, kw, k) * (1.0 - smoothstep(4.0 - kw, 4.0 + kw, k)) * (smoothstep(0.0, kw * 1.5, f) - smoothstep(0.36 - kw * 0.75, 0.36 + kw * 0.75, f));
	float side = smoothstep(1.42 - px.x, 1.42 + px.x, abs(p.x)) * (1.0 - smoothstep(1.52 - px.x, 1.52 + px.x, abs(p.x)));
	// chips: three scales laid askew to one another, so that none of them shows its squares
	float flake = noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 7.0) * 0.5 + noise(mat2(vec2(0.45, 0.89), vec2(-0.89, 0.45)) * p * 19.0) * 0.3 + noise(p * 47.0) * 0.2;
	float worn = smoothstep(0.2, 0.34, flake + h * 0.05 * near - track * 0.12);
	float ink = max(arm, side) * worn;
	ALBEDO = mix(steel, paint.rgb * 0.7, ink);
	METALLIC = mix(0.55, 0.0, ink);
	ROUGHNESS = mix(mix(0.62, 0.34, track), 0.5, ink);
	float run = pow(max(0.0, 1.0 - fract(TIME * 1.6 - floor(k) * 0.25)), 2.5);
	EMISSION = paint.rgb * ink * mix(0.28, 0.5 + 2.2 * run, live);
}
