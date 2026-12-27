class_name WashingLine
extends MeshInstance3D
## Washing strung over a lane between two houses (plans/old-town.md, phase 8): a cord, and sheets,
## shirts and towels pegged along it, stirring in the wind. Built in code, one mesh.

const SAG := 0.035
const WHITES: Array[Color] = [Color("d9d3c4"), Color("cfc8b8"), Color("dcd7cc")]
const COLORS: Array[Color] = [Color("8fa3b3"), Color("b98a86"), Color("c3a970"), Color("90a083"), Color("a9654f")]
## Outlines, hung from the cord (x along it, y down), metres.
const SHIRT: Array[Vector2] = [Vector2(-0.24, 0), Vector2(0.24, 0), Vector2(0.44, 0.34), Vector2(0.32, 0.42), Vector2(0.21, 0.26), Vector2(0.23, 0.74), Vector2(-0.23, 0.74), Vector2(-0.21, 0.26), Vector2(-0.32, 0.42), Vector2(-0.44, 0.34)]

static var _shader: Shader

var from := Vector3.ZERO
var to := Vector3.ZERO


func _ready() -> void:
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, from)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(from.snapped(Vector3.ONE * 0.1)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var span := from.distance_to(to)
	for i in 14:
		var a := _at(i / 14.0)
		var b := _at((i + 1) / 14.0)
		var up := Vector3.UP * 0.008
		_piece(st, [a - up, b - up, b + up, a + up], Color("6b5a44"), [0.0, 0.0, 0.0, 0.0])
	var s := 0.9
	while s < span - 1.3:
		var kind := rng.randf()
		var w := 0.9 if kind < 0.6 else rng.randf_range(1.0, 1.5) if kind < 0.8 else rng.randf_range(0.42, 0.6)
		if s + w > span - 0.7:
			break
		if kind < 0.6:
			var c: Color = COLORS[rng.randi() % COLORS.size()] if rng.randf() < 0.55 else WHITES[rng.randi() % WHITES.size()]
			_hang(st, SHIRT, s + w / 2.0, span, c)
		else:
			var drop := rng.randf_range(0.95, 1.25) if kind < 0.8 else rng.randf_range(0.5, 0.75)
			_sheet(st, s, w, drop, span, WHITES[rng.randi() % WHITES.size()] if kind < 0.9 else COLORS[rng.randi() % COLORS.size()])
		s += w + rng.randf_range(0.08, 0.45)
	st.generate_normals()
	mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = _cloth()
	material_override = mat
	visibility_range_end = 120.0


## The cord a share `t` along, sagging, from this node.
func _at(t: float) -> Vector3:
	return (to - from) * t + Vector3.DOWN * 4.0 * t * (1.0 - t) * SAG * from.distance_to(to)


func _hang(st: SurfaceTool, outline: Array[Vector2], s: float, span: float, c: Color) -> void:
	var pts := PackedVector2Array(outline)
	var tris := Geometry2D.triangulate_polygon(pts)
	for i in tris:
		var q := pts[i]
		st.set_color(c)
		st.set_uv(Vector2(s, q.y))
		st.add_vertex(_at((s + q.x) / span) + Vector3.DOWN * q.y)


func _sheet(st: SurfaceTool, s: float, w: float, drop: float, span: float, c: Color) -> void:
	for i in 4:
		for j in 3:
			var p := []
			for e: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				p.append(_at((s + w * e.x / 4.0) / span) + Vector3.DOWN * drop * e.y / 3.0)
			_piece(st, p, c, [drop * j / 3.0, drop * j / 3.0, drop * (j + 1) / 3.0, drop * (j + 1) / 3.0])


func _piece(st: SurfaceTool, q: Array, c: Color, down: Array) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(c)
		st.set_uv(Vector2(0.0, down[i]))
		st.add_vertex(q[i])


static func _cloth() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled;
varying vec3 at;
void vertex() {
	at = VERTEX;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float loose = UV.y * UV.y;
	float gust = 0.55 + 0.45 * sin(TIME * 0.37 + w.x * 0.05);
	VERTEX.x += (sin(TIME * 1.7 + w.x * 1.9 + w.z * 1.3) * 0.10 + 0.05) * loose * gust;
	VERTEX.z += (cos(TIME * 1.4 + w.z * 2.1 + w.x * 1.1) * 0.10 + 0.05) * loose * gust;
}
void fragment() {
	float fold = 0.5 + 0.5 * sin((at.x + at.z) * 19.0 + at.y * 2.0);
	ALBEDO = COLOR.rgb * COLOR.rgb * mix(0.80, 1.0, fold);
	ROUGHNESS = 0.92;
	BACKLIGHT = COLOR.rgb * COLOR.rgb * 0.35;
}
"""
	return _shader
