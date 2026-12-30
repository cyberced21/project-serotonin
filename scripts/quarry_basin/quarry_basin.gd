class_name QuarryBasin
extends "res://scripts/voxel_hill/voxel_hill.gd"
## The mining half (plans/voxel-world.md, "The two halves"): one VoxelLodTerrain over the outline of
## Hearthvale's `mining` terrain shape (QuarryBasinShape), a canyon with mesas (BasinGenerator) you
## can dig anywhere, with the test hill's layers, veins, ore crystals, cave, lamps (T) and XP tally
## (VoxelHill does all of that; this sets it up in the main game). Terrain3D gets a hole over it; round
## its edge the ground stays level with Terrain3D's for a few metres, with boulders over the join,
## then the walls drop sheer. A ramp road comes down the east wall from the end of the quarry road.
## What stood in the pit before (the old quarry, its nodes and dressing) is put away.
##
## Saved with the world: the dug ground as modified blocks in <world>/basin_voxels.sqlite (written on
## every save), lamps, crystals and the dig tallies in the world's save.json ("quarry_basin").
## Hearthvale only; --no-basin leaves it out (the old quarry corner as it was).

const BASIN_GENERATOR := preload("res://scripts/quarry_basin/basin_generator.gd")
const BASIN_SEED := 2027
## The voxels' box (m) is the outline's box and the skirt round it (MARGIN), from BASIN_BOTTOM up
## to the highest ground in it and a little.
const MARGIN := 8.0
const BASIN_BOTTOM := -36.0
const BASIN_BEDROCK := -32.0
## The ground's solid this many levels of detail out: with only the finest, wherever that hadn't come
## (or never did: _follow) you saw ground and fell through it.
const COLLISION_LODS := 3
## The voxel viewer comes after you at this speed at most (m/s). Moved a long way at once (put back
## after a fall, the cart, the debug menu), it left patches of the ground stuck at a coarser level for
## good (Voxel Tools 1.7's octrees): "half generated" (playtest, 2026-12-30).
static var viewer_speed := 60.0
## Held waiting for ground this long (s) at most.
const HOLD_MOST := 5.0
var _held_for := 0.0
var _starting := true  # (loading the world: held till the ground's there, however long)
const FALL_CATCH_Y := -110.0  # (well below the canyon floor and its caves)
## Terrain3D's vertices more than this far in from the outline (m) are cut out (the hole).
const HOLE_IN := 0.5
const FILE := "basin_voxels.sqlite"
const BOULDERS := ["res://models/frostveil/boulder_b.glb", "res://models/frostveil/boulders.glb", "res://models/scenery/boulder_big.glb"]
## Boulders along the rim: one every so many metres, and kept this far from the ramp's top.
const BOULDER_STEP := 2.6
const RAMP_CLEAR := 5.0
## The scene's parts that hold things standing on the ground: any of their things inside the pit
## (more than PIT_IN m in) are put away (hidden, out of the physics).
const PIT_HOLDERS := ["Layout", "Quarry", "Ruins", "Places", "Scenery", "Landslide", "PathLamps", "Life",
	"CartLine", "RoadLook", "Creek", "Trader"]  # (GrassField: none grows over a hole)
const PIT_IN := 1.0

var _terrain3d: Terrain3D
var _heights := PackedFloat32Array()
var holes := 0  # Terrain3D vertices cut out (tests)
var boulders := 0
var put_away := 0  # things that stood in the pit (tests)
var _heights_origin := Vector2i.ZERO
var _heights_size := Vector2i.ZERO
## You've been in the cave under mesa M (its frames go up on the board: canyon:cave). Saved.
var cave_found := false
var works: CanyonWorks
var dressing: CanyonFloor  # the grass and stones on the floor
## How near (m) the cave's third point you must come to have found it.
const CAVE_FOUND_NEAR := 3.0
## The basin in the world now, if there is one (Biome, Roads and the rest ask it where the canyon is).
static var live: QuarryBasin


## (x, z) is in the canyon (on the voxel ground, `apron` m out past its rim counted in), with a
## basin in the world.
static func in_canyon(x: float, z: float, apron := 0.0) -> bool:
	return live != null and QuarryBasinShape.edge_distance(x, z) > -apron


static func enabled(tree: SceneTree) -> bool:
	return ClassDB.class_exists("VoxelLodTerrain") and not "--no-basin" in OS.get_cmdline_user_args() \
		and _has_mining() and tree.get_first_node_in_group("terrain") != null


## The map has a `mining` shape (Hearthvale's mining half, the valley's side canyon).
static func _has_mining() -> bool:
	for s: Dictionary in Maps.read_layout(LayoutAnchors.layout_path).get("terrain", []):
		if s.get("type", "") == "mining":
			return true
	return false


func _enter_tree() -> void:
	QuarryBasinShape.load_from(LayoutAnchors.layout_path)
	BASIN_GENERATOR.configure(QuarryBasinShape.CANYON)
	var lo := QuarryBasinShape.MIN - Vector2.ONE * MARGIN
	var hi := QuarryBasinShape.MAX + Vector2.ONE * MARGIN
	_heights_origin = Vector2i(lo.floor())
	_heights_size = Vector2i(hi.ceil()) - _heights_origin + Vector2i.ONE
	area = AABB(Vector3(lo.x, BASIN_BOTTOM, lo.y), Vector3(hi.x - lo.x, 100.0, hi.y - lo.y))
	bedrock_y = BASIN_BEDROCK
	save_key = &"quarry_basin"
	assay_here = true
	folder = Worlds.folder(Worlds.current) if not Worlds.current.is_empty() else Worlds.root.path_join("basin_scratch")
	DirAccess.make_dir_recursive_absolute(folder)


func _ready() -> void:
	if not enabled(get_tree()):
		set_process(false)
		set_physics_process(false)
		queue_free()
		return
	live = self
	var t0 := Time.get_ticks_msec()
	_terrain3d = get_tree().get_first_node_in_group("terrain") as Terrain3D
	_sample_heights()
	var t1 := Time.get_ticks_msec()
	super._ready()
	var t2 := Time.get_ticks_msec()
	_cut_hole()
	var t3 := Time.get_ticks_msec()
	_dress_rim()
	_clear_pit()
	works = CanyonWorks.new()
	works.name = "CanyonWorks"
	works.basin = self
	add_child(works)
	dressing = CanyonFloor.new()
	dressing.name = "CanyonFloor"
	dressing.basin = self
	add_child(dressing)
	print("QuarryBasin: built in %d ms (heights %d, generator %d, hole %d, rest %d; %d terrain vertices cut, %d boulders, %d things put away)" % [
		Time.get_ticks_msec() - t0, t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t3, holes, boulders, put_away])


## A canyon project's need (Projects: "canyon:cave").
func need_met(need: StringName) -> bool:
	match need:
		&"canyon:cave":
			return cave_found
	return false


func to_dict() -> Dictionary:
	var d := super.to_dict()
	d["cave_found"] = cave_found
	d["seams_grown"] = _seams_grown.keys()
	return d


func from_dict(d: Dictionary) -> void:
	super.from_dict(d)
	cave_found = bool(d.get("cave_found", false))
	_seams_grown.clear()
	for i in d.get("seams_grown", []):
		_seams_grown[int(i)] = true


## Which marked seams have had their crystals grown (once each, when their ground first loads).
var _seams_grown := {}
var _seam_next := false  # one grew just now: try the next one next frame


## Crystals along each marked seam's face, so it glints from across the canyon: once its ground is
## loaded (then they're in the save, like the cave's).
func _grow_seams() -> void:
	_seam_next = false
	var faces: Array = _gen.get("seam_faces")
	for i in faces.size():
		if _seams_grown.has(i) or (faces[i] as Array).is_empty():
			continue
		var box := AABB()
		var first := true
		for row: Array in faces[i]:
			for p: Vector3 in row:
				box = AABB(p, Vector3.ZERO) if first else box.expand(p)
				first = false
		box = box.grow(1.5)
		var local := AABB(to_local(box.position), box.size)
		if not _tool.is_area_editable(AABB((local.position / voxel).floor(), (local.size / voxel).ceil())):
			continue
		var tried := {}
		for row: Array in faces[i]:
			var a: Vector3 = row[0]
			var b: Vector3 = row[1]
			var steps := maxi(ceili(a.distance_to(b) / 0.6), 1)
			for k in steps + 1:
				_grow_clusters(to_local(a.lerp(b, float(k) / steps)), 0.9, tried)
		_seams_grown[i] = true
		_seam_next = true
		return  # (one a frame: all eight at once held the game still for 2.5 s)


func _exit_tree() -> void:
	if live == self:
		live = null


## The heightmap over the basin, read before the hole is cut (get_height is NAN in a hole).
func _sample_heights() -> void:
	_heights.resize(_heights_size.x * _heights_size.y)
	var data := _terrain3d.data
	var top := -INF
	for z in _heights_size.y:
		for x in _heights_size.x:
			var h: float = data.get_height(Vector3(_heights_origin.x + x, 0.0, _heights_origin.y + z))
			h = 0.0 if is_nan(h) else h
			_heights[z * _heights_size.x + x] = h
			top = maxf(top, h)
	area.size.y = top + 6.0 - area.position.y


func _make_generator() -> Object:
	var gen: Object = BASIN_GENERATOR.new()
	gen.set("heights", _heights)
	gen.set("heights_origin", _heights_origin)
	gen.set("heights_size", _heights_size)
	if _gen:  # (the main thread's copy worked the grids out: the terrain's shares them)
		for g in ["grid_h", "grid_up", "grid_b", "grid_d"]:
			gen.set(g, _gen.get(g))
	gen.call("setup", BASIN_SEED)
	gen.set("voxel_size", voxel)
	return gen


## The voxels answer for a spot inside the outline and above their bedrock: the old mine's levels
## (y -40 and down, under the old quarry) are their own ground.
func covers(p: Vector3) -> bool:
	return p.y > bedrock_y - 4.0 and edge(p.x, p.z) > HOLE_IN


## How far (m) (x, z) is in from the outline (negative outside).
func edge(x: float, z: float) -> float:
	return _gen.call("edge_d", x, z) if _gen else QuarryBasinShape.edge_distance(x, z)


func _build() -> void:
	var t := VoxelLodTerrain.new()
	terrain = t
	t.name = "BasinGround"
	t.scale = Vector3.ONE * voxel
	var mesher := VoxelMesherTransvoxel.new()
	mesher.texturing_mode = VoxelMesherTransvoxel.TEXTURES_SINGLE_S4
	mesher.textures_ignore_air_voxels = true
	t.mesher = mesher
	var format := VoxelFormat.new()
	format.indices_depth = VoxelBuffer.DEPTH_8_BIT
	t.format = format
	t.generator = _make_generator()
	var stream := VoxelStreamSQLite.new()
	stream.database_path = ProjectSettings.globalize_path(folder.path_join(FILE))
	t.stream = stream
	t.voxel_bounds = AABB((area.position / voxel).floor(), (area.size / voxel).ceil())
	# all of LOD0's data kept in memory (dig anywhere, at once): streamed instead, digging somewhere
	# and then going ~100 m off left the levels of detail stuck, nothing loading round you again
	# (Voxel Tools 1.7; --basin-streaming to try it again)
	t.full_load_mode_enabled = "--basin-streaming" not in OS.get_cmdline_user_args()
	t.lod_count = 5
	t.lod_distance = 64.0  # (voxels: LOD0, with collision and digging, ~32 m round you)
	t.view_distance = 1100  # (voxels: the whole basin from the village)
	t.generate_collisions = true
	t.collision_lod_count = COLLISION_LODS
	t.collision_layer = 1
	t.collision_mask = 0
	_tune(t)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	ground_mat = mat
	t.material = mat
	t.set_meta("voxel_rock", self)
	add_child(t)
	_tool = t.get_voxel_tool()
	_viewer = VoxelViewer.new()
	_viewer.name = "VoxelViewer"
	_viewer.view_distance = 1100
	_viewer.process_mode = Node.PROCESS_MODE_ALWAYS  # (it rides on the player, who is held while it loads)
	add_child(_viewer)


## Perf settings to try from the command line (tools/basin_shots.gd): --basin-cache (keep generated
## blocks), --basin-clipbox (the clipbox streaming), --basin-lod-distance=N, --basin-view=N (voxels).
func _tune(t: VoxelLodTerrain) -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--basin-cache":
			t.cache_generated_blocks = true
		elif a == "--basin-clipbox":
			t.streaming_system = VoxelLodTerrain.STREAMING_SYSTEM_CLIPBOX
		elif a.begins_with("--basin-lod-distance="):
			t.lod_distance = float(a.get_slice("=", 1))
		elif a == "--basin-nocol":
			t.generate_collisions = false
		elif a.begins_with("--basin-col-delay="):
			t.collision_update_delay = int(a.get_slice("=", 1))
		elif a.begins_with("--basin-view="):
			t.view_distance = int(a.get_slice("=", 1))
	print("QuarryBasin: cache %s, streaming %d, lod distance %.0f, view %d" % [t.cache_generated_blocks, t.streaming_system, t.lod_distance, t.view_distance])


## The player carries the voxel viewer; held in the air only if the game starts in the basin, until
## the ground under them has collision.
func _place_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		_player = get_parent().get_node_or_null("Player") as Node3D
	if _player:
		_viewer.global_position = _player.global_position
		_held = covers(_player.global_position)
		if _held:
			_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		_held = false
	Ground.voxels = self


func _bring_dog() -> void:
	pass  # (Hearthvale's own dog follows you in: it asks Ground where the floor is)


## In the basin with no voxel ground loaded under you yet (you got there faster than it loads, or
## the game put you there), you wait in the air until it is; fallen through, you're put back on top.
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _player == null:
		return
	_follow(delta)
	if _held:
		_held_for += delta
		if _held_for > HOLD_MOST and not _starting:  # (it isn't coming: back to where there is some)
			_held = false
			_player.process_mode = Node.PROCESS_MODE_INHERIT
			_player.call("put_back", 1.0)
		return
	_held_for = 0.0
	_starting = false
	if _gen and (_seam_next or Engine.get_physics_frames() % 30 == 7):
		_grow_seams()
	var p := _player.global_position
	if not cave_found:
		var c: Vector4 = BASIN_GENERATOR.BASIN_CAVE_FLOOR[2]
		if p.distance_to(Vector3(c.x, c.y + 1.0, c.z)) < CAVE_FOUND_NEAR:
			cave_found = true
			SaveGame.mark_dirty()
			Projects.changed.emit()  # (the frames go up on the board)
	if not covers(p):
		# fell through the ground (no collision yet): catch them below the old mine's deepest level
		var deepest := FALL_CATCH_Y if Maps.current() == Maps.DEFAULT else bedrock_y - 4.0
		if p.y < deepest and edge(p.x, p.z) > HOLE_IN:
			if _player.call("put_back"):
				return
			_player.global_position = Vector3(p.x, height(p.x, p.z) + 1.0, p.z)
			_player.set("velocity", Vector3.ZERO)
			_player.reset_physics_interpolation()
			_hold()
	elif not _tool.is_area_editable(AABB((to_local(p) / voxel).floor() - Vector3(4, 6, 4), Vector3(8, 12, 8))) or _not_solid_yet(p):
		_hold()


func _follow(delta: float) -> void:
	_viewer.global_position = _viewer.global_position.move_toward(_player.global_position, viewer_speed * delta)


## There's ground in the voxels just under you, but nothing solid: its collision is still being made
## (you came faster than it, or it's behind after a lot of digging). You'd drop through what you see.
func _not_solid_yet(p: Vector3) -> bool:
	if _player.call("is_on_floor") or blocked(p + Vector3.UP * 0.5) or not (blocked(p + Vector3.DOWN * 0.7) or blocked(p + Vector3.DOWN * 0.2)):
		return false
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.9, p + Vector3.DOWN * 1.8, 1)
	return not preload("res://scripts/voxel_hill/voxel_hill.gd").ground_under(get_world_3d(), q)


## Crystals on the veins the cave cuts through: only round those veins (the hill's way, every voxel
## in the cave's box, is far too slow in a box this size).
func _grow_box(box: AABB) -> void:
	var t0 := Time.get_ticks_msec()
	var tried := {}
	for v: Array in _gen.call("veins"):
		var a: Vector3 = v[0]
		var b: Vector3 = v[1]
		var r: float = v[2]
		if not AABB(a, Vector3.ZERO).expand(b).grow(r + 1.0).intersects(box):
			continue
		var steps := maxi(ceili(a.distance_to(b) / 0.5), 1)
		for i in steps + 1:
			var p := a.lerp(b, float(i) / steps)
			if absf(float(_gen.call("cave_sdf", p))) < r + 1.0:
				_grow_clusters(to_local(p), r + 0.75, tried)
	print("QuarryBasin: cave crystals grown in %d ms" % (Time.get_ticks_msec() - t0))


## A bite: the grass and stones on it go too.
func _paint_fresh(spheres: Array[Vector4]) -> void:
	super._paint_fresh(spheres)
	if dressing:
		for s in spheres:
			dressing.clear(to_global(Vector3(s.x, s.y, s.z)), s.w + 0.25)


func _hold() -> void:
	_held = true
	_player.process_mode = Node.PROCESS_MODE_DISABLED


## The ground under `p` is loaded and has collision: from the untouched top, or (dug away above
## you, in a shaft or a tunnel) just under you.
func ground_ready(p: Vector3) -> bool:
	if not covers(p):
		return true  # (taken out of the basin while held: Terrain3D's ground)
	if not _tool.is_area_editable(AABB((to_local(p) / voxel).floor() - Vector3(8, 16, 8), Vector3(16, 32, 16))):
		return false
	var over := height(p.x, p.z)
	# (down in a tunnel the untouched top being solid says nothing of the floor under you)
	for top in ([Vector3(p.x, over + 4.0, p.z)] if p.y > over - 2.0 else []) + [p + Vector3.UP * 1.0]:
		var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 10.0, 1)
		if preload("res://scripts/voxel_hill/voxel_hill.gd").ground_under(get_world_3d(), q):  # (not the player held there while it loads)
			return true
	return false


# --- the join with Terrain3D --------------------------------------------------------------------

## Terrain3D's hole over the basin: every vertex more than HOLE_IN inside the outline.
func _cut_hole() -> void:
	var data := _terrain3d.data
	var grid: PackedFloat32Array = _gen.get("grid_d")
	# (the grid is a metre a cell; the land's vertices may be finer: each takes its nearest cell's)
	var step := _terrain3d.vertex_spacing
	var per := maxi(roundi(1.0 / step), 1)
	for z in _heights_size.y * per:
		for x in _heights_size.x * per:
			var gx := mini(roundi(x * step), _heights_size.x - 1)
			var gz := mini(roundi(z * step), _heights_size.y - 1)
			if grid[gz * _heights_size.x + gx] > HOLE_IN:
				data.set_control_hole(Vector3(_heights_origin.x + x * step, 0.0, _heights_origin.y + z * step), true)
				holes += 1
	data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
	var col: Object = _terrain3d.get_collision()
	if col:
		col.call("update", true)


## Boulders along the rim's foot, half sunk, over the line where the voxels meet the heightmap
## (not on the world's edge, where there's no Terrain3D, nor at the ramp's top).
func _dress_rim() -> void:
	var meshes: Array[Mesh] = []
	for path: String in BOULDERS:
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var n := scene.instantiate()
		var mi := n.find_children("*", "MeshInstance3D", true, false)
		if not mi.is_empty():
			meshes.append((mi[0] as MeshInstance3D).mesh)
		n.free()
	if meshes.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = BASIN_SEED
	var xforms: Array[Array] = []
	for m in meshes:
		xforms.append([])
	var ramp_top: Vector2 = BASIN_GENERATOR.RAMP[0]
	var outline := QuarryBasinShape.OUTLINE
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var along := b - a
		var steps := int(along.length() / BOULDER_STEP)
		for s in steps:
			var p := a + along * (s + rng.randf()) / steps
			var out := Vector2(along.y, -along.x).normalized()  # (the outline runs round clockwise: out is to its left)
			if edge(p.x + out.x, p.y + out.y) > 0.0:
				out = -out
			p += out * rng.randf_range(-0.2, 0.9)
			if not QuarryBasinShape.rimmed(p.x - out.x, p.y - out.y) or p.distance_to(ramp_top) < RAMP_CLEAR:
				continue
			var g: float = _terrain3d.data.get_height(Vector3(p.x, 0.0, p.y))
			if is_nan(g):
				g = height(p.x, p.y)
			var k := rng.randi() % meshes.size()
			var sc := rng.randf_range(0.9, 1.7)
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled(Vector3.ONE * sc)
			xforms[k].append(Transform3D(basis, Vector3(p.x, g - 0.35 * sc, p.y)))
	var rock := CanyonFloor.stone_material()  # (loose rock of the canyon's own)
	for k in meshes.size():
		if xforms[k].is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[k]
		mm.instance_count = xforms[k].size()
		for j in xforms[k].size():
			mm.set_instance_transform(j, xforms[k][j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RimBoulders%d" % k
		mmi.multimesh = mm
		mmi.material_override = rock
		add_child(mmi)
		mmi.global_transform = Transform3D.IDENTITY
		boulders += xforms[k].size()


# --- the pit ---------------------------------------------------------------------------------

## Puts away what stood where the pit is now (the old quarry and its dressing, nodes, props, lamps,
## grass): every thing under PIT_HOLDERS more than PIT_IN m inside the outline is hidden and taken
## out of the physics; multimeshes (grass, scattered stones) lose their instances in it.
func _clear_pit() -> void:
	var root := get_parent()
	for holder_name: String in PIT_HOLDERS:
		var holder := root.get_node_or_null(holder_name)
		if holder:
			_clear_under(holder)


func _clear_under(node: Node) -> void:
	for c in node.get_children():
		if c is MultiMeshInstance3D:
			_thin_multimesh(c as MultiMeshInstance3D)
			continue
		if c is Node3D and _in_pit((c as Node3D).global_position):
			_put_away(c as Node3D)
			continue
		_clear_under(c)


func _in_pit(p: Vector3) -> bool:
	return edge(p.x, p.z) > PIT_IN and p.y > BASIN_BOTTOM - 8.0


func _put_away(n: Node3D) -> void:
	n.visible = false
	n.process_mode = Node.PROCESS_MODE_DISABLED  # (its bodies leave the physics with it)
	put_away += 1


func _thin_multimesh(mmi: MultiMeshInstance3D) -> void:
	var mm := mmi.multimesh
	if mm == null or mm.instance_count == 0:
		return
	var keep: Array[int] = []
	var xf := mmi.global_transform
	for i in mm.instance_count:
		if not _in_pit(xf * mm.get_instance_transform(i).origin):
			keep.append(i)
	if keep.size() == mm.instance_count:
		return
	var copy := MultiMesh.new()
	copy.transform_format = mm.transform_format
	copy.use_colors = mm.use_colors
	copy.use_custom_data = mm.use_custom_data
	copy.mesh = mm.mesh
	copy.instance_count = keep.size()
	for j in keep.size():
		copy.set_instance_transform(j, mm.get_instance_transform(keep[j]))
		if mm.use_colors:
			copy.set_instance_color(j, mm.get_instance_color(keep[j]))
		if mm.use_custom_data:
			copy.set_instance_custom_data(j, mm.get_instance_custom_data(keep[j]))
	put_away += mm.instance_count - keep.size()
	mmi.multimesh = copy


# --- saving -------------------------------------------------------------------------------------

## A world's basin files (Worlds.reset wipes them with the save).
static func files(world_folder: String) -> Array[String]:
	var out: Array[String] = []
	for suffix in ["", "-wal", "-shm"]:
		out.append(world_folder.path_join(FILE + suffix))
	return out
