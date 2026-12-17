shader_type spatial;

// The voxel spike's rock (plans/voxel-spike.md): smooth Transvoxel meshes have no UVs, so
// everything is from world space. The quarry walls' banded rock (terrain.gdshader: quarry_rock /
// quarry_rock_2 in quarry_band-metre bands), a triplanar grain texture over it, and copper flecks
// in the cells VoxelRock.ore_at() also finds (the same integer hash), so what you see is what drops.
// Lit like the terrain: lambert, no specular.

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

uniform vec3 quarry_rock : source_color = vec3(0.56, 0.53, 0.49);
uniform vec3 quarry_rock_2 : source_color = vec3(0.47, 0.44, 0.41);
uniform float quarry_band = 1.25;
uniform sampler2D grain : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float grain_scale = 0.35;
uniform float grain_strength = 0.22;
uniform vec3 ore_color : source_color = vec3(0.88, 0.54, 0.29);
uniform float ore_cell = 1.5;
uniform float ore_chance = 0.12;
uniform float ore_radius = 0.45;
uniform float triplanar_sharpness = 4.0;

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

vec3 triplanar(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(triplanar_sharpness));
	w /= (w.x + w.y + w.z);
	vec3 x = texture(grain, p.zy * grain_scale).rgb;
	vec3 y = texture(grain, p.xz * grain_scale).rgb;
	vec3 z = texture(grain, p.xy * grain_scale).rgb;
	return x * w.x + y * w.y + z * w.z;
}

void fragment() {
	vec3 n = normalize(v_world_normal);
	float band = mod(floor(v_world.y / quarry_band), 2.0);
	vec3 col = mix(quarry_rock, quarry_rock_2, band);
	float g = triplanar(v_world, n).r;
	col *= 1.0 + (g - 0.5) * 2.0 * grain_strength;
	// copper: a blob in some of the ore_cell-metre cells (VoxelRock.ore_at)
	ivec3 cell = ivec3(floor(v_world / ore_cell));
	if (hash01(cell) < ore_chance) {
		vec3 centre = (vec3(cell) + 0.5) * ore_cell;
		float d = length(v_world - centre) / ore_cell;
		float fleck = smoothstep(ore_radius, ore_radius - 0.08, d + (g - 0.5) * 0.25);
		col = mix(col, ore_color, fleck);
	}
	// up-facing ledges a touch paler (dust), undersides darker
	col *= 0.9 + 0.15 * clamp(n.y, -1.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
