shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Procedural flipbook for fireballs, smoke and soft puffs. COLOR.a carries the particle's remaining life.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fire = 1.0;
uniform float energy = 4.0;
uniform float softness = 0.5;
uniform float density = 1.0;
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: no fireball swallows him
varying float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034);
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	float a = seed * 6.283;
	mat4 rot = mat4(vec4(cos(a), sin(a), 0.0, 0.0), vec4(-sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]) * rot * mat4(vec4(sc.x, 0.0, 0.0, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	float life = clamp(COLOR.a, 0.0, 1.0);
	float age = 1.0 - life;
	vec2 p = UV - 0.5;
	float n = texture(noise_tex, UV * 0.55 + vec2(seed, seed * 3.1) + vec2(0.0, age * 0.35)).g;
	float n2 = texture(noise_tex, UV * 1.3 - vec2(seed * 2.0, age * 0.5)).g;
	float d = length(p) * 2.0 + (n - 0.5) * 1.1 + (n2 - 0.5) * 0.5;
	float body = smoothstep(1.0, 1.0 - softness, d) * smoothstep(1.0, 0.75, length(p) * 2.0);
	float heat = clamp((life - 0.35) * 1.8 + (n2 - 0.5) * 1.4 - d * 0.35, 0.0, 1.0) * fire;
	vec3 hot = mix(vec3(0.9, 0.16, 0.02), vec3(1.0, 0.85, 0.45), smoothstep(0.35, 0.9, heat)) * energy;
	ALBEDO = mix(COLOR.rgb, hot, smoothstep(0.02, 0.35, heat));
	float clear = 1.0;
	if (hero.w > 0.0 && VERTEX.z > hero.z - 1.5) {
		vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
		clear = smoothstep(0.75, 1.5, length(off * vec2(1.0, 0.72)) / hero.w); // all the way to zero: twenty faint layers still add up to a wall
	}
	ALPHA = density * clear * body * smoothstep(0.12, 0.6, life) * mix(0.75, 1.0, heat) * smoothstep(1.0, 3.0, -VERTEX.z);
}
