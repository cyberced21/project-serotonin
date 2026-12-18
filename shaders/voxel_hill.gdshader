shader_type spatial;

// The test hill's ground (plans/voxel-world.md, phase 1; VoxelHill). What each voxel is comes
// from the mesher (Transvoxel, "single" texturing): CUSTOM1 carries up to four indices and their
// weights (HillGenerator's layers):
//   0 soil: grass where it faces up and hasn't been dug, earth on banks
//   1 sandstone, 2 limestone, 3 granite: stone broken into facets with dark cracks, in 3D cells so
//     it never stretches round a tunnel's bend
//   4 coal, 5 copper, 6 iron, 7 gold, 8 crystal (the veins, phase 2): a dark rock full of nuggets of
//     the ore's colour; gold and crystal glint a little, so a vein shows in a dark cave
//   16 and up: the same, freshly dug (VoxelHill paints round every bite): bare earth, paler stone
// Lambert, like the terrain. No textures: everything is worked out from world position.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert;

uniform vec3 grass_color : source_color = vec3(0.34, 0.52, 0.22);
uniform vec3 grass_color_2 : source_color = vec3(0.45, 0.58, 0.25);
uniform vec3 earth_color : source_color = vec3(0.40, 0.29, 0.19);
uniform vec3 sandstone_color : source_color = vec3(0.80, 0.64, 0.43);
uniform vec3 limestone_color : source_color = vec3(0.77, 0.75, 0.69);
uniform vec3 granite_color : source_color = vec3(0.47, 0.47, 0.51);
uniform float facet_scale = 2.2;
uniform float fresh_facet_scale = 3.4;
uniform float crack_width = 0.05;
uniform float crack_dark = 0.6;
uniform float facet_tilt = 0.4;
uniform vec3 shadow_tint = vec3(0.86, 0.9, 0.97);
uniform float fresh_brightness = 1.18;
// which sandstone look (see sandstone()); 0 the faceted, bedded one; 5 (painted stripes) picked 2026-12-17
uniform int sand_style = 5;
// how much finer detail the limestone and granite carry (see rock_detail()); 0 the plain facets;
// 3 (rough) picked 2026-12-17
uniform int rock_style = 3;
// where grass gives way to bare earth on a slope (normal y)
uniform float grass_slope = 0.62;
// Fault sight (the mining talent): where one layer of rock meets the next shows as a faint dark line.
uniform float fault_sight = 0.0;

varying vec3 v_world;
varying vec3 v_world_normal;
varying flat vec4 v_indices;  // (flat: blending two indices across a triangle made a speckle)
varying vec4 v_weights;

vec4 decode_8bit_vec4(float v) {
	uint i = floatBitsToUint(v);
	return vec4(float(i & 0xffu), float((i >> 8u) & 0xffu), float((i >> 16u) & 0xffu), float((i >> 24u) & 0xffu));
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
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

// Sandstone looks to choose from (sand_style; 0 is the faceted, bedded look above):
//   1 soft bedding: no blocks, wavy bands of paler and warmer sand, fine grain
//   2 weathered: big soft blotches of cream, tan and ochre, faint wide bands
//   3 cross-bedded: thin slanted laminations in sets a metre or so tall, each set its own slant
//   4 big slabs: a few large soft-edged blocks, faint bedding across them
//   5 ochre stripes: strong bands of cream, ochre and rust, painted-desert style
vec3 sandstone(int style, bool fresh, inout vec3 tilt) {
	vec3 p = v_world;
	float grain = noise3(p * 14.0) * 0.08 - 0.04;
	vec3 cream = sandstone_color * vec3(1.12, 1.08, 1.02);
	vec3 tan = sandstone_color;
	vec3 ochre = sandstone_color * vec3(1.05, 0.82, 0.58);
	vec3 rust = sandstone_color * vec3(0.95, 0.6, 0.45);
	vec3 col = tan;
	tilt = vec3(0.0);
	if (style == 1) {
		float bed = p.y * 2.2 + fbm3(p * 0.25) * 3.0;
		float b = 0.5 + 0.5 * sin(bed * 3.14159);
		col = mix(tan, cream, b * 0.7) * (0.94 + 0.06 * sin(bed * 9.0));
		tilt.y = cos(bed * 3.14159) * 0.12;
	} else if (style == 2) {
		float blot = fbm3(p * 0.35);
		col = mix(mix(ochre, tan, smoothstep(0.3, 0.5, blot)), cream, smoothstep(0.55, 0.75, blot));
		col *= 0.95 + 0.05 * sin((p.y + fbm3(p * 0.2) * 2.0) * 4.0);
		col *= 0.9 + fbm3(p * 1.5) * 0.2;
	} else if (style == 3) {
		float set_h = 1.1;
		float set_i = floor((p.y + noise2(p.xz * 0.15) * 0.6) / set_h);
		float a = hash12(vec2(set_i, 3.7)) * 6.2832;
		float slant = 0.35 + hash12(vec2(set_i, 9.1)) * 0.5;
		float lam = p.y * 5.0 - dot(p.xz, vec2(cos(a), sin(a))) * slant * 5.0 + noise3(p * 0.8) * 1.5;
		col = mix(tan, cream, 0.5 + 0.5 * sin(lam * 3.14159)) * mix(1.0, 0.98, step(0.5, hash12(vec2(set_i, 1.3))));
		float edge = abs(fract((p.y + noise2(p.xz * 0.15) * 0.6) / set_h) - 0.5);
		col *= mix(0.86, 1.0, smoothstep(0.42, 0.5, 0.5 - edge + 0.42));
	} else if (style == 4) {
		vec3 t;
		vec2 fc = facet(p * vec3(0.38, 0.6, 0.38), t);
		float crack = 1.0 - smoothstep(0.0, 0.035, fc.x);
		col = mix(tan, cream, fc.y * 0.6) * mix(1.0, 0.82, crack);
		col *= 0.95 + 0.05 * sin((p.y + noise2(p.xz * 0.3)) * 7.0);
		tilt = t * 0.18;
	} else if (style == 5) {
		float bed = p.y * 0.9 + fbm3(p * 0.18) * 2.2;
		float k = fract(bed);
		col = k < 0.35 ? cream : (k < 0.6 ? ochre : (k < 0.8 ? tan : rust));
		col = mix(col, tan, 0.15) * (0.95 + 0.05 * sin(bed * 40.0));
	}
	return col * (1.0 + grain);
}

// Bumps: the slope of a small fbm, to lean the normal by (tilt) so the light catches a rough face.
vec3 bump(vec3 p, float scale) {
	float e = 0.12;
	vec3 q = p * scale;
	float f = fbm3(q);
	return vec3(fbm3(q + vec3(e, 0, 0)) - f, fbm3(q + vec3(0, e, 0)) - f, fbm3(q + vec3(0, 0, e)) - f) / e;
}

// Finer detail on the limestone and granite over the big facets (rock_style), for the cave:
//   1 chipped: small facets and hairline cracks inside the big ones, fine grain
//   2 the rock's own grain: limestone in beds with thin dark partings and pale shell flecks;
//     granite salt-and-pepper (dark mica, pink feldspar, white quartz crystals)
//   3 rough: a bumpy, pitted face that catches the lamp light, tone mottled
//   4 stained: mineral streaks running down the walls (rust, dark seeps), pale calcite crusts
//   5 rich: 1, 2 and 4 together, with a little of 3's bumps
void rock_detail(int style, bool lime, inout vec3 col, inout vec3 tilt) {
	vec3 p = v_world;
	bool chips = style == 1 || style == 5;
	bool grain = style == 2 || style == 5;
	bool rough = style == 3 || style == 5;
	bool stain = style == 4 || style == 5;
	if (chips) {
		vec3 t2;
		vec2 fc = facet(p * facet_scale * 3.4, t2);
		float crack = 1.0 - smoothstep(0.0, 0.07, fc.x);
		col *= (0.92 + 0.16 * fc.y) * mix(1.0, 0.78, crack);
		col *= 0.95 + noise3(p * 22.0) * 0.1;
		tilt += t2 * 0.22;
	}
	if (grain && lime) {
		float bed = p.y * 1.6 + fbm3(p * 0.2) * 1.2;
		float k = fract(bed);
		float parting = 1.0 - smoothstep(0.0, 0.045, min(k, 1.0 - k));
		col *= (0.93 + 0.14 * hash12(vec2(floor(bed), 5.3))) * mix(1.0, 0.62, parting);
		vec3 t3;
		vec2 fl = facet(p * 17.0, t3);
		col = mix(col, col * 1.25, step(0.93, fl.y) * smoothstep(0.02, 0.1, fl.x) * 0.6);
	} else if (grain) {
		vec3 t3;
		vec2 xt = facet(p * 20.0, t3);
		float h = xt.y;
		vec3 crystal = h < 0.1 ? col * 0.55 : (h > 0.86 ? mix(col, vec3(0.74, 0.55, 0.5), 0.35) : (h > 0.72 ? col * 1.14 : col));
		col = mix(col * 0.95, crystal, smoothstep(0.0, 0.05, xt.x));
	}
	if (rough) {
		tilt += bump(p, 2.5) * (style == 5 ? 0.35 : 0.9) + bump(p, 9.0) * (style == 5 ? 0.12 : 0.3);
		col *= 0.9 + fbm3(p * 1.3) * 0.2;
		col *= mix(0.75, 1.0, smoothstep(0.16, 0.3, fbm3(p * 5.5)));  // pits
	}
	if (stain) {
		float streak = fbm3(p * vec3(2.6, 0.22, 2.6) + vec3(0.0, fbm3(p * 0.5) * 0.6, 0.0));
		col = mix(col, col * vec3(1.12, 0.78, 0.55), smoothstep(0.56, 0.7, streak) * 0.65);
		col *= mix(1.0, 0.68, smoothstep(0.33, 0.2, streak));
		col = mix(col, col * vec3(1.15, 1.13, 1.08), smoothstep(0.6, 0.75, fbm3(p * 0.7 + 11.0)) * 0.5);
	}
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

// An ore: nuggets (whole facet cells) of the ore's colour in a darker rock.
void ore(float id, bool fresh, inout vec3 col, inout vec3 tilt, inout vec3 glow) {
	int k = int(id + 0.5);
	vec3 rock = k == 4 ? vec3(0.16, 0.15, 0.15) : (k == 8 ? granite_color * 0.8 : vec3(0.36, 0.33, 0.31));
	vec3 nug = k == 4 ? vec3(0.05, 0.05, 0.06) : k == 5 ? vec3(0.27, 0.62, 0.45) : k == 6 ? vec3(0.62, 0.3, 0.16)
		: k == 7 ? vec3(0.95, 0.75, 0.25) : vec3(0.62, 0.82, 0.98);
	// the vein's face: its dark host rock in facets, flecked with small sharp facets of the ore
	// (the crystals themselves are meshes, OreCrystals; this is just the ground they grow from)
	vec3 t;
	vec2 fc = facet(v_world * 3.0, t);
	float crack = 1.0 - smoothstep(0.0, crack_width, fc.x);
	vec3 t2;
	vec2 fl = facet(v_world * 9.0, t2);
	float is_nug = step(k == 4 ? 0.6 : (k == 8 ? 0.93 : 0.86), fl.y) * smoothstep(0.0, 0.08, fl.x);
	col = mix(rock * (0.75 + 0.35 * fc.y), nug * (0.6 + 0.3 * fl.y), is_nug * 0.7) * mix(1.0, crack_dark, crack);
	tilt = t * facet_tilt + t2 * 0.35 * is_nug;
	if (fresh) {
		col *= fresh_brightness;
	}
}

void material(float id, vec3 n, inout vec3 col, inout vec3 tilt, inout vec3 glow) {
	bool fresh = id > 15.5;
	float layer = mod(id, 16.0);
	tilt = vec3(0.0);
	glow = vec3(0.0);
	if (layer > 3.5) {
		ore(layer, fresh, col, tilt, glow);
		return;
	}
	if (layer < 0.5) {
		// soil: grass on top, earth where it's steep or dug
		float g = noise2(v_world.xz * 0.35) * 0.6 + noise2(v_world.xz * 2.1) * 0.4;
		vec3 grass = mix(grass_color, grass_color_2, g);
		float earthy = noise2(v_world.xz * 3.0 + v_world.y) * 0.25;
		vec3 earth = earth_color * (0.85 + earthy);
		float up = fresh ? 0.0 : smoothstep(grass_slope, grass_slope + 0.12, n.y);
		col = mix(earth, grass, up);
		return;
	}
	bool sand = layer < 1.5;
	vec3 base = sand ? sandstone_color : (layer < 2.5 ? limestone_color : granite_color);
	vec3 t;
	// sandstone: soft and bedded, flatter blocks with faint joints; the harder rock: sharper facets
	vec3 fp = sand ? v_world * vec3(0.8, 1.5, 0.8) : v_world * facet_scale;
	vec2 fc = facet(fp * (fresh ? fresh_facet_scale / facet_scale : 1.0), t);
	float crack = 1.0 - smoothstep(0.0, crack_width * (fresh ? 0.6 : 1.0), fc.x);
	tilt = t * facet_tilt * (sand ? 0.5 : 1.0);
	col = base * mix(shadow_tint, vec3(2.0) - shadow_tint, mix(0.5, fc.y, sand ? 0.45 : 1.0));
	col *= mix(1.0, sand ? mix(1.0, crack_dark, 0.22) : crack_dark, crack);
	if (sand && sand_style == 0) {
		// bedding: bands of warmer and paler sand, wavy
		float bed = v_world.y * 2.6 + noise2(v_world.xz * 0.4) * 2.5;
		col *= 0.9 + 0.1 * sin(bed * 3.14159) + 0.06 * sin(bed * 7.3);
		col = mix(col, col * vec3(1.06, 0.97, 0.88), 0.5 + 0.5 * sin(bed * 0.9));
	} else if (sand) {
		col = sandstone(sand_style, fresh, tilt);
	} else if (rock_style > 0) {
		rock_detail(rock_style, layer < 2.5, col, tilt);
	}
	if (fresh) {
		col *= fresh_brightness;
	}
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 albedo = vec3(0.0);
	vec3 tilt = vec3(0.0);
	vec3 glow = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		float w = v_weights[i];
		if (w <= 0.01) continue;
		vec3 c; vec3 tl; vec3 g;
		material(v_indices[i], n, c, tl, g);
		albedo += c * w;
		tilt += tl * w;
		glow += g * w;
		total += w;
	}
	if (total <= 0.0) {
		material(0.0, n, albedo, tilt, glow);
	} else {
		albedo /= total;
		tilt /= total;
		glow /= total;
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
	vec3 nn = normalize(n + (tilt - n * dot(tilt, n)));
	NORMAL = mat3(VIEW_MATRIX) * nn;
	ALBEDO = albedo;
	EMISSION = glow;
	ROUGHNESS = 1.0;
}
