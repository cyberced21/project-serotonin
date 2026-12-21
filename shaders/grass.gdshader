shader_type spatial;
render_mode specular_disabled, cull_disabled;

// Dense grass round the player (scripts/grass_field.gd): clumps of blades drawn with MultiMesh,
// each coloured to match the ground it grows on (the instance colour). UV.y runs 0 at a blade's
// root to 1 at its tip: the tip bends in the shared wind and away from the player, the root is
// darker, and clumps shrink into the ground toward the edge of the ring so it never pops.

global uniform vec2 wind_direction;
global uniform float wind_strength;
// A gust sweeping across the world (Wind): where its front is along the wind (m), how wide, how much.
global uniform vec4 wind_gust;
// Where the player stands (set by GrassField each frame), and how far round them grass parts.
global uniform vec3 grass_pusher;
uniform float push_radius = 1.1;
// The ring: full size inside fade_start, gone at fade_end (metres from the camera, set by GrassField).
uniform float fade_start = 30.0;
uniform float fade_end = 38.0;
uniform float sway = 0.12;
uniform vec3 tip_tint : source_color = vec3(1.1, 1.08, 0.8);
uniform float root_dark = 0.72;

void vertex() {
	vec3 world_root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = UV.y;
	float bend = t * t;
	// shrink toward the ring's edge
	float d = length(world_root.xz - CAMERA_POSITION_WORLD.xz);
	float fade = 1.0 - smoothstep(fade_start, fade_end, d);
	VERTEX *= fade;
	// wind: a slow gust rolling across the world plus a quick flutter
	float phase = dot(world_root.xz, vec2(0.21, 0.17));
	float gust = 0.6 + 0.4 * sin(TIME * 0.7 - dot(world_root.xz, wind_direction) * 0.08);
	float gk = (dot(world_root.xz, normalize(wind_direction)) - wind_gust.x) / max(wind_gust.y, 0.1);
	float squall = wind_gust.z * exp(-gk * gk);  // the gust passing: the grass lies down in it
	float w = (sin(TIME * 1.9 + phase) * 0.35 + 0.65) * gust * wind_strength * sway * (1.0 + squall * 2.2);
	vec3 offset = vec3(wind_direction.x, 0.0, wind_direction.y) * w;
	offset += vec3(sin(TIME * 4.3 + phase * 3.0), 0.0, cos(TIME * 3.7 + phase * 2.0)) * 0.02 * wind_strength;
	// parted by the player
	vec3 away = world_root - grass_pusher;
	float near = 1.0 - smoothstep(0.0, push_radius, length(away.xz));
	near *= 1.0 - smoothstep(0.5, 1.6, abs(away.y));
	offset += normalize(vec3(away.x, 0.0, away.z) + vec3(0.001, 0.0, 0.0)) * near * 0.45;
	vec3 local_offset = (inverse(mat3(MODEL_MATRIX)) * offset) * bend;
	VERTEX += local_offset;
	VERTEX.y -= length(local_offset) * 0.35 * bend;  // a bent blade is shorter
	// light it like the ground under it, not like a flat card
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
}

// The tall meadow (plans/world-refine.md): each blade its own shade (UV.x), a few with straw tips;
// the clump's flowers and clover (UV2.x: 1 flower head, 2 stalk, 3 clover; UV2.y the colour).
uniform vec3 straw : source_color = vec3(0.72, 0.64, 0.40);
uniform float straw_share = 0.28;
const vec3 FLOWER_COLORS[4] = vec3[](vec3(0.85, 0.84, 0.78), vec3(0.86, 0.70, 0.16), vec3(0.50, 0.38, 0.70), vec3(0.80, 0.42, 0.50));

void fragment() {
	float part = UV2.x;
	vec3 c;
	if (part > 2.5) {
		c = COLOR.rgb * vec3(0.78, 1.0, 0.72);  // clover: a bluer green
	} else if (part > 1.5) {
		c = COLOR.rgb * mix(root_dark, 0.9, UV.y);  // flower stalk
	} else if (part > 0.5) {
		c = FLOWER_COLORS[int(UV2.y + 0.5)];  // flower head (sRGB-ish; lit like the blades)
	} else {
		// a blade: its own shade, darker at the root, warm at the tip; a share go straw-tipped
		float own = UV.x;
		c = COLOR.rgb * mix(vec3(0.82, 0.92, 0.80), vec3(1.12, 1.06, 0.86), own);
		c *= mix(root_dark, 1.0, UV.y);
		c = mix(c, c * tip_tint, smoothstep(0.6, 1.0, UV.y));
		float dry = step(1.0 - straw_share, fract(own * 7.31));
		c = mix(c, straw * (0.75 + 0.4 * own), dry * smoothstep(0.35, 1.0, UV.y) * 0.85);
	}
	ALBEDO = c;
	// straight up on both sides (a double-sided face's back would otherwise point down, dark)
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	BACKLIGHT = c * 0.1;
}
