shader_type spatial;

// The minerals growing on a vein's face and on the chunks pried from it (OreCrystals,
// plans/canyon-look.md): one shader, a set of numbers for each mineral. UV: x round a crystal
// (0..1), y from its foot to its tip. Everything else is worked out from the mesh's own space.

render_mode diffuse_burley, cull_back;

uniform vec3 color : source_color = vec3(0.5);
uniform vec3 color_2 : source_color = vec3(0.4);  // patches: rust, verdigris, veils in quartz
uniform float patches = 0.5;    // how much of it they cover (0..1)
uniform float patch_size = 12.0;  // (per metre)
uniform float metal = 0.0;      // of `color`; the patches are never metal
uniform float rough = 0.4;
uniform float rough_2 = 0.8;
uniform float lines = 0.0;      // growth lines across a crystal's sides
uniform float bumps = 0.3;      // how uneven the surface is
uniform float clear = 0.0;      // 0 solid .. 1 clear: you see veils and cracks inside
uniform float glow = 0.0;       // a little light of its own, toward the tips

varying vec3 v_pos;
varying vec3 v_ray;  // from the eye, in the mesh's space

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), u.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), u.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

float fbm(vec3 p) {
	return noise(p) * 0.6 + noise(p * 2.1 + 5.0) * 0.4;
}

void vertex() {
	v_pos = VERTEX + MODEL_MATRIX[3].xyz;  // (so no two clusters carry the same marks)
	v_ray = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	float near = 1.0 - smoothstep(6.0, 18.0, length(VERTEX));
	float n = fbm(v_pos * patch_size);
	// (a clear stone has no patches on it, only what hangs inside)
	float over = smoothstep(0.72 - patches * 0.6, 0.9 - patches * 0.6, n) * (1.0 - clear);
	vec3 c = mix(color, color_2, over);
	c *= 1.0 + (noise(v_pos * patch_size * 3.0) - 0.5) * 0.4 * (1.0 - clear);
	float r = mix(rough, rough_2, over);
	if (clear > 0.0) {
		// looking into it: veils and healed cracks hang at two depths behind the face
		vec3 ray = normalize(v_ray);
		float veil = smoothstep(0.35, 0.85, fbm((v_pos + ray * 0.025) * patch_size))
				+ smoothstep(0.45, 0.85, fbm((v_pos + ray * 0.06) * patch_size * 1.7 + 9.0)) * 0.6;
		float crack = smoothstep(0.96, 0.995, 1.0 - abs(fbm((v_pos + ray * 0.02) * patch_size * 0.8 + 4.0) * 2.0 - 1.0));
		float foot = 1.0 - smoothstep(0.0, 0.55, UV.y);  // milky where it grows from the rock
		vec3 inside = mix(color * 0.55, color_2, clamp(veil * 0.22 + crack * 0.25 + foot * 0.6, 0.0, 1.0));
		float edge = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0001, 1.0), 2.5);
		c = mix(c, inside + color_2 * edge * 0.25, clear);
	}
	// growth lines round the sides, and an uneven face
	vec3 lean = vec3(noise(v_pos * 34.0), noise(v_pos * 34.0 + 7.0), noise(v_pos * 34.0 + 13.0)) - 0.5;
	float line = noise(vec3(floor(UV.x * 6.0) * 3.7, UV.y * 38.0, 1.0)) - 0.5;
	NORMAL = normalize(NORMAL + (lean * bumps + vec3(0.0, line * lines, 0.0)) * near);
	ALBEDO = c;
	METALLIC = metal * (1.0 - over);
	ROUGHNESS = r;
	SPECULAR = 0.5;
	EMISSION = c * glow * (0.3 + 0.7 * UV.y);
}
