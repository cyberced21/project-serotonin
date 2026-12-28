class_name LanternString
extends Node3D
## A string of the festival's lanterns sagging between two points (world), a lantern every GAP metres,
## each swinging a little on its hook. `lit` (0 to 1) is how brightly they glow: dark by day and until
## the night of it (plans/ending.md). The look is LOOK's model (tools/blender/fest_lanterns.py), picked on a page.

const LOOK := "a"
const GAP := 1.35
const SAG := 0.065
## No lantern this near either end (m): strings meet there.
const CLEAR := 0.9

var from := Vector3.ZERO
var to := Vector3.ZERO
var lit := 0.0:
	set(v):
		lit = v
		if _lamps:
			_lamps.set_instance_shader_parameter(&"lit", v)
var _lamps: MultiMeshInstance3D


func _ready() -> void:
	add_to_group("lantern_string")
	var span := from.distance_to(to)
	var n := maxi(2, roundi((span - CLEAR * 2.0) / GAP))
	var end := CLEAR / span
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = lantern_mesh("hung")
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(from)
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at(lerpf(end, 1.0 - end, (i + 0.5) / n)) - global_position))
	_lamps = MultiMeshInstance3D.new()
	_lamps.multimesh = mm
	_lamps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lamps)
	_lamps.set_instance_shader_parameter(&"lit", lit)
	var cord := ImmediateMesh.new()
	var side := (to - from).cross(Vector3.UP).normalized() * 0.007
	var up := Vector3.UP * 0.007
	cord.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n * 3:
		var a := at(float(i) / (n * 3)) - global_position
		var b := at(float(i + 1) / (n * 3)) - global_position
		for w: Vector3 in [side, up]:  # (two crossed ribbons: seen from any side)
			for v: Vector3 in [a - w, b - w, b + w, a - w, b + w, a + w]:
				cord.surface_set_normal(Vector3.UP)
				cord.surface_add_vertex(v)
	cord.surface_end()
	var m := MeshInstance3D.new()
	m.mesh = cord
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("4a3826")
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	add_child(m)


## The cord's point a share `t` of the way along.
func at(t: float) -> Vector3:
	return from.lerp(to, t) + Vector3.DOWN * (4.0 * t * (1.0 - t)) * SAG * from.distance_to(to)


func count() -> int:
	return _lamps.multimesh.instance_count


static var _meshes: Dictionary[String, Mesh] = {}


## The picked look's lantern, `kind` "hung" (from its hook) or "river" (on the waterline).
static func lantern_mesh(kind: String) -> Mesh:
	if not _meshes.has(kind):
		var scene := (load("res://models/festival/%s_%s.glb" % [kind, LOOK]) as PackedScene).instantiate()
		var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate() as Mesh
		scene.free()
		for i in mesh.get_surface_count():
			var own := mesh.surface_get_material(i)
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://shaders/festival_lantern.gdshader")
			mat.set_shader_parameter(&"paper", 1.0 if own and own.resource_name.begins_with("Paper") else 0.0)
			mat.set_shader_parameter(&"swing", 1.0 if kind == "hung" else 0.0)
			mesh.surface_set_material(i, mat)
		_meshes[kind] = mesh
	return _meshes[kind]
