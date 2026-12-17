shader_type spatial;

// The voxel mine level's rock (plans/voxel-spike.md, part 2). What each voxel is comes from the
// mesher (Transvoxel, "single" texturing): CUSTOM1 carries up to four indices and their weights.
//   0  rock, weathered: the level's palette rock, broken into facets with dark cracks between
//      them (3D cells, so it never stretches round the tunnels' bends as a projected texture
//      does), each facet its own tone and tilt; roofs darker, the foot of the walls darker
//   1+ ore (OreWall.ORES): the ore's palette swatch in smaller, glinting facets, bright specks
//   8  fresh rock: freshly broken, paler and cleaner, in smaller sharper facets (painted round
//      every bite, so where you've dug shows)
// The floor near the level's floor height is packed earth. Lambert, as the terrain.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert;

#include "res://shaders/detail.gdshaderinc"
global uniform sampler2DArray ground_tex : filter_nearest_mipmap_anisotropic, repeat_enable;
const float LAYER_DIRT = 1.0;

uniform sampler2D palette : source_color, filter_nearest;
uniform vec2 rock_uv = vec2(0.5625, 0.0625);
uniform vec2 floor_uv = vec2(0.3125, 0.5625);
uniform vec2 ore_uv[6];
// the level's floor height (world y): the floor is earth, not rock
uniform float floor_y = -40.0;
// facets a metre: weathered rock, fresh breaks, ore
uniform float facet_scale = 2.0;
uniform float fresh_facet_scale = 3.4;
uniform float ore_facet_scale = 4.5;
uniform float crack_width = 0.05;
uniform float crack_dark = 0.6;
uniform float facet_tilt = 0.45;
uniform float stone_strength = 0.5;
uniform float skin_grey = 0.2;
uniform vec3 shadow_tint = vec3(0.84, 0.88, 0.96);
uniform float fresh_brightness = 1.25;
uniform float ore_metallic = 0.45;
uniform float ore_roughness = 0.4;
uniform float ore_glow = 0.14;

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec4 v_indices;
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

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

// The facet at `p` (cells a unit apart): x the gap to the next facet (0 on a crack), y a tone
// 0..1, and in `tilt` which way the facet leans.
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

// the colour, roughness, metallic, glow and facet tilt of material `id` here
void material(float id, vec3 n, float stone, inout vec3 col, inout float rough, inout float metal,
		inout float glow, inout vec3 tilt) {
	bool ore = id >= 1.0 && id <= 5.0;
	bool fresh = id > 7.5;
	float scale = ore ? ore_facet_scale : (fresh ? fresh_facet_scale : facet_scale);
	vec3 t;
	vec2 fc = facet(v_world * scale, t);
	float crack = 1.0 - smoothstep(0.0, crack_width * (fresh ? 0.6 : 1.0), fc.x);
	tilt = t * facet_tilt * (fresh ? 1.2 : 1.0);
	if (ore) {
		vec3 c = texture(palette, ore_uv[int(id)]).rgb;
		float speck = step(0.93, hash13(floor(v_world * 18.0)));
		col = c * mix(0.7, 1.2, fc.y) * mix(1.0, 0.55, crack) + speck * 0.35;
		rough = ore_roughness;
		metal = ore_metallic;
		glow = ore_glow + speck * 0.4;
		return;
	}
	vec3 base = texture(palette, rock_uv).rgb;
	col = mix(base, vec3(dot(base, vec3(0.299, 0.587, 0.114))), fresh ? 0.0 : skin_grey);
	col *= mix(1.0, stone, stone_strength);
	col *= mix(shadow_tint, vec3(2.0) - shadow_tint, fc.y);
	col *= mix(1.0, crack_dark, crack);
	if (fresh) {
		col *= fresh_brightness;
		col = mix(col, col * vec3(1.06, 1.0, 0.92), 0.5);  // a warmer, cleaner break
	} else {
		// roofs darker; walls darker toward their foot
		col *= n.y < -0.4 ? 0.75 : mix(0.78, 1.0, clamp((v_world.y - floor_y) / 1.4, 0.0, 1.0));
	}
	rough = 1.0;
	metal = 0.0;
	glow = 0.0;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	// the box mine's stone (detail.gdshaderinc's stone slice), faint, over the facets
	vec3 tw = pow(abs(n), vec3(16.0));
	tw /= tw.x + tw.y + tw.z;
	vec3 dp = v_world * detail_scale * 2.0;
	float stone_d = texture(detail_tex, vec3(dp.zy, 0.0)).r * tw.x + texture(detail_tex, vec3(dp.xz, 0.0)).r * tw.y
			+ texture(detail_tex, vec3(dp.xy, 0.0)).r * tw.z;
	float stone = 1.0 + (stone_d - 0.5) * 2.0 * DETAIL_ROW_STRENGTH[0] * detail_strength;

	vec3 albedo = vec3(0.0);
	vec3 tilt = vec3(0.0);
	float rough = 0.0;
	float metal = 0.0;
	float glow = 0.0;
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		float w = v_weights[i];
		if (w <= 0.01) continue;
		vec3 c; float r; float m; float g; vec3 tl;
		material(v_indices[i], n, stone, c, r, m, g, tl);
		albedo += c * w;
		rough += r * w;
		metal += m * w;
		glow += g * w;
		tilt += tl * w;
		total += w;
	}
	if (total <= 0.0) {
		material(0.0, n, stone, albedo, rough, metal, glow, tilt);
		total = 1.0;
	} else {
		albedo /= total;
		rough /= total;
		metal /= total;
		glow /= total;
		tilt /= total;
	}
	// the floor: packed earth on flat ground near the level's floor
	float floor_w = smoothstep(0.75, 0.9, n.y) * (1.0 - smoothstep(0.25, 0.6, v_world.y - floor_y));
	if (floor_w > 0.0) {
		float dirt = texture(ground_tex, vec3(v_world.xz * 0.45, LAYER_DIRT)).r;
		vec3 earth = texture(palette, floor_uv).rgb * mix(0.8, 1.15, dirt) * 0.85;
		float k = floor_w * (1.0 - clamp(metal * 2.0, 0.0, 1.0));
		albedo = mix(albedo, earth, k);
		tilt *= 1.0 - k * 0.8;
	}
	vec3 nn = normalize(n + (tilt - n * dot(tilt, n)));
	NORMAL = mat3(VIEW_MATRIX) * nn;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = albedo * glow;
}
