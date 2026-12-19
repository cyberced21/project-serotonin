extends VoxelGeneratorScript
## The test hill's ground (plans/voxel-world.md, phase 1): a meadow with one hill on it, steeper on
## its east side, in layers that get harder the deeper you go below the surface:
##   0 soil (a metre or so: grass on top), 1 sandstone, 2 limestone, 3 granite (the hill's core).
## Depth is measured down from the surface straight above, so tunnelling sideways into the hill takes
## you through sandstone into limestone and on to granite as the hill rises over you.
## Signed distance (SDF: negative inside the ground) in voxels, the layer in CHANNEL_INDICES.
## Runs on the voxel engine's threads: plain maths and noise only, nothing changes after setup().
## World space: the terrain is scaled to `voxel_size`, so voxel v is at v * voxel_size metres.

##
## Phase 2 (veins and depth): ore veins, thin wandering tubes of ore through the rock, each kind in
## its own depth band (ORES): coal and copper in the sandstone, iron in the limestone, gold in the
## granite, and crystal in a few pockets deep down. They're laid out once in setup() from the seed
## as chains of short segments (a random walk that keeps to its band), so the main thread can ask
## how far the nearest vein is (VoxelHill's ore ring) without sampling noise. And one cave (CAVE):
## a winding passage in from the east face, down through the layers to a chamber in the granite.

const SDF := VoxelBuffer.CHANNEL_SDF
const INDICES := VoxelBuffer.CHANNEL_INDICES
const SOIL := 0
const SANDSTONE := 1
const LIMESTONE := 2
const GRANITE := 3
## Ore indices follow the layers'.
const COAL := 4
const COPPER := 5
const IRON := 6
const GOLD := 7
const CRYSTAL := 8
## Each ore: its index, the depth band (m below the surface) its veins keep to, how many veins, how
## long (segments of SEG m) and how thick (radius, m). Crystal: pockets, short and fat.
const ORES := [
	{"index": COAL, "band": Vector2(1.5, 5.0), "veins": 7, "segs": 9, "r": 0.5},
	{"index": COPPER, "band": Vector2(2.0, 6.0), "veins": 7, "segs": 8, "r": 0.42},
	{"index": IRON, "band": Vector2(6.0, 12.0), "veins": 7, "segs": 9, "r": 0.42},
	{"index": GOLD, "band": Vector2(13.0, 22.0), "veins": 5, "segs": 7, "r": 0.36},
	{"index": CRYSTAL, "band": Vector2(14.0, 24.0), "veins": 5, "segs": 2, "r": 0.7},
]
const SEG := 2.2
## The cave: its passage as points (m) and the passage's radius at each, ending in a chamber.
const CAVE: Array[Vector4] = [
	Vector4(36.0, 1.3, -14.0, 1.5),
	Vector4(30.0, 1.0, -14.6, 1.6),
	Vector4(24.0, 0.4, -12.8, 1.7),
	Vector4(18.5, -0.6, -14.8, 1.8),
	Vector4(14.0, -1.0, -14.0, 3.6),
	Vector4(10.5, -0.6, -13.2, 4.2),
]

## Every vein segment, flat: [a, b] (m) and its radius and ore index in `_seg_info` (r, index).
var _seg_a := PackedVector3Array()
var _seg_b := PackedVector3Array()
var _seg_info := PackedVector2Array()
var _cave_box := AABB()
var _passage_boxes: Array[AABB] = []
var _wobble := FastNoiseLite.new()
## The passages cut through the ground (each like CAVE: points and radii, m), and how much each
## one's walls wobble (m). The first is the cave (its walls get veins you can see). Set before setup().
var passages: Array = [CAVE]
var passage_wobble := PackedFloat32Array([0.35])
## Where veins start (x, z in m), and how many of each ore's there are against ORES (setup()).
var vein_area := Rect2(-24.0, -30.0, 64.0, 60.0)
var vein_scale := 1.0
## The deepest a vein can go (m): the hill's ground stands on a plane at 0 (the basin sets its bedrock).
var vein_floor := 0.0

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
	_wobble.seed = seed_ + 3
	_wobble.frequency = 0.35
	_lay_veins(seed_)
	_passage_boxes.clear()
	for passage: Array in passages:
		var box := AABB(Vector3(passage[0].x, passage[0].y, passage[0].z), Vector3.ZERO)
		for c: Vector4 in passage:
			box = box.merge(AABB(Vector3(c.x, c.y, c.z) - Vector3.ONE * (c.w + 1.0), Vector3.ONE * (c.w + 1.0) * 2.0))
		_passage_boxes.append(box)
	_cave_box = _passage_boxes[0]  # (the cave's alone: VoxelHill grows crystals in it)


## Each vein: a start somewhere under the hill at its band's depth, then a walk of short segments
## that turns gently and is pulled back into the band when it strays.
func _lay_veins(seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 31 + 7
	for ore: Dictionary in ORES:
		var band: Vector2 = ore["band"]
		var placed := 0
		var tries := 0
		var want := roundi(int(ore["veins"]) * vein_scale)
		while placed < want and tries < want * 60:
			tries += 1
			var x := rng.randf_range(vein_area.position.x, vein_area.end.x)
			var z := rng.randf_range(vein_area.position.y, vein_area.end.y)
			var h := height(x, z)
			if h - vein_floor < band.x + 2.0 or not vein_ok(x, z):
				continue  # the ground isn't that deep here
			var depth := rng.randf_range(band.x, minf(band.y, h - vein_floor - 0.5))
			var p := Vector3(x, h - depth, z)
			var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.3), rng.randf_range(-1, 1)).normalized()
			for s in int(ore["segs"]):
				var q := p + dir * SEG * (0.6 if int(ore["index"]) == CRYSTAL else 1.0)
				var d := height(q.x, q.z) - q.y
				if d < band.x:  # too shallow: turn down
					dir.y -= 0.5
				elif d > band.y:
					dir.y += 0.5
				_seg_a.append(p)
				_seg_b.append(q)
				_seg_info.append(Vector2(float(ore["r"]) * rng.randf_range(0.8, 1.15), float(ore["index"])))
				p = q
				dir = (dir + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.25, 0.25), rng.randf_range(-0.6, 0.6))).normalized()
			placed += 1
	# and a few that show in the cave's walls (none of the random ones reach it), so walking in you
	# see what a deposit looks like: copper near the mouth, iron down the passage, gold and a
	# crystal pocket in the chamber. Each runs along the wall, its middle just inside the rock.
	var cave: Array = passages[0]
	for s: Array in [[1, 2, -1.0, 0.3, COPPER, 0.42], [2, 3, 1.0, 0.5, IRON, 0.42], [4, 5, -1.0, 0.9, GOLD, 0.38],
			[4, 4, 1.0, 1.2, CRYSTAL, 0.7]]:
		var c0: Vector4 = cave[s[0]]
		var c1: Vector4 = cave[s[1]]
		var a := Vector3(c0.x, c0.y + s[3], c0.z + s[2] * (c0.w * 0.95 + float(s[5]) * 0.5))
		var b := Vector3(c1.x, c1.y + s[3], c1.z + s[2] * (c1.w * 0.95 + float(s[5]) * 0.5))
		if s[0] == s[1]:  # (a pocket: short)
			b = a + Vector3(-1.2, 0.3, 0.0)
		_seg_a.append(a)
		_seg_b.append(b)
		_seg_info.append(Vector2(s[5], s[4]))


## A vein may start at (x, z) (m).
func vein_ok(_x: float, _z: float) -> bool:
	return true


## How far `p` (m) is from the nearest vein's middle, and which ore that is: Vector2(m, index).
## (The main thread's ore ring and the tests; the generator itself works per block.)
func nearest_vein(p: Vector3) -> Vector2:
	var best := Vector2(INF, -1)
	for i in _seg_a.size():
		var d := _seg_dist(p, _seg_a[i], _seg_b[i]) - _seg_info[i].x
		if d < best.x:
			best = Vector2(d, _seg_info[i].y)
	return best


## Every vein segment, for tests and shots: [[a, b, radius, index], ...].
func veins() -> Array:
	var out := []
	for i in _seg_a.size():
		out.append([_seg_a[i], _seg_b[i], _seg_info[i].x, int(_seg_info[i].y)])
	return out


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## The cave's distance field at `p` (m): negative inside the passage.
func cave_sdf(p: Vector3) -> float:
	var best := 9.0
	for k in passages.size():
		if not _passage_boxes[k].has_point(p):
			continue
		var cave: Array = passages[k]
		var near := 9.0
		for i in cave.size() - 1:
			var a := Vector3(cave[i].x, cave[i].y, cave[i].z)
			var b := Vector3(cave[i + 1].x, cave[i + 1].y, cave[i + 1].z)
			var ab := b - a
			var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var r := lerpf(cave[i].w, cave[i + 1].w, t)
			var q := p - (a + ab * t)
			q.y *= 1.25 if q.y > 0.0 else 1.6  # a lower roof, and a flatter floor to walk on
			near = minf(near, q.length() - r)
		best = minf(best, near + _wobble.get_noise_3dv(p) * passage_wobble[k])
	return best


## The ore at `p` (m), or -1.
func ore_at(p: Vector3) -> int:
	for i in _seg_a.size():
		if _seg_dist(p, _seg_a[i], _seg_b[i]) < _seg_info[i].x:
			return int(_seg_info[i].y)
	return -1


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


## What the untouched ground at `p` (m) is made of: an ore where a vein runs, else its layer.
func material(p: Vector3) -> int:
	var o := ore_at(p)
	return o if o >= 0 else layer(p)


## The untouched ground at `p` (m) is solid (under the surface and outside the cave).
func solid(p: Vector3) -> bool:
	return p.y < height(p.x, p.z) and cave_sdf(p) > 0.0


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
	# the veins and the cave that reach into this block
	var lo := Vector3(origin) * voxel_size
	var box := AABB(lo, Vector3(size) * vs).grow(1.0)
	var segs := PackedInt32Array()
	for s in _seg_a.size():
		var r := _seg_info[s].x
		if AABB(_seg_a[s], Vector3.ZERO).expand(_seg_b[s]).grow(r).intersects(box):
			segs.append(s)
	var cave := false
	for b in _passage_boxes:
		cave = cave or b.intersects(box)
	var deep := y1 < hmin - 2.0 and not cave
	if deep:
		buffer.fill_f(-4.0, SDF)
	for z in size.z:
		for x in size.x:
			var i := z * size.x + x
			var h := hs[i]
			var b := bs[i]
			for y in size.y:
				var wy := (origin.y + y * step) * voxel_size
				var sdf := -4.0
				if not deep:
					sdf = (wy - h) * slope[i] / vs
					if cave:
						var w := Vector3((origin.x + x * step) * voxel_size, wy, (origin.z + z * step) * voxel_size)
						sdf = maxf(sdf, -cave_sdf(w) / vs)
					buffer.set_voxel_f(clampf(sdf, -4.0, 4.0), x, y, z, SDF)
				if wy < h + 0.6:
					var k := layer_at(h - wy, b)
					if not segs.is_empty() and sdf < 1.5:
						var w := Vector3((origin.x + x * step) * voxel_size, wy, (origin.z + z * step) * voxel_size)
						for s in segs:
							if _seg_dist(w, _seg_a[s], _seg_b[s]) < _seg_info[s].x:
								k = int(_seg_info[s].y)
								break
					buffer.set_voxel(k, x, y, z, INDICES)
