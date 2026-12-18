extends "res://scripts/voxel_hill/hill_generator.gd"
## The Quarry Basin's ground (plans/voxel-world.md §4b, H1): the test hill's layers, veins, crystals
## and cave, on the ground Terrain3D's heightmap has there (sampled once into `heights` before
## Terrain3D's hole is cut), so everything laid out in the quarry corner still stands where it
## stood. Round the edge a rock rim rises (RIM_*): at the outline itself it's exactly the
## heightmap's height, so the join with Terrain3D is a line at the rim's foot, covered by rocks.
## Outside the outline the voxels sink just under the heightmap (Terrain3D draws there).
## The tunnel in (TUNNEL) is a passage like the cave's, through the rim from the quarry road.
## Runs on the voxel engine's threads: `heights` is only read.

const Shape := preload("res://scripts/quarry_basin/quarry_basin_shape.gd")
## The rim: how high (m, with RIM_VARY of noise), its outer face's rise (m in from the outline),
## the crest's far edge, and where it's back down to the heightmap.
const RIM_H := 8.0
const RIM_VARY := 3.0
const RIM_RISE := 2.5
const RIM_CREST := 3.8
const RIM_W := 8.0
## How deep the voxels sink under the heightmap outside the outline (m), from how far out, and
## over how far. Not right at the outline: Terrain3D drops every 1 m cell that touches its hole, so
## up to ~1.4 m out the voxels are the only ground drawn and must stay on the heightmap (sunk at
## once, they left a dark trench along the seam).
const SINK := 3.0
const SINK_FROM := 2.0
const SINK_W := 2.0
## Just under the heightmap outside (m), so the two grounds don't flicker where both draw.
const TUCK := 0.04
## Past the sunk skirt the voxels are air: the terrain's bounds round out to whole chunks (to x 0
## and further), and ground out there would stand in Terrain3D's way. On the world's west edge
## (no rim, no Terrain3D past it) they stop at the outline.
const SKIRT := SINK_FROM + SINK_W + 2.0
const NONE := -1000.0
## The tunnel in from the quarry road: its line (m, floor height + TUNNEL_R / 1.6 so the floor is
## at the given y) and radius. Its mouth sits on the outline beside the road's end (≈ -65, 61).
const TUNNEL_R := 2.1
## The floor heights at the tunnel's points (m): level at the mouth, then down to the quarry's
## first terrace.
const TUNNEL_FLOOR: Array[Vector3] = [
	Vector3(-63.0, 26.0, 64.8),
	Vector3(-66.8, 26.0, 65.6),
	Vector3(-73.6, 21.05, 71.6),
	Vector3(-74.6, 21.0, 72.5),
]
## The cave: in from the basin's west floor under Frostpeak's west flank, down to a chamber.
const BASIN_CAVE_FLOOR: Array[Vector4] = [  # (x, floor y over the ground at its mouth, z, radius)
	Vector4(-160.0, -0.2, -20.0, 1.6),
	Vector4(-153.0, -1.2, -26.0, 1.7),
	Vector4(-146.0, -3.0, -31.0, 1.8),
	Vector4(-139.0, -4.6, -37.0, 1.9),
	Vector4(-133.0, -5.4, -43.0, 3.6),
	Vector4(-128.0, -5.4, -47.0, 4.2),
]

## The heightmap over the sampled box (m, a vertex a metre): heights[(z - origin.y) * size.x + x - origin.x].
var heights := PackedFloat32Array()
var heights_origin := Vector2i(-258, -122)
var heights_size := Vector2i(200, 294)
var _rim := FastNoiseLite.new()
## Worked out once in setup() over the heightmap's box, a vertex a metre (QuarryBasin shares them
## between its two generators): the ground's height with the rim, the surface normal's y, and the
## three layer boundaries (HillGenerator.boundaries). Blocks read these, not the noise.
var grid_h := PackedFloat32Array()
var grid_up := PackedFloat32Array()
var grid_b := PackedVector3Array()
## Vein segments by BIN m square (x, z): which ones reach into it.
const BIN := 16.0
var _bins: Dictionary[Vector2i, PackedInt32Array] = {}


func setup(seed_: int) -> void:
	_rim.seed = seed_ + 11
	_rim.frequency = 0.045
	_rim.fractal_octaves = 3
	vein_area = Rect2(Shape.MIN.x + 10.0, Shape.MIN.y + 10.0, Shape.MAX.x - Shape.MIN.x - 20.0, Shape.MAX.y - Shape.MIN.y - 20.0)
	vein_scale = 9.0
	var tunnel: Array[Vector4] = []
	for f in TUNNEL_FLOOR:
		tunnel.append(Vector4(f.x, f.y + TUNNEL_R / 1.6, f.z, TUNNEL_R))
	var cave: Array[Vector4] = []
	var mouth := heightmap(BASIN_CAVE_FLOOR[0].x, BASIN_CAVE_FLOOR[0].z)
	for c in BASIN_CAVE_FLOOR:
		cave.append(Vector4(c.x, mouth + c.y + c.w / 1.6, c.z, c.w))
	passages = [cave, tunnel]
	passage_wobble = PackedFloat32Array([0.35, 0.08])
	_depth.seed = seed_ + 2  # (as HillGenerator.setup sets it: the grids need it first)
	_depth.frequency = 0.08
	_depth.fractal_octaves = 2
	if grid_h.size() != heights_size.x * heights_size.y:
		_make_grids()
	super.setup(seed_)
	_bin_veins()


func _make_grids() -> void:
	var n := heights_size.x * heights_size.y
	grid_h.resize(n)
	grid_up.resize(n)
	grid_b.resize(n)
	for z in heights_size.y:
		for x in heights_size.x:
			var wx := float(heights_origin.x + x)
			var wz := float(heights_origin.y + z)
			var d := Shape.edge_distance(wx, wz)
			grid_h[z * heights_size.x + x] = NONE if d < -SKIRT or (d < 0.0 and not Shape.rimmed(wx, wz)) else heights[z * heights_size.x + x] + rim(wx, wz, d)
	for z in heights_size.y:
		for x in heights_size.x:
			var i := z * heights_size.x + x
			var gx := (grid_h[i + 1 if x + 1 < heights_size.x else i] - grid_h[i - 1 if x > 0 else i]) * 0.5
			var gz := (grid_h[i + heights_size.x if z + 1 < heights_size.y else i] - grid_h[i - heights_size.x if z > 0 else i]) * 0.5
			var up := 1.0 / sqrt(1.0 + gx * gx + gz * gz)
			grid_up[i] = up
			var dn := _depth.get_noise_2d(heights_origin.x + x, heights_origin.y + z)
			grid_b[i] = Vector3((1.0 + dn * 0.35) * smoothstep(0.62, 0.8, up), 5.0 + dn * 1.6, 13.0 + dn * 3.0)


func _bin_veins() -> void:
	_bins.clear()
	for s in _seg_a.size():
		var box := AABB(_seg_a[s], Vector3.ZERO).expand(_seg_b[s]).grow(_seg_info[s].x + 0.5)
		for bz in range(floori(box.position.z / BIN), floori(box.end.z / BIN) + 1):
			for bx in range(floori(box.position.x / BIN), floori(box.end.x / BIN) + 1):
				var k := Vector2i(bx, bz)
				if not _bins.has(k):
					_bins[k] = PackedInt32Array()
				_bins[k].append(s)


## The heightmap's height at (x, z) (m): bilinear between its vertices, as Terrain3D draws it.
func heightmap(x: float, z: float) -> float:
	var fx := clampf(x - heights_origin.x, 0.0, heights_size.x - 1.001)
	var fz := clampf(z - heights_origin.y, 0.0, heights_size.y - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var i := iz * heights_size.x + ix
	if heights.size() < heights_size.x * heights_size.y:
		return 0.0
	var a := lerpf(heights[i], heights[i + 1], tx)
	var b := lerpf(heights[i + heights_size.x], heights[i + heights_size.x + 1], tx)
	return lerpf(a, b, tz)


## The rim's height over the heightmap `d` m in from the outline (negative: sunk, outside it).
func rim(x: float, z: float, d: float) -> float:
	if d <= 0.0:
		return -TUCK * smoothstep(0.0, 0.3, -d) - SINK * smoothstep(SINK_FROM, SINK_FROM + SINK_W, -d)
	if not Shape.rimmed(x, z) or d >= RIM_W:
		return 0.0
	var top := RIM_H + _rim.get_noise_2d(x, z) * RIM_VARY
	var up := smoothstep(0.0, RIM_RISE, d)
	var down := 1.0 - smoothstep(RIM_CREST, RIM_W, d)
	return top * up * down


func height(x: float, z: float) -> float:
	if grid_h.is_empty():
		return heightmap(x, z) + rim(x, z, Shape.edge_distance(x, z))
	return _h(x, z)


func boundaries(x: float, z: float) -> Vector3:
	var fx := clampf(x - heights_origin.x, 0.0, heights_size.x - 1.001)
	var fz := clampf(z - heights_origin.y, 0.0, heights_size.y - 1.001)
	var i := int(fz) * heights_size.x + int(fx)
	var tx := fx - int(fx)
	var tz := fz - int(fz)
	return grid_b[i].lerp(grid_b[i + 1], tx).lerp(grid_b[i + heights_size.x].lerp(grid_b[i + heights_size.x + 1], tx), tz)


## The ground's height from the grid; air (NONE) off it.
func _h(x: float, z: float) -> float:
	if x < heights_origin.x or z < heights_origin.y or x > heights_origin.x + heights_size.x - 1 or z > heights_origin.y + heights_size.y - 1:
		return NONE
	return _bilerp(grid_h, x, z)


func _bilerp(g: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf(x - heights_origin.x, 0.0, heights_size.x - 1.001)
	var fz := clampf(z - heights_origin.y, 0.0, heights_size.y - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var i := iz * heights_size.x + ix
	return lerpf(lerpf(g[i], g[i + 1], tx), lerpf(g[i + heights_size.x], g[i + heights_size.x + 1], tx), fz - iz)


## The test hill's block, faster: columns from the grids, veins only from the bins round the block,
## and at coarse levels of detail (lod 2 up: 2 m voxels and bigger) no veins or passages at all.
func _generate_block(buffer: VoxelBuffer, origin: Vector3i, lod: int) -> void:
	var size := buffer.get_size()
	var step := 1 << lod
	var vs := voxel_size * step
	var n := size.x * size.z
	var hs := PackedFloat32Array()
	hs.resize(n)
	var hmin := 1e9
	var hmax := -1e9
	for z in size.z:
		for x in size.x:
			var h := _h((origin.x + x * step) * voxel_size, (origin.z + z * step) * voxel_size)
			hs[z * size.x + x] = h
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
	var y0 := origin.y * voxel_size
	var y1 := (origin.y + (size.y - 1) * step) * voxel_size
	if y0 > hmax + 2.0:
		buffer.fill_f(4.0, SDF)  # all air
		return
	var lo := Vector3(origin) * voxel_size
	var box := AABB(lo, Vector3(size) * vs).grow(1.0)
	var segs := PackedInt32Array()
	var fine := lod <= 1
	if fine:
		var seen := {}
		for bz in range(floori(box.position.z / BIN), floori(box.end.z / BIN) + 1):
			for bx in range(floori(box.position.x / BIN), floori(box.end.x / BIN) + 1):
				for s in _bins.get(Vector2i(bx, bz), PackedInt32Array()):
					if not seen.has(s) and AABB(_seg_a[s], Vector3.ZERO).expand(_seg_b[s]).grow(_seg_info[s].x).intersects(box):
						seen[s] = true
						segs.append(s)
	var cave := false
	if fine:
		for b in _passage_boxes:
			cave = cave or b.intersects(box)
	var deep := y1 < hmin - 2.0 and not cave
	if deep:
		buffer.fill_f(-4.0, SDF)
	for z in size.z:
		for x in size.x:
			var i := z * size.x + x
			var wx := (origin.x + x * step) * voxel_size
			var wz := (origin.z + z * step) * voxel_size
			var h := hs[i]
			var up := _bilerp(grid_up, wx, wz)
			var b := boundaries(wx, wz)
			if deep and segs.is_empty():
				# whole runs of one layer at once
				var yl := 0
				while yl < size.y:
					var k := layer_at(h - (origin.y + yl * step) * voxel_size, b)
					var ye := yl + 1
					while ye < size.y and layer_at(h - (origin.y + ye * step) * voxel_size, b) == k:
						ye += 1
					buffer.fill_area(k, Vector3i(x, yl, z), Vector3i(x + 1, ye, z + 1), INDICES)
					yl = ye
				continue
			for y in size.y:
				var wy := (origin.y + y * step) * voxel_size
				var sdf := -4.0
				if not deep:
					sdf = (wy - h) * up / vs
					if cave:
						sdf = maxf(sdf, -cave_sdf(Vector3(wx, wy, wz)) / vs)
					buffer.set_voxel_f(clampf(sdf, -4.0, 4.0), x, y, z, SDF)
				if wy < h + 0.6:
					var k := layer_at(h - wy, b)
					if not segs.is_empty() and sdf < 1.5:
						var w := Vector3(wx, wy, wz)
						for s in segs:
							if _seg_dist(w, _seg_a[s], _seg_b[s]) < _seg_info[s].x:
								k = int(_seg_info[s].y)
								break
					buffer.set_voxel(k, x, y, z, INDICES)


## Veins keep to the basin's middle, clear of the rim and the tunnel.
func vein_ok(x: float, z: float) -> bool:
	return Shape.edge_distance(x, z) > RIM_W + 4.0 and Vector2(x, z).distance_to(Vector2(-70.0, 69.0)) > 16.0
