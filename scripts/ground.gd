class_name Ground
extends RefCounted
## Which ground is under a point (plans/voxel-world.md §4b, H1): the voxel ground where it covers
## (the Quarry Basin in Hearthvale, or all of the voxel test hill), else Terrain3D, or the Veiled
## Hollow's floor in the cave. Only the player, the dog, lamps and drops ask through here; the rest
## of the world asks Terrain3D, which has a hole over the basin.

## The live voxel ground (VoxelHill or QuarryBasin): it sets this itself.
static var voxels: Node3D
static var _terrain: Terrain3D


## The voxel ground at `p` (world), or null where it's Terrain3D's.
static func voxels_at(p: Vector3) -> Node3D:
	if voxels == null or not is_instance_valid(voxels) or not voxels.is_inside_tree():
		return null
	return voxels if voxels.call("covers", p) else null


## The floor under `p` (world): on voxel ground the dug floor (a tunnel's, not the hill's top over
## it), in the Hollow the cave's, else the heightmap's. NAN where there's none in reach (voxel
## ground not loaded there yet, or off the map).
static func floor_or_nan(p: Vector3, terrain: Terrain3D = null) -> float:
	var v := voxels_at(p)
	if v:
		return v.call("floor_near", p)
	var cave := VeiledHollow.floor_at(p)
	if not is_nan(cave):
		return cave
	var t := terrain if terrain else _find_terrain()
	return t.data.get_height(p) if t and t.data else NAN


## The ground's height at (x, z) as laid out, before any digging: the map's, and where to put
## something down when the voxels there aren't loaded. NAN off the map.
static func untouched_height(p: Vector3, terrain: Terrain3D = null) -> float:
	var v := voxels_at(p)
	if v:
		return v.call("height", p.x, p.z)
	var t := terrain if terrain else _find_terrain()
	return t.data.get_height(p) if t and t.data else NAN


## Solid voxel ground at `p` (world): rock in the way. False off the voxels.
static func blocked(p: Vector3) -> bool:
	var v := voxels_at(p)
	return v != null and v.call("blocked", p)


static func _find_terrain() -> Terrain3D:
	if _terrain == null or not is_instance_valid(_terrain):
		var tree := Engine.get_main_loop() as SceneTree
		_terrain = tree.get_first_node_in_group("terrain") as Terrain3D if tree else null
	return _terrain
