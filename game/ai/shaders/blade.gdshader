// A blade of heat, not a strip of paper: always turned to the lens about its own length, white at the heart, its colour
// burning at the edge, and the edge never still. The mesh is a unit quad; the node's z axis is the blade.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
uniform float width = 1.15; // the glow and all, metres
instance uniform vec4 tint : source_color = vec4(1.0, 0.1, 0.05, 1.0);
instance uniform float heat = 1.0; // 0: a thread that shows where it will be, 1: burning
instance uniform float reach = 20.0; // metres

void vertex() {
	vec3 a = (MODEL_MATRIX * vec4(0.0, 0.0, 0.5, 1.0)).xyz;
	vec3 b = (MODEL_MATRIX * vec4(0.0, 0.0, -0.5, 1.0)).xyz;
	vec3 along = normalize(b - a);
	vec3 p = mix(a, b, UV.y);
	p += normalize(cross(along, CAMERA_POSITION_WORLD - p) + vec3(0.0, 0.0001, 0.0)) * (UV.x - 0.5) * width;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float z = UV.y * reach;
	float lick = 1.0 + 0.16 * sin(z * 7.0 - TIME * 47.0) + 0.1 * sin(z * 19.0 + TIME * 71.0) + 0.07 * sin(z * 41.0 - TIME * 113.0);
	float point = smoothstep(0.0, 0.25, z) * (1.0 - smoothstep(reach - 1.6, reach, z)); // drawn out to a point
	float x = abs(UV.x - 0.5) * 2.0 / max(0.02, point * mix(0.35, 1.0, heat));
	// knots of light running out along it: it pours, it is not a painted bar
	float knot = pow(0.5 + 0.5 * sin(z * 2.6 - TIME * 38.0), 6.0) * heat;
	float core = 1.0 - smoothstep(0.13 + 0.06 * knot, 0.21 + 0.08 * knot, x);
	float edge = 1.0 - smoothstep((0.3 + 0.1 * knot) * lick, (0.48 + 0.1 * knot) * lick, x);
	float air = exp(-x * x * 4.0) * (0.42 + 0.3 * knot) * heat * step(x, 1.0) * (1.0 - smoothstep(0.75, 1.0, x));
	ALBEDO = mix(tint.rgb * mix(1.3, 2.0, edge), vec3(1.9, 1.75, 1.5), core * heat * 0.92);
	ALPHA = max(max(core, edge * 0.92), air) * mix(0.55, 1.0, heat) * smoothstep(0.6, 1.8, -VERTEX.z);
}
