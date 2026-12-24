// The shared model surface (node_surface.gdshader, and node_foliage.gdshader with FOLIAGE defined).
// Hit flash, hover highlight and a colour tint are *instance* uniforms, so every node shares one
// material.
//   materials/node_surface.tres — greybox: no texture, colour from the `albedo` instance uniform
//                                  (Geometry > Instance Shader Parameters).
//   materials/node_palette.tres — models: colour from the palette atlas (art/palette.png) at the
//                                  mesh's UVs; `albedo` stays white (or tints, if you set it).

instance uniform vec4 albedo : source_color = vec4(1.0);
// Palette atlas; unset = white, so greybox meshes just show `albedo`. Nearest + no mipmaps so a
// face never bleeds into the swatch next to it.
uniform sampler2D palette : source_color, filter_nearest, repeat_disable, hint_default_white;
// 0 = normal, 1 = white. Tweened from code on each hit.
instance uniform float flash = 0.0;
// 1 while the crosshair is on this node.
instance uniform float highlight = 0.0;

// Detail slice for greybox meshes (no palette UVs): -1 = pick by palette row (models).
uniform int detail_layer = -1;

#include "res://shaders/detail.gdshaderinc"

#ifndef ROCK
// Bark (plans/bark.md): faces whose UV.x is past the palette (>= 2) show a slice of the bark
// texture (tools/bark_real.py): UV.x = 2.5 + 8 * slice + tiles round the trunk, UV.y = tiles up it
// (make_models.py bark_uv). Slices: 0 starter, 1 oak, 2 pine, 3 birch;
// 4 is birch again without its dark foot, for the little logs it drops.
// Past those (UV.x >= SAWN), the palette again: a log's sawn end, its rings left clear of plank grain.
const float SAWN = 42.0;
global uniform sampler2DArray bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray bark_normal : filter_linear_mipmap_anisotropic, repeat_enable;
const float BIRCH_SLICE = 3.0;
const float OAK_SLICE = 1.0;
// How far up a birch its old, dark, cracked foot reaches (m), and how dark it is.
uniform float birch_foot = 0.75;
uniform vec3 birch_foot_tint = vec3(0.4, 0.38, 0.37);
#endif

#ifdef FOLIAGE
// Leaf cards (tools/blender/make_models.py leafy()): faces whose UV2.x >= 1 show a slice of the
// cut-out leaf texture (art/textures/leaves.png); UV2 is (1 + slice + u, v) on them, (0, 0) else.
// The texture is coloured round grey (each leaf its own shade and hue), filtered smoothly so the
// leaves' outlines stay clean.
global uniform sampler2DArray leaf_tex : filter_linear_mipmap_anisotropic, repeat_disable;
// Shared wind (Project Settings > Shader Globals; the grass uses it too).
global uniform vec2 wind_direction;
global uniform float wind_strength;
global uniform vec4 wind_gust;  // (Wind: a gust's front along the wind, its width, how much)
// How far card tips flutter (m), and how much the whole crown leans with the gusts.
uniform float flutter = 0.05;
uniform float crown_sway = 0.012;
// How much light comes through backlit leaves.
uniform float translucency = 0.6;
varying float v_card;
#endif

uniform vec3 highlight_color : source_color = vec3(1.0, 0.92, 0.6);
// 0..1: lamps, lanterns and windows lit after dark (set by DayNightSky).
instance uniform float glow = 0.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.74, 0.4);
// Per-instance glow colour instead of the warm lamp one, used when its alpha is 1 (crystals).
instance uniform vec4 glow_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);

// The place's dressing (NodeTheme, set per node): theme_a = (moss, snow, wet, dust), each 0..1;
// theme_b = (hue shift in turns, value, saturation, vein glint); theme_c, the leaves instead of
// theme_b's colour = (autumn 0..1, value, saturation, shimmer: a rare look's glints, 0..1). The defaults leave the model as made.
instance uniform vec4 theme_a = vec4(0.0);
instance uniform vec4 theme_b = vec4(0.0, 1.0, 1.0, 1.0);
instance uniform vec4 theme_c = vec4(0.0, 1.0, 1.0, 0.0);
uniform vec3 moss_color : source_color = vec3(0.2, 0.32, 0.1);
uniform vec3 snow_color : source_color = vec3(0.9, 0.94, 1.0);
uniform vec3 dust_color : source_color = vec3(0.8, 0.74, 0.64);
#ifdef ROCK
// Stone faces wear the canyon's photo-scanned rock (plans/canyon-look.md, tools/make_canyon_photo.py),
// projected from three sides in the mesh's own space, so it stays put on pieces that break off. The
// palette still says which colour the stone is; ore faces are packed with grains of their mineral.
#include "res://shaders/ore_look.gdshaderinc"
global uniform sampler2DArray canyon_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2DArray canyon_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int photo_slice = 2;        // (granite)
uniform float photo_metres = 1.5;   // how wide the photo is drawn
uniform float photo_bump = 0.8;
uniform float photo_own = 0.0;      // 1: the photo's own colour, not the palette's
// each slice's mean colour (linear), as make_canyon_photo.py prints them
const vec3 PHOTO_MEAN[5] = vec3[](vec3(0.334, 0.208, 0.104), vec3(0.399, 0.334, 0.267),
		vec3(0.298, 0.267, 0.231), vec3(0.011, 0.008, 0.005), vec3(0.298, 0.22, 0.148));
const vec3 STONE_TONE = vec3(0.2, 0.182, 0.158);  // the evened-out grey of a rock
const vec3 VERDIGRIS = vec3(0.1, 0.24, 0.17);
const vec3 CRYSTAL_BLUE = vec3(0.14, 0.42, 0.75);  // (as OreCrystals' crystal)
varying flat mat3 v_to_view;  // (the mesh's space to the camera's, for the bumps)
// A rock's weathered skin pulled toward the ground's range, as the terrain's own rock is: the
// darkest stone lifted (linear) and the colour greyed a little, so it sits in the grass instead
// of standing out of it like a cut-out. Ore and fresh breaks stay as made.
uniform float skin_lift = 0.02;
uniform float skin_grey = 0.2;
#endif
varying vec3 v_world;         // world position and normal, for the dressing
varying vec3 v_world_normal;
varying float v_rise;         // height above the node's origin (m)
// Metres of damp soil and moss up a trunk's foot (set by ResourceNode on its trees; 0 = none), so
// it grows out of the ground instead of standing on it. By the mesh's own height, so the stump
// keeps it and the felled log doesn't. (Rocks have theirs baked: bake_weathering's soil.)
instance uniform float foot = 0.0;
uniform vec3 soil_color : source_color = vec3(0.36, 0.29, 0.2);
varying float v_local_y;

#ifdef ROCK
// A rock of many pieces is drawn as one mesh (ResourceNode merges them): UV2.x is the piece's
// index + 1 on every vertex (0 = not a piece), and these bits say which have broken off, 24 to a
// component (a float holds whole numbers that big exactly).
instance uniform vec4 pieces_gone = vec4(0.0);
// The fault (ResourceNode): a piece worked loose, centred at xyz (world) and w across; the fresh
// breaks round it, the walls of the gap it opened, go dark, so the gap reads as a deep crack
// rather than a pale line (w 0 = no fault).
instance uniform vec4 fault_shadow = vec4(0.0);
// The baked shade (tools/blender/make_models.py bake_weathering); alpha 0 on fresh cut faces.
varying vec4 v_shade;

bool piece_gone(int i) {
	int w = i / 24;
	float word = w == 0 ? pieces_gone.x : w == 1 ? pieces_gone.y : w == 2 ? pieces_gone.z : pieces_gone.w;
	return ((uint(word) >> uint(i - w * 24)) & 1u) == 1u;
}
// Crumbs (plans/crumbs.md): a mesh of crumbs, drawn up close, has the crumb's index + 1 in UV2.x
// and its piece's in UV2.y; crumbs_gone holds a texel a crumb, CRUMB_ROW to a row (red: dug out).
const int CRUMB_ROW = 64;
uniform bool use_crumbs = false;
uniform sampler2D crumbs_gone : filter_nearest, repeat_disable;
#endif

#ifdef WALL
// An ore wall's layer (OreWall, node_wall.gdshader): the ore isn't in the mesh. Veins are sheets
// through the panel (its own space: x across, y up, z out of the face), each a plane (xyz normal,
// w its distance from the origin) bowed by two waves (vein_wave: xyz how tight and which way, w how
// far). piece_ore says which ore each piece carries (0 = none: the vein isn't drawn on it, so a
// piece shows ore exactly when it drops some); ore_uv is each ore's palette swatch.
// OreWall mirrors the vein maths (_vein_distance) to decide which pieces carry ore.
uniform int vein_count = 0;
uniform vec4 vein_plane[4];
uniform vec4 vein_wave[4];
uniform float vein_width[4];
uniform int piece_ore[96];
uniform vec2 ore_uv[8];
// The piece under the crosshair (its index; -1 none): the hover highlight and the hit flash light
// that piece alone, not the whole wall.
instance uniform float aim_piece = -1.0;
varying vec3 v_panel;
varying vec3 v_panel_normal;
varying flat int v_piece;

float vein_distance(int i, vec3 p) {
	vec4 pl = vein_plane[i];
	vec4 wv = vein_wave[i];
	float phase = pl.w * 3.1;
	float bow = sin(dot(p, wv.xyz) + phase) * 0.6 + sin(dot(p, wv.zxy * 1.7) + phase * 1.3) * 0.4;
	return dot(p, pl.xyz) - pl.w + bow * wv.w;
}

// 1 on a vein, easing off at its edges; `halo` 1 near one (where flecks of ore are scattered).
float vein_mask(vec3 p, out float halo) {
	float m = 0.0;
	halo = 0.0;
	for (int i = 0; i < vein_count; i++) {
		float w = vein_width[i];
		float d = abs(vein_distance(i, p));
		m = max(m, 1.0 - smoothstep(w * 0.55, w, d));
		halo = max(halo, 1.0 - smoothstep(w, w * 2.6, d));
	}
	return m;
}
#endif

void vertex() {
	DETAIL_CAPTURE
	v_local_y = VERTEX.y;
#ifdef ROCK
	v_shade = COLOR;
	v_to_view = mat3(normalize(MODELVIEW_MATRIX[0].xyz), normalize(MODELVIEW_MATRIX[1].xyz), normalize(MODELVIEW_MATRIX[2].xyz));
	int piece = int(UV2.x + 0.5) - 1;
	bool gone = false;
	if (use_crumbs) {
		int crumb = piece;
		piece = int(UV2.y + 0.5) - 1;
		gone = crumb >= 0 && texelFetch(crumbs_gone, ivec2(crumb % CRUMB_ROW, crumb / CRUMB_ROW), 0).r > 0.5;
	} else {
		gone = piece >= 0 && piece < 96 && piece_gone(piece);
	}
#ifdef WALL
	v_panel = VERTEX;
	v_panel_normal = NORMAL;
	v_piece = piece;
#endif
	if (gone) {
		VERTEX = vec3(0.0);  // every corner on one point: the triangle draws nothing
	}
#endif
#ifdef FOLIAGE
	v_card = step(0.999, UV2.x);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831;
	float gust = 0.65 + 0.35 * sin(TIME * 0.4 + origin.x * 0.05 + origin.z * 0.04);
	float gk = (dot(origin.xz, normalize(wind_direction)) - wind_gust.x) / max(wind_gust.y, 0.1);
	gust *= 1.0 + wind_gust.z * exp(-gk * gk) * 2.5;  // a gust passing: crowns lean, leaves thrash
	float h = max(VERTEX.y, 0.0);
	// the crown leans with the wind (more the higher up), and each card flutters on its own
	vec2 lean = wind_direction * (sin(TIME * 0.9 + phase) * 0.5 + 0.6) * crown_sway * h * h * gust;
	float t = TIME * 3.1 + dot(VERTEX, vec3(3.7, 2.3, 4.1)) + phase;
	vec3 flap = vec3(sin(t), sin(t * 1.3 + 1.1) * 0.6, cos(t * 0.9)) * flutter * v_card * gust;
	VERTEX += (vec3(lean.x, 0.0, lean.y) + flap) * wind_strength;
#endif
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_rise = v_world.y - MODEL_MATRIX[3].y;
}

float theme_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Smooth value noise, 0..1.
float theme_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(theme_hash(i), theme_hash(i + vec3(1, 0, 0)), f.x),
			mix(theme_hash(i + vec3(0, 1, 0)), theme_hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(theme_hash(i + vec3(0, 0, 1)), theme_hash(i + vec3(1, 0, 1)), f.x),
			mix(theme_hash(i + vec3(0, 1, 1)), theme_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// How much of a field (0..1) an amount (0..1) covers: none at 0, the highest parts first, and at
// most about half of it (the stone always shows through).
float theme_cover(float field, float amount) {
	float edge = 1.0 - amount * 0.55;
	return amount <= 0.001 ? 0.0 : smoothstep(edge, edge + 0.12, field);
}

// `c` dressed by the place, as much as `skin` (0 = keep as made: ore, fresh breaks, cut wood);
// `leaf` (0..1) takes the leaves' colour (theme_c) instead of the bark and stone's (theme_b).
// `wet` comes back for the roughness.
vec3 theme_dress(vec3 c, float skin, float leaf, out float wet) {
	wet = 0.0;
	if (skin <= 0.0) {
		return c;
	}
	vec3 dressed = c;
	float up = v_world_normal.y;
	float n = theme_noise(v_world * 2.3) * 0.65 + theme_noise(v_world * 7.1) * 0.35;
	// wet: the foot darkens and shines
	wet = theme_cover(1.0 - smoothstep(0.0, 1.6, v_rise) * 0.8 + (n - 0.5) * 0.25, theme_a.z);
	dressed = mix(dressed, dressed * vec3(0.42, 0.46, 0.4), wet);  // dark, a touch of algae
	// moss: tops and hollows, broken up by the noise
	float moss = theme_cover((up * 0.5 + 0.5) * 0.55 + n * 0.45, theme_a.x);
	dressed = mix(dressed, moss_color * (0.75 + 0.5 * n), moss * 0.9);
	// dust: pale, over the tops, and a little everywhere
	float dust = theme_cover((up * 0.5 + 0.5) * 0.5 + n * 0.5, theme_a.w);
	dressed = mix(dressed, dust_color * (0.85 + 0.3 * n), dust * 0.75);
	dressed = mix(dressed, vec3(dot(dressed, vec3(0.333))), theme_a.w * 0.25);
	// colour (after the moss and dust, so they take the place's cast too): hue turned round the
	// grey axis, then saturation and value
	float angle = theme_b.x * (1.0 - leaf) * 6.2831853;
	vec3 k = vec3(0.57735);
	float cs = cos(angle);
	dressed = dressed * cs + cross(k, dressed) * sin(angle) + k * dot(k, dressed) * (1.0 - cs);
	float luma = dot(dressed, vec3(0.299, 0.587, 0.114));
	vec2 sat_value = mix(theme_b.zy, theme_c.zy, leaf);
	dressed = max(mix(vec3(luma), dressed, sat_value.x) * sat_value.y, vec3(0.0));
	// autumn: patches of the canopy turned gold
	float autumn = theme_cover(theme_noise(v_world * 0.9 + 7.0), theme_c.x) * leaf;
	dressed = mix(dressed, luma * vec3(1.75, 1.2, 0.4), autumn);
	// snow: on whatever faces up
	float snow = theme_cover(smoothstep(0.3, 0.95, up) * 0.8 + n * 0.2, theme_a.y);
	dressed = mix(dressed, snow_color * (0.92 + 0.08 * n), snow);
	wet *= 1.0 - snow;
	return mix(c, dressed, skin);
}

#if !defined(FOLIAGE) && !defined(ROCK)
// A tree's growth rings where it's cut (TrunkCarve._ring_uv2, plans/v-cut.md): UV2.x = -3 - rings in
// from the bark (below 0: still the bark, drawn from the palette), UV2.y = the ring count (+0.5 on
// the V's upper face, which looks down: a shade darker). Each ring pale earlywood, ending in a thin
// dark line of latewood; darker toward the heart. Same sums as TrunkCarve.ring_colour().
const vec3 RING_SAP = vec3(0.871, 0.527, 0.270);    // f0c08e, linear
const vec3 RING_HEART = vec3(0.319, 0.090, 0.030);  // 9a5430, linear: a redder-brown core
const vec3 INNER_BARK = vec3(0.090, 0.041, 0.017);  // 54381f, linear: the dark band under the bark
const float INNER_BARK_RINGS = 0.55;  // how wide (in rings) the inner bark shows round the cut
vec3 tree_rings(float rp, float n) {
	float heart = smoothstep(0.35 * n, 0.7 * n, rp);
	vec3 early = mix(RING_SAP, RING_HEART, heart);
	float f = fract(rp);
	// (each ring a touch different, so they read as grown, not printed)
	float h = fract(sin(floor(rp) * 12.9898) * 43758.5453);
	early *= 0.94 + 0.12 * h;
	float line = smoothstep(0.66, 0.72, f) * (1.0 - smoothstep(0.95, 1.0, f));
	return mix(early, early * 0.18, line);  // (about 0.45 in sRGB: bold)
}
#endif

#ifdef ROCK
// The photo at `p` (mesh space, m): colour and height, and the surface's tilt in mesh space.
vec4 rock_photo(float slice, vec3 p, vec3 n, out vec3 tilt) {
	vec3 w = max(pow(abs(normalize(n)), vec3(5.0)) - 0.02, vec3(0.0));
	w /= w.x + w.y + w.z;
	vec3 q = p / photo_metres;
	vec3 ux = vec3(q.z, -q.y, slice);
	vec3 uy = vec3(q.x, q.z, slice);
	vec3 uz = vec3(q.x, -q.y, slice);
	vec2 nx = texture(canyon_normal, ux).rg * 2.0 - 1.0;
	vec2 ny = texture(canyon_normal, uy).rg * 2.0 - 1.0;
	vec2 nz = texture(canyon_normal, uz).rg * 2.0 - 1.0;
	tilt = w.x * vec3(0.0, nx.y, nx.x) + w.y * vec3(ny.x, 0.0, -ny.y) + w.z * vec3(nz.x, nz.y, 0.0);
	return texture(canyon_albedo, ux) * w.x + texture(canyon_albedo, uy) * w.y + texture(canyon_albedo, uz) * w.z;
}

// Which ore a palette swatch is (its ore row): 4 coal, 5 copper, 6 iron, 7 gold, 8 crystal.
int ore_of(vec2 uv) {
	int c = int(floor(uv.x * 8.0));
	return c < 2 ? 5 : c < 4 ? 6 : c == 4 ? 7 : c == 5 ? 4 : 8;
}
#endif

#ifndef ROCK
// A normal map's normal (OpenGL, xy only) turned into view space with no tangents in the mesh (a
// carved trunk has none): the way the UVs run across the pixel gives them. UV.y runs down the
// texture and the map's green points up it, hence the minus.
vec3 bark_bump(vec3 n, vec3 p, vec2 uv, vec2 map) {
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	vec3 t = a * ux.x + b * uy.x;
	vec3 s = a * ux.y + b * uy.y;
	float big = max(dot(t, t), dot(s, s));
	if (big < 1e-20) {
		return n;  // (no UVs to go by: one point of the texture)
	}
	float k = inversesqrt(big) * (dot(px, a) < 0.0 ? -1.0 : 1.0);
	vec2 m = map * 2.0 - 1.0;
	return normalize(t * k * m.x - s * k * m.y + n * sqrt(max(1.0 - dot(m, m), 0.05)));
}
#endif

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
#ifdef ROCK
	vec3 base = texture(palette, UV).rgb * albedo.rgb;
#else
	bool sawn = UV.x >= SAWN;
	vec3 base = texture(palette, sawn ? UV - vec2(SAWN, 0.0) : UV).rgb * albedo.rgb;
	bool barked = UV.x > 1.5 && !sawn;
#ifndef FOLIAGE
	barked = barked && UV2.x > -3.0 + INNER_BARK_RINGS;  // (the notch's faces show their rings)
#endif
	if (barked) {
		float slice = floor((UV.x - 2.0) / 8.0);
		vec3 buv = vec3(UV.x - 2.5 - 8.0 * slice, UV.y, min(slice, BIRCH_SLICE));
		base = texture(bark_albedo, buv).rgb;
		vec2 bump = texture(bark_normal, buv).rg;
		if (slice == BIRCH_SLICE && v_detail_pos.y < birch_foot) {
			// (by the mesh's own height, as `foot`: the stump keeps it, the log doesn't)
			// (it climbs its own cracks first, so the edge is torn like bark, not a smudge)
			buv.z = OAK_SLICE;
			vec3 dark = texture(bark_albedo, buv).rgb;
			float crack = 1.0 - smoothstep(0.04, 0.3, dark.g);
			float ragged = 0.15 + theme_noise(v_detail_pos * vec3(7.0, 2.0, 7.0)) * 0.4 + crack * 0.45;
			float old = 1.0 - smoothstep(-0.04, 0.05, v_detail_pos.y / birch_foot - ragged);
			base = mix(base, dark * birch_foot_tint, old);
			bump = mix(bump, texture(bark_normal, buv).rg, old);
		}
		base *= albedo.rgb;
		NORMAL = bark_bump(NORMAL, VERTEX, UV, bump);
	}
#endif
#if !defined(FOLIAGE) && !defined(ROCK)
	if (UV2.x < -3.0 + INNER_BARK_RINGS) {
		float rp = -UV2.x - 3.0;
		float shade = fract(UV2.y) > 0.25 ? 0.72 : 1.0;
		base = (rp < 0.0 ? INNER_BARK : tree_rings(rp, floor(UV2.y))) * shade;
	}
#endif
#ifdef FOLIAGE
	if (v_card > 0.5) {
		float slice = floor(UV2.x - 1.0);
		vec2 cuv = vec2((UV2.x - 1.0 - slice) / 0.998, UV2.y);
		vec4 leaf = texture(leaf_tex, vec3(cuv, slice));
		base *= 0.45 + 0.75 * leaf.rgb;
		// mipmaps thin the cut-outs with distance: fatten them back up
		float a = leaf.a * (1.0 + clamp(length(VERTEX) / 25.0, 0.0, 1.5));
		// cards seen edge-on smear into streaks: fade them out (the true face, not the soft normal)
		vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		a *= smoothstep(0.12, 0.35, abs(dot(face, VIEW)));
		ALPHA = clamp(a, 0.0, 1.0);
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;  // both sides share the canopy's outward normal
		}
		BACKLIGHT = base * translucency;
		rim *= 0.25;  // (so many cards are seen edge-on that the highlight's rim would gild the crown)
	} else {
		if (!barked) {
			base *= DETAIL(UV);
		}
		ALPHA = 1.0;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.5;
#elif defined(ROCK)
	int row = photo_own > 0.5 ? 0 : int(floor(UV.y * 8.0));  // (its own colour: any model, whatever its UVs)
	vec3 tilt = vec3(0.0);
	vec4 stone = vec4(1.0);
	vec3 ore_gleam = vec3(0.0, 0.5, 0.0);  // (ore from grains: how much, its roughness, its metal)
	int column = int(floor(UV.x * 8.0));
	bool crystal = (row == 1 && ore_of(UV) == 8) || (row == 6 && column >= 6);
	if (row != 5 && (row != 6 || crystal)) {  // (all but metal and paint)
		stone = rock_photo(float(photo_slice), v_detail_pos, v_detail_nrm, tilt);
		vec3 grit = stone.rgb / PHOTO_MEAN[photo_slice];
		if (row == 3 || (row == 4 && column == 6)) {
			// verdigris bled out of the copper (leaves row), or moss: uneven, thin over the stone's high points
			float n = theme_noise(v_world * 9.0) * 0.6 + theme_noise(v_world * 31.0) * 0.4;
			vec3 stain = row == 3 ? VERDIGRIS * grit : mix(base, moss_color, 0.6);
			float bare = smoothstep(0.42, 0.6, stone.a * 0.5 + theme_noise(v_world * 5.0) * 0.5);
			base = mix(stain * (0.5 + 0.9 * n), STONE_TONE * grit, bare * 0.85);
		} else if (row != 1 && !crystal) {
			// (the models paint each face its own shade: evened out, or the faces show as a patchwork)
			if (row == 0 || row == 4) {
				base = mix(base, STONE_TONE * albedo.rgb, 0.8);
			} else if (row == 2) {  // (iron and gold rocks borrow the wood row's browns)
				base = mix(vec3(dot(base, vec3(0.299, 0.587, 0.114))) + vec3(0.05, 0.035, 0.025), base, 0.55);
			} else if (row == 7 && column < 5) {  // (coal's shale: dark, without the palette's lavender)
				base = vec3(dot(base, vec3(0.299, 0.587, 0.114))) * vec3(0.5, 0.48, 0.47);
			}
			base = mix(base * grit, stone.rgb * albedo.rgb, photo_own);
		} else if (crystal) {
			// a crystal's face: clear, with veils and healed cracks hanging behind it
			base = mix(base, CRYSTAL_BLUE, 0.75);
			float veil = noise3(v_detail_pos * vec3(9.0, 4.0, 9.0)) * 0.6 + noise3(v_detail_pos * 21.0 + 5.0) * 0.4;
			float crack = smoothstep(0.93, 0.99, 1.0 - abs(noise3(v_detail_pos * 9.0 + 4.0) * 2.0 - 1.0));
			base = mix(base * 0.45, mix(base, vec3(1.0), 0.45), clamp(smoothstep(0.2, 0.9, veil) * 0.6 + crack * 0.2 + rim * 0.5, 0.0, 1.0));
			tilt *= 0.12;
			ore_gleam = vec3(1.0, 0.1, 0.0);
		} else {
			Grains o = ore_grains(ore_of(UV), v_detail_pos, 0.35 + 0.5 * noise3(v_detail_pos * 5.0), stone.a, length(VERTEX));
			base = mix(vec3(0.07, 0.06, 0.052) * grit, o.col * albedo.rgb, o.cover);
			tilt = tilt + o.lean * 0.45 * o.cover;
			ore_gleam = vec3(1.0, mix(0.9, o.rough, o.cover), o.metal * o.cover);
		}
	} else {
		base *= detail_layer < 0 ? DETAIL(UV) : DETAIL_LAYER(detail_layer);
	}
#else
	if (!barked && !sawn) {
		base *= detail_layer < 0 ? DETAIL(UV) : DETAIL_LAYER(detail_layer);
	}
#endif
#ifdef ROCK
	// weathered outside (the baked shade), fresh breaks (alpha 0) clean and a touch brighter
	float fresh = 1.0 - step(0.5, v_shade.a);
	// (baked as seen, sRGB: brought into linear like any colour, or the shading barely shows.
	// Squared, near enough: pow(shade, 2.2) came out NaN on some pixels, which the glow smeared
	// into big white blobs)
	base *= mix(mix(v_shade.rgb * v_shade.rgb, vec3(1.0), photo_own * 0.65), vec3(fresh_brightness), fresh);
	if (fault_shadow.w > 0.0) {
		float gap = 1.0 - smoothstep(fault_shadow.w * 0.5, fault_shadow.w, distance(v_world, fault_shadow.xyz));
#ifdef WALL
		// a wall's loose slab: only the walls of its gap, not the fresh face round it
		gap *= 1.0 - smoothstep(0.5, 0.9, abs(v_panel_normal.z));
#endif
		base *= mix(1.0, 0.1, fresh * gap);
	}
	float ore = float(row == 1 || row == 5);  // the palette's ore and metal rows glint
#ifdef WALL
	vec3 wall_glint = vec3(0.0);
	int kind = v_piece >= 0 && v_piece < 96 ? piece_ore[v_piece] : 0;
	if (kind > 0) {
		// ragged edges (the point looked up wanders a little), and flecks of ore scattered round it
		vec3 wander = vec3(theme_noise(v_panel * 5.0), theme_noise(v_panel * 5.0 + 11.0), theme_noise(v_panel * 5.0 + 23.0)) - 0.5;
		float halo;
		float vein = vein_mask(v_panel + wander * 0.12, halo);
		float fleck = step(0.8, theme_noise(v_panel * 16.0 + 4.0)) * halo;
		vein = max(vein, fleck);
		// on the weathered face the ore is dulled; a fresh break shows it bright; never one flat colour
		Grains o = ore_grains(ore_of(ore_uv[kind]), v_panel, 0.2 + 0.55 * noise3(v_panel * 3.5 + 8.0), stone.a, length(VERTEX));
		vec3 ore_c = mix(vec3(0.07, 0.06, 0.052), o.col, o.cover) * mix(0.7, 1.15, fresh);
		base = mix(base, ore_c, vein);
		tilt = mix(tilt, tilt + o.lean * 0.45, vein * o.cover);
		ore_gleam = mix(ore_gleam, vec3(1.0, mix(0.9, o.rough, o.cover), o.metal * o.cover), vein);
		ore = max(ore, vein);
		// glints: points of the vein catching the light as you move past them, so a seam reads
		// even at the back of a dark alcove
		float spark = smoothstep(0.86, 0.97, theme_noise(v_panel * 26.0 + VIEW * 2.5));
		wall_glint = o.col * spark * vein;
		row = vein > 0.5 ? 1 : row;  // (glows like the palette's ore row, below)
	}
#endif
	float skin = (1.0 - fresh) * (1.0 - ore);
	base = mix(base, mix(base, vec3(dot(base, vec3(0.299, 0.587, 0.114))), skin_grey) + skin_lift, skin);
	float wet;
	base = theme_dress(base, (1.0 - fresh) * (1.0 - ore), 0.0, wet);  // the skin, never the ore or a break
	base *= mix(1.0, theme_b.w, ore);
	ROUGHNESS = mix(mix(0.95, 0.4, wet), ore_roughness, ore);
	METALLIC = ore * ore_metallic * theme_b.w;
	ROUGHNESS = mix(ROUGHNESS, ore_gleam.y, ore_gleam.x);
	METALLIC = mix(METALLIC, ore_gleam.z, ore_gleam.x);
	vec3 bump = v_to_view * tilt * photo_bump;
	NORMAL = normalize(NORMAL + bump - NORMAL * dot(bump, NORMAL));
	SPECULAR = mix(mix(0.2, 0.45, wet), 0.5, ore);
#else
	// the palette's leaves row takes the leaves' colour; cut wood (the pale wood swatches the axe's
	// notch and the end grain use, see TrunkCarve) stays as made
	int row = barked ? -1 : int(floor(UV.y * 8.0));
	float cut_wood = float(row == 2 && UV.x >= 0.625);
	if (foot > 0.0) {  // a ragged line of soil, going over to moss here and there
		float n = theme_noise(v_world * 3.0);
		float band = 1.0 - smoothstep(0.0, 1.0, v_local_y / foot + (n - 0.5) * 0.8);
		vec3 grime = mix(soil_color, moss_color, smoothstep(0.35, 0.75, theme_noise(v_world * 1.7 + 3.0)));
		base = mix(base, grime * (0.8 + 0.4 * n), band * 0.7 * (1.0 - cut_wood));
	}
	float wet;
	base = theme_dress(base, 1.0 - cut_wood, float(row == 3), wet);
	ROUGHNESS = mix(1.0, 0.5, wet);
#endif
	vec3 lit = mix(glow_color, glow_tint.rgb, glow_tint.a);
	float lift = highlight;
	float white = flash;
#ifdef WALL
	float aimed = float(v_piece >= 0 && abs(float(v_piece) - aim_piece) < 0.5);
	lift *= aimed;
	white *= aimed;
#endif
	ALBEDO = mix(mix(base, lit, glow * 0.6), vec3(1.0), white);
	// highlight: the node lifted in its own colours, a thin warm rim round its edges (a flat yellow
	// wash swamped dark leaves and pale bark alike)
	EMISSION = vec3(white) * 0.6 + (base * 0.22 + highlight_color * rim * rim * 0.3) * lift + lit * glow * 2.0;
	// shimmer: a rare look's (NodeTheme) slow glints, so it's spotted from a way off
	float glint = smoothstep(0.78, 0.95, theme_noise(v_world * 5.0 + vec3(0.0, TIME * 0.6, 0.0)));
	EMISSION += base * glint * theme_c.w * 2.5;
#ifdef ROCK
	EMISSION += base * float(row == 1) * ore_glow * theme_b.w;  // ore still reads down in the shade of a hole
#endif
#ifdef WALL
	EMISSION += wall_glint;
#endif
	// A leaf or twig far off can come out with no direction at all (its normal cancels to nothing, or
	// NaN). Direct light hides that, but global illumination turns the pixel infinite, and the bloom
	// smears it into a blinding white ball. Face it at you instead. (tools/glare_probe.gd)
	if (!(dot(NORMAL, NORMAL) > 0.0001)) {
		NORMAL = VIEW;
	}
}
