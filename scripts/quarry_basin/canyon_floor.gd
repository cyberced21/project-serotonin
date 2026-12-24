class_name CanyonFloor
extends Node3D
## What lies on the canyon's level ground (plans/canyon-look.md): the valley's grass (GrassField's
## clumps) where the ground is painted green (voxel_hill.gdshader's patches), stones and pebbles of
## the canyon's own rock where it's bare, thicker under the walls. Seeded: the same every visit.
##
## The ground can be dug, so it's laid square by square (CELL m) once that square's voxels are loaded
## and you're near, only where the ground is still as it was; a bite takes what
## stood on it (clear()). Looks only: nothing to bump into. Follows GraphicsSettings (grass_density,
## foliage_distance).

const CELL := 8
const SEED := 4117
## Per m², and how far (m) each is drawn.
const GRASS_PER_M2 := 10.0
const STONES_PER_M2 := 0.5
const GRASS_FAR := 40.0
const STONES_FAR := 75.0
## How green the ground must be for grass (the shader's patches: 0.44 bare .. 0.54 green).
const GREEN := 0.475
## Level enough (the ground's normal, y).
const GRASS_LEVEL := 0.86
const STONE_LEVEL := 0.75
## Kept off the rim's join, the ramp, and the things that stand down there (m).
const FROM_RIM := 1.5
const FROM_RAMP := 1.2
const KEEP := 2.0
const HUT_KEEP := 4.5
## Ground this far under a spot must still be there, or nothing's laid on it.
const PROBE := 0.2
const GRASS_SHADER := preload("res://shaders/grass.gdshader")
const GRASS_COLOR := Color(0.36, 0.43, 0.19)  # the ground shader's
const GRASS_DRY := Color(0.47, 0.45, 0.24)
const STONE_SLICE := 0  # make_canyon_photo.py's sandstone
## [model, scale from, scale to, share]
const STONES := [
	["res://models/scenery/shore_stone.glb", 0.3, 1.3, 0.86],
	["res://models/scenery/boulder_flat.glb", 0.2, 0.55, 0.09],
	["res://models/scenery/boulder_big.glb", 0.2, 0.5, 0.05],
]

signal _next_frame  # (not the tree's: gone if the world's left while a square is being laid)

var basin: QuarryBasin
var laid := 0  # things standing now (tests)
var _gen: Object
var _kinds: Array[Dictionary] = []  # {mesh, material, from, to, share, far}; the first is the grass
var _keep: Array[Vector3] = []  # (x, z, radius)
var _todo: Array[Vector2i] = []
var _cells: Dictionary[Vector2i, Array] = {}  # -> its MultiMeshInstance3Ds
## What stands in each, from its middle (kept here: reading it back from the renderer is slow, and
## there's nothing to read without one).
var _stand: Dictionary[MultiMeshInstance3D, Array] = {}
var _reach := 0.0
var _laying := false
var _task := -1
var _rest_till := 0  # (process frame)
var _round := 0  # (goes up when it all starts over: a square half laid is dropped)
var _bites: Array[Vector4] = []  # taken while a square was being laid


func _ready() -> void:
	_gen = basin.get("_gen")
	var grass := ShaderMaterial.new()
	grass.shader = GRASS_SHADER
	_kinds.append({"mesh": GrassField._make_clump(false, false), "material": grass, "far": GRASS_FAR})
	var stone := stone_material()
	for spec: Array in STONES:
		_kinds.append({"mesh": SceneryScatter._mesh_of(load(spec[0])), "material": stone,
			"from": spec[1], "to": spec[2], "share": spec[3], "far": STONES_FAR})
	var hut := basin.works.hut_spot().origin
	_keep.append(Vector3(hut.x, hut.z, HUT_KEEP))
	for use in basin.works.find_children("*", "CanyonUse", true, false):
		var at := (use as Node3D).global_position
		_keep.append(Vector3(at.x, at.z, KEEP))
	GraphicsSettings.changed.connect(_restart)
	_restart()


## Loose rock of the canyon's own: its photo, on any rock model.
static func stone_material() -> ShaderMaterial:
	var m := PaletteMaterial.ROCK.duplicate() as ShaderMaterial
	m.set_shader_parameter("photo_slice", STONE_SLICE)
	m.set_shader_parameter("photo_own", 1.0)
	return m


## Everything taken up, to be laid again as you come near (the graphics settings changed).
func _restart() -> void:
	_round += 1
	for key in _cells:
		for mmi: Node in _cells[key]:
			mmi.queue_free()
	_cells.clear()
	_stand.clear()
	laid = 0
	var reach: float = GraphicsSettings.get_value(&"foliage_distance")
	_reach = STONES_FAR * reach + CELL
	(_kinds[0]["material"] as ShaderMaterial).set_shader_parameter("fade_end", GRASS_FAR * reach - 1.0)
	(_kinds[0]["material"] as ShaderMaterial).set_shader_parameter("fade_start", GRASS_FAR * reach - 10.0)
	_todo.clear()
	var lo := Vector2i((QuarryBasinShape.MIN / CELL).floor())
	var hi := Vector2i((QuarryBasinShape.MAX / CELL).ceil())
	for z in range(lo.y, hi.y):
		for x in range(lo.x, hi.x):
			_todo.append(Vector2i(x, z))


func _process(_delta: float) -> void:
	_next_frame.emit()
	if _laying or _todo.is_empty() or Engine.get_process_frames() < _rest_till:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# the nearest square not laid yet
	var here := Vector2(cam.global_position.x, cam.global_position.z) / CELL - Vector2(0.5, 0.5)
	var best := -1
	var near := _reach / CELL
	for i in _todo.size():
		var d := here.distance_to(Vector2(_todo[i]))
		if d < near:
			near = d
			best = i
	if best < 0:
		_rest_till = Engine.get_process_frames() + 20  # (nothing near to lay: look again shortly)
		_drop_far(here)
		return
	var key := _todo[best]
	_todo.remove_at(best)
	_laying = true
	_bites.clear()
	if not await _lay(key) and is_inside_tree():
		_todo.append(key)  # (its ground isn't loaded yet)
		_rest_till = Engine.get_process_frames() + 20
	_laying = false


## Takes up the squares well out of sight behind you (laid again, just the same, if you come back).
func _drop_far(here: Vector2) -> void:
	for key: Vector2i in _cells.keys():
		if here.distance_to(Vector2(key)) > _reach / CELL + 3.0:
			for mmi: MultiMeshInstance3D in _cells[key]:
				laid -= (_stand[mmi] as Array).size()
				_stand.erase(mmi)
				mmi.queue_free()
			_cells.erase(key)
			_todo.append(key)


## Lays one square, worked out on another thread; false: its ground isn't loaded yet.
func _lay(key: Vector2i) -> bool:
	var corner := Vector2(key * CELL)
	if basin.edge(corner.x + CELL * 0.5, corner.y + CELL * 0.5) < -CELL:
		return true  # (out past the rim)
	# its heights, once a metre, and a copy of its voxels
	var n := CELL + 1
	var hs := PackedFloat32Array()
	var low := INF
	var high := -INF
	for z in n:
		for x in n:
			var h := float(_gen.call("height", corner.x + x, corner.y + z))
			hs.append(h)
			low = minf(low, h)
			high = maxf(high, h)
	var tool := basin.get("_tool") as VoxelTool
	var from := Vector3i((basin.to_local(Vector3(corner.x, low - 1.0, corner.y)) / basin.voxel).floor())
	var size := Vector3i((Vector3(CELL, high - low + 1.5, CELL) / basin.voxel).ceil()) + Vector3i.ONE * 2
	if not tool.is_area_editable(AABB(from, size)):
		return false
	var voxels := VoxelBuffer.new()
	voxels.create(size.x, size.y, size.z)
	tool.copy(from, voxels, 1 << VoxelBuffer.CHANNEL_SDF)
	var centre := Vector3(corner.x + CELL * 0.5, (low + high) * 0.5, corner.y + CELL * 0.5)
	var tufts := int(GRASS_PER_M2 * float(GraphicsSettings.get_value(&"grass_density")) * CELL * CELL)
	var stand: Array[Array] = []
	var buffers: Array[PackedFloat32Array] = []
	for k in _kinds:
		stand.append([] as Array[Transform3D])
		buffers.append(PackedFloat32Array())
	var round_ := _round
	_task = WorkerThreadPool.add_task(_work_out.bind(key, hs, voxels, from, centre, tufts, stand, buffers))
	while not WorkerThreadPool.is_task_completed(_task):
		await _next_frame
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if round_ != _round:
		return true
	var made: Array = []
	var reach: float = GraphicsSettings.get_value(&"foliage_distance")
	for k in _kinds.size():
		if stand[k].is_empty():
			continue
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = _multimesh(_kinds[k]["mesh"], stand[k].size(), k == 0, buffers[k])
		mmi.material_override = _kinds[k]["material"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if k == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.visibility_range_end = float(_kinds[k]["far"]) * reach + (CELL if k == 0 else 0)  # (the blades fade themselves)
		if k > 0:
			mmi.visibility_range_end_margin = 6.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.set_meta(&"grass", k == 0)
		add_child(mmi)
		mmi.global_position = centre
		laid += stand[k].size()
		made.append(mmi)
		_stand[mmi] = stand[k]
	_cells[key] = made
	for b: Vector4 in _bites.duplicate():
		clear(Vector3(b.x, b.y, b.z), b.w)
	return true


## On another thread: what stands where in a square (`stand`, a list per kind, from `centre`), and
## the same as the renderer takes it (`buffers`). Reads only what's fixed: the generator's grids.
func _work_out(key: Vector2i, hs: PackedFloat32Array, voxels: VoxelBuffer, from: Vector3i, centre: Vector3,
		tufts: int, stand: Array[Array], buffers: Array[PackedFloat32Array]) -> void:
	var corner := Vector2(key * CELL)
	var n := CELL + 1
	# once a metre: how green, may anything lie there
	var greens := PackedFloat32Array()
	var ok := PackedByteArray()
	for z in n:
		for x in n:
			var at := corner + Vector2(x, z)
			greens.append(patches(at.x, at.y))
			ok.append(int(basin.edge(at.x, at.y) > FROM_RIM and not _kept(at.x, at.y)
				and (_gen.call("ramp_at", at.x, at.y) as Vector2).x > float(_gen.get("RAMP_HALF")) + FROM_RAMP))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([SEED, key])
	var stones := int(STONES_PER_M2 * CELL * CELL)
	for i in stones + tufts:  # (the stones first: the same ones whatever the grass setting)
		var grass := i >= stones
		var fx := rng.randf() * CELL
		var fz := rng.randf() * CELL
		var pick := rng.randf()
		var size := rng.randf()
		var yaw := rng.randf() * TAU
		var luck := rng.randf()
		var a := int(fz) * n + int(fx)
		if ok[a] + ok[a + 1] + ok[a + n] + ok[a + n + 1] < 4:
			continue
		var tx := fx - int(fx)
		var tz := fz - int(fz)
		var green := lerpf(lerpf(greens[a], greens[a + 1], tx), lerpf(greens[a + n], greens[a + n + 1], tx), tz)
		if grass and green + (luck - 0.5) * 0.05 < GREEN:
			continue
		var up := Vector3(hs[a] + hs[a + n] - hs[a + 1] - hs[a + n + 1], 2.0, hs[a] + hs[a + 1] - hs[a + n] - hs[a + n + 1]).normalized()
		if up.y < (GRASS_LEVEL if grass else STONE_LEVEL):
			continue
		if not grass and luck > (0.06 if green > GREEN else 0.6) + (1.0 - up.y) * 4.0:
			continue
		var k := 0
		var s := lerpf(0.45, 0.95, size)
		if not grass:
			k = 1
			while k < _kinds.size() - 1 and pick > float(_kinds[k]["share"]):
				pick -= float(_kinds[k]["share"])
				k += 1
			s = lerpf(_kinds[k]["from"], _kinds[k]["to"], size * size)
		var y := lerpf(lerpf(hs[a], hs[a + 1], tx), lerpf(hs[a + n], hs[a + n + 1], tx), tz)
		if not _solid(voxels, Vector3(corner.x + fx, y - PROBE, corner.y + fz) / basin.voxel - Vector3(from)):
			continue  # (dug away)
		var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
		stand[k].append(Transform3D(turn.scaled(Vector3.ONE * s),
			Vector3(corner.x + fx, y, corner.y + fz) - centre - up * (0.02 if grass else -0.03 * s)))
	for k in stand.size():
		buffers[k] = _buffer(stand[k], k == 0, centre)


## The copied ground at `g` (in voxels from the copy's corner) is rock, blended between voxels.
static func _solid(voxels: VoxelBuffer, g: Vector3) -> bool:
	var lo := Vector3i(g.floor())
	var f := g - Vector3(lo)
	var s := 0.0
	for i in 8:
		var o := Vector3i(i & 1, (i >> 1) & 1, (i >> 2) & 1)
		var w := (f.x if o.x else 1.0 - f.x) * (f.y if o.y else 1.0 - f.y) * (f.z if o.z else 1.0 - f.z)
		s += voxels.get_voxel_f(lo.x + o.x, lo.y + o.y, lo.z + o.z, VoxelBuffer.CHANNEL_SDF) * w
	return s < 0.0


## `stand` as a MultiMesh's buffer. `grass`: each clump its own green, from its place (so a bite
## nearby doesn't recolour the rest).
static func _buffer(stand: Array, grass: bool, centre: Vector3) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for t: Transform3D in stand:
		var b := t.basis
		out.append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z])
		if grass:
			var at := t.origin + centre
			var tint := fposmod(sin(snappedf(at.x, 0.01) * 12.9898 + snappedf(at.z, 0.01) * 78.233) * 43758.5453, 1.0)
			var c := (GRASS_COLOR.lerp(GRASS_DRY, tint * tint) * (1.12 + 0.25 * tint)).srgb_to_linear()
			out.append_array([c.r, c.g, c.b, 1.0])
	return out


static func _multimesh(mesh: Mesh, count: int, grass: bool, buffer: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = grass
	mm.mesh = mesh
	mm.instance_count = count
	if count > 0:
		mm.buffer = buffer
	return mm


func _exit_tree() -> void:
	if _task >= 0:  # (it reads the basin: let it finish first)
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## A bite taken at `at` (world), `r` m round: whatever stood on it goes.
func clear(at: Vector3, r: float) -> void:
	if _laying:
		_bites.append(Vector4(at.x, at.y, at.z, r))
	var lo := Vector2i(floori((at.x - r) / CELL), floori((at.z - r) / CELL))
	var hi := Vector2i(floori((at.x + r) / CELL), floori((at.z + r) / CELL))
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for mmi: MultiMeshInstance3D in _cells.get(Vector2i(x, z), []):
				var stood: Array[Transform3D] = _stand[mmi]
				var stand: Array[Transform3D] = []
				for t in stood:
					if (mmi.global_position + t.origin).distance_to(at) > r:
						stand.append(t)
				if stand.size() < stood.size():
					laid -= stood.size() - stand.size()
					_stand[mmi] = stand
					mmi.multimesh = _multimesh(mmi.multimesh.mesh, stand.size(), mmi.get_meta(&"grass"),
						_buffer(stand, mmi.get_meta(&"grass"), mmi.global_position))


func _kept(x: float, z: float) -> bool:
	for k in _keep:
		if Vector2(x - k.x, z - k.y).length() < k.z:
			return true
	return false


## Where everything laid stands, in the world (tests).
func standing() -> PackedVector3Array:
	var out := PackedVector3Array()
	for mmi in _stand:
		for t: Transform3D in _stand[mmi]:
			out.append(mmi.global_position + t.origin)
	return out


# --- the shader's green patches (voxel_hill.gdshader soil(): keep the same) ---------------------------

static func patches(x: float, z: float) -> float:
	var p := Vector3(x * 0.09, z * 0.09, 3.0)
	return _noise3(p) * 0.55 + _noise3(p * 2.03 + Vector3.ONE * 7.1) * 0.3 + _noise3(p * 4.1 + Vector3.ONE * 3.3) * 0.15


static func _hash13(p: Vector3) -> float:
	p *= 0.1031
	p -= p.floor()
	p += Vector3.ONE * p.dot(Vector3(p.z, p.y, p.x) + Vector3.ONE * 31.32)
	return fposmod((p.x + p.y) * p.z, 1.0)


static func _noise3(p: Vector3) -> float:
	var i := p.floor()
	var f := p - i
	var u := f * f * (Vector3.ONE * 3.0 - 2.0 * f)
	var plane := func(k: float) -> float:
		return lerpf(lerpf(_hash13(i + Vector3(0, 0, k)), _hash13(i + Vector3(1, 0, k)), u.x),
			lerpf(_hash13(i + Vector3(0, 1, k)), _hash13(i + Vector3(1, 1, k)), u.x), u.y)
	return lerpf(plane.call(0.0), plane.call(1.0), u.z)
