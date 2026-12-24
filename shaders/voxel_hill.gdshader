shader_type spatial;

// The canyon's and the test hill's ground (plans/canyon-look.md; VoxelHill, QuarryBasin). What each
// voxel is comes from the mesher (Transvoxel, "single" texturing): CUSTOM1 carries up to four
// indices and their weights (the generators' layers):
//   0 soil: grass where it faces up and hasn't been dug, earth on banks
//   1 sandstone (`look`), 2 limestone, 3 granite
//   4 coal, 5 copper, 6 iron, 7 gold, 8 crystal: dark host rock with the ore running through it
//   16 and up: the same, freshly dug (VoxelHill paints round every bite): cleaner, brighter stone
// Photo-scanned rock (tools/make_canyon_photo.py, and the terrain's own grass and earth), projected
// from three sides in world space, since voxel meshes have no UVs. Side projections keep the
// photo's up as up, so beds of rock lie level round the whole canyon. Lambert, like the terrain.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert;

global uniform sampler2DArray canyon_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray canyon_normal : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray ground_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray ground_normal : filter_linear_mipmap_anisotropic, repeat_enable;
// tools/make_canyon_photo.py's slices
const float LIMESTONE = 3.0;
const float GRANITE = 4.0;
const float HOST = 5.0;
const float RUBBLE = 6.0;

// which sandstone: 0 red layered cliff, 1 golden slabs, 2 buff rock under painted bands
uniform int look = 0;
uniform vec3 grass_color : source_color = vec3(0.36, 0.43, 0.19);
uniform float fresh_brightness = 1.22;
uniform float normal_strength = 1.0;
// where grass gives way to bare earth on a slope (normal y)
uniform float grass_slope = 0.62;
// Fault sight (the mining talent): where one layer of rock meets the next shows as a faint dark line.
uniform float fault_sight = 0.0;

varying vec3 v_world;
varying vec3 v_world_normal;
varying flat vec4 v_indices;  // (flat: blending two indices across a triangle made a speckle)
varying vec4 v_weights;

// What the ground is at a pixel.
struct Ground {
	vec3 col;
	float height;  // (which of two grounds shows where they meet)
	vec3 tilt;
	float metal;
	float rough;
};

// The pixel's place in the world, how it changes across the screen, and its three projections' weights.
struct Spot {
	vec3 p;
	vec3 dx;
	vec3 dy;
	vec3 side;
	float dist;
};

vec4 decode_8bit_vec4(float v) {
	uint i = floatBitsToUint(v);
	return vec4(float(i & 0xffu), float((i >> 8u) & 0xffu), float((i >> 16u) & 0xffu), float((i >> 24u) & 0xffu));
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), u.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), u.x), u.y);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), u.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), u.x), u.y);
	float b = mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), u.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), u.x), u.y);
	return mix(a, b, u.z);
}

float fbm3(vec3 p) {
	return noise3(p) * 0.55 + noise3(p * 2.03 + 7.1) * 0.3 + noise3(p * 4.1 + 3.3) * 0.15;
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

// Slice `s` of the canyon's photos (or the terrain's: `terrain`), `metres` across, from three sides:
// colour and height, and the surface's tilt in world space.
vec4 photo(Spot at, bool terrain, float s, float metres, out vec3 tilt) {
	vec3 p = at.p / metres;
	vec3 dx = at.dx / metres;
	vec3 dy = at.dy / metres;
	vec4 c = vec4(0.0);
	tilt = vec3(0.0);
	if (at.side.x > 0.0) {
		vec3 uv = vec3(p.z, -p.y, s);
		vec2 gx = vec2(dx.z, -dx.y);
		vec2 gy = vec2(dy.z, -dy.y);
		c += at.side.x * (terrain ? textureGrad(ground_albedo, uv, gx, gy) : textureGrad(canyon_albedo, uv, gx, gy));
		vec2 n = (terrain ? textureGrad(ground_normal, uv, gx, gy).rg : textureGrad(canyon_normal, uv, gx, gy).rg) * 2.0 - 1.0;
		tilt += at.side.x * vec3(0.0, terrain ? -n.y : n.y, n.x);
	}
	if (at.side.y > 0.0) {
		vec3 uv = vec3(p.x, p.z, s);
		vec2 gx = dx.xz;
		vec2 gy = dy.xz;
		c += at.side.y * (terrain ? textureGrad(ground_albedo, uv, gx, gy) : textureGrad(canyon_albedo, uv, gx, gy));
		vec2 n = (terrain ? textureGrad(ground_normal, uv, gx, gy).rg : textureGrad(canyon_normal, uv, gx, gy).rg) * 2.0 - 1.0;
		tilt += at.side.y * vec3(n.x, 0.0, terrain ? n.y : -n.y);
	}
	if (at.side.z > 0.0) {
		vec3 uv = vec3(p.x, -p.y, s);
		vec2 gx = vec2(dx.x, -dx.y);
		vec2 gy = vec2(dy.x, -dy.y);
		c += at.side.z * (terrain ? textureGrad(ground_albedo, uv, gx, gy) : textureGrad(canyon_albedo, uv, gx, gy));
		vec2 n = (terrain ? textureGrad(ground_normal, uv, gx, gy).rg : textureGrad(canyon_normal, uv, gx, gy).rg) * 2.0 - 1.0;
		tilt += at.side.z * vec3(n.x, terrain ? -n.y : n.y, 0.0);
	}
	return c;
}

// A rock: its photo up close, giving way with distance to the same photo drawn much bigger, so a far
// wall shows ledges and cracks instead of a small tile over and over.
Ground rock(Spot at, float s, float metres) {
	Ground g;
	vec4 c = photo(at, false, s, metres, g.tilt);
	// here and there the photo shifted along its beds, so it doesn't show as a repeating tile
	float shift = smoothstep(0.46, 0.54, noise3(at.p * vec3(0.33, 0.7, 0.33) + 5.0) + (c.a - 0.5) * 0.15);
	if (shift > 0.0) {
		vec3 t2;
		Spot moved = at;
		moved.p += vec3(0.43, 0.27, 0.43) * metres;
		c = mix(c, photo(moved, false, s, metres, t2), shift);
		g.tilt = mix(g.tilt, t2, shift);
	}
	float far = smoothstep(18.0, 80.0, at.dist) * 0.8;
	if (far > 0.0) {
		vec3 big_tilt;
		vec4 big = photo(at, false, s, metres * 4.7, big_tilt);
		c = mix(c, big, far);
		g.tilt = mix(g.tilt, big_tilt, far);
	}
	g.col = c.rgb * (0.82 + 0.36 * noise3(at.p * 0.11));
	g.height = c.a;
	g.metal = 0.0;
	g.rough = 0.95;
	return g;
}

Ground sandstone(Spot at, float up) {
	Ground g;
	if (look == 0) {
		g = rock(at, 0.0, 5.0);
		g.col *= vec3(1.25, 1.45, 1.7);  // (the photo is a deep red: eased toward the valley's earth)
	} else if (look == 1) {
		g = rock(at, 1.0, 5.0);
	} else {
		g = rock(at, 2.0, 3.0);
		float bed = at.p.y * 0.55 + fbm3(at.p * 0.12) * 1.8 + (g.height - 0.5) * 0.25;
		float k = fract(bed);
		vec3 band = mix(vec3(1.05, 1.0, 0.95), vec3(1.0, 0.74, 0.55), smoothstep(0.3, 0.42, k) - smoothstep(0.62, 0.75, k));
		band = mix(band, vec3(0.78, 0.5, 0.38), smoothstep(0.78, 0.84, k) - smoothstep(0.93, 0.99, k));
		g.col *= band;
	}
	// sand and stones gather on ledges
	float ledge = smoothstep(0.72, 0.9, up + (g.height - 0.5) * 0.15);
	if (ledge > 0.0) {
		Ground r = rock(at, RUBBLE, 2.5);
		g.col = mix(g.col, r.col, ledge);
		g.tilt = mix(g.tilt, r.tilt, ledge);
	}
	return g;
}

Ground soil(Spot at, float up, bool fresh) {
	Ground g;
	g.metal = 0.0;
	g.rough = 1.0;
	vec4 earth = photo(at, true, 1.0, 2.5, g.tilt);
	g.col = earth.rgb;
	g.height = earth.a;
	float grassy = fresh ? 0.0 : smoothstep(grass_slope, grass_slope + 0.12, up);
	if (grassy > 0.0) {
		// a dry floor: grass in broad patches, sand and stones showing between
		float patches = fbm3(vec3(at.p.xz * 0.09, 3.0)) + (earth.a - 0.5) * 0.12;
		float green = smoothstep(0.44, 0.54, patches);
		Ground r = rock(at, RUBBLE, 2.5);
		vec3 t;
		vec4 leaf = photo(at, true, 0.0, 2.2, t);
		vec3 grass = grass_color * (0.35 + 1.3 * smoothstep(0.0, 0.35, dot(leaf.rgb, vec3(0.3, 0.6, 0.1))))
				* (0.85 + 0.3 * noise3(at.p * 0.4));
		g.col = mix(g.col, mix(r.col, grass, green), grassy);
		g.tilt = mix(g.tilt, mix(r.tilt, t, green), grassy);
	}
	return g;
}

// An ore: dark host rock packed with angular grains of the ore, thick along its beds and scattered
// between them, each grain tilted its own way so they glint one by one as you pass. (The crystals
// that grow out of it are meshes: OreCrystals.)
Ground ore(Spot at, int k) {
	Ground g = rock(at, k == 8 ? GRANITE : HOST, 2.2);
	if (k == 8) {
		g.col *= vec3(0.5, 0.52, 0.6);
	} else if (k != 4) {
		g.col = g.col * 5.0 + vec3(0.012, 0.01, 0.008);  // (the photo is near black: coal's, as it is)
	} else {
		g.col *= 1.6;
	}
	vec3 warp = vec3(noise3(at.p * 9.0), noise3(at.p * 9.0 + 9.0), noise3(at.p * 9.0 + 21.0)) * 0.05;
	float bed = fbm3(at.p * vec3(0.9, 3.2, 0.9) + warp * 6.0);
	float rich = smoothstep(0.44, 0.72, bed + (0.5 - g.height) * 0.3) * 0.62 + 0.03;
	vec3 lean;
	vec2 grain = facet((at.p + warp) * vec3(27.0, 40.0, 27.0), lean);
	vec3 lean_2;
	vec2 speck = facet((at.p + warp) * 85.0, lean_2);
	float vein = step(1.0 - rich, grain.y) * smoothstep(0.0, 0.1, grain.x);
	float dust = step(1.0 - rich * 0.6, speck.y) * smoothstep(0.0, 0.1, speck.x);
	lean = vein > dust ? lean : lean_2;
	vein = max(vein, dust * 0.85) * mix(0.7, 1.0, smoothstep(0.2, 0.5, g.height));
	// (from further off than you could see a grain, just how rich the rock is)
	vein = mix(vein, rich * 0.55, smoothstep(6.0, 18.0, at.dist));
	g.tilt += lean * 0.45 * vein * (1.0 - smoothstep(6.0, 18.0, at.dist));
	float tone = mix(noise3(at.p * 7.0), fract(grain.y * 17.0), 0.45);
	vec3 c;
	float metal = 0.0;
	float rough = 0.5;
	if (k == 4) {
		c = vec3(0.02, 0.02, 0.024);
		rough = 0.22;  // (bright coal: glassy black bands)
	} else if (k == 5) {
		float green = smoothstep(0.35, 0.55, tone);  // verdigris over native copper
		c = mix(vec3(0.72, 0.33, 0.17), vec3(0.09, 0.36, 0.27), green);
		metal = 1.0 - green;
		rough = mix(0.35, 0.7, green);
	} else if (k == 6) {
		float rust = smoothstep(0.4, 0.6, tone);
		c = mix(vec3(0.36, 0.35, 0.36), vec3(0.36, 0.13, 0.05), rust);
		metal = 0.9 * (1.0 - rust);
		rough = mix(0.32, 0.85, rust);
	} else if (k == 7) {
		float quartz = smoothstep(0.52, 0.66, tone);  // gold in white quartz
		c = mix(vec3(1.0, 0.68, 0.22), vec3(0.46, 0.43, 0.38), quartz);
		metal = 1.0 - quartz;
		rough = 0.32;
	} else {
		c = mix(vec3(0.3, 0.48, 0.62), vec3(0.62, 0.74, 0.82), tone);
		rough = 0.15;
	}
	g.col = mix(g.col, c * (0.45 + 0.75 * fract(grain.y * 31.0)) * (0.7 + 0.5 * g.height), vein);
	g.metal = metal * vein;
	g.rough = mix(g.rough, rough, vein);
	g.height = mix(g.height, 1.0, vein * 0.5);
	return g;
}

Ground ground(Spot at, float id, float up) {
	bool fresh = id > 15.5;
	int layer = int(mod(id, 16.0) + 0.5);
	Ground g;
	if (layer == 0) {
		return soil(at, up, fresh);
	} else if (layer == 1) {
		g = sandstone(at, fresh ? 0.0 : up);
	} else if (layer == 2) {
		g = rock(at, LIMESTONE, 3.0);
	} else if (layer == 3) {
		g = rock(at, GRANITE, 3.0);
		g.col *= vec3(0.62, 0.64, 0.7);
	} else {
		g = ore(at, layer);
	}
	if (fresh) {
		g.col *= fresh_brightness;
	}
	return g;
}

// VoxelLodTerrain's seams between levels of detail (Voxel Tools' Transvoxel shader snippet): a
// vertex on a side next to a coarser block moves to its second position, carried in CUSTOM0.
// (On the test hill's VoxelTerrain the mask stays 0 and nothing moves.)
uniform int u_transition_mask;

vec3 transvoxel_position(vec3 vertex_pos, vec4 vertex_custom) {
	int border_mask = int(vertex_custom.a);
	int cell_border_mask = border_mask & 63;  // which sides the cell touches
	int vertex_border_mask = (border_mask >> 6) & 63;  // which sides the vertex touches
	int m = u_transition_mask & cell_border_mask;
	float t = float(m != 0);
	t *= float((vertex_border_mask & ~u_transition_mask) == 0);
	return mix(vertex_pos, vertex_custom.xyz, t);
}

void vertex() {
	VERTEX = transvoxel_position(VERTEX, CUSTOM0);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_indices = decode_8bit_vec4(CUSTOM1.x);
	v_weights = decode_8bit_vec4(CUSTOM1.y) / 255.0;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	Spot at;
	at.p = v_world;
	at.dx = dFdx(v_world);
	at.dy = dFdy(v_world);
	at.dist = length(VERTEX);
	vec3 side = max(pow(abs(n), vec3(5.0)) - 0.02, vec3(0.0));
	at.side = side / (side.x + side.y + side.z);

	// the one to four grounds here; where two meet, the higher stones of each stand over the other
	Ground here[4];
	float w[4];
	float top = 0.0;
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		w[i] = 0.0;
		if (v_weights[i] > 0.01) {
			here[i] = ground(at, v_indices[i], n.y);
			w[i] = v_weights[i] + here[i].height * 0.45 * min(v_weights[i] * 4.0, 1.0);
			top = max(top, w[i]);
			total += v_weights[i];
		}
	}
	vec3 albedo = vec3(0.0);
	vec3 tilt = vec3(0.0);
	float metal = 0.0;
	float rough = 0.0;
	if (total <= 0.0) {
		Ground g = ground(at, 0.0, n.y);  // (a plain mesh, with no indices: grass)
		albedo = g.col;
		tilt = g.tilt;
		rough = g.rough;
	} else {
		float sum = 0.0;
		for (int i = 0; i < 4; i++) {
			float k = w[i] > 0.0 ? max(w[i] - top + 0.22, 0.0) : 0.0;
			if (k > 0.0) {
				albedo += here[i].col * k;
				tilt += here[i].tilt * k;
				metal += here[i].metal * k;
				rough += here[i].rough * k;
				sum += k;
			}
		}
		albedo /= sum;
		tilt /= sum;
		metal /= sum;
		rough /= sum;
	}
	if (fault_sight > 0.0 && total > 0.0) {
		// the two rock layers (sandstone, limestone, granite) blended here, and how evenly
		float la = -1.0; float lb = -1.0; float wa = 0.0; float wb = 0.0;
		for (int i = 0; i < 4; i++) {
			float w = v_weights[i];
			float l = mod(v_indices[i], 16.0);
			if (w <= 0.01 || l < 0.5 || l > 3.5) continue;
			if (la < 0.0 || abs(l - la) < 0.5) { la = l; wa += w; }
			else if (lb < 0.0 || abs(l - lb) < 0.5) { lb = l; wb += w; }
		}
		float band = smoothstep(0.06, 0.3, min(wa, wb) / total);
		albedo = mix(albedo, albedo * 0.5 + vec3(0.05, 0.04, 0.03), band * fault_sight * 0.55);
	}
	vec3 lean = tilt * normal_strength;
	NORMAL = mat3(VIEW_MATRIX) * normalize(n + (lean - n * dot(lean, n)) * 0.95);
	ALBEDO = albedo;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.5, 1.0 - rough);
}
