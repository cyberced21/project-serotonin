shader_type spatial;

// The voxel mine level's rock (plans/voxel-spike.md, part 2). What each voxel is comes from the
// mesher (Transvoxel, "single" texturing): CUSTOM1 carries up to four indices and their weights.
//   0  rock, weathered: the level's palette rock in the box mine's stone (detail.gdshaderinc),
//      the terrain's rock texture for tone and crevices; roofs darker, the foot of the walls
//      darker, the floor earthy
//   1+ ore (OreWall.ORES): the ore's palette swatch, glinting, with bright specks
//   8  fresh rock: freshly broken, paler and cleaner (painted round every bite)
// World-space, projected from three sides (there are no UVs). Lambert, as the terrain.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert;

#include "res://shaders/detail.gdshaderinc"
global uniform sampler2DArray ground_tex : filter_nearest_mipmap_anisotropic, repeat_enable;
const float LAYER_ROCK = 2.0;
const float LAYER_DIRT = 1.0;

uniform sampler2D palette : source_color, filter_nearest;
uniform vec2 rock_uv = vec2(0.5625, 0.0625);
uniform vec2 floor_uv = vec2(0.3125, 0.5625);
uniform vec2 ore_uv[6];
// the level's floor height (world y): the floor is earth, not rock
uniform float floor_y = -40.0;
uniform float ground_scale = 0.22;
uniform float texture_strength = 0.35;
uniform vec3 shadow_tint = vec3(0.62, 0.72, 0.90);
uniform float crevice_strength = 0.35;
uniform vec3 crevice_tint : source_color = vec3(0.42, 0.48, 0.62);
uniform float normal_strength = 0.6;
// the old mine's stone: greyed a little, as its rocks are (node_surface skin_grey)
uniform float skin_grey = 0.2;
uniform float fresh_brightness = 1.22;
uniform float ore_metallic = 0.45;
uniform float ore_roughness = 0.4;
uniform float ore_glow = 0.12;

varying vec3 v_world;
varying vec3 v_world_normal;
varying vec4 v_indices;
varying vec4 v_weights;

vec4 decode_8bit_vec4(float v) {
	uint i = floatBitsToUint(v);
	return vec4(float(i & 0xffu), float((i >> 8u) & 0xffu), float((i >> 16u) & 0xffu), float((i >> 24u) & 0xffu));
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_indices = decode_8bit_vec4(CUSTOM1.x);
	v_weights = decode_8bit_vec4(CUSTOM1.y) / 255.0;
}

// the colour, roughness, metallic and glow of material `id` here
void material(float id, vec4 t, vec3 n, inout vec3 col, inout float rough, inout float metal, inout float glow) {
	float shade = 0.35 + 0.65 * smoothstep(0.0, 0.6, t.g);
	float k = clamp(0.5 + (t.r - 0.5) * 2.0 * texture_strength, 0.0, 1.0);
	if (id >= 1.0 && id <= 5.0) {
		vec3 ore = texture(palette, ore_uv[int(id)]).rgb;
		// specks that catch your lantern
		float speck = step(0.93, hash13(floor(v_world * 18.0)));
		col = ore * mix(0.75, 1.2, k) + speck * 0.35;
		rough = ore_roughness;
		metal = ore_metallic;
		glow = ore_glow + speck * 0.4;
		return;
	}
	bool fresh = id > 7.5;
	vec3 base = texture(palette, rock_uv).rgb;
	col = mix(base, vec3(dot(base, vec3(0.299, 0.587, 0.114))), fresh ? 0.0 : skin_grey);
	col *= detail_factor_layer(0, v_world, n);  // the stone the box mine's walls are made of
	col *= mix(shadow_tint, vec3(2.0) - shadow_tint, fresh ? 0.5 + (k - 0.5) * 0.5 : k);
	col *= mix(vec3(1.0), mix(crevice_tint, vec3(1.0), shade), crevice_strength * (fresh ? 0.4 : 1.0));
	if (fresh) {
		col *= fresh_brightness;
		col = mix(col, col * vec3(1.06, 1.0, 0.92), 0.5);  // a warmer, cleaner break
	}
	// roofs darker; walls darker toward their foot
	col *= n.y < -0.4 ? 0.72 : mix(0.75, 1.0, clamp((v_world.y - floor_y) / 1.4, 0.0, 1.0));
	rough = 1.0;
	metal = 0.0;
	glow = 0.0;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	vec3 tw = pow(abs(n), vec3(6.0));
	tw /= tw.x + tw.y + tw.z;
	vec2 sx = v_world.zy * ground_scale;
	vec2 sy = v_world.xz * ground_scale;
	vec2 sz = v_world.xy * ground_scale;
	vec4 tx = texture(ground_tex, vec3(sx, LAYER_ROCK));
	vec4 ty = texture(ground_tex, vec3(sy, LAYER_ROCK));
	vec4 tz = texture(ground_tex, vec3(sz, LAYER_ROCK));
	vec4 t = vec4(tx.rg * tw.x + ty.rg * tw.y + tz.rg * tw.z,
			0.5 * tw.x + ty.b * tw.y + tz.b * tw.z, tx.b * tw.x + ty.a * tw.y + 0.5 * tw.z);

	vec3 albedo = vec3(0.0);
	float rough = 0.0;
	float metal = 0.0;
	float glow = 0.0;
	float total = 0.0;
	for (int i = 0; i < 4; i++) {
		float w = v_weights[i];
		if (w <= 0.0) continue;
		vec3 c; float r; float m; float g;
		material(v_indices[i], t, n, c, r, m, g);
		albedo += c * w;
		rough += r * w;
		metal += m * w;
		glow += g * w;
		total += w;
	}
	if (total <= 0.0) {
		material(0.0, t, n, albedo, rough, metal, glow);
		total = 1.0;
	} else {
		albedo /= total;
		rough /= total;
		metal /= total;
		glow /= total;
	}
	// the floor: packed earth on flat ground near the level's floor
	float floor_w = smoothstep(0.75, 0.9, n.y) * (1.0 - smoothstep(0.25, 0.6, v_world.y - floor_y));
	if (floor_w > 0.0) {
		float d = texture(ground_tex, vec3(sy, LAYER_DIRT)).r;
		vec3 earth = texture(palette, floor_uv).rgb * mix(0.8, 1.15, d) * 0.85;
		albedo = mix(albedo, earth, floor_w * (1.0 - metal * 2.0));
	}
	vec2 tilt = t.ba * 2.0 - 1.0;
	vec3 nn = normalize(n + vec3(tilt.x, 0.0, tilt.y) * normal_strength);
	NORMAL = mat3(VIEW_MATRIX) * nn;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = albedo * glow;
}
