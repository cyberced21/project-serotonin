shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A tongue of the festival's bonfire (FestivalNight): a card turned to you about its upright, with fire
// climbing it: broad and bright at its foot, torn into licks at the top.
uniform float seed = 0.0;
uniform float strength = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = normalize(vec3(CAMERA_POSITION_WORLD.x - at.x, 0.0001, CAMERA_POSITION_WORLD.z - at.z));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(to, 0.0), vec4(at, 1.0));
}

void fragment() {
	float up = 1.0 - UV.y;
	float t = TIME + seed * 17.3;
	float n = noise(vec2(UV.x * 3.6 + seed * 7.0, up * 2.6 - t * 2.3)) * 0.62 + noise(vec2(UV.x * 8.0 - seed * 3.0, up * 5.4 - t * 3.9)) * 0.38;
	float x = (UV.x - 0.5) * 2.0 + (n - 0.5) * 0.75 * up + sin(t * 2.1 + up * 4.0) * 0.10 * up;
	float wide = 0.78 * pow(1.0 - up, 0.62) * smoothstep(0.0, 0.16, up + 0.05);
	float body = 1.0 - smoothstep(wide * 0.35, wide + 0.001, abs(x));
	float torn = smoothstep(up * 0.92 - 0.12, up * 0.92 + 0.22, n + 0.16);
	float heat = body * torn * smoothstep(1.0, 0.8, up) * smoothstep(0.0, 0.08, up);
	vec3 c = mix(vec3(0.75, 0.10, 0.015), vec3(1.0, 0.40, 0.07), smoothstep(0.05, 0.5, heat));
	c = mix(c, vec3(1.0, 0.80, 0.38), smoothstep(0.5, 1.0, heat * (1.15 - up * 0.6)));
	ALBEDO = c * strength * 0.95;
	ALPHA = smoothstep(0.0, 0.35, heat) * smoothstep(0.0, 0.03, UV.x) * smoothstep(1.0, 0.97, UV.x);
}
