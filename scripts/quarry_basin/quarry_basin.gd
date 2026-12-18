class_name QuarryBasin
extends "res://scripts/voxel_hill/voxel_hill.gd"
## The Quarry Basin (plans/voxel-world.md §4b, H1): the voxel test hill's ground in Hearthvale's
## quarry corner (QuarryBasinShape), one VoxelLodTerrain you can dig anywhere, with the hill's
## layers, veins, ore crystals, cave, lamps (T) and XP tally (VoxelHill does all of that; this sets it
## up in the main game). Its ground starts as Terrain3D's heightmap there (BasinGenerator), so the
## quarry and everything laid out in it stand where they stood; Terrain3D gets a hole over it, and a
## rock rim rings it, meeting the heightmap exactly at the outline, with boulders over the join.
## You get in by a short timbered tunnel from the end of the quarry road.
##
## Saved with the world: the dug ground as modified blocks in <world>/basin_voxels.sqlite (written on
## every save), lamps, crystals and the dig tallies in the world's save.json ("quarry_basin").
## Hearthvale only; --no-basin leaves it out (the quarry corner as it was).

const BASIN_GENERATOR := preload("res://scripts/quarry_basin/basin_generator.gd")
const BASIN_SEED := 2027
## The voxels' box (m): the outline's box and a little, from well under the quarry floor to over
## Frostpeak's flank.
const BASIN_AREA := AABB(Vector3(-258.0, -36.0, -122.0), Vector3(196.0, 132.0, 294.0))
const BASIN_BEDROCK := -30.0
## Terrain3D's vertices more than this far in from the outline (m) are cut out (the hole).
const FALL_CATCH_Y := -110.0  # (below Mine.LEVEL_Y's deepest level, -80)
const HOLE_IN := 0.5
## The sampled heightmap: a metre past the voxels' box all round.
const HEIGHTS_ORIGIN := Vector2i(-264, -128)  # (the outline's box and the generator's skirt, and a bit)
const HEIGHTS_SIZE := Vector2i(214, 308)
const FILE := "basin_voxels.sqlite"
const BOULDERS := ["res://models/frostveil/boulder_b.glb", "res://models/frostveil/boulders.glb", "res://models/scenery/boulder_big.glb"]
## Boulders along the rim's foot: one every so many metres, and kept this far from the tunnel's mouth.
const BOULDER_STEP := 2.6
const MOUTH_CLEAR := 4.5
const TIMBER := Color(0.4, 0.28, 0.17)
const FRAME_STEP := 1.7

var _terrain3d: Terrain3D
var _heights := PackedFloat32Array()
var holes := 0  # Terrain3D vertices cut out (tests)
var boulders := 0
var frames := 0


static func enabled(tree: SceneTree) -> bool:
	return ClassDB.class_exists("VoxelLodTerrain") and not "--no-basin" in OS.get_cmdline_user_args() \
		and Maps.current() == Maps.DEFAULT and tree.get_first_node_in_group("terrain") != null


func _enter_tree() -> void:
	area = BASIN_AREA
	bedrock_y = BASIN_BEDROCK
	save_key = &"quarry_basin"
	folder = Worlds.folder(Worlds.current) if not Worlds.current.is_empty() else Worlds.root.path_join("basin_scratch")
	DirAccess.make_dir_recursive_absolute(folder)


func _ready() -> void:
	if not enabled(get_tree()):
		set_process(false)
		set_physics_process(false)
		queue_free()
		return
	var t0 := Time.get_ticks_msec()
	_terrain3d = get_tree().get_first_node_in_group("terrain") as Terrain3D
	_sample_heights()
	super._ready()
	_cut_hole()
	_dress_rim()
	_timber_tunnel()
	print("QuarryBasin: built in %d ms (%d terrain vertices cut, %d boulders, %d frames)" % [Time.get_ticks_msec() - t0, holes, boulders, frames])


## The heightmap over the basin, read before the hole is cut (get_height is NAN in a hole).
func _sample_heights() -> void:
	_heights.resize(HEIGHTS_SIZE.x * HEIGHTS_SIZE.y)
	var data := _terrain3d.data
	for z in HEIGHTS_SIZE.y:
		for x in HEIGHTS_SIZE.x:
			var h: float = data.get_height(Vector3(HEIGHTS_ORIGIN.x + x, 0.0, HEIGHTS_ORIGIN.y + z))
			_heights[z * HEIGHTS_SIZE.x + x] = 0.0 if is_nan(h) else h


func _make_generator() -> Object:
	var gen: Object = BASIN_GENERATOR.new()
	gen.set("heights", _heights)
	gen.set("heights_origin", HEIGHTS_ORIGIN)
	gen.set("heights_size", HEIGHTS_SIZE)
	if _gen:  # (the main thread's copy worked the grids out: the terrain's shares them)
		for g in ["grid_h", "grid_up", "grid_b"]:
			gen.set(g, _gen.get(g))
	gen.call("setup", BASIN_SEED)
	gen.set("voxel_size", VOXEL)
	return gen


## The voxels answer for a spot inside the outline and above their bedrock: the old mine's levels
## (y -40 and down, under the quarry) are their own ground.
func covers(p: Vector3) -> bool:
	return p.y > bedrock_y - 4.0 and QuarryBasinShape.edge_distance(p.x, p.z) > HOLE_IN


func _build() -> void:
	var t := VoxelLodTerrain.new()
	terrain = t
	t.name = "BasinGround"
	t.scale = Vector3.ONE * VOXEL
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
	t.voxel_bounds = AABB((area.position / VOXEL).floor(), (area.size / VOXEL).ceil())
	# all of LOD0's data kept in memory (dig anywhere, at once): streamed instead, digging somewhere
	# and then going ~100 m off left the levels of detail stuck, nothing loading round you again
	# (Voxel Tools 1.7; --basin-streaming to try it again)
	t.full_load_mode_enabled = "--basin-streaming" not in OS.get_cmdline_user_args()
	t.lod_count = 5
	t.lod_distance = 64.0  # (voxels: LOD0, with collision and digging, ~32 m round you)
	t.view_distance = 1100  # (voxels: the whole basin from the village)
	t.generate_collisions = true
	t.collision_lod_count = 1
	t.collision_layer = 1
	t.collision_mask = 0
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	t.material = mat
	t.set_meta("voxel_rock", self)
	add_child(t)
	_tool = t.get_voxel_tool()
	_viewer = VoxelViewer.new()
	_viewer.name = "VoxelViewer"
	_viewer.view_distance = 1100
	_viewer.process_mode = Node.PROCESS_MODE_ALWAYS  # (it rides on the player, who is held while it loads)
	add_child(_viewer)


## The player carries the voxel viewer; held in the air only if the game starts in the basin, until
## the ground under them has collision.
func _place_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player == null:
		_player = get_parent().get_node_or_null("Player") as Node3D
	if _player:
		_viewer.reparent(_player, false)
		_viewer.position = Vector3.ZERO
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
	if _player == null or _held:
		return
	var p := _player.global_position
	if not covers(p):
		# fell through the ground (no collision yet): catch them below the old mine's deepest level
		if p.y < FALL_CATCH_Y and QuarryBasinShape.edge_distance(p.x, p.z) > HOLE_IN:
			_player.global_position = Vector3(p.x, height(p.x, p.z) + 1.0, p.z)
			_player.set("velocity", Vector3.ZERO)
			_player.reset_physics_interpolation()
			_hold()
	elif not _tool.is_area_editable(AABB((to_local(p) / VOXEL).floor() - Vector3(4, 6, 4), Vector3(8, 12, 8))):
		_hold()


## Crystals on the veins the cave cuts through: only round those veins (the hill's way, every voxel
## in the cave's box, is far too slow in a box this size).
func _grow_box(box: AABB) -> void:
	var t0 := Time.get_ticks_msec()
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
				_grow_clusters(to_local(p), r + 0.75)
	print("QuarryBasin: cave crystals grown in %d ms" % (Time.get_ticks_msec() - t0))


func _hold() -> void:
	_held = true
	_player.process_mode = Node.PROCESS_MODE_DISABLED


## The ground under `p` is loaded and has collision: from the untouched top, or (dug away above
## you, in a shaft or a tunnel) just under you.
func ground_ready(p: Vector3) -> bool:
	if not covers(p):
		return true  # (taken out of the basin while held: Terrain3D's ground)
	if not _tool.is_area_editable(AABB((to_local(p) / VOXEL).floor() - Vector3(8, 16, 8), Vector3(16, 32, 16))):
		return false
	var space := get_world_3d().direct_space_state
	for top in [Vector3(p.x, height(p.x, p.z) + 4.0, p.z), p + Vector3.UP * 1.0]:
		var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 10.0, 1)
		if not space.intersect_ray(q).is_empty():
			return true
	return false


# --- the join with Terrain3D --------------------------------------------------------------------

## Terrain3D's hole over the basin: every vertex more than HOLE_IN inside the outline.
func _cut_hole() -> void:
	var data := _terrain3d.data
	var lo := Vector2i(QuarryBasinShape.MIN.floor())
	var hi := Vector2i(QuarryBasinShape.MAX.ceil())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if QuarryBasinShape.edge_distance(x, z) > HOLE_IN:
				data.set_control_hole(Vector3(x, 0.0, z), true)
				holes += 1
	data.update_maps(Terrain3DRegion.TYPE_CONTROL, true, false)
	var col: Object = _terrain3d.get_collision()
	if col:
		col.call("update", true)


## Boulders along the rim's foot, half sunk, over the line where the voxels meet the heightmap
## (not on the world's edge, where there's no rim, nor in the tunnel's mouth).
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
	var mouth := Vector2(BASIN_GENERATOR.TUNNEL_FLOOR[1].x, BASIN_GENERATOR.TUNNEL_FLOOR[1].z)
	var outline := QuarryBasinShape.OUTLINE
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var along := b - a
		var steps := int(along.length() / BOULDER_STEP)
		for s in steps:
			var p := a + along * (s + rng.randf()) / steps
			var out := Vector2(along.y, -along.x).normalized()  # (the outline runs round clockwise: out is to its left)
			if QuarryBasinShape.edge_distance(p.x + out.x, p.y + out.y) > 0.0:
				out = -out
			p += out * rng.randf_range(-0.2, 0.9)
			if not QuarryBasinShape.rimmed(p.x - out.x, p.y - out.y) or p.distance_to(mouth) < MOUTH_CLEAR:
				continue
			var g: float = _terrain3d.data.get_height(Vector3(p.x, 0.0, p.y))
			if is_nan(g):
				g = height(p.x, p.y)
			var k := rng.randi() % meshes.size()
			var sc := rng.randf_range(0.9, 1.7)
			var basis := Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled(Vector3.ONE * sc)
			xforms[k].append(Transform3D(basis, Vector3(p.x, g - 0.35 * sc, p.y)))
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
		add_child(mmi)
		mmi.global_transform = Transform3D.IDENTITY
		boulders += xforms[k].size()


# --- the tunnel in ------------------------------------------------------------------------------

## Timber frames along the tunnel (two posts and a cap, every FRAME_STEP m), a heavier portal at the
## mouth, and two lamps.
func _timber_tunnel() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = TIMBER
	wood.roughness = 1.0
	var floors: Array[Vector3] = BASIN_GENERATOR.TUNNEL_FLOOR
	var r: float = BASIN_GENERATOR.TUNNEL_R
	var holder := Node3D.new()
	holder.name = "TunnelTimbers"
	add_child(holder)
	var walked := 0.0
	var next := 0.0
	for i in range(1, floors.size() - 1):
		var a := floors[i]
		var b := floors[i + 1]
		var seg := Vector2(b.x - a.x, b.z - a.z).length()
		while next <= walked + seg:
			var t := (next - walked) / seg
			var at := a.lerp(b, t)
			_frame(holder, wood, at, Vector3(b.x - a.x, 0.0, b.z - a.z).normalized(), r, next == 0.0)
			next += FRAME_STEP
		walked += seg
	# lamps: one just inside the mouth, one at the bottom (on the posts' caps' level, on the wall)
	var dir := (floors[2] - floors[1]).normalized()
	var side := Vector3(dir.z, 0.0, -dir.x)
	for f in [0.18, 0.85]:
		var at := floors[1].lerp(floors[2], f)
		var lamp := place_lamp(at + Vector3.UP * (r / 1.6 + 0.7) + side * (r * 0.8), -side)
		lamps.erase(lamp)  # (the tunnel's own: not saved, not taken up with T)
		for body in lamp.find_children("*", "StaticBody3D", true, false):
			body.queue_free()


func _frame(holder: Node3D, wood: Material, floor_at: Vector3, dir: Vector3, r: float, portal: bool) -> void:
	var side := Vector3(dir.z, 0.0, -dir.x)
	var c := floor_at + Vector3.UP * r / 1.6  # the passage's middle
	var post_x := r * 0.83
	var post_floor := c.y - (r / 1.6) * sqrt(maxf(1.0 - pow(post_x / r, 2.0), 0.0))
	var cap_y := c.y + r / 1.25 * sqrt(maxf(1.0 - pow(post_x / r, 2.0), 0.0)) - 0.12
	var thick := 0.24 if portal else 0.17
	var basis := Basis.looking_at(dir)
	for sgn in [-1.0, 1.0]:
		var post := _part(holder, _box(Vector3(thick, cap_y - post_floor + 0.3, thick)), wood, Vector3.ZERO)
		post.global_transform = Transform3D(basis.rotated(dir, sgn * 0.06), Vector3(c.x, (post_floor + cap_y) * 0.5 - 0.15, c.z) + side * sgn * post_x)
	var cap := _part(holder, _box(Vector3(post_x * 2.0 + 0.6, thick * 1.1, thick)), wood, Vector3.ZERO)
	cap.global_transform = Transform3D(basis, Vector3(c.x, cap_y + thick * 0.5, c.z))
	if portal:  # a sill under the threshold, over the join with the road
		var sill := _part(holder, _box(Vector3(post_x * 2.0, 0.08, 0.6)), wood, Vector3.ZERO)
		sill.global_transform = Transform3D(basis, Vector3(c.x, floor_at.y + 0.02, c.z))
	frames += 1


# --- saving -------------------------------------------------------------------------------------

## A world's basin files (Worlds.reset wipes them with the save).
static func files(world_folder: String) -> Array[String]:
	var out: Array[String] = []
	for suffix in ["", "-wal", "-shm"]:
		out.append(world_folder.path_join(FILE + suffix))
	return out
