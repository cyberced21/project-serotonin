extends VoxelGeneratorScript
## The voxel mine level's rock (plans/voxel-spike.md, part 2): solid rock with the open cells of
## the level's map (MineLayout) carved out as rounded tunnels, and ore veins through it as voxel
## data (CHANNEL_INDICES: VoxelMineLevel.ORE_* = OreWall's ore kinds). Signed distance in voxels,
## negative inside the rock. Runs on the voxel engine's threads: plain maths and noise only, and
## nothing here changes after the terrain is made (VoxelMineLevel makes a new one to change it).
##
## Level space: x and z in metres from the map's corner, y up from the floor (as MineLevel); the
## terrain under the level is scaled to VOXEL_SIZE, so voxel v is at v * VOXEL_SIZE.

const SDF := VoxelBuffer.CHANNEL_SDF
const INDICES := VoxelBuffer.CHANNEL_INDICES
const CELL := 4.0
const HEIGHT := 4.0

var voxel_size := 0.5
var level := 0
## The open cells when the terrain was made (cell -> kind, a MineLayout character).
var open: Dictionary[Vector2i, String] = {}
## The ores a vein can be here (OreWall kinds), picked from by a slow noise.
var ore_kinds: Array[int] = [1]
## The shaft up from the way in (level 1's "E"): its half width and how far up it goes.
var shaft_half := 1.3
var shaft_height := 7.0

var _rough := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _vein := FastNoiseLite.new()
var _patch := FastNoiseLite.new()
var _kind := FastNoiseLite.new()
var _pocket := FastNoiseLite.new()


func setup(seed_: int) -> void:
	_rough.seed = seed_
	_rough.frequency = 0.28
	_rough.fractal_octaves = 2
	_detail.seed = seed_ + 1
	_detail.frequency = 1.1
	_vein.seed = seed_ + 2
	_vein.frequency = 0.16
	_vein.fractal_octaves = 1
	_patch.seed = seed_ + 3
	_patch.frequency = 0.12
	_kind.seed = seed_ + 4
	_kind.frequency = 0.05
	_pocket.seed = seed_ + 5
	_pocket.frequency = 0.35


func _get_used_channels_mask() -> int:
	return (1 << SDF) | (1 << INDICES)


## The air of the open cells at `p` (level space, m): negative inside a tunnel. The rounded box of
## each open cell near p, reaching into the open cells beside it so they join up.
func air(p: Vector3) -> float:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var best := 1e9
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var k: String = open.get(c + Vector2i(dx, dz), "")
			if k != "":
				best = minf(best, cell_air(p, c + Vector2i(dx, dz), k))
	return best


func cell_air(p: Vector3, c: Vector2i, k: String) -> float:
	var room := k in ["C", "K", "S"]
	var inset := 0.2 if room else 0.5
	var x0 := c.x * CELL + (-1.2 if open.has(c + Vector2i(-1, 0)) else inset)
	var x1 := (c.x + 1) * CELL - (-1.2 if open.has(c + Vector2i(1, 0)) else inset)
	var z0 := c.y * CELL + (-1.2 if open.has(c + Vector2i(0, -1)) else inset)
	var z1 := (c.y + 1) * CELL - (-1.2 if open.has(c + Vector2i(0, 1)) else inset)
	var top := HEIGHT + (0.5 if room else 0.0)
	var d := _round_box(p, Vector3(x0, -0.6, z0), Vector3(x1, top, z1), 1.0)
	d = maxf(d, -p.y)  # the floor is flat at 0
	if k == "E" and level == 0:  # the shaft up to the quarry, over the middle
		var m := Vector3((c.x + 0.5) * CELL, 0.0, (c.y + 0.5) * CELL)
		var s := _round_box(p, m + Vector3(-shaft_half, HEIGHT - 1.0, -shaft_half),
			m + Vector3(shaft_half, HEIGHT + shaft_height, shaft_half), 0.3)
		d = minf(d, s)
	return d


static func _round_box(p: Vector3, lo: Vector3, hi: Vector3, r: float) -> float:
	var c := (lo + hi) * 0.5
	var h := (hi - lo) * 0.5 - Vector3.ONE * r
	var q := (p - c).abs() - h
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - r


## The rock's signed distance at `p` (m): the tunnels, roughened (less near the floor, so it stays
## walkable).
func rock(p: Vector3) -> float:
	var a := air(p)
	if a > 3.0:
		return -a  # deep in the rock: no need for the detail
	var amount := lerpf(0.08, 1.0, clampf(p.y / 0.9, 0.0, 1.0))
	return -a + (_rough.get_noise_3dv(p) * 0.38 + _detail.get_noise_3dv(p) * 0.07) * amount


## What the rock is at `p`: 0 plain rock, else an ore kind (OreWall.ORES index). A vein is a thin
## sheet (where a noise crosses zero) broken into patches; here and there a pocket.
func ore(p: Vector3) -> int:
	var v := absf(_vein.get_noise_3dv(p))
	var pocket := _pocket.get_noise_3dv(p) > 0.72
	if not pocket and (v > 0.05 or _patch.get_noise_3dv(p) < -0.05):
		return 0
	var k := (_kind.get_noise_3dv(p) * 0.5 + 0.5) * ore_kinds.size()
	return ore_kinds[clampi(int(k), 0, ore_kinds.size() - 1)]


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	var size := buffer.get_size()
	var step := 1 << lod
	for z in size.z:
		for x in size.x:
			for y in size.y:
				var p := Vector3(origin + Vector3i(x, y, z) * step) * voxel_size
				var d := rock(p)
				buffer.set_voxel_f(d / voxel_size, x, y, z, SDF)
				if d < 0.6:  # (ore only matters in and at the rock)
					buffer.set_voxel(ore(p), x, y, z, INDICES)
