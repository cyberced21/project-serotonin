shader_type spatial;
render_mode cull_disabled;
// The crowd's clothes (scripts/townsperson.gd, tools/blender/people_kit.py): a few bodies whose cloth is
// baked pale, coloured per person. The mesh's vertex colour says which: red the main garment, green the second.

uniform sampler2D cloth : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D folds : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 first : source_color = vec3(0.6);
uniform vec3 second : source_color = vec3(0.7);

const float PALE = 0.52;  // how light the pale cloth was baked (linear)

void fragment() {
	vec3 c = texture(cloth, UV).rgb;
	c *= mix(vec3(1.0), first / PALE, COLOR.r) * mix(vec3(1.0), second / PALE, COLOR.g);
	ALBEDO = min(c, vec3(0.9));
	NORMAL_MAP = texture(folds, UV).rgb;
	ROUGHNESS = 0.84;
}
