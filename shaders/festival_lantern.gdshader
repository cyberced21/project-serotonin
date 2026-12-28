shader_type spatial;
// The festival's lanterns (LanternString): the paper's vertex colour is how much light comes through it.
uniform float paper = 1.0;
uniform float swing = 1.0;
uniform vec3 flame : source_color = vec3(1.0, 0.74, 0.44);
uniform vec3 day : source_color = vec3(0.80, 0.70, 0.56);  // the unlit paper
instance uniform float lit = 0.0;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float t = TIME * 1.3 + at.x * 1.7 + at.z * 2.3;
	vec2 lean = vec2(sin(t), cos(t * 0.8 + 1.0)) * 0.05 * swing * -VERTEX.y;
	VERTEX.xz += lean * mat2(vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[2].x), vec2(MODEL_MATRIX[0].z, MODEL_MATRIX[2].z));
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(1.0), day, paper);
	ROUGHNESS = mix(0.6, 0.9, paper);
	SPECULAR = 0.3;
	BACKLIGHT = COLOR.rgb * day * 0.12 * paper;
	EMISSION = COLOR.rgb * flame * paper * lit * 2.6;
}
