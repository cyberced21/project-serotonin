shader_type spatial;
render_mode cull_disabled;  // (the river's are open cups: you see down into them)
// The festival's lanterns (LanternString, RiverLanterns): the paper's vertex colour is how much light
// comes through it (its ribs and folds are darker), kept under the glare so they still show when lit.
uniform float paper = 1.0;
uniform float swing = 1.0;
uniform vec3 flame : source_color = vec3(1.0, 0.62, 0.30);
uniform vec3 edge : source_color = vec3(0.93, 0.30, 0.09);  // the paper seen slantwise, lit
uniform vec3 day : source_color = vec3(0.80, 0.70, 0.56);  // the unlit paper
uniform float strength = 1.5;
instance uniform float lit = 0.0;
instance uniform float many = 1.0;  // how many on the string: they light one after another, the last first
varying flat float on;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float t = TIME * 1.3 + at.x * 1.7 + at.z * 2.3;
	vec2 lean = vec2(sin(t), cos(t * 0.8 + 1.0)) * 0.05 * swing * -VERTEX.y;
	VERTEX.xz += lean * mat2(vec2(MODEL_MATRIX[0].x, MODEL_MATRIX[2].x), vec2(MODEL_MATRIX[0].z, MODEL_MATRIX[2].z));
	on = many > 1.5 ? clamp(lit * (many + 1.0) - (many - 1.0 - float(INSTANCE_ID)), 0.0, 1.0) : lit;
	on *= 0.94 + 0.06 * sin(TIME * 7.0 + at.x * 5.1 + at.z * 3.7);  // (a candle, not a bulb)
}

void fragment() {
	float shade = COLOR.g / 0.74;  // (1 where the paper's brightest)
	ALBEDO = mix(COLOR.rgb, day * mix(1.0, shade, 0.5), paper);
	ROUGHNESS = mix(0.6, 0.9, paper);
	SPECULAR = 0.3;
	BACKLIGHT = day * 0.12 * paper;
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float through = pow(shade, 1.3);  // (the ribs stay dark against it)
	facing = FRONT_FACING ? facing : 1.0;
	EMISSION = through * mix(edge * 0.45, flame, smoothstep(0.05, 0.95, facing)) * paper * on * strength;
}
