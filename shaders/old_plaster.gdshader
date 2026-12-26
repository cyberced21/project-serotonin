shader_type spatial;

// The old town's painted plaster (plans/old-town.md): paint that fades, stains under the eaves and
// by the ground, and flakes off to the rubble wall behind it. One material does every wall: the
// mesh carries the paint (COLOR.rgb), how worn it is (COLOR.a: 0 new, 1 a ruin), its place in metres
// (UV: along, up) and its own numbers (UV2: the wall's height, a seed so no two walls match).
// tools/blender/oldtown_preview.py does the same sums: change both together.

uniform sampler2D wear_map : filter_linear_mipmap_anisotropic, repeat_enable; // R patches, G edges, B grain, A streaks; evened out
uniform sampler2D rubble_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rubble_normal : filter_linear_mipmap_anisotropic, repeat_enable;

const vec3 FADED = vec3(0.50, 0.44, 0.35);
const vec3 DIRT = vec3(0.13, 0.105, 0.075);
const vec3 EDGE = vec3(0.62, 0.56, 0.46);

float patches(vec2 p, float low) {
	return texture(wear_map, p / 8.0).r * 0.90 + texture(wear_map, p / 2.6).g * 0.10 + low * 0.10;
}

void fragment() {
	float wear = COLOR.a;
	vec2 p = UV + vec2(UV2.y * 7.0, UV2.y * 13.0);
	float up = UV.y;
	vec4 broad = texture(wear_map, p / 8.0);
	vec4 near = texture(wear_map, p / 2.6);
	float low = 1.0 - smoothstep(0.1, 2.4, up);
	float line = 1.03 - wear * 0.42;
	float at = broad.r * 0.90 + near.g * 0.10 + low * 0.10;
	float hole = smoothstep(line, line + 0.012, at);
	float rim = smoothstep(line - 0.035, line, at);

	vec3 paint = mix(COLOR.rgb, FADED, wear * 0.45);
	paint *= mix(0.90, 1.08, broad.r);
	paint *= 1.0 - 0.064 * smoothstep(0.55, 1.0, near.b);
	float under = smoothstep(2.2, 0.1, UV2.x - up);
	float foot = 1.0 - smoothstep(0.1, 1.4, up);
	float dirt = smoothstep(0.35, 0.95, broad.a) * min(under * 0.8 + foot + 0.2, 1.0) * (0.30 + wear * 0.55);
	paint = mix(paint, DIRT, dirt);
	paint = mix(paint, EDGE, rim * 0.5);

	vec3 stone = texture(rubble_albedo, p / 2.4).rgb * vec3(1.2, 1.08, 0.9);
	ALBEDO = mix(paint, stone, hole);
	ROUGHNESS = 0.93;
	SPECULAR = 0.25;

	// the plaster's thickness: a lip round each bare patch, facing the light or away from it
	const float D = 0.012;
	float lip_x = smoothstep(line, line + 0.012, patches(p + vec2(D, 0.0), low)) - hole;
	float lip_y = smoothstep(line, line + 0.012, patches(p + vec2(0.0, D), low)) - hole;
	vec3 rough = texture(rubble_normal, p / 2.4).rgb;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), rough, hole) + vec3(lip_x, -lip_y, 0.0) * 0.35;
}
