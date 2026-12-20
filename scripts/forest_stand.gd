class_name ForestStand
extends SceneryScatter
## A whole wood of choppable trees, drawn cheaply (plans/pinewood-stand.md): a map editor patch
## with "Stand" ticked. The bake (tools/bake_layout.gd) calls place(), which picks every tree's
## spot the way NodeSpawner would (seeded; spacing; off paths, water, steep ground; clear of what's
## already there), and writes the result into layout.tscn: where each tree stands, its kind and its
## look (the model or a variant). The game only draws them: each tree as a copy, at size 1, so a
## real tree can stand in for it without it showing. The copies are the trees' own Body_* meshes,
## a MultiMesh per look per STAND_CELL square, one surface per material.
## Each tree's key, `<save_prefix>_<n>`, is its draw number: moving something in the map editor
## drops only the trees it now covers, the rest keep theirs.
## In the game the trees near you wake: a real ResourceNode (saved under `node:<key>`) stands in
## for the copy, which is hidden. Walk away and it goes back to sleep, a copy again.

## The copies are filed in squares this size (m): bigger than SceneryScatter.CELL, as each look
## is its own MultiMesh in a square.
const STAND_CELL := 64.0
## A tree this near the player (m) wakes...
const WAKE_RANGE := 14.0
## ... and goes back to sleep past this (the gap stops it flickering at the edge), unless it's busy.
const SLEEP_RANGE := 20.0
## How often the stand looks round the player (s).
const CHECK_EVERY := 0.25
## Trees made in one frame, at most (a jog into the forest mustn't hitch).
const WAKE_PER_FRAME := 2
## A safety net: never more than this many awake.
const MAX_AWAKE := 40
## The trees are filed in squares this size (m) to find the ones near the player.
const NEAR_CELL := 16.0
## A falling trunk wakes the sleeping trees this near its line (m): the crush takes those within
## 0.9 m of where it lands (ResourceNode._crush_along), and it may roll a little.
const ALONG_FALL := 2.0
## How far a tree's foot sinks into the ground (NodeSpawner.sink), so it doesn't float on slopes.
const SINK := 0.15
const MAX_TRIES_PER_TREE := 20
## A felled tree whose time is up but may not grow back yet (_may_regrow) asks again after this (s).
const REGROW_RETRY := 5.0
## A surface format's custom-channel bits (CUSTOM0-3: the leaf cards' wind data).
const _CUSTOM_FORMATS := (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM_BASE) \
	| (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + Mesh.ARRAY_FORMAT_CUSTOM_BITS)) \
	| (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + 2 * Mesh.ARRAY_FORMAT_CUSTOM_BITS)) \
	| (Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + 3 * Mesh.ARRAY_FORMAT_CUSTOM_BITS))

## The kinds of tree (ResourceNode scenes), each with its variants.
@export var entries: Array[SpawnEntry] = []
@export var save_prefix := "stand"
@export_group("Baked")
## Every tree, by index: its draw number (its key), where its foot is, its turn, which entry,
## which look (0 = the entry's model, v = variant v).
@export var ids := PackedInt32Array()
@export var spots := PackedVector3Array()
@export var yaws := PackedFloat32Array()
@export var kinds := PackedInt32Array()
@export var looks := PackedInt32Array()

var _copy_of: Array[MultiMesh] = []  # tree -> the MultiMesh its copy is in
var _copy_at := PackedInt32Array()  # ... which instance it is
var _copy_centre := PackedVector3Array()  # ... and where that MultiMesh stands
var _shown := PackedByteArray()  # tree -> 1 while its copy is drawn
var _trunk_of: Array[CollisionShape3D] = []  # tree -> its trunk box (or null)
var _near: Dictionary[Vector2i, PackedInt32Array] = {}  # NEAR_CELL square -> its trees
var _awake: Dictionary[int, ResourceNode] = {}
var _waking: Array[int] = []  # the trees to wake, nearest first
var _check_in := 0.0
var _player: Node3D
## Felled trees that are asleep -> their saved state (ResourceNode.to_dict()), its respawn_left
## counted down here.
var _felled: Dictionary[int, Dictionary] = {}
var _stumps: Dictionary[int, MeshInstance3D] = {}  # ... and what's drawn for each
var _stump_meshes := {}  # kind * 1000 + look -> its Rubble_* mesh (or null)


## (In the group from the start: the scenery that scatters before it keeps off its trunks.)
func _enter_tree() -> void:
	add_to_group("forest_stand")


func _scatter() -> void:
	if not spots.is_empty():
		_build_copies()
		_build_trunks()
		for i in spots.size():
			_near.get_or_add(_near_cell(spots[i]), PackedInt32Array()).append(i)
		_load_felled()
		SaveGame.saving.connect(_store_felled)
	set_process(not spots.is_empty())
	_finish()


func size() -> int:
	return spots.size()


func key_of(i: int) -> StringName:
	return StringName("%s_%04d" % [save_prefix, ids[i]])


## Where tree `i`'s state is saved (as a ResourceNode saves itself).
func node_key(i: int) -> StringName:
	return StringName("node:" + key_of(i))


func xform_of(i: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaws[i]), spots[i])


## Tree `i`'s real tree while it's awake, else null.
func awake_tree(i: int) -> ResourceNode:
	return _awake.get(i)


func awake_count() -> int:
	return _awake.size()


## Whether tree `i`'s copy is drawn (asleep) or hidden (awake).
## (Its own record: a headless MultiMesh doesn't keep instance transforms to read back.)
func copy_shown(i: int) -> bool:
	return _copy_of[i] != null and _shown[i] == 1


# --- waking and sleeping ------------------------------------------------------------------------

func _process(delta: float) -> void:
	for i in _felled.keys():
		_felled[i]["respawn_left"] = float(_felled[i]["respawn_left"]) - delta
		if _felled[i]["respawn_left"] <= 0.0:
			if _may_regrow(i):
				_regrow(i)
			else:
				_felled[i]["respawn_left"] = REGROW_RETRY
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = CHECK_EVERY
		_check()
	for k in WAKE_PER_FRAME:
		if _waking.is_empty():
			break
		_wake(_waking.pop_front())


## Sends the far trees to sleep and lines up the near ones to wake.
func _check() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
		if _player == null:
			return
	var at := _player.global_position
	for i in _awake.keys():
		if _flat_distance(i, at) > SLEEP_RANGE and not _awake[i].is_busy():
			_sleep(i)
	var want: Array[int] = []
	var c := _near_cell(at)
	var reach := ceili(WAKE_RANGE / NEAR_CELL)
	for y in range(c.y - reach, c.y + reach + 1):
		for x in range(c.x - reach, c.x + reach + 1):
			for i in _near.get(Vector2i(x, y), PackedInt32Array()):
				if not _awake.has(i) and _flat_distance(i, at) < WAKE_RANGE and _may_wake(i):
					want.append(i)
	want.sort_custom(func(a: int, b: int) -> bool: return _flat_distance(a, at) < _flat_distance(b, at))
	_waking = want.slice(0, maxi(MAX_AWAKE - _awake.size(), 0))


## A real tree in place of tree `i`'s copy.
func _wake(i: int) -> void:
	if _awake.has(i) or _awake.size() >= MAX_AWAKE:
		return
	if _felled.has(i):  # (it takes up its stump and the time left as it registers)
		SaveGame.store(node_key(i), _felled[i])
		_felled.erase(i)
		_drop_stump(i)
	var e := entries[kinds[i]]
	var tree := e.scene.instantiate() as ResourceNode
	tree.save_id = key_of(i)
	tree.name = String(key_of(i))
	if looks[i] > 0:
		tree.model = e.variants[looks[i] - 1]
	tree.transform = global_transform.affine_inverse() * xform_of(i)
	_woken(tree)
	add_child(tree)
	_awake[i] = tree
	_show_copy(i, false)


# --- hooks for a stand with rules of its own (FarmWood) -------------------------------------------

## Whether tree `i` may wake (a dug-out stump stays asleep: there's nothing there to wake).
func _may_wake(i: int) -> bool:
	return not (_felled.has(i) and _felled[i].get("dug", false))


## Whether felled tree `i`, its time up, may grow back now (else it waits REGROW_RETRY and asks again).
func _may_regrow(_i: int) -> bool:
	return true


## A real tree just made for a copy, before it's added.
func _woken(_tree: ResourceNode) -> void:
	pass


## Tree `i` back to a copy, or to a stump if it's felled; what's been done to it is saved now (a
## freed node only keeps what was saved last time).
func _sleep(i: int) -> void:
	var tree: ResourceNode = _awake[i]
	_awake.erase(i)
	var d := tree.to_dict()
	tree.queue_free()
	if d.has("respawn_left"):
		_felled[i] = d
		SaveGame.store(node_key(i), d)
		_show_copy(i, false)
		_add_stump(i)
		return
	if d.size() == 1 and int(d.get("hits_left", -1)) == tree.max_hits:
		SaveGame.forget(node_key(i))  # (untouched: no need to keep it)
	else:
		SaveGame.store(node_key(i), d)  # (half cut: its notch is there when it wakes)
	_show_copy(i, true)


## A trunk falling from `from` toward `dir` (flat), `reach` long, is about to land: the sleeping
## trees along it wake now, so it can crush them (Dominoes). A felled one stays a stump.
func wake_along(from: Vector3, dir: Vector3, reach: float) -> void:
	var a := Vector2(from.x, from.z)
	var b := a + Vector2(dir.x, dir.z).normalized() * reach
	var lo := Vector2i(floori(minf(a.x, b.x) / NEAR_CELL) - 1, floori(minf(a.y, b.y) / NEAR_CELL) - 1)
	var hi := Vector2i(floori(maxf(a.x, b.x) / NEAR_CELL) + 1, floori(maxf(a.y, b.y) / NEAR_CELL) + 1)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			for i in _near.get(Vector2i(x, y), PackedInt32Array()):
				if _awake.has(i) or _felled.has(i) or not _may_wake(i):
					continue
				var p := Vector2(spots[i].x, spots[i].z)
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < ALONG_FALL:
					_wake(i)


## Grown back while asleep: the copy again.
func _regrow(i: int) -> void:
	var fine: bool = _felled[i].get("fine", false)
	_felled.erase(i)
	_drop_stump(i)
	if fine:  # (Grove keeper: it grows back fine-grained)
		SaveGame.store(node_key(i), {"fine": true})
	else:
		SaveGame.forget(node_key(i))
	_show_copy(i, true)


## Time passes while you sleep (Home.skip_to_morning): the felled trees `seconds` nearer growing
## back. (Awake ones count their own: ResourceNode.fast_forward.)
func fast_forward(seconds: float) -> void:
	for d in _felled.values():
		d["respawn_left"] = maxf(float(d["respawn_left"]) - seconds, 0.01)


## Debug: every felled tree grows back now.
func respawn_now() -> void:
	fast_forward(INF)


## The felled trees from the save, without making any trees.
func _load_felled() -> void:
	for i in spots.size():
		var d := SaveGame.saved_data(node_key(i))
		if d.has("respawn_left"):
			_felled[i] = d.duplicate(true)
			_show_copy(i, false)
			if not d.get("dug", false):
				_add_stump(i)


## Before a save: the felled trees' time left as it is now.
func _store_felled() -> void:
	for i in _felled:
		SaveGame.store(node_key(i), _felled[i])


func _add_stump(i: int) -> void:
	var look := kinds[i] * 1000 + looks[i]
	if not _stump_meshes.has(look):
		_stump_meshes[look] = copy_mesh(model_of(i), "rubble_")
	var mesh: ArrayMesh = _stump_meshes[look]
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var stump := MeshInstance3D.new()
	stump.name = "Stump_%d" % i
	stump.mesh = mesh
	stump.set_instance_shader_parameter("foot", ResourceNode.TRUNK_FOOT)
	add_child(stump)
	stump.global_transform = xform_of(i)
	_stumps[i] = stump


func _drop_stump(i: int) -> void:
	if _stumps.has(i):
		_stumps[i].queue_free()
		_stumps.erase(i)


## Whether a stump is drawn for tree `i` (asleep and felled).
func has_stump(i: int) -> bool:
	return _stumps.has(i)


func is_felled(i: int) -> bool:
	return _felled.has(i)


## Tree `i`'s copy drawn or hidden (a zero-sized instance), its trunk box with it (an awake tree
## has its own).
func _show_copy(i: int, on: bool) -> void:
	_shown[i] = 1 if on else 0
	if _copy_of[i]:
		var t := xform_of(i)
		_copy_of[i].set_instance_transform(_copy_at[i], Transform3D(t.basis, t.origin - _copy_centre[i])
			if on else Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	if _trunk_of[i]:
		_trunk_of[i].disabled = not on


func _flat_distance(i: int, at: Vector3) -> float:
	return Vector2(spots[i].x - at.x, spots[i].z - at.z).length()


static func _near_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / NEAR_CELL), floori(p.z / NEAR_CELL))


# --- placing (the bake) -----------------------------------------------------------------------------

## Picks the trees' spots: up to `count`, inside `polygon` (world XZ) or `ring` (centre x, z, inner
## and outer radius), `spacing` apart, on `allowed` ground ids (empty = anything not bare), thinning
## out over the last `fringe` metres to the edge. Run in the world it'll stand in, after
## everything it must keep clear of.
## `heart` (x, z, reach; reach 0: none): the trees close in toward it, their spacing easing from
## `spacing` at `reach` m out to `heart_spacing` at it (plans/pinewood-alive.md: thicker toward the
## heart). `clearings`: [Vector3(x, z, radius)] kept open (sunlit glades).
func place(polygon: PackedVector2Array, ring: Vector4, count: int, spacing: float, rng_seed: int,
		allowed: Array[int], fringe: float, heart := Vector3.ZERO, heart_spacing := 0.0,
		clearings: Array[Vector3] = []) -> void:
	var terrain := get_tree().get_first_node_in_group("terrain") as Terrain3D
	ids.clear()
	spots.clear()
	yaws.clear()
	kinds.clear()
	looks.clear()
	if terrain == null or terrain.data == null or entries.is_empty():
		return
	var box := Rect2(Vector2(ring.x - ring.w, ring.y - ring.w), Vector2(ring.w, ring.w) * 2.0)
	if ring.w <= 0.0:
		box = Rect2(polygon[0], Vector2.ZERO)
		for p in polygon:
			box = box.expand(p)
	_collect_keep_out()
	var ground := ScatterLayer.new()
	ground.allowed_ids = allowed
	ground.min_normal_y = 0.75
	ground.clearance = 1.0  # (off the path's edges)
	ground.collide = true  # (trees grow above the snow line too)
	var taken: Dictionary[Vector2i, PackedVector2Array] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in count * MAX_TRIES_PER_TREE:
		if spots.size() >= count:
			break
		# draw every random number before checking, so a rejected spot doesn't shift the rest
		var p := Vector2(rng.randf_range(box.position.x, box.end.x), rng.randf_range(box.position.y, box.end.y))
		if ring.w > 0.0:  # spread evenly over the ring's area (as NodeSpawner)
			var r := sqrt(lerpf(ring.z * ring.z, ring.w * ring.w, (p.x - box.position.x) / box.size.x))
			p = Vector2(ring.x, ring.y) + Vector2.from_angle((p.y - box.position.y) / box.size.y * TAU) * r
		var pick := rng.randf()
		var yaw := rng.randf() * TAU
		var thin := rng.randf()
		var edge := _to_edge(p, polygon, ring)
		if edge < 0.0 or (fringe > 0.0 and thin < (1.0 - smoothstep(0.0, fringe, edge)) * 0.85):
			continue
		var gap := spacing
		if heart.z > 0.0 and heart_spacing > 0.0:
			gap = lerpf(heart_spacing, spacing, smoothstep(0.0, heart.z, p.distance_to(Vector2(heart.x, heart.y))))
		var open := false
		for c in clearings:
			if p.distance_to(Vector2(c.x, c.y)) < c.z:
				open = true
		if open or _crowded(taken, p, gap, spacing):
			continue
		var at: Variant = _place(terrain, ground, p, 1.0, yaw)
		if at == null:
			continue
		var kind := _pick_kind(pick)
		if kind < 0:
			continue
		var cluster := hash([rng_seed, floori(p.x / NodeSpawner.CLUSTER_SIZE), floori(p.y / NodeSpawner.CLUSTER_SIZE)])
		ids.append(i)
		spots.append((at as Transform3D).origin - Vector3.UP * SINK)
		yaws.append(yaw)
		kinds.append(kind)
		looks.append(NodeSpawner._pick_look(entries[kind].variants.size(), cluster, hash(String(key_of(ids.size() - 1)))))
		taken.get_or_add(Vector2i((p / spacing).floor()), PackedVector2Array()).append(p)
		if frame_budget_ms > 0.0 and i % 64 == 0:
			await get_tree().process_frame


## How far inside the shape `p` is (m), or -1 outside it.
static func _to_edge(p: Vector2, polygon: PackedVector2Array, ring: Vector4) -> float:
	if ring.w > 0.0:
		var r := p.distance_to(Vector2(ring.x, ring.y))
		return -1.0 if r > ring.w or r < ring.z else minf(ring.w - r, r - ring.z if ring.z > 0.0 else INF)
	if not Geometry2D.is_point_in_polygon(p, polygon):
		return -1.0
	var best := INF
	for k in polygon.size():
		var q := Geometry2D.get_closest_point_to_segment(p, polygon[k], polygon[(k + 1) % polygon.size()])
		best = minf(best, p.distance_to(q))
	return best


## Whether a tree stands within `gap` m of `p` (the trees are filed in `cell` m squares, gap <= cell).
static func _crowded(taken: Dictionary[Vector2i, PackedVector2Array], p: Vector2, gap: float, cell := -1.0) -> bool:
	if cell <= 0.0:
		cell = gap
	var c := Vector2i((p / cell).floor())
	for y in range(c.y - 1, c.y + 2):
		for x in range(c.x - 1, c.x + 2):
			for q in taken.get(Vector2i(x, y), PackedVector2Array()):
				if p.distance_squared_to(q) < gap * gap:
					return true
	return false


## Which entry a `pick` (0-1) lands on, by weight, or -1.
func _pick_kind(pick: float) -> int:
	var total := 0.0
	for e in entries:
		total += e.weight
	if total <= 0.0:
		return -1
	var x := pick * total
	for k in entries.size():
		x -= entries[k].weight
		if x <= 0.0:
			return k
	return entries.size() - 1


## A tree scene's model variants (models/variants/<model>_v1.glb...), for the bake to fill an
## entry's `variants`.
static func variants_of(scene: PackedScene) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	var model := model_of_scene(scene)
	if model == null:
		return out
	var base := model.resource_path.get_file().get_basename()
	for v in range(1, 100):
		var path := "res://models/variants/%s_v%d.glb" % [base, v]
		if not ResourceLoader.exists(path):
			break
		out.append(load(path))
	return out


## The model a ResourceNode scene wears (its `model`, from it or the scene it inherits).
static func model_of_scene(scene: PackedScene) -> PackedScene:
	var inst := scene.instantiate()
	var model: PackedScene = inst.get("model")
	inst.free()
	return model


# --- drawing ------------------------------------------------------------------------------------

## The model tree `i` wears.
func model_of(i: int) -> PackedScene:
	var e := entries[kinds[i]]
	return e.variants[looks[i] - 1] if looks[i] > 0 else model_of_scene(e.scene)


func _build_copies() -> void:
	_copy_of.resize(spots.size())
	_copy_at.resize(spots.size())
	_copy_centre.resize(spots.size())
	_shown.resize(spots.size())
	_shown.fill(1)
	var cells: Dictionary[Vector3i, Array] = {}  # (kind * 1000 + look, cell x, cell z) -> its trees
	for i in spots.size():
		var o := spots[i]
		cells.get_or_add(Vector3i(kinds[i] * 1000 + looks[i], floori(o.x / STAND_CELL), floori(o.z / STAND_CELL)), []).append(i)
	var meshes := {}  # kind * 1000 + look -> its copy
	for key in cells:
		var trees: Array = cells[key]
		if not meshes.has(key.x):
			meshes[key.x] = copy_mesh(model_of(trees[0]))
		var mesh: ArrayMesh = meshes[key.x]
		if mesh == null:
			continue
		var centre := Vector3((key.y + 0.5) * STAND_CELL, 0.0, (key.z + 0.5) * STAND_CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = trees.size()
		for j in trees.size():
			var t := xform_of(trees[j])
			mm.set_instance_transform(j, Transform3D(t.basis, t.origin - centre))
			_copy_of[trees[j]] = mm
			_copy_at[trees[j]] = j
			_copy_centre[trees[j]] = centre
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Copies_%d_%d_%d" % [key.x, key.y, key.z]
		mmi.multimesh = mm
		mmi.set_instance_shader_parameter("foot", ResourceNode.TRUNK_FOOT)  # (as ResourceNode._dress)
		add_child(mmi)
		mmi.global_position = centre


## One mesh of a tree model's Body_* parts as they stand (no stump), a surface per material: what
## ResourceNode._apply_model would build, merged. (`prefix` "rubble_": its stump instead.)
static func copy_mesh(model: PackedScene, prefix := "body_") -> ArrayMesh:
	if model == null:
		return null
	var inst := model.instantiate()
	var groups := {}  # [material, format] -> [arrays...]
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		if not m.name.to_lower().begins_with(prefix):
			continue
		var xform := Transform3D.IDENTITY  # relative to the model root (it isn't in the tree)
		var n: Node = m
		while n != inst:
			xform = (n as Node3D).transform * xform if n is Node3D else xform
			n = n.get_parent()
		var mesh: Mesh = (m as MeshInstance3D).mesh
		var material := PaletteMaterial.for_mesh(mesh)
		for s in mesh.get_surface_count():
			groups.get_or_add([material, mesh.surface_get_format(s)], []).append(_moved(mesh.surface_get_arrays(s), xform))
	inst.free()
	# lower-detail versions of it for far away (a mesh built here gets none of the LODs an imported
	# one has, so every far pine drew all its triangles: plans/pinewood-alive.md, phase 9)
	var lodded := ImporterMesh.new()
	for group in groups:
		lodded.add_surface(Mesh.PRIMITIVE_TRIANGLES, _joined(groups[group]), [], {}, group[0], "", group[1] & _CUSTOM_FORMATS)
	lodded.generate_lods(25.0, 60.0, [])
	return lodded.get_mesh()


## A surface's arrays moved by `xform` (positions, normals, tangents).
static func _moved(arrays: Array, xform: Transform3D) -> Array:
	var out := arrays.duplicate()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moved := PackedVector3Array()
	moved.resize(verts.size())
	for v in verts.size():
		moved[v] = xform * verts[v]
	out[Mesh.ARRAY_VERTEX] = moved
	var turn := xform.basis.inverse().transposed()
	if arrays[Mesh.ARRAY_NORMAL] != null:
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var turned := PackedVector3Array()
		turned.resize(normals.size())
		for v in normals.size():
			turned[v] = (turn * normals[v]).normalized()
		out[Mesh.ARRAY_NORMAL] = turned
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var tangents: PackedFloat32Array = (arrays[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
		for v in range(0, tangents.size(), 4):
			var t := (xform.basis * Vector3(tangents[v], tangents[v + 1], tangents[v + 2])).normalized()
			tangents[v] = t.x
			tangents[v + 1] = t.y
			tangents[v + 2] = t.z
		out[Mesh.ARRAY_TANGENT] = tangents
	if arrays[Mesh.ARRAY_INDEX] == null:  # (so it can be joined with indexed ones)
		out[Mesh.ARRAY_INDEX] = PackedInt32Array(range(verts.size()))
	return out


## Surfaces of one format end to end, their indices shifted.
static func _joined(parts: Array) -> Array:
	var out: Array = parts[0].duplicate()
	for k in range(1, parts.size()):
		var part: Array = parts[k]
		var base: int = (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for a in Mesh.ARRAY_MAX:
			if out[a] == null or part[a] == null:
				continue
			if a == Mesh.ARRAY_INDEX:
				var idx: PackedInt32Array = part[a]
				var shifted := PackedInt32Array()
				shifted.resize(idx.size())
				for v in idx.size():
					shifted[v] = idx[v] + base
				out[a] = (out[a] as PackedInt32Array) + shifted
			else:
				out[a] = out[a] + part[a]
	return out


## A box per trunk, the size of its kind's own collision shape.
func _build_trunks() -> void:
	var shapes: Array[CollisionShape3D] = []
	for e in entries:
		var inst := e.scene.instantiate()
		var found := inst.find_children("*", "CollisionShape3D", true, false)
		shapes.append((found[0] as CollisionShape3D).duplicate() if not found.is_empty() else null)
		inst.free()
	var body := StaticBody3D.new()
	body.name = "Trunks"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_trunk_of.resize(spots.size())
	for i in spots.size():
		var proto := shapes[kinds[i]]
		if proto == null:
			continue
		var shape := CollisionShape3D.new()
		shape.shape = proto.shape
		body.add_child(shape)
		shape.global_transform = xform_of(i) * proto.transform
		_trunk_of[i] = shape
	for s in shapes:
		if s:
			s.free()
