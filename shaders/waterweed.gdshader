shader_type spatial;
render_mode cull_disabled, specular_disabled;

// The lake bed's plants (LakeWeeds, plans/world-flow.md): cut out of art/textures/waterweed.png,
// swaying the way things do under water: slowly, the whole length of them, a swell rolling through
// the stand. Only the water over them moves them, so there's no gust.

uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float strength = 0.09;
uniform float speed = 0.55;
uniform float backlight = 0.35;
uniform float lift = 1.5;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float own = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float h = max(VERTEX.y, 0.0);
	float lean = h * sqrt(h) * strength;
	float t = TIME * speed + dot(origin.xz, vec2(0.35, 0.22)) + own * 1.2 - h * 0.7;
	VERTEX.x += (sin(t) + 0.3 * sin(t * 2.3 + own * 6.0)) * lean;
	VERTEX.z += sin(t * 0.8 + 1.7) * lean * 0.6;
	COLOR.rgb = vec3(0.82 + 0.3 * own) * mix(0.6, 1.0, clamp(h * 1.6, 0.0, 1.0));  // (darker down in the stand)
}

void fragment() {
	vec4 c = texture(leaves, UV);
	ALBEDO = c.rgb * COLOR.rgb * lift;
	// (light comes down through the water from all over: lit mostly from above, no black sides)
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.75));
	ALPHA = clamp(c.a * (1.0 + clamp(length(VERTEX) / 18.0, 0.0, 1.0)), 0.0, 1.0);  // (mipmaps thin the leaves far off)
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
	BACKLIGHT = c.rgb * backlight;
}
