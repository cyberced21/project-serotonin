extends Node
## Flecks down the river (plans/motion.md, phase 7): foam and now and then a leaf riding the
## current of the rivers near you, so you see which way and how fast each flows. Near you only:
## a few dozen flecks, each walking down its river's line (LayoutWater.rivers: source to mouth,
## points about a metre apart) at the current's pace, wobbling a little across it and turning
## slowly; past you or too far off, one starts again upstream of you. Drawn as two MultiMeshes.
##
## Looks for the pick page (`-- --flecks=a|b|c`): a, sparse foam; b, foam and the odd leaf;
## c, more foam, in little clumps.

## Rivers within this far of you (m) carry flecks; a fleck farther than FAR is started again.
const REACH := 30.0
const FAR := 36.0
## The current (m/s) [min, max], and how far across from the middle a fleck may ride (of the half width).
const SPEED := Vector2(0.55, 0.95)
const ACROSS := 0.7
## How far upstream of you a fleck may start (points, about a metre each).
const UPSTREAM := 28
## By look: [foam flecks, leaves, foam in clumps of this many].
const LOOKS := {"a": [24, 0, 1], "b": [22, 6, 1], "c": [45, 0, 3]}

var foam: MultiMeshInstance3D
var leaves: MultiMeshInstance3D
## Each fleck: [river index, position along it (points), across (m), speed (points/s), turn, spin].
var _flecks: Array = []
var _rivers: Array[Dictionary] = []
var _near: Array = []  # [river index, the point nearest you]
var _look_in := 0.0
var _rng := RandomNumberGenerator.new()
var active := 0  # flecks on the water now (tests)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.seed = 2207
	var spec: Array = LOOKS[look()]
	foam = _make(int(spec[0]), _foam_mesh(), Color(0.96, 0.97, 0.95))
	foam.name = "Foam"
	add_child(foam)
	leaves = _make(int(spec[1]), Airborne._leaf_mesh(0.12), Color(0.78, 0.66, 0.26))
	leaves.name = "RiverLeaves"
	add_child(leaves)
	for i in int(spec[0]) + int(spec[1]):
		_flecks.append([-1, 0.0, 0.0, 0.0, 0.0, 0.0])


static func look() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--flecks=") and a.get_slice("=", 1) in ["a", "b", "c"]:
			return a.get_slice("=", 1)
	return "a"


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		foam.visible = false
		leaves.visible = false
		_rivers.clear()
		return
	if _rivers.is_empty():
		_rivers = LayoutWater.rivers()
	var at := player.global_position
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.5
		_find_near(at)
	foam.visible = not _near.is_empty()
	leaves.visible = foam.visible
	if _near.is_empty():
		active = 0
		return
	var n_foam: int = foam.multimesh.instance_count
	var clump: int = LOOKS[look()][2]
	active = 0
	for i in _flecks.size():
		var f: Array = _flecks[i]
		if f[0] < 0 or not _ride(f, delta, at):
			_start(f, i, clump)
		var mm := foam.multimesh if i < n_foam else leaves.multimesh
		var k := i if i < n_foam else i - n_foam
		var r: Dictionary = _rivers[f[0]]
		var pts: PackedVector2Array = r["pts"]
		var lv: PackedFloat32Array = r["levels_pts"]
		var j := clampi(int(f[1]), 0, pts.size() - 2)
		var t: float = clampf(f[1] - j, 0.0, 1.0)
		var p := pts[j].lerp(pts[j + 1], t)
		var along := (pts[j + 1] - pts[j]).normalized()
		var side := Vector2(-along.y, along.x)
		var wobble: float = sin(f[1] * 0.9 + i) * 0.15
		var q := p + side * (float(f[2]) + wobble)
		var y := lerpf(lv[j], lv[j + 1], t) + 0.025
		f[4] = float(f[4]) + float(f[5]) * delta
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, float(f[4])), Vector3(q.x, y, q.y)))
		active += 1


## Moves fleck `f` downstream; false once it's past the end, over a drop or too far from you.
func _ride(f: Array, delta: float, at: Vector3) -> bool:
	var r: Dictionary = _rivers[f[0]]
	var pts: PackedVector2Array = r["pts"]
	var before := int(f[1])
	f[1] = float(f[1]) + float(f[3]) * delta
	if f[1] >= pts.size() - 1.0:
		return false
	for d in (r.get("drops", PackedInt32Array()) as PackedInt32Array):
		if before < d and int(f[1]) >= d:
			return false  # (over the edge: it's lost in the churn below)
	var p := pts[int(f[1])]
	return Vector2(p.x - at.x, p.y - at.z).length() < FAR


## Starts fleck `f` again on one of the rivers near you, a little upstream of you (a clump's
## flecks start together).
func _start(f: Array, i: int, clump: int) -> void:
	var near: Array = _near[_rng.randi() % _near.size()]
	var r: Dictionary = _rivers[near[0]]
	var pts: PackedVector2Array = r["pts"]
	var lead := i - (i % clump)
	if clump > 1 and lead != i and _flecks[lead][0] == near[0]:
		var l: Array = _flecks[lead]
		f[0] = l[0]
		f[1] = float(l[1]) - _rng.randf_range(0.2, 0.8)
		f[2] = float(l[2]) + _rng.randf_range(-0.25, 0.25)
		f[3] = l[3]
	else:
		f[0] = near[0]
		f[1] = clampf(float(near[1]) + _rng.randf_range(-UPSTREAM, UPSTREAM * 0.3), 0.0, pts.size() - 2.0)
		f[2] = _rng.randf_range(-ACROSS, ACROSS) * float(r.get("half", 1.5))
		f[3] = _rng.randf_range(SPEED.x, SPEED.y)
	f[4] = _rng.randf() * TAU
	f[5] = _rng.randf_range(-0.6, 0.6)


## The rivers near `at`: each with the point of it nearest you.
func _find_near(at: Vector3) -> void:
	_near.clear()
	for ri in _rivers.size():
		var pts: PackedVector2Array = _rivers[ri].get("pts", PackedVector2Array())
		var lv: PackedFloat32Array = _rivers[ri].get("levels_pts", PackedFloat32Array())
		if pts.size() < 2 or lv.size() != pts.size():
			continue
		var best := INF
		var bi := 0
		for k in range(0, pts.size(), 2):
			var d := Vector2(pts[k].x - at.x, pts[k].y - at.z).length()
			if d < best:
				best = d
				bi = k
		if best < REACH:
			_near.append([ri, bi])
	if _near.is_empty():
		for f: Array in _flecks:
			f[0] = -1


func _make(count: int, mesh: Mesh, colour: Color) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for k in count:
		mm.set_instance_transform(k, Transform3D(Basis(), Vector3(0, -1000, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = _material(colour)
	mi.custom_aabb = AABB(Vector3(-4000, -100, -4000), Vector3(8000, 400, 8000))
	mi.visible = false
	return mi


## A fleck of foam: a small flat irregular disc.
static func _foam_mesh() -> ArrayMesh:
	var v := PackedVector3Array([Vector3.ZERO])
	var idx := PackedInt32Array()
	var n := 7
	for k in n:
		var a := TAU * k / n
		var r := 0.07 * (0.7 + 0.3 * sin(k * 2.3))
		v.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	for k in n:
		idx.append_array(PackedInt32Array([0, 1 + k, 1 + (k + 1) % n]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	var normals := PackedVector3Array()
	for k in v.size():
		normals.append(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _material(colour: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat
