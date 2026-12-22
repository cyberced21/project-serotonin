shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Photo-scanned plants drawn with MultiMesh (plans/world-refine.md: the Poly Haven ferns, nettles,
// dandelions, celandine, grasses, shrubs and moss, models/plants/, scattered by SceneryScatter).
// Their own photo colour, cut out where it's see-through; they sway like sway_instanced.gdshader:
// the lean grows with height over the plant's base, each plant's phase from where it stands.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float strength = 0.25;
uniform float speed = 1.3;
// A little light comes through the leaves.
uniform float backlight = 0.25;
// Some of the photos are far darker than the grass they stand in: brought up to it.
uniform float lift = 1.0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float phase = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.2831;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + origin.x * 0.04 + origin.z * 0.03);
	float h = max(VERTEX.y, 0.0);
	float lean = h * h * strength * gust * 4.0;
	float t = TIME * speed + phase;
	VERTEX.x += sin(t) * lean;
	VERTEX.z += sin(t * 0.8 + 1.7) * lean * 0.6;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = min(c.rgb * lift, vec3(0.6));
	// (lit mostly from above, like the grass: a leaf edge-on to the sun mustn't go black)
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.65));
	// (the photos' background is plain black, and most of them came without their see-through mask)
	ALPHA = c.a * smoothstep(0.002, 0.012, max(c.r, max(c.g, c.b)));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.9;
	BACKLIGHT = c.rgb * lift * backlight;
}
