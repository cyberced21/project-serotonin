shader_type spatial;
// Falling water (plans/frostveil.md): painterly and soft. A curved sheet (Falls builds it: UV.x
// across, UV.y down from the lip) with streaks scrolling down it at two speeds, white and foamy at
// the lip and the base, see-through blue-green between (what's behind shows a little), its sides
// frayed. Lit, so it takes the day's light; a touch of glow in the foam so it reads at dusk.
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

// (the same pale water as a cascade's white water: shaders/water.gdshader rapids_color)
uniform vec3 water_color : source_color = vec3(0.55, 0.76, 0.76);
uniform vec3 foam_color : source_color = vec3(0.94, 0.97, 1.0);
uniform sampler2D streaks : repeat_enable, filter_linear_mipmap;
// How fast it falls (UV per second at the bottom; it speeds up as it falls).
uniform float speed = 0.55;
// How many streaks across.
uniform float across = 3.0;
// See-through-ness of the clear water between the streaks.
uniform float clear_alpha = 0.42;
global uniform float water_time;

void fragment() {
	float t = water_time;
	float fall = UV.y * UV.y * 0.6 + UV.y * 0.4;  // (accelerating: the streaks stretch as they fall)
	float s1 = texture(streaks, vec2(UV.x * across, fall * 1.1 - t * speed)).r;
	float s2 = texture(streaks, vec2(UV.x * across * 2.3 + 0.37, fall * 2.4 - t * speed * 1.7)).r;
	// (and fine threads, like a cascade's: shaders/water.gdshader)
	float s3 = texture(streaks, vec2(UV.x * across * 6.0 + 0.71, fall * 3.5 - t * speed * 2.3)).r;
	float streak = smoothstep(0.42, 0.78, s1 * 0.55 + s2 * 0.4 + s3 * 0.22);
	float lip = 1.0 - smoothstep(0.0, 0.14, UV.y);
	float base = smoothstep(0.72, 1.0, UV.y);
	float sides = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float fray = texture(streaks, vec2(UV.x * 5.0, fall * 0.8 - t * speed * 0.9)).r;
	float foam = clamp(streak * 0.85 + lip * 0.9 + base * 0.8, 0.0, 1.0);
	ALBEDO = mix(water_color, foam_color, foam);
	ALPHA = clamp((clear_alpha + foam * 0.62) * smoothstep(0.1, 0.5, sides + fray * 0.35 - 0.15), 0.0, 0.94);
	ROUGHNESS = mix(0.12, 0.6, foam);
	SPECULAR = 0.6;
	EMISSION = foam_color * foam * 0.05;
}
