shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Muzzle fire and the heart of a blast: a camera-facing quad. Mode 0: petals thrown along `angle`. Mode 1: a round
// glow with ragged spikes.
uniform int mode = 0;
uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.15, 1.0);
instance uniform float age = 0.0;
instance uniform float angle = 0.0;
instance uniform float seed = 0.0;
instance uniform float power = 1.0;

float hash(float n) { return fract(sin(n * 91.7 + seed * 13.1) * 4375.5); }

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float fade = (1.0 - age * age) * smoothstep(0.4, 1.2, -VERTEX.z);
	if (mode == 0) {
		float c = cos(angle);
		float s = sin(angle);
		vec2 q = vec2(p.x * c + p.y * s, -p.x * s + p.y * c); // x: down the barrel
		float tongue = smoothstep(0.17, 0.0, abs(q.y) + abs(q.x - 0.34) * 0.24 - 0.02) * step(0.0, q.x);
		float side = 0.0;
		for (int i = 0; i < 2; i++) {
			float t = (i == 0 ? 0.75 : -0.75) + (hash(float(i)) - 0.5) * 0.5;
			vec2 d = vec2(q.x * cos(t) + q.y * sin(t), -q.x * sin(t) + q.y * cos(t));
			side += smoothstep(0.08, 0.0, abs(d.y) + d.x * 0.16 - 0.03) * step(0.0, d.x);
		}
		float core = exp(-dot(q - vec2(0.1, 0.0), q - vec2(0.1, 0.0)) * 34.0);
		float a = atan(q.y, q.x);
		float flick = 0.75 + 0.5 * hash(floor(a * 5.0));
		ALBEDO = (tint.rgb * (tongue * 1.8 + side * 1.1) * flick + vec3(2.6, 2.3, 1.7) * core) * fade * power;
	} else {
		float r = length(p);
		float a = atan(p.y, p.x);
		float k = (a / TAU + 0.5) * 17.0;
		float len = 0.35 + 0.6 * hash(floor(k));
		float spike = smoothstep(0.5, 0.0, abs(fract(k) - 0.5)) * smoothstep(len, 0.0, r) * 0.7;
		float core = exp(-r * r * 9.0);
		float halo = exp(-r * r * 3.0) * 0.45;
		ALBEDO = (tint.rgb * (halo + spike) * 1.6 + vec3(2.4, 2.0, 1.4) * core) * fade * power * smoothstep(1.0, 0.8, r);
	}
}
