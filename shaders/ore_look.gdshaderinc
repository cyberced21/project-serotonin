// The ores' look (plans/canyon-look.md), shared by the canyon's veins (voxel_hill.gdshader) and the
// ore rocks and ore walls (node_surface.gdshaderinc): angular grains of the mineral packed in host
// rock, each tilted its own way so they glint one by one as you pass.
// k: 4 coal, 5 copper, 6 iron, 7 gold, 8 crystal.

struct Grains {
	float cover;  // how much of the pixel is ore
	vec3 col;
	vec3 lean;    // (each grain's own tilt)
	float metal;
	float rough;
};

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), u.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), u.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// The facet at `p` (cells a unit apart): x the gap to the next facet (0 on a crack), y a tone.
vec2 facet(vec3 p, out vec3 tilt) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec3 best = vec3(0.0);
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 o = vec3(float(x), float(y), float(z));
		vec3 r = o + hash33(cell + o) * 0.85 - f;
		float d = dot(r, r);
		if (d < d1) {
			d2 = d1;
			d1 = d;
			best = cell + o;
		} else if (d < d2) {
			d2 = d;
		}
	}
	vec3 h = hash33(best + 17.0);
	tilt = h * 2.0 - 1.0;
	return vec2(sqrt(d2) - sqrt(d1), h.x);
}

// The grains at `p` (m) in rock this `rich` (0..1), `height` the host rock's own (0..1), `dist` m away.
Grains ore_grains(int k, vec3 p, float rich, float height, float dist) {
	Grains g;
	vec3 lean_2;
	vec2 grain = facet(p * vec3(27.0, 40.0, 27.0), g.lean);
	vec2 speck = facet(p * 85.0, lean_2);
	float vein = step(1.0 - rich, grain.y) * smoothstep(0.0, 0.1, grain.x);
	float dust = step(1.0 - rich * 0.6, speck.y) * smoothstep(0.0, 0.1, speck.x);
	g.lean = vein > dust ? g.lean : lean_2;
	vein = max(vein, dust * 0.85) * mix(0.7, 1.0, smoothstep(0.2, 0.5, height));
	// (from further off than you could see a grain, just how rich the rock is)
	float far = smoothstep(6.0, 18.0, dist);
	g.cover = mix(vein, rich * mix(0.55, 0.85, smoothstep(0.6, 1.0, rich)), far);
	g.lean *= 1.0 - far;
	float tone = mix(noise3(p * 7.0), fract(grain.y * 17.0), 0.45);
	g.metal = 0.0;
	if (k == 4) {
		g.col = vec3(0.02, 0.02, 0.024);
		g.rough = 0.22;  // (bright coal: glassy black bands)
	} else if (k == 5) {
		float green = smoothstep(0.35, 0.55, tone);  // verdigris over native copper
		g.col = mix(vec3(0.72, 0.33, 0.17), vec3(0.09, 0.36, 0.27), green);
		g.metal = 1.0 - green;
		g.rough = mix(0.35, 0.7, green);
	} else if (k == 6) {
		float rust = smoothstep(0.4, 0.6, tone);
		g.col = mix(vec3(0.36, 0.35, 0.36), vec3(0.36, 0.13, 0.05), rust);
		g.metal = 0.9 * (1.0 - rust);
		g.rough = mix(0.32, 0.85, rust);
	} else if (k == 7) {
		float quartz = smoothstep(0.52, 0.66, tone);  // gold in white quartz
		g.col = mix(vec3(1.0, 0.68, 0.22), vec3(0.46, 0.43, 0.38), quartz);
		g.metal = 1.0 - quartz;
		g.rough = 0.32;
	} else {
		g.col = mix(vec3(0.3, 0.48, 0.62), vec3(0.62, 0.74, 0.82), tone);
		g.rough = 0.15;
	}
	g.col *= (0.45 + 0.75 * fract(grain.y * 31.0)) * (0.7 + 0.5 * height);
	return g;
}
