shader_type spatial;
render_mode cull_disabled;

// The old town's flowers, ivy and weeds: cards cut from art/oldtown/plants.png, lit as the round
// clump they stand in for (the mesh's normals point out from its middle), the same from both sides.

uniform sampler2D plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 c = texture(plants, UV);
	ALBEDO = c.rgb * COLOR.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.10, 0.13, 0.05);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;  // (the engine turns a far side's normal round: turn it back)
	}
}
