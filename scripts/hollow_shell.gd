class_name HollowShell
extends RefCounted
## The Veiled Hollow's rock (plans/frostveil.md): the cave's walls, floors and ceilings as one
## lumpy shell, built from its layout entry (VeiledHollow's spec). The cave's air is described as
## a field of distances (negative in the air, positive in the rock): its rooms (round, with a
## domed ceiling), the tunnels between them, the pockets off them and the alcoves its ore seams sit
## in, roughed up with noise (but smooth round a panel, so it sits flush). Surface nets turn the
## field into a mesh: one vertex per cell the surface passes through, a quad across each grid edge
## it cuts. The bake builds it once and saves it (VeiledHollow.SHELL); the game only loads it.
## Faces look into the air (Godot's front: clockwise seen from the cave).

const STEP := 0.5
## The rock's lumps: big and slow, and a finer grain on top (m).
const LUMPS := Vector2(0.55, 0.15)
## Within this far (m) of a panel's alcove or a square tunnel the rock goes smooth.
const CALM := 1.5
## How far east the shell reaches (m, world x): the cave's mouth opens through the cliff here
## (VeiledHollow frames it).
const MOUTH_PAD := 0.3

var _rooms: Array[Dictionary] = []
var _tunnels: Array[Dictionary] = []
var _boxes: Array[Dictionary] = []  # {"inv": Transform3D (world -> box), "half": Vector3}
var _big := FastNoiseLite.new()
var _fine := FastNoiseLite.new()
var _mouth_x := INF  # (where the shell stops, east)


func _init(spec: Dictionary) -> void:
	_big.seed = int(spec.get("seed", 7))
	_big.frequency = 0.18
	_big.fractal_octaves = 2
	_fine.seed = _big.seed + 1
	_fine.frequency = 0.7
	for r in spec.get("rooms", []):
		_rooms.append(VeiledHollow.room_of(r))
	for t in spec.get("tunnels", []):
		var tun := VeiledHollow.tunnel_of(t)
		_tunnels.append(tun)
		if t.has("pocket"):
			_rooms.append(VeiledHollow.pocket_room(tun))
		if t.has("plug"):
			var f := VeiledHollow.plug_frame(tun)
			_boxes.append(_box(f, Vector3(tun["half"], tun["height"] / 2.0, 2.2)))
	for s in VeiledHollow.seam_frames(spec):
		_boxes.append(_box(s, Vector3(1.55, 2.05, 1.25)))
	var m: Dictionary = spec.get("mouth", {})
	_mouth_x = float(m.get("x", INF))


## An alcove box from a panel's frame (origin at its face's foot, -Z into the rock): reaching
## `half.z * 2` back from just in front of the face.
static func _box(frame: Transform3D, half: Vector3) -> Dictionary:
	var centre := frame * Vector3(0, half.y, -half.z + 0.15)
	var t := Transform3D(frame.basis.orthonormalized(), centre)
	return {"inv": t.affine_inverse(), "half": half}


## The bounds the shell is built in: round the rooms and tunnels, with room for the lumps.
func bounds() -> AABB:
	var box := AABB()
	var first := true
	for r in _rooms:
		var c: Vector2 = r["c"]
		var rr: Vector2 = r["radii"]
		var b := AABB(Vector3(c.x - rr.x, r["floor"], c.y - rr.y), Vector3(rr.x * 2, r["height"], rr.y * 2))
		box = b if first else box.merge(b)
		first = false
	for t in _tunnels:
		for p: Vector2 in [t["a"], t["b"]]:
			box = box.expand(Vector3(p.x, t["floor"].x, p.y)).expand(Vector3(p.x, t["floor"].y + t["height"], p.y))
	box = box.grow(1.6)
	if box.end.x > _mouth_x:
		box.size.x = _mouth_x - box.position.x
	return box


## How far `p` is from the cave's rock: negative in its air.
func air(p: Vector3) -> float:
	var calm := 1.0
	var d := INF
	for b in _boxes:
		var db := _box_distance(p, b)
		d = minf(d, db)
		calm = minf(calm, clampf(db / CALM, 0.0, 1.0))
	for t in _tunnels:
		if t["square"]:
			calm = minf(calm, clampf(_tunnel(p, t, 0.0) / CALM, 0.0, 1.0))
	if p.x > _mouth_x - 2.0:  # (the mouth's outline stays true where VeiledHollow frames it)
		calm = minf(calm, clampf((_mouth_x - p.x) / 1.6, 0.0, 1.0))
	var n := (_big.get_noise_3dv(p) * LUMPS.x + _fine.get_noise_3dv(p) * LUMPS.y) * calm
	for r in _rooms:
		d = minf(d, _room(p, r, n))
	for t in _tunnels:
		d = minf(d, _tunnel(p, t, 0.0 if t["square"] else n * 0.7))
	return d


func _room(p: Vector3, r: Dictionary, n: float) -> float:
	var q: Vector2 = (Vector2(p.x, p.z) - r["c"]) / r["radii"]
	var ql: float = q.length()
	var rr: Vector2 = r["radii"]
	var wall: float = (ql - 1.0) * minf(rr.x, rr.y)
	var floor_y: float = VeiledHollow.room_floor(r, Vector2(p.x, p.z))
	var ceiling: float = r["floor"] + r["height"] * (1.0 - 0.38 * ql * ql)
	return maxf(maxf(wall + n, p.y - ceiling + n * 1.2), floor_y - p.y + n * 0.12)


func _tunnel(p: Vector3, t: Dictionary, n: float) -> float:
	var at := VeiledHollow.along(t, Vector2(p.x, p.z))
	var d: float = at.x
	var half: float = t["half"]
	var floor_y: float = lerpf(t["floor"].x, t["floor"].y, at.y)
	var ceiling: float = floor_y + t["height"] * (1.0 if t["square"] else 1.0 - 0.45 * minf(d / half, 1.0) ** 2)
	return maxf(maxf(d - half + n, p.y - ceiling + n), floor_y - p.y + n * 0.12)


static func _box_distance(p: Vector3, b: Dictionary) -> float:
	var q: Vector3 = b["inv"] * p
	var e: Vector3 = q.abs() - b["half"]
	return Vector3(maxf(e.x, 0), maxf(e.y, 0), maxf(e.z, 0)).length() + minf(maxf(e.x, maxf(e.y, e.z)), 0.0)


## The shell: [its mesh (vertex colours: the shade the rock is darkened by), its faces for a
## ConcavePolygonShape3D].
func build() -> Array:
	var box := bounds()
	var n := Vector3i(ceili(box.size.x / STEP) + 1, ceili(box.size.y / STEP) + 1, ceili(box.size.z / STEP) + 1)
	var o := box.position
	var vals := PackedFloat32Array()
	vals.resize(n.x * n.y * n.z)
	for k in n.z:
		for j in n.y:
			for i in n.x:
				vals[(k * n.y + j) * n.x + i] = air(o + Vector3(i, j, k) * STEP)
	var cells := Vector3i(n.x - 1, n.y - 1, n.z - 1)
	var vid := PackedInt32Array()
	vid.resize(cells.x * cells.y * cells.z)
	vid.fill(-1)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	const CORNERS := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
		Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
	const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]
	var v := PackedFloat32Array()
	v.resize(8)
	for k in cells.z:
		for j in cells.y:
			for i in cells.x:
				var inside := 0
				for c in 8:
					var cc: Vector3i = CORNERS[c]
					v[c] = vals[((k + cc.z) * n.y + j + cc.y) * n.x + i + cc.x]
					if v[c] < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				var sum := Vector3.ZERO
				var count := 0
				for e: Array in EDGES:
					var a: float = v[e[0]]
					var b: float = v[e[1]]
					if (a < 0.0) != (b < 0.0):
						var t := a / (a - b)
						sum += Vector3(CORNERS[e[0]]).lerp(Vector3(CORNERS[e[1]]), t)
						count += 1
				var local := sum / count
				# the field's slope across the cell (it rises into the rock): its normal faces the other way
				var g := Vector3(
					(v[1] - v[0]) + (v[3] - v[2]) + (v[5] - v[4]) + (v[7] - v[6]),
					(v[2] - v[0]) + (v[3] - v[1]) + (v[6] - v[4]) + (v[7] - v[5]),
					(v[4] - v[0]) + (v[5] - v[1]) + (v[6] - v[2]) + (v[7] - v[3]))
				vid[(k * cells.y + j) * cells.x + i] = verts.size()
				verts.append(o + (Vector3(i, j, k) + local) * STEP)
				norms.append(-g.normalized() if g.length_squared() > 0.0 else Vector3.UP)
	var index := PackedInt32Array()
	for k in n.z:
		for j in n.y:
			for i in n.x:
				var here := vals[(k * n.y + j) * n.x + i]
				for axis in 3:
					var step := Vector3i(1 if axis == 0 else 0, 1 if axis == 1 else 0, 1 if axis == 2 else 0)
					var far := Vector3i(i, j, k) + step
					if far.x >= n.x or far.y >= n.y or far.z >= n.z:
						continue
					var there := vals[(far.z * n.y + far.y) * n.x + far.x]
					if (here < 0.0) == (there < 0.0):
						continue
					# the four cells round this edge
					var u := Vector3i(0, 1, 0) if axis == 0 else Vector3i(1, 0, 0)
					var w := Vector3i(0, 0, 1) if axis != 2 else Vector3i(0, 1, 0)
					var quad := PackedInt32Array()
					for off: Vector3i in [Vector3i.ZERO, u, u + w, w]:
						var c := Vector3i(i, j, k) - u - w + off
						if c.x < 0 or c.y < 0 or c.z < 0 or c.x >= cells.x or c.y >= cells.y or c.z >= cells.z:
							break
						var id := vid[(c.z * cells.y + c.y) * cells.x + c.x]
						if id < 0:
							break
						quad.append(id)
					if quad.size() < 4:
						continue
					var to_air := Vector3(step) * (-1.0 if here < 0.0 else 1.0)
					var facing := (verts[quad[1]] - verts[quad[0]]).cross(verts[quad[2]] - verts[quad[0]])
					if facing.dot(to_air) > 0.0:  # (Godot's front is clockwise: its cross points away from the air)
						quad = PackedInt32Array([quad[0], quad[3], quad[2], quad[1]])
					index.append_array([quad[0], quad[1], quad[2], quad[0], quad[2], quad[3]])
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for q in verts.size():
		colors[q] = _shade(verts[q], norms[q])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var faces := PackedVector3Array()
	faces.resize(index.size())
	for q in index.size():
		faces[q] = verts[index[q]]
	return [mesh, faces]


## Darker overhead and at the foot of the walls, mottled.
func _shade(p: Vector3, normal: Vector3) -> Color:
	var s := 0.82 + 0.14 * _big.get_noise_3dv(p * 2.3)
	if normal.y < -0.5:
		s *= 0.72
	elif normal.y > 0.7:
		s *= 0.9
	else:
		s *= lerpf(0.7, 1.0, clampf((p.y - _floor_near(p)) / 1.6, 0.0, 1.0))
	return Color(s, s, s)


func _floor_near(p: Vector3) -> float:
	var best := INF
	var floor_y := p.y
	for r in _rooms:
		var q: Vector2 = (Vector2(p.x, p.z) - r["c"]) / r["radii"]
		if q.length() < best:
			best = q.length()
			floor_y = r["floor"]
	return floor_y
