shader_type spatial;

// The test hill's ground (plans/voxel-world.md, phase 1; VoxelHill). What each voxel is comes
// from the mesher (Transvoxel, "single" texturing): CUSTOM1 carries up to four indices and their
// weights (HillGenerator's layers):
//   0 soil: grass where it faces up and hasn't been dug, earth on banks
//   1 sandstone, 2 limestone, 3 granite: stone broken into facets with dark cracks, in 3D cells so
//     it never stretches round a tunnel's bend
//   4..7 the same, freshly dug (VoxelHill paints round every bite): bare earth, paler cleaner stone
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
// where grass gives way to bare earth on a slope (normal y)
uniform float grass_slope = 0.62;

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

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_indices = decode_8bit_vec4(CUSTOM1.x);
	v_weights = decode_8bit_vec4(CUSTOM1.y) / 255.0;
}

void material(float id, vec3 n, inout vec3 col, inout vec3 tilt) {
	bool fresh = id > 3.5;
	float layer = mod(id, 4.0);
	tilt = vec3(0.0);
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
	if (sand) {
		// bedding: bands of warmer and paler sand, wavy
		float bed = v_world.y * 2.6 + noise2(v_world.xz * 0.4) * 2.5;
		col *= 0.9 + 0.1 * sin(bed * 3.14159) + 0.06 * sin(bed * 7.3);
		col = mix(col, col * vec3(1.06, 0.97, 0.88), 0.5 + 0.5 * sin(bed * 0.9));
	}
	if (fresh) {
		col *= fresh_brightness;
	}
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 albedo = vec3(0.0);
	vec3 tilt = vec3(0.0);
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		float w = v_weights[i];
		if (w <= 0.01) continue;
		vec3 c; vec3 tl;
		material(v_indices[i], n, c, tl);
		albedo += c * w;
		tilt += tl * w;
		total += w;
	}
	if (total <= 0.0) {
		material(0.0, n, albedo, tilt);
	} else {
		albedo /= total;
		tilt /= total;
	}
	vec3 nn = normalize(n + (tilt - n * dot(tilt, n)));
	NORMAL = mat3(VIEW_MATRIX) * nn;
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
}
