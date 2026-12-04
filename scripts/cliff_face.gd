class_name CliffFace
extends Node3D
## A cliff's rock face (plans/frostveil.md). The terrain generator cuts the land inside the cliff's
## outline down to its floor (a near-sheer wall where the land was higher: the heightmap's rough
## shape); this dresses that wall with granite (models/frostveil/, Poly Haven's Namaqualand scans,
## greyed: tools/blender/frostveil_rocks.py). Walking each edge of the outline, wherever the wall is
## taller than MIN_WALL it stands pieces along it, side by side and overlapping, in rows stacked up
## to the top, each pushed back so its face sits at the wall's foot; boulders lie at the foot.
## `gaps` (x, z, radius) are left open: a cave's mouth. The same `seed`, the same face every time.
## The cut land is the wall; the pieces and boulders, standing proud of it, are solid too (a
## convex hull each, so you don't walk into the rock).

## [scene, size (m: along the wall, up, deep)] as tools/blender/frostveil_rocks.py printed them.
## (cliff_b.glb and boulder_a.glb are left out: decimating them broke them into dozens of loose
## shards, which hung off the wall as fins and splinters.)
const PIECES := [
	["res://models/frostveil/cliff_a.glb", Vector3(8.28, 4.96, 4.39)],
]
const BOULDERS := ["res://models/frostveil/boulder_b.glb", "res://models/frostveil/boulders.glb"]
## Loose bits of a scan smaller than this share of its faces are dropped (_whole).
const SPECK := 0.02
## Walls lower than this (m) get no rock: the land's own slope is enough.
const MIN_WALL := 1.6
## How far out from the edge (m) the top of the wall is read.
const TOP_OUT := 2.5
## How wide each piece stands along the wall (m), at least and at most.
const PIECE_WIDTH := Vector2(6.0, 10.0)
## Each row is at most this tall (m): a taller wall gets rows stacked.
const ROW_HEIGHT := 6.5
## The pieces stand this far proud of the top (m): a rough lip.
const LIP := 0.7
## A wall at least this tall (m) is guarded along its top: a boulder every GUARD_STEP m, GUARD_OUT m back.
const GUARD_WALL := 4.0
const GUARD_STEP := 2.2
const GUARD_OUT := 1.9

@export var points := PackedVector2Array()
@export var floor_height := 0.0
@export var seed := 0
## Left open: (x, z, radius).
@export var gaps := PackedVector3Array()
## Along the top of a wall taller than GUARD_WALL a row of low boulders (with collision) keeps you
## from walking off by accident, except at these (x, z, radius): a spot to jump from into deep water.
@export var jumps := PackedVector3Array()

static var _meshes := {}
static var _hulls := {}  # mesh path -> its convex hull's points


func _ready() -> void:
	add_to_group("cliff_face")
	_build.call_deferred()


## How many pieces it stood (for the tests).
var pieces := 0


func _build() -> void:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	if terrain == null or terrain.data == null or points.size() < 3:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for e in points.size():
		var a := points[e]
		var b := points[(e + 1) % points.size()]
		var length := a.distance_to(b)
		if length < 0.5:
			continue
		var along := (b - a) / length
		var out := Vector2(along.y, -along.x)
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.3, points):
			out = -out
		var t := 0.0
		while t < length:
			var width := rng.randf_range(PIECE_WIDTH.x, PIECE_WIDTH.y)
			var at := a + along * minf(t + width * 0.5, length)
			var top := _height(terrain, at + out * TOP_OUT)
			var wall := top - floor_height
			if wall >= MIN_WALL and not _in_gap(at, width * 0.5):
				_stand(at, along, out, wall, width, rng)
				if rng.randf() < 0.6:
					_boulder(terrain, at - out * rng.randf_range(1.0, 3.0) + along * rng.randf_range(-2.0, 2.0), rng)
			t += width * 0.8
		var g := GUARD_STEP * 0.5
		while g < length:
			var at := a + along * g
			var q := at + out * GUARD_OUT
			if _height(terrain, at + out * TOP_OUT) - floor_height >= GUARD_WALL and not _in_gap(at, 0.8) and not _in(jumps, q, 0.6):
				_guard(terrain, q, rng)
			g += GUARD_STEP * rng.randf_range(0.8, 1.15)


## One column of pieces at `at` on the wall: rows from the floor to just over the top.
func _stand(at: Vector2, along: Vector2, out: Vector2, wall: float, width: float, rng: RandomNumberGenerator) -> void:
	var rows := ceili((wall + LIP) / ROW_HEIGHT)
	var row_h := (wall + LIP + 0.4) / rows
	for r in rows:
		var piece: Array = PIECES[rng.randi() % PIECES.size()]
		var size: Vector3 = piece[1]
		# (the top row shallower: its open back, standing proud of the land behind the rim, showed)
		var deep := rng.randf_range(0.55, 0.8) if r < rows - 1 else rng.randf_range(0.3, 0.4)
		var scale := Vector3(width / size.x, row_h * 1.15 / size.y, deep)
		var flip := 1.0 if rng.randf() < 0.5 else -1.0  # (scanned all round: either face will do)
		var x := Vector3(along.x, 0.0, along.y) * flip
		var z := Vector3(out.x, 0.0, out.y) * flip
		var basis := Basis(x * scale.x, Vector3.UP * scale.y, z * scale.z).rotated(Vector3.UP, rng.randf_range(-0.12, 0.12))
		# pushed back into the wall so its face sits at the foot, a little further for each row up
		var back := size.z * scale.z * 0.5 - 0.3 + r * 0.6
		var p := at + out * (back + rng.randf_range(-0.3, 0.3)) + along * rng.randf_range(-0.8, 0.8)
		var y := floor_height - 0.4 + r * row_h
		var xform := Transform3D(basis, Vector3(p.x, y, p.y))
		if _add(piece[0], xform):
			_solid(piece[0], xform)
		pieces += 1


func _boulder(terrain: Terrain3D, at: Vector2, rng: RandomNumberGenerator) -> void:
	if _in_gap(at, 1.5):
		return
	# only on the floor: by an inside corner "in front of" one wall is up the next one, and the
	# boulder hung half out of its face
	if _height(terrain, at) > floor_height + 0.6 or not Geometry2D.is_point_in_polygon(at, points):
		return
	var s := rng.randf_range(0.6, 1.4)
	var basis := Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * s)
	var path: String = BOULDERS[rng.randi() % BOULDERS.size()]
	var xform := Transform3D(basis, Vector3(at.x, _height(terrain, at) - 0.25 * s, at.y))
	if _add(path, xform):
		_solid(path, xform)


## A low boulder on top of the wall, solid: the guard.
func _guard(terrain: Terrain3D, at: Vector2, rng: RandomNumberGenerator) -> void:
	var path: String = BOULDERS[rng.randi() % 2]
	var s := rng.randf_range(0.6, 0.9)
	var yaw := rng.randf() * TAU
	var xform := Transform3D(Basis.from_euler(Vector3(0, yaw, 0)).scaled(Vector3.ONE * s), Vector3(at.x, _height(terrain, at) - 0.15, at.y))
	var m := _add(path, xform)
	if m == null:
		return
	var body := StaticBody3D.new()
	body.name = "Guard"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var aabb := m.mesh.get_aabb()
	box.size = aabb.size * s * Vector3(0.85, 1.0, 0.85)
	shape.shape = box
	shape.position = Vector3(0, box.size.y * 0.5, 0)
	body.add_child(shape)
	body.transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), xform.origin + Basis.from_euler(Vector3(0, yaw, 0)) * (aabb.get_center() * s * Vector3(1, 0, 1)))
	add_child(body)
	guards += 1


## How many guard boulders it set (for the tests).
var guards := 0


func _add(path: String, xform: Transform3D) -> MeshInstance3D:
	var mesh := _mesh(path)
	if mesh == null:
		return null
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.transform = xform
	add_child(m)
	return m


## A body round a piece: its mesh's convex hull, put where the piece stands (scale and all: a
## physics body mustn't be scaled, so the points are).
func _solid(path: String, xform: Transform3D) -> void:
	if not _hulls.has(path):
		var hull := _mesh(path).create_convex_shape(true, true) as ConvexPolygonShape3D
		_hulls[path] = hull.points if hull else PackedVector3Array()
	var pts: PackedVector3Array = _hulls[path]
	if pts.is_empty():
		return
	var placed := PackedVector3Array()
	placed.resize(pts.size())
	for i in pts.size():
		placed[i] = xform * pts[i]
	var shape := ConvexPolygonShape3D.new()
	shape.points = placed
	var body := StaticBody3D.new()
	body.name = "Rock"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _in_gap(at: Vector2, reach: float) -> bool:
	return _in(gaps, at, reach)


static func _in(spots: PackedVector3Array, at: Vector2, reach: float) -> bool:
	for g in spots:
		if at.distance_to(Vector2(g.x, g.y)) < g.z + reach:
			return true
	return false


static func _height(terrain: Terrain3D, at: Vector2) -> float:
	var h: float = terrain.data.get_height(Vector3(at.x, 0.0, at.y))
	return 0.0 if is_nan(h) else h


## The first mesh in a piece's scene, loaded once.
static func _mesh(path: String) -> Mesh:
	if not _meshes.has(path):
		var mesh: Mesh = null
		if ResourceLoader.exists(path):
			var inst := (load(path) as PackedScene).instantiate()
			var found := inst.find_children("*", "MeshInstance3D", true, false)
			if not found.is_empty():
				mesh = _whole((found[0] as MeshInstance3D).mesh)
				# the scans are open behind: drawn two-sided, their insides showed black over the
				# top of the cliff. One-sided, you see past the open back to the land it's sunk in.
				for s in mesh.get_surface_count():
					var mat := mesh.surface_get_material(s) as BaseMaterial3D
					if mat:
						mat = mat.duplicate()
						mat.cull_mode = BaseMaterial3D.CULL_BACK
						mesh.surface_set_material(s, mat)
			inst.free()
		_meshes[path] = mesh
	return _meshes[path]


## `mesh` without its specks: the triangles in pieces (joined at shared corners) smaller than SPECK
## of the whole, which floated loose off the rock.
static func _whole(mesh: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		# corners welded by position (a seam in the UVs splits a vertex but not the rock)
		var weld := {}
		var parent := PackedInt32Array()
		var corner := PackedInt32Array()
		corner.resize(v.size())
		for i in v.size():
			var key := Vector3i((v[i] * 1000.0).round())
			if not weld.has(key):
				weld[key] = parent.size()
				parent.append(parent.size())
			corner[i] = weld[key]
		var root := func(x: int) -> int:
			while parent[x] != x:
				parent[x] = parent[parent[x]]
				x = parent[x]
			return x
		var tris := idx.size() / 3
		for t in tris:
			var a: int = root.call(corner[idx[t * 3]])
			for k in [1, 2]:
				var b: int = root.call(corner[idx[t * 3 + k]])
				if a != b:
					parent[b] = a
		var size := {}
		for t in tris:
			var r: int = root.call(corner[idx[t * 3]])
			size[r] = int(size.get(r, 0)) + 1
		var kept := PackedInt32Array()
		for t in tris:
			if size[root.call(corner[idx[t * 3]])] >= tris * SPECK:
				kept.append_array(idx.slice(t * 3, t * 3 + 3))
		arr[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(surface, mesh.surface_get_material(surface))
	return out
