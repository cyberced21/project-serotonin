shader_type spatial;

// The voxel spike's rock (plans/voxel-spike.md). Smooth Transvoxel meshes have no UVs, so it's all
// from world space, the way terrain.gdshader draws its cliffs: the quarry walls' banded rock
// colours (quarry_rock / quarry_rock_2 in quarry_band-metre bands) under the terrain's own rock
// slice of ground_tex, projected from three sides, with its tone, crevices, lichen and per-texel
// tilt. Copper flecks in the cells VoxelRock.ore_cell_at() also finds (the same integer hash), so
// what you see is what drops. Lit like the terrain: lambert, no specular.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

global uniform sampler2DArray ground_tex : filter_nearest_mipmap_anisotropic, repeat_enable;
const float LAYER_ROCK = 2.0;

// as terrain.gdshader
uniform vec3 quarry_rock : source_color = vec3(0.56, 0.53, 0.49);
uniform vec3 quarry_rock_2 : source_color = vec3(0.47, 0.44, 0.41);
uniform float quarry_band = 1.25;
uniform float ground_scale = 0.3;
uniform float texture_strength = 0.75;
uniform vec3 shadow_tint = vec3(0.62, 0.72, 0.90);
uniform vec3 lichen_tint : source_color = vec3(0.92, 1.06, 0.62);
uniform float second_strength = 0.7;
uniform float crevice_strength = 0.45;
uniform vec3 crevice_tint : source_color = vec3(0.42, 0.48, 0.62);
uniform float normal_strength = 1.0;
uniform float coarse_strength = 0.3;
uniform float coarse_scale = 0.23;

uniform vec3 ore_color : source_color = vec3(0.78, 0.5, 0.3);
uniform float ore_cell = 1.5;
uniform float ore_chance = 0.12;
uniform float ore_radius = 0.3;
// how far up close counts as close (crevices and tilt fade out further off, as on the terrain)
uniform float near_distance = 30.0;

varying vec3 v_world;
varying vec3 v_world_normal;

uint hash3(ivec3 c) {
	uint h = uint(c.x) * 73856093u ^ uint(c.y) * 19349663u ^ uint(c.z) * 83492791u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return h;
}

float hash01(ivec3 c) {
	return float(hash3(c) & 65535u) / 65535.0;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w_normal = normalize(v_world_normal);
	// rock projected from three sides (terrain.gdshader's cliffs)
	vec3 tw = pow(abs(w_normal), vec3(6.0));
	tw /= tw.x + tw.y + tw.z;
	vec4 tx = texture(ground_tex, vec3(v_world.zy * ground_scale, LAYER_ROCK));
	vec4 ty = texture(ground_tex, vec3(v_world.xz * ground_scale, LAYER_ROCK));
	vec4 tz = texture(ground_tex, vec3(v_world.xy * ground_scale, LAYER_ROCK));
	vec4 t = vec4(tx.rg * tw.x + ty.rg * tw.y + tz.rg * tw.z,
			0.5 * tw.x + ty.b * tw.y + tz.b * tw.z, tx.b * tw.x + ty.a * tw.y + 0.5 * tw.z);

	float band = mod(floor(v_world.y / quarry_band), 2.0);
	vec3 surface = mix(quarry_rock, quarry_rock_2, band);
	float second = step(0.97, t.g);
	float shade = 0.35 + 0.65 * smoothstep(0.0, 0.6, t.g);
	float k = clamp(0.5 + (t.r - 0.5) * 2.0 * texture_strength, 0.0, 1.0);
	vec3 albedo = surface * mix(vec3(1.0), lichen_tint, second * second_strength);
	albedo *= mix(shadow_tint, vec3(2.0) - shadow_tint, k);
	float coarse = texture(ground_tex, vec3(v_world.xz * ground_scale * coarse_scale, LAYER_ROCK)).r;
	albedo *= 1.0 + (coarse - 0.5) * coarse_strength;
	float near = 1.0 - smoothstep(near_distance * 0.5, near_distance, length(VERTEX));
	albedo *= mix(vec3(1.0), mix(crevice_tint, vec3(1.0), shade), crevice_strength * near);

	// copper: a fleck in some of the ore_cell-metre cells (VoxelRock.ore_cell_at)
	ivec3 cell = ivec3(floor(v_world / ore_cell));
	if (hash01(cell) < ore_chance) {
		vec3 centre = (vec3(cell) + 0.5) * ore_cell;
		float d = length(v_world - centre) / ore_cell;
		float fleck = step(d + (t.r - 0.5) * 0.15, ore_radius);
		albedo = mix(albedo, ore_color * (0.8 + 0.4 * t.r), fleck);
	}

	vec2 tilt = t.ba * 2.0 - 1.0;
	vec3 n = normalize(w_normal + vec3(tilt.x, 0.0, tilt.y) * normal_strength * near);
	NORMAL = mat3(VIEW_MATRIX) * n;
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
}
