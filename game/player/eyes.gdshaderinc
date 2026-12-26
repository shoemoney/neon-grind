// Eyes that look and lids that close, on a head whose eyes are only painted. tools/faces.py gives the head a second
// UV (the face seen from the front, at rest) and a picture of the skin round both eyes in that view. The lids are that
// skin, pulled over the ball with its own lashes; the ball under them is worked out here. At rest nothing is replaced
// outside the opening.
uniform sampler2D eyes_tex : source_color, filter_linear, repeat_disable;
uniform vec4 eyes_patch = vec4(0.0); // where eyes_tex lies in the second UV: corner, size
uniform vec2 eyes_frame = vec2(0.24, 1.7); // metres across the second UV, height of its middle
uniform vec4 eye_at[2]; // middle of the opening x, y, half its width, tilt
uniform vec3 eye_up[2]; // the lids: (1 - s*s) * (a + b s + c s s) over the line between the corners
uniform vec3 eye_low[2];
uniform vec3 eye_iris[2]; // x, y, radius
uniform vec3 iris_colour : source_color = vec3(0.3);
uniform vec3 eye_white : source_color = vec3(0.6);

instance uniform vec4 eyes = vec4(0.0); // yaw to his left, pitch up (radians), lids 0 open .. 1 shut, lower lid 0..1
instance uniform vec4 head_turn = vec4(0.0); // how the head is turned in the world, a quaternion

uniform float lid_shade = 0.0028; // metres under the upper lid that its shadow reaches down the ball
uniform float lid_dark = 0.45; // what is left of the light right under the lid

const float BALL = 0.0125;

vec3 turned(vec4 q, vec3 v) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

// base: the skin's colour, replaced where an eye or a moved lid shows. Returns 1 on the wet ball. n: the ball's normal in
// the head's own space. flat_: 1 where the lid is drawn out over the ball and the head's normal map no longer fits.
float draw_eyes(vec2 uv2, inout vec3 base, out vec3 n, out float flat_) {
	n = vec3(0.0, 0.0, -1.0);
	flat_ = 0.0;
	vec2 q = (uv2 - eyes_patch.xy) / eyes_patch.zw;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) {
		return 0.0;
	}
	vec2 p = vec2(0.5 - uv2.x, 0.5 - uv2.y) * eyes_frame.x + vec2(0.0, eyes_frame.y);
	int i = p.x > 0.0 ? 0 : 1; // his right eye first
	vec4 at = eye_at[i];
	float s = (p.x - at.x) / at.z;
	float along = (p.x - at.x) * at.w;
	float y = p.y - at.y - along;
	float bell = max(1.0 - s * s, 0.0);
	vec3 by = vec3(1.0, s, s * s) * bell;
	float up = dot(eye_up[i], by);
	float low = min(dot(eye_low[i], by), up);
	float shut = clamp(eyes.z, 0.0, 1.0);
	float wide = clamp(-eyes.z, 0.0, 0.5);
	float meet = mix(low, up, 0.16);
	// the upper lid rides on the ball: it follows the eye up and down
	float now_up = mix(up + bell * (wide * 0.006 + clamp(eyes.y, -0.45, 0.45) * 0.0055), meet, shut);
	float now_low = mix(low - bell * wide * 0.0015 + bell * min(eyes.y, 0.0) * 0.002, meet, max(shut, eyes.w * 0.42));
	now_up = max(now_up, now_low);
	float soft = max(fwidth(y), 0.00004);
	// skin above and below, stretched from where it is at rest to where the lid is now
	const float ABOVE = 0.0085;
	const float BELOW = 0.0085;
	float from = y;
	if (y > now_up) {
		float span = up + ABOVE - now_up;
		from = y < up + ABOVE ? up + 0.0001 + (y - now_up) / max(span, 0.0001) * (ABOVE - 0.0001) : y;
	} else if (y < now_low) {
		float span = now_low - low + BELOW;
		from = y > low - BELOW ? low - 0.0002 - (now_low - y) / max(span, 0.0001) * (BELOW - 0.0002) : y;
	}
	float moved = smoothstep(0.00005, 0.0004, abs(from - y));
	if (moved > 0.0) {
		vec2 pick = vec2(0.5 - p.x / eyes_frame.x, 0.5 - (from + at.y + along - eyes_frame.y) / eyes_frame.x);
		base = mix(base, textureLod(eyes_tex, (pick - eyes_patch.xy) / eyes_patch.zw, 0.0).rgb, moved);
		flat_ = moved * bell * smoothstep(0.0, 0.0015, abs(from - y));
	}
	// the root of the lashes: the line that draws an eye from three metres off
	base *= 1.0 - 0.72 * smoothstep(0.0, 0.25, bell) * smoothstep(0.0013 + soft, 0.0002, abs(y - now_up - 0.0003)) - 0.3 * smoothstep(0.0, 0.25, bell) * smoothstep(0.0008 + soft, 0.0, abs(now_low - 0.0003 - y));
	float open = smoothstep(-soft, soft, now_up - y) * smoothstep(-soft, soft, y - now_low) * step(abs(s), 0.985);
	if (open <= 0.0) {
		return 0.0;
	}
	vec3 iris = eye_iris[i];
	vec2 off = (p - iris.xy) / BALL;
	vec3 dir = normalize(vec3(off, -sqrt(max(1.0 - dot(off, off), 0.02))));
	vec3 look = vec3(-sin(eyes.x) * cos(eyes.y), sin(eyes.y), -cos(eyes.x) * cos(eyes.y));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), look));
	vec3 over = cross(look, right);
	vec2 e = vec2(dot(dir, right), dot(dir, over)) * BALL / iris.z;
	float d = dot(dir, look) > 0.0 ? length(e) : 9.0;
	float rim_soft = max(fwidth(d), 0.02);
	float turn = atan(e.y, e.x);
	// fibres run outward; the light falls through the cornea and lies on the far side
	float fibre = 0.5 + 0.5 * sin(turn * 23.0 + 3.0 * sin(turn * 5.0) + d * 4.0) * sin(turn * 41.0 + 1.7);
	vec3 ring = iris_colour * mix(0.74, 1.2, fibre * smoothstep(1.0, 0.45, d)) * (1.0 + 0.35 * smoothstep(0.3, -0.9, e.y));
	ring = mix(ring, iris_colour * 1.5 + 0.03, smoothstep(0.62, 0.42, d) * 0.35);
	ring *= mix(1.0, 0.28, smoothstep(0.74, 1.0, d));
	ring = mix(vec3(0.006), ring, smoothstep(0.42 - rim_soft, 0.42 + rim_soft, d));
	float corner = smoothstep(0.55, 1.0, abs(s));
	vec3 white = eye_white * mix(vec3(1.0), vec3(0.78, 0.5, 0.46), corner);
	vec3 ball = mix(ring, white, smoothstep(1.0 - rim_soft * 1.5, 1.0 + rim_soft * 1.5, d));
	// the lids and lashes throw a shadow on it
	ball *= mix(lid_dark, 1.0, smoothstep(0.0, lid_shade, now_up - y)) * mix(0.7, 1.0, smoothstep(0.0, 0.0009, y - now_low));
	base = mix(base, ball, open);
	n = normalize(mix(dir, look, 0.0) + (right * e.x + over * e.y) * 0.22 * smoothstep(1.05, 0.85, d));
	return open;
}

// One small light in each eye, high on the camera's left where the key of the night scenes sits.
float eye_spark(vec3 normal, vec3 view, float far) { // far off it grows, or the eyes go out as two dark holes
	vec3 h = normalize(view + normalize(vec3(-0.36, 0.34, 0.87)));
	float away = smoothstep(1.8, 5.0, far);
	return pow(clamp(dot(normal, h), 0.0, 1.0), mix(mix(700.0, 190.0, smoothstep(0.9, 1.7, far)), 60.0, away)); // near, it stands beside the pupil and not on it
}
