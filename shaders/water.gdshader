shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// Water (Valheim-style): a smooth surface rippled by layers of small moving waves, broken foam
// where it meets the shore, the sky reflected at grazing angles and the sun glinting off the
// ripples. What's under it (the bed, fish, your legs) is seen through it (the screen behind it),
// losing its light colour by colour with every metre of water the view passes through (red first,
// then green: clear in the shallows, green-teal, then deep blue), with the water's own colour
// filling in (plans/water.md). The view through it bends a little with the ripples, but only a
// little (a fish within the spear's reach is about where it looks) and never onto something in
// front of the water.
// From below (diving, plans/water.md) it's the surface seen from under the water: a bright, rippling
// window straight up onto the sky (Snell's window: everything above the water squeezed into a cone
// about 49° round the vertical), and outside it a dark mirror of the water itself.
// Use on a subdivided PlaneMesh (≈1 m per quad) or strip at the water level.

// One look for every water (plans/water-look.md): even a hand's depth has the water's own tint,
// the bed under it blurred and dulled the deeper it lies, the colour deepening smoothly from the
// shallows' green-teal to the deep's blue, the shore fading out softly.
// Light lost per metre of water the view passes through, per colour.
uniform vec3 absorb = vec3(0.85, 0.32, 0.24);
// The water's own colour (light scattered back out of it): green-teal in the shallows, blue in the
// deep (by `deep_at` m of view through it), and how quickly it fills in (per m).
uniform vec3 shallow_color : source_color = vec3(0.10, 0.36, 0.34);
uniform vec3 deep_color : source_color = vec3(0.03, 0.17, 0.25);
uniform float deep_at = 3.5;
uniform float scatter = 1.4;
// The bed seen through it: blurred (screen mip levels per m of view through the water) and dulled
// (its colour drained towards its brightness, `bed_dull` at a metre).
uniform float bed_blur = 2.2;
uniform float bed_dull = 0.55;
// The water fades in over this much depth (m) at the shore: no hard edge.
uniform float shore_fade = 0.07;
// How white the faint, broken foam along the shore gets at most.
uniform float shore_foam = 0.4;
// How far the ripples bend the view through the water (screen fraction, at a metre of water).
uniform float refraction = 0.025;
// Metres of water the debug view shows as white.
uniform float clarity_depth = 1.1;

uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
// Water thinner than this (m) foams up faintly along the shore, in a broken, drifting band.
uniform float foam_depth = 0.14;

// The waves (plans/water.md): a few Gerstner waves running with the wind, the same sum and the
// same clock (water_time) as the Waves autoload, so what floats rides what you see. Each body of
// water scales them (WaterBody.wave_scale sets `waves` on its surface: the lake's chop, a pond's
// calm); the small ripples on top only bend the light.
instance uniform float waves = 0.35;
// A river's current (m/s): its ripples and streaks run downstream, the way given by the vertex
// colour (red, blue: the x, z of the flow, 0..1 for -1..1). 0 for still water.
instance uniform float flow_speed = 0.0;
// A river's ribbon (flow_speed > 0, Creek._build_surface) carries more per vertex: UV2 = (its
// current's speed, a share of flow_speed; its waves), easing into the still water it runs into and
// quickening into a lip, and UV = (rapids: 0 smooth .. 1 white water tumbling down a step; metres
// along it), COLOR.g = across it (0..1). The current carries the ripples and streaks along in two
// phases a half period apart, cross-fading (a flow map), so they never smear where it speeds up.
uniform float flow_period = 4.0;
// Where falling water lands (Falls: x, y, z the landing, w how far round it the water churns, m;
// w = 0 for none): the water there foams, bubbles and ripples harder, fading with distance.
global uniform vec4 churn_0;
global uniform vec4 churn_1;
global uniform vec4 churn_2;
global uniform vec4 churn_3;
global uniform vec4 churn_4;
global uniform vec4 churn_5;
global uniform vec4 churn_6;
global uniform vec4 churn_7;
// White water: its churning foam, and the pale water between.
uniform vec3 rapids_color : source_color = vec3(0.42, 0.68, 0.68);
global uniform float water_time;
global uniform vec2 wind_direction;
uniform float ripple_strength = 0.22;
uniform float ripple_scale = 2.2;
// How mirror-like the surface is at grazing angles (0 = never).
uniform float reflectivity : hint_range(0.0, 1.0) = 0.75;

// Seen from below: the window's edge (cosine of its half-angle, ~49°) and its colour; daylight
// under the water (UnderwaterView sets it).
uniform float window_cos = 0.66;
uniform vec3 window_tint : source_color = vec3(0.55, 0.78, 0.8);
// Outside the window the surface mirrors the water below it: the underwater murk's colour
// (keep near underwater.gdshaderinc's murk_color).
uniform vec3 mirror_color : source_color = vec3(0.18, 0.46, 0.48);
global uniform float under_light;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// Debug: show water thickness as greyscale (white = clarity_depth or more).
uniform bool debug_thickness = false;

varying vec3 v_world;

varying vec2 v_flow;
varying float v_waves;
varying float v_speed;
varying float v_rapids;
varying float v_along;
varying float v_side;

// Keep in step with Waves.WAVES (scripts/autoload/waves.gd): angle off the wind, wavelength, height.
const vec3 WAVES[4] = vec3[](vec3(0.0, 7.0, 0.05), vec3(0.5, 4.3, 0.035), vec3(-0.6, 2.9, 0.022), vec3(1.1, 1.9, 0.012));
const float STEEPNESS = 0.5;
const float PACE = 0.7;

// The Gerstner sum at `p` (world XZ): where the water there has moved to (xyz offset), and in `n`
// the surface's normal.
vec3 gerstner(vec2 p, float scale, out vec3 n) {
	vec3 offset = vec3(0.0);
	vec3 slope = vec3(0.0);  // (d/dx, the circling's lift, d/dz)
	vec2 wind = normalize(wind_direction);
	for (int i = 0; i < 4; i++) {
		float a = WAVES[i].x;
		vec2 dir = vec2(wind.x * cos(a) - wind.y * sin(a), wind.x * sin(a) + wind.y * cos(a));
		float k = 6.28318 / WAVES[i].y;
		float h = WAVES[i].z * scale;
		float f = k * (dot(dir, p) - sqrt(9.8 / k) * PACE * water_time);
		offset += vec3(dir.x * STEEPNESS * h * cos(f), h * sin(f), dir.y * STEEPNESS * h * cos(f));
		slope += vec3(dir.x * k * h * cos(f), STEEPNESS * k * h * sin(f), dir.y * k * h * cos(f));
	}
	n = normalize(vec3(-slope.x, 1.0 - slope.y, -slope.z));
	return offset;
}

// Slope (d/dx, d/dz) of a sum of small sine ripples running in different directions.
vec2 ripples(vec2 p, float t) {
	vec2 g = vec2(0.0);
	const int N = 6;
	for (int i = 0; i < N; i++) {
		float a = float(i) * 2.399;  // golden angle: directions spread round the circle
		vec2 dir = vec2(cos(a), sin(a));
		float k = ripple_scale * (1.0 + float(i) * 0.37);
		float w = 1.0 / (1.0 + float(i) * 0.6);
		g += dir * k * w * cos(dot(p, dir) * k + t * (1.3 + float(i) * 0.21));
	}
	return g / float(N);
}

// How hard the water at `p` churns (0..1) from falling water landing near it, and (in `centre`) the
// nearest landing's centre (XZ).
float churn(vec3 p, out vec2 centre) {
	vec4 spots[8] = vec4[](churn_0, churn_1, churn_2, churn_3, churn_4, churn_5, churn_6, churn_7);
	float c = 0.0;
	centre = p.xz;
	for (int i = 0; i < 8; i++) {
		vec4 s = spots[i];
		if (s.w <= 0.0 || abs(p.y - s.y) > 1.2) {
			continue;
		}
		float k = 1.0 - smoothstep(0.0, s.w, length(p.xz - s.xz));
		if (k > c) {
			c = k;
			centre = s.xz;
		}
	}
	return c;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_flow = COLOR.rb * 2.0 - 1.0;
	v_waves = waves;
	v_speed = 0.0;
	v_rapids = 0.0;
	v_along = 0.0;
	v_side = 0.5;
	if (flow_speed > 0.0) {  // (a river's ribbon: how its water moves, per vertex)
		v_speed = flow_speed * UV2.x;
		v_waves = UV2.y;
		v_rapids = UV.x;
		v_along = UV.y;
		v_side = COLOR.g;
	}
	vec3 n;
	VERTEX += gerstner(v_world.xz, v_waves, n);  // (an offset: a surface is moved, never turned or scaled)
}

void fragment() {
	// the waves' normal, per pixel, bent by the ripples (carried downstream on a river)
	vec3 mesh_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);  // (up, but down a cascade's curtain)
	vec3 wave_n;
	gerstner(v_world.xz, v_waves, wave_n);
	vec2 flow = flow_speed > 0.0 ? normalize(v_flow + vec2(0.0001)) : vec2(0.0);
	vec2 across = vec2(-flow.y, flow.x);
	vec2 rip;
	// a river's streaks: long, faint lanes of slicker water running with the current
	float streak = 0.0;
	if (v_speed > 0.001) {
		float ph0 = fract(water_time / flow_period);
		float ph1 = fract(water_time / flow_period + 0.5);
		float w0 = 1.0 - abs(1.0 - 2.0 * ph0);  // (each phase fades out as it resets)
		vec2 p0 = v_world.xz - flow * v_speed * ph0 * flow_period;
		vec2 p1 = v_world.xz - flow * v_speed * ph1 * flow_period + vec2(3.7, 1.9);
		rip = mix(ripples(p1, water_time), ripples(p0, water_time), w0);
		vec2 q0 = vec2(dot(p0, flow) * 0.35, dot(v_world.xz, across) * 2.2);
		vec2 q1 = vec2(dot(p1, flow) * 0.35, dot(v_world.xz, across) * 2.2 + 11.0);
		float s0 = smoothstep(0.55, 0.85, vnoise(q0)) * 0.6 + smoothstep(0.6, 0.9, vnoise(q0 * 2.3 + 7.0)) * 0.4;
		float s1 = smoothstep(0.55, 0.85, vnoise(q1)) * 0.6 + smoothstep(0.6, 0.9, vnoise(q1 * 2.3 + 7.0)) * 0.4;
		streak = mix(s1, s0, w0) * smoothstep(0.0, 0.6, v_speed / flow_speed);
	} else {
		rip = ripples(v_world.xz, water_time);
	}
	vec2 landing;
	float churned = churn(v_world, landing);
	rip *= ripple_strength * 0.1 * (1.0 + v_rapids * 2.0 + churned * 3.5);
	vec3 n = normalize(vec3(wave_n.x / wave_n.y - rip.x, 1.0, wave_n.z / wave_n.y - rip.y));
	// down a cascade the surface is the curtain's own, roughened by the tumbling water
	n = normalize(mix(n, mesh_n + vec3(rip.x, 0.0, rip.y) * 3.0, smoothstep(0.5, 0.9, v_rapids)));
	// white water: churning foam tumbling down (along the ribbon), broken across it
	float white = 0.0;
	float ragged = 0.5;  // (a curtain's frayed sides)
	if (v_rapids > 0.001) {
		float a = dot(v_world.xz, across);
		float n1 = vnoise(vec2(a * 1.4, v_along * 1.1 - water_time * 2.6));
		float n2 = vnoise(vec2(a * 3.1 + 5.0, v_along * 2.6 - water_time * 3.4));
		float n3 = vnoise(vec2(a * 7.0 - 3.0, v_along * 5.5 - water_time * 4.3));
		// down a curtain, fine streaks of white falling, long and thin, teal showing between
		float fall = smoothstep(0.5, 0.9, v_rapids);
		float streaks = smoothstep(0.5, 0.85, vnoise(vec2(a * 7.5, v_along * 0.6 - water_time * 3.2)) * 0.65
				+ vnoise(vec2(a * 15.0 + 2.0, v_along * 1.1 - water_time * 4.1)) * 0.35);
		float blobs = smoothstep(0.35, 0.8, n1 * 0.5 + n2 * 0.33 + n3 * 0.22);
		white = clamp(v_rapids * (0.12 + mix(0.95, 0.4, fall) * blobs + 0.45 * streaks * fall), 0.0, 1.0);
		ragged = n2;
	}
	// where falling water lands: foam boiling up at the centre, breaking into patches spreading out
	if (churned > 0.001) {
		vec2 off = v_world.xz - landing;
		float r = length(off);
		float ang = atan(off.y, off.x);
		float spread = vnoise(vec2(r * 1.1 - water_time * 1.3, ang * 2.5 + r * 0.2)) * 0.6
				+ vnoise(vec2(r * 2.6 - water_time * 2.0, ang * 5.0 - r * 0.4)) * 0.4;
		float boil = vnoise(v_world.xz * 1.4 + vec2(water_time * 0.7, -water_time * 0.9)) * 0.6
				+ vnoise(v_world.xz * 3.3 - vec2(water_time * 1.1, water_time * 0.5)) * 0.4;
		float fine = smoothstep(0.3, 0.7, vnoise(v_world.xz * 5.0 + vec2(-water_time * 1.6, water_time * 1.2)));
		float c = pow(churned, 1.2);
		white = max(white, clamp(c * 2.2 * (0.35 + 0.65 * boil) * (0.55 + 0.45 * fine)
				+ smoothstep(0.42, 0.72, spread * 0.65 + boil * 0.35) * churned * 0.9 * fine, 0.0, 1.0));
	}
	if (!FRONT_FACING && v_rapids < 0.5) {
		// how near straight up you're looking at this bit of surface (bent a little by the ripples)
		vec3 up_ray = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
		float c = dot(up_ray, n);
		float window = smoothstep(window_cos - 0.04, window_cos + 0.03, c);
		float rim = window * (1.0 - smoothstep(window_cos + 0.03, window_cos + 0.14, c));
		NORMAL = normalize((VIEW_MATRIX * vec4(-n, 0.0)).xyz);
		ALBEDO = vec3(0.0);
		EMISSION = mix(mirror_color, window_tint * (1.0 + rim * 0.8), window) * under_light;
		ALPHA = mix(1.0, 0.35, window);  // (the sky and the trees show through the window)
		ROUGHNESS = 0.3;
		SPECULAR = 0.0;
	} else {
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

		// how much water is in front of whatever is behind this pixel: straight down (foam), and
		// along the view (the colour)
		float raw_depth = texture(depth_tex, SCREEN_UV).r;
		vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_depth, 1.0);
		behind.xyz /= behind.w;
		float behind_y = (INV_VIEW_MATRIX * vec4(behind.xyz, 1.0)).y;
		float surface_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
		float thickness = max(surface_y - behind_y, 0.0);
		float surface_dist = length(VERTEX);
		float path = raw_depth > 0.0 ? max(length(behind.xyz) - surface_dist, 0.0) : 60.0;

		// the view through it, nudged by the ripples, unless that would land on something in front
		vec2 bent = SCREEN_UV + vec2(n.x, n.z) * refraction * clamp(path, 0.0, 1.0);
		float bent_raw = texture(depth_tex, bent).r;
		vec4 bent_at = INV_PROJECTION_MATRIX * vec4(bent * 2.0 - 1.0, bent_raw, 1.0);
		if (bent_raw > 0.0 && length(bent_at.xyz / bent_at.w) < surface_dist) {
			bent = SCREEN_UV;
		} else if (bent_raw > 0.0) {
			path = max(length(bent_at.xyz / bent_at.w) - surface_dist, 0.0);
		}
		// the bed through it: blurred and dulled the further the view goes through the water, then
		// losing its light colour by colour
		vec3 bed = textureLod(screen_tex, bent, clamp(path * bed_blur, 0.0, 3.0)).rgb;
		float luma = dot(bed, vec3(0.3, 0.55, 0.15));
		bed = mix(bed, vec3(luma), clamp(path * bed_dull, 0.0, 0.85));
		vec3 through = bed * exp(-absorb * path);
		vec3 own = mix(shallow_color, deep_color, smoothstep(0.0, deep_at, path));
		vec3 color = own * (1.0 - exp(-scatter * path));
		float k = clamp(thickness / clarity_depth, 0.0, 1.0);

		// shore foam: faint, soft and broken, drifting and lapping in and out (further on the lake,
		// with its bigger waves: the crests' own lift is already in the thickness), and a thin wash
		// line left a little further out by the last lap, fading as it goes back
		float broken = vnoise(v_world.xz * 1.3 + vec2(TIME * 0.12, -TIME * 0.09));
		float lap = 0.5 + 0.5 * sin(water_time * 0.9 + broken * 5.0 + dot(v_world.xz, normalize(wind_direction)) * 0.35);
		float edge = foam_depth * (0.4 + broken) * (0.8 + 0.4 * lap) * (1.0 + 0.25 * waves);
		float foam = (1.0 - smoothstep(edge * 0.2, edge, thickness)) * shore_foam;
		float wash_at = edge * (1.5 + 0.5 * (1.0 - lap));
		float wash = (1.0 - smoothstep(0.0, edge * 0.15, abs(thickness - wash_at))) * (0.2 + 0.25 * lap)
				* smoothstep(0.3, 0.8, waves);  // (only where real waves wash up: the lake)
		foam = max(foam, wash * smoothstep(0.45, 0.6, vnoise(v_world.xz * 5.0 + TIME * 0.05)));
		foam *= smoothstep(0.35, 0.7, vnoise(v_world.xz * 2.4 - TIME * 0.06));
		color = mix(color, foam_color, foam);
		// white water: pale, churning, not see-through
		float rush = max(white, smoothstep(0.3, 1.0, v_rapids) * 0.6);
		color = mix(color, mix(rapids_color, foam_color, white), rush);
		foam = max(foam, white);

		// more of the sky at grazing angles (Fresnel), less of what's under it
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * reflectivity;

		color = mix(color, color * 1.3 + vec3(0.03), streak * 0.45);  // (a river's slick lanes)
		ALBEDO = color;
		EMISSION = through * (1.0 - fresnel) * (1.0 - max(foam, rush)) + foam_color * white * 0.3 * under_light;  // (foam stays white in shade, by day)
		ALPHA = smoothstep(0.0, shore_fade, thickness);  // (fading in from the shore)
		// a curtain is there however thin the water behind it, frayed at its sides
		float fray = smoothstep(0.0, 0.3, v_side + (ragged - 0.5) * 0.2) * smoothstep(1.0, 0.7, v_side - (ragged - 0.5) * 0.2);
		ALPHA = mix(ALPHA, fray, smoothstep(0.5, 0.9, v_rapids));
		ROUGHNESS = mix(0.06, 0.6, foam);  // a crisp mirror for the sky, sharp sun glints off the ripples
		SPECULAR = 0.5;
		if (debug_thickness) {
			ALBEDO = vec3(0.0);
			EMISSION = vec3(k);  // unlit, so it reads true (note: screenshots are sRGB-encoded)
			ALPHA = 1.0;
		}
	}
}
