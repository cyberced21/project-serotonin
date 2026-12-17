extends VoxelGeneratorScript
## The test hill's ground (plans/voxel-world.md, phase 1): a meadow with one hill on it, steeper on
## its east side, in layers that get harder the deeper you go below the surface:
##   0 soil (a metre or so: grass on top), 1 sandstone, 2 limestone, 3 granite (the hill's core).
## Depth is measured down from the surface straight above, so tunnelling sideways into the hill takes
## you through sandstone into limestone and on to granite as the hill rises over you.
## Signed distance (SDF: negative inside the ground) in voxels, the layer in CHANNEL_INDICES.
## Runs on the voxel engine's threads: plain maths and noise only, nothing changes after setup().
## World space: the terrain is scaled to `voxel_size`, so voxel v is at v * voxel_size metres.

const SDF := VoxelBuffer.CHANNEL_SDF
const INDICES := VoxelBuffer.CHANNEL_INDICES
const SOIL := 0
const SANDSTONE := 1
const LIMESTONE := 2
const GRANITE := 3

var voxel_size := 0.5
## The hill's middle (m) and its height and radius.
var hill_center := Vector2(10.0, 0.0)
var hill_height := 28.0
var hill_radius := 42.0
## How far out (m, along x or z) the ground is dead flat at height 0 (VoxelHill's meadow plane).
var edge_flat := 92.0

var _lump := FastNoiseLite.new()
var _meadow := FastNoiseLite.new()
var _depth := FastNoiseLite.new()


func setup(seed_: int) -> void:
	_lump.seed = seed_
	_lump.frequency = 0.03
	_lump.fractal_octaves = 3
	_meadow.seed = seed_ + 1
	_meadow.frequency = 0.05
	_depth.seed = seed_ + 2
	_depth.frequency = 0.08
	_depth.fractal_octaves = 2


func _get_used_channels_mask() -> int:
	return (1 << SDF) | (1 << INDICES)


## The ground's height at (x, z) in metres.
func height(x: float, z: float) -> float:
	var d := Vector2(x, z) - hill_center
	d.x *= 1.7 if d.x > 0.0 else 1.0  # the east side is steeper: a face to tunnel into
	d.y *= 1.15
	var r := d.length() / hill_radius
	var dome := hill_height * exp(-r * r * 2.2)
	var shoulder := 7.0 * exp(-(Vector2(x, z) - hill_center - Vector2(-24.0, 20.0)).length_squared() / 300.0)
	var lumps := _lump.get_noise_2d(x, z) * 3.5 * clampf(dome / 6.0, 0.0, 1.0)
	# the meadow's ripple dies away toward the edge of the voxels, where a flat plane carries on
	var edge := 1.0 - smoothstep(edge_flat - 14.0, edge_flat, maxf(absf(x), absf(z)))
	return dome + shoulder + lumps + _meadow.get_noise_2d(x, z) * 0.6 * edge


## Where each layer ends, as depth below the surface (m): [soil, sandstone, limestone]. Soil thins
## out on steep ground, so cliffs and steep faces show their rock.
func boundaries(x: float, z: float) -> Vector3:
	var n := _depth.get_noise_2d(x, z)
	var gx := height(x + 0.5, z) - height(x - 0.5, z)
	var gz := height(x, z + 0.5) - height(x, z - 0.5)
	var up := 1.0 / sqrt(1.0 + gx * gx + gz * gz)  # the surface normal's y
	var soil := (1.0 + n * 0.35) * smoothstep(0.62, 0.8, up)
	return Vector3(soil, 5.0 + n * 1.6, 13.0 + n * 3.0)


## The layer at depth `depth` below the surface (m), with the column's boundaries `b`.
## (The air just over the surface takes the layer just under it: the mesher blends the voxels
## either side of the surface, and air marked soil over bare rock drew a brick-like grid of
## earth and stone on steep faces.)
static func layer_at(depth: float, b: Vector3) -> int:
	depth = maxf(depth, 0.0)
	if depth < b.x and b.x > 0.05:
		return SOIL
	if depth < b.y:
		return SANDSTONE
	if depth < b.z:
		return LIMESTONE
	return GRANITE


## The layer of the untouched ground at `p` (m), for tests and the bench.
func layer(p: Vector3) -> int:
	return layer_at(height(p.x, p.z) - p.y, boundaries(p.x, p.z))


func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	var size := buffer.get_size()
	var step := 1 << lod
	var vs := voxel_size * step
	var n := size.x * size.z
	var hs := PackedFloat32Array()
	var slope := PackedFloat32Array()
	hs.resize(n)
	slope.resize(n)
	var bs: Array[Vector3] = []
	bs.resize(n)
	var hmin := 1e9
	var hmax := -1e9
	for z in size.z:
		for x in size.x:
			var wx := (origin.x + x * step) * voxel_size
			var wz := (origin.z + z * step) * voxel_size
			var h := height(wx, wz)
			var gx := (height(wx + 0.5, wz) - height(wx - 0.5, wz))
			var gz := (height(wx, wz + 0.5) - height(wx, wz - 0.5))
			var i := z * size.x + x
			hs[i] = h
			slope[i] = 1.0 / sqrt(1.0 + gx * gx + gz * gz)  # (y - h) * this ~ the true distance
			bs[i] = boundaries(wx, wz)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
	var y0 := origin.y * voxel_size
	var y1 := (origin.y + (size.y - 1) * step) * voxel_size
	if y0 > hmax + 2.0:
		buffer.fill_f(4.0, SDF)  # all air
		return
	var deep := y1 < hmin - 2.0
	if deep:
		buffer.fill_f(-4.0, SDF)
	for z in size.z:
		for x in size.x:
			var i := z * size.x + x
			var h := hs[i]
			var b := bs[i]
			for y in size.y:
				var wy := (origin.y + y * step) * voxel_size
				if not deep:
					buffer.set_voxel_f(clampf((wy - h) * slope[i] / vs, -4.0, 4.0), x, y, z, SDF)
				if wy < h + 0.6:
					buffer.set_voxel(layer_at(h - wy, b), x, y, z, INDICES)
