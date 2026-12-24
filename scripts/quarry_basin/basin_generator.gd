extends "res://scripts/voxel_hill/hill_generator.gd"
## The mining half's ground (plans/voxel-world.md, "The two halves"): a canyon with mesas (shape C).
## Round its edge the ground stays at Terrain3D's height (sampled once into `heights` before
## Terrain3D's hole is cut) for LIP m, so the join is a line on level ground, covered by boulders;
## then a sheer wall drops to a flat floor at FLOOR_Y. Five flat-topped mesas stand on the floor,
## and a ramp road cut into the east wall comes down from the quarry road's end. The test hill's
## layers, veins, ore crystals and a cave (into mesa M) are in it.
## Outside the outline the voxels sink just under the heightmap (Terrain3D draws there).
## Runs on the voxel engine's threads: `heights` and the grids are only read.

const Shape := preload("res://scripts/quarry_basin/quarry_basin_shape.gd")
## The canyon: its floor (m, with FLOOR_VARY of noise), the level rim's width in from the outline
## (m), the wall's width (m, plus up to WALL_WANDER of noise in or out).
## The floor, the mesas, the ramp and the cave are Hearthvale's unless the map's `mining` shape
## says otherwise (its `canyon`: configure(), plans/valley.md): static, set before any thread reads.
static var FLOOR_Y := -15.0
const FLOOR_VARY := 1.2
const LIP := 3.0
const WALL_W := 6.0
const WALL_WANDER := 4.0
## The mesas: (x, z, radius, top y) m. N behind Frostpeak, Q where the quarry pit was, M mid-canyon
## (the first you see from the ramp, the cave's in it), W by the west edge, S at the south end.
const HEARTH_MESAS: Array[Vector4] = [
	Vector4(-150.0, -190.0, 34.0, 23.0),
	Vector4(-195.0, 55.0, 26.0, 21.0),
	Vector4(-150.0, 175.0, 36.0, 22.0),
	Vector4(-205.0, 300.0, 26.0, 20.0),
	Vector4(-145.0, 430.0, 32.0, 22.0),
]
const MESA_SIDE := 5.0
## How far the wall may step in from its line in bays and buttresses (m, 0: as straight as its
## outline, Hearthvale's), from the map's `canyon` `rough`. Faded out near the mesas and the ramp, so
## the ways past them stay open. With it the wall is steeper in places and gentler in others.
static var ROUGH := 0.0
## Marked seam faces (plans/valley.md, "Rich digging spots", picked 2026-12-19): a band of ore
## showing on the canyon wall, richer the deeper you dig in. Each: [Vector2 (x, z) near the wall,
## ore index, length along the wall (m)], from the map's `canyon` `seams`. Hearthvale has none.
static var SEAMS: Array = []
const SEAM_ORES := {"coal": COAL, "copper": COPPER, "iron": IRON, "gold": GOLD}
## How far each of a seam's four strands runs, of its length (top to bottom).
const SEAM_REACH := [0.7, 1.15, 1.25, 0.85]
## Each seam's rows of ore on the face (where its crystals grow): [[a, b], ...] per seam.
var seam_faces: Array = []
## The ramp down the east wall: its line (x, z m) from the quarry road's end on the rim down to the
## floor, its half-width (m) and how far (m) its edges blend into the wall and the drop.
const HEARTH_RAMP: Array[Vector2] = [Vector2(-66.0, 61.0), Vector2(-74.5, 76.0), Vector2(-74.5, 330.0), Vector2(-92.0, 344.0)]
const RAMP_HALF := 2.6
const RAMP_EDGE := 1.2
## How deep the voxels sink under the heightmap outside the outline (m), from how far out, and
## over how far. Not right at the outline: Terrain3D drops every 1 m cell that touches its hole, so
## up to ~1.4 m out the voxels are the only ground drawn and must stay on the heightmap.
const SINK := 3.0
const SINK_FROM := 2.0
const SINK_W := 2.0
## Just under the heightmap outside (m), so the two grounds don't flicker where both draw.
const TUCK := 0.04
## Past the sunk skirt the voxels are air, and past the world's edges.
const SKIRT := SINK_FROM + SINK_W + 2.0
const NONE := -1000.0
## The least the ground's normal leans to up (its y) the SDF is scaled by: on the sheer walls it
## stays a usable distance.
const UP_MIN := 0.2
## How far from the outline (m) the distance grid is exact; past that it's only in or out.
const NEAR := 24.0
## The cave: in from the floor on mesa M's east side, down to a chamber under its top
## (x, floor y over the canyon's floor, z, radius).
const HEARTH_CAVE: Array[Vector4] = [
	Vector4(-106.0, 0.4, 176.5, 1.7),  # (on the floor, past the slope's foot: the mouth)
	Vector4(-112.0, 0.4, 176.0, 1.7),
	Vector4(-119.0, -0.4, 177.0, 1.8),
	Vector4(-126.0, -1.6, 175.0, 1.9),
	Vector4(-133.0, -2.6, 176.0, 2.0),
	Vector4(-140.0, -3.2, 177.0, 3.8),
	Vector4(-146.0, -3.2, 175.0, 4.4),
]
## The ones in use: (x, z, radius, top y) a mesa; the ramp's line; the cave (x, floor y, z, radius).
static var MESAS: Array[Vector4] = HEARTH_MESAS.duplicate()
static var RAMP: Array[Vector2] = HEARTH_RAMP.duplicate()
static var BASIN_CAVE_FLOOR: Array[Vector4] = _cave_at(HEARTH_CAVE, -15.0)


## The canyon's shape from the map's `mining` shape's `canyon` ({} for Hearthvale's):
## floor_y, mesas [[x, z, r, top]], ramp [[x, z]], cave [[x, y over the floor, z, r]].
static func configure(spec: Dictionary) -> void:
	FLOOR_Y = float(spec.get("floor_y", -15.0))
	ROUGH = clampf(float(spec.get("rough", 0.0)), 0.0, 7.0)  # (the wall must still reach the floor inside NEAR)
	SEAMS = []
	for sm: Array in spec.get("seams", []):
		SEAMS.append([Vector2(float(sm[0]), float(sm[1])), int(SEAM_ORES.get(String(sm[2]), COAL)), float(sm[3])])
	MESAS = HEARTH_MESAS.duplicate()
	if spec.has("mesas"):
		MESAS.clear()
		for m: Array in spec["mesas"]:
			MESAS.append(Vector4(float(m[0]), float(m[1]), float(m[2]), float(m[3])))
	RAMP = HEARTH_RAMP.duplicate()
	if spec.has("ramp"):
		RAMP.clear()
		for p: Array in spec["ramp"]:
			RAMP.append(Vector2(float(p[0]), float(p[1])))
	var cave := HEARTH_CAVE
	if spec.has("cave"):
		cave = []
		for c: Array in spec["cave"]:
			cave.append(Vector4(float(c[0]), float(c[1]), float(c[2]), float(c[3])))
	BASIN_CAVE_FLOOR = _cave_at(cave, FLOOR_Y)


static func _cave_at(cave: Array[Vector4], floor_y: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for c in cave:
		out.append(Vector4(c.x, floor_y + c.y, c.z, c.w))
	return out

## The heightmap over the sampled box (m, a vertex a metre): heights[(z - origin.y) * size.x + x - origin.x].
var heights := PackedFloat32Array()
var heights_origin := Vector2i(-264, -264)
var heights_size := Vector2i(242, 784)
var _noise := FastNoiseLite.new()
var _ramp_top := 0.0
var _ramp_len := 1.0
## Worked out once in setup() over the heightmap's box, a vertex a metre (QuarryBasin shares them
## between its generators): the ground's height, the surface normal's y, the three layer boundaries
## (HillGenerator.boundaries), and how far in from the outline each vertex is (m, NEAR at most;
## negative outside). Blocks read these, not the noise.
var grid_h := PackedFloat32Array()
var grid_up := PackedFloat32Array()
var grid_b := PackedVector3Array()
var grid_d := PackedFloat32Array()
## Vein segments by BIN m square (x, z): which ones reach into it.
const BIN := 16.0
var _bins: Dictionary[Vector2i, PackedInt32Array] = {}


func setup(seed_: int) -> void:
	_noise.seed = seed_ + 11
	_noise.frequency = 0.03
	_noise.fractal_octaves = 3
	vein_area = Rect2(Shape.MIN.x + 8.0, Shape.MIN.y + 8.0, Shape.MAX.x - Shape.MIN.x - 16.0, Shape.MAX.y - Shape.MIN.y - 16.0)
	vein_scale = 20.0
	vein_floor = -32.0  # (QuarryBasin.BASIN_BEDROCK)
	var cave: Array[Vector4] = []
	for c in BASIN_CAVE_FLOOR:
		cave.append(Vector4(c.x, c.y + c.w / 1.6, c.z, c.w))
	passages = [cave]
	passage_wobble = PackedFloat32Array([0.35])
	_ramp_len = 0.0
	for k in RAMP.size() - 1:
		_ramp_len += RAMP[k].distance_to(RAMP[k + 1])
	_ramp_top = heightmap(RAMP[0].x, RAMP[0].y)
	_depth.seed = seed_ + 2  # (as HillGenerator.setup sets it: the grids need it first)
	_depth.frequency = 0.08
	_depth.fractal_octaves = 2
	if grid_h.size() != heights_size.x * heights_size.y:
		_make_grids()
	super.setup(seed_)
	_lay_seams()
	_bin_veins()


func _make_grids() -> void:
	var t0 := Time.get_ticks_msec()
	var w := heights_size.x
	var n := w * heights_size.y
	_make_distance()
	grid_h.resize(n)
	grid_up.resize(n)
	grid_b.resize(n)
	for z in heights_size.y:
		for x in w:
			var wx := float(heights_origin.x + x)
			var wz := float(heights_origin.y + z)
			var i := z * w + x
			var d := grid_d[i]
			var hm := heights[i]
			if d <= 0.0:
				grid_h[i] = NONE if d < -SKIRT or Shape.world_edge_distance(wx, wz) < 0.0 \
					else hm - TUCK * smoothstep(0.0, 0.3, -d) - SINK * smoothstep(SINK_FROM, SINK_FROM + SINK_W, -d)
			else:
				grid_h[i] = canyon(wx, wz, d, hm)
	for z in heights_size.y:
		for x in w:
			var i := z * w + x
			# (a neighbour with no ground counts as this one's height: the drop to NONE isn't a slope,
			# and a slope that steep shrank the SDF to nothing, which the coarse levels of detail
			# rounded to 0 and meshed as dark sheets along the edges)
			var c := grid_h[i]
			var gx := (_or(grid_h[i + 1 if x + 1 < w else i], c) - _or(grid_h[i - 1 if x > 0 else i], c)) * 0.5
			var gz := (_or(grid_h[i + w if z + 1 < heights_size.y else i], c) - _or(grid_h[i - w if z > 0 else i], c)) * 0.5
			var up := maxf(1.0 / sqrt(1.0 + gx * gx + gz * gz), UP_MIN)
			grid_up[i] = up
			var dn := _depth.get_noise_2d(heights_origin.x + x, heights_origin.y + z)
			grid_b[i] = Vector3((1.0 + dn * 0.35) * smoothstep(0.62, 0.8, up), 5.0 + dn * 1.6, 13.0 + dn * 3.0)
	print("BasinGenerator: grids %dx%d in %d ms" % [w, heights_size.y, Time.get_ticks_msec() - t0])


static func _or(h: float, fallback: float) -> float:
	return fallback if h <= NONE + 1.0 else h


## grid_d: each vertex's distance in from the outline, exact within NEAR m of it (each edge
## stamps the vertices round it), its sign from a scanline per row.
func _make_distance() -> void:
	var w := heights_size.x
	var hgt := heights_size.y
	grid_d.resize(w * hgt)
	grid_d.fill(NEAR * NEAR)
	var o := Vector2(heights_origin)
	var pts := Shape.OUTLINE
	var m := pts.size()
	for k in m:
		var a := pts[k]
		var b := pts[(k + 1) % m]
		var ab := b - a
		var ll := ab.length_squared()
		var x0 := maxi(floori(minf(a.x, b.x) - NEAR - o.x), 0)
		var x1 := mini(ceili(maxf(a.x, b.x) + NEAR - o.x), w - 1)
		var z0 := maxi(floori(minf(a.y, b.y) - NEAR - o.y), 0)
		var z1 := mini(ceili(maxf(a.y, b.y) + NEAR - o.y), hgt - 1)
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var p := Vector2(o.x + x, o.y + z)
				var t := clampf((p - a).dot(ab) / ll, 0.0, 1.0) if ll > 0.0 else 0.0
				var dd := p.distance_squared_to(a + ab * t)
				var i := z * w + x
				if dd < grid_d[i]:
					grid_d[i] = dd
	for z in hgt:
		var wz := o.y + z
		var xs := PackedFloat32Array()
		for k in m:
			var a := pts[k]
			var b := pts[(k + 1) % m]
			if (a.y > wz) != (b.y > wz):
				xs.append(a.x + (wz - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var j := 0
		var inside := false
		for x in w:
			var wx := o.x + x
			while j < xs.size() and xs[j] <= wx:
				inside = not inside
				j += 1
			var i := z * w + x
			grid_d[i] = sqrt(grid_d[i]) * (1.0 if inside else -1.0)


## The canyon's height at (x, z), `d` m in from the outline, where the heightmap is `hm`: the level
## rim, the wall, the floor, the mesas on it and the ramp.
func canyon(x: float, z: float, d: float, hm: float) -> float:
	var nz := _noise.get_noise_2d(x, z)
	var floor_y := FLOOR_Y + nz * FLOOR_VARY
	var wall0 := LIP + (nz * 0.5 + 0.5) * WALL_WANDER
	var wall_w := WALL_W
	if ROUGH > 0.0:
		var room := _bay_room(x, z)
		# bays and buttresses (~75 m apart), a jag in the rock face (~8 m), and a wall that's a sheer
		# cliff in one place and a steep slope in the next
		var bay := clampf(_noise.get_noise_2d(x * 0.45 + 900.0, z * 0.45 - 300.0) * 1.8 + 0.35, 0.0, 1.0)
		var jag := _noise.get_noise_2d(x * 4.0 - 700.0, z * 4.0 + 150.0) * 0.5 + 0.5
		wall0 += (bay * ROUGH + jag * 1.2) * room
		wall_w *= 1.0 + 0.35 * _noise.get_noise_2d(x * 0.3 - 1200.0, z * 0.3 + 500.0) * 2.0 * room
	var t := clampf((d - wall0) / wall_w, 0.0, 1.0)
	# a steep drop with two narrow ledges partway down (the rock's bedding)
	var drop := smoothstep(0.0, 1.0, t)
	drop = drop + 0.05 * sin(drop * TAU * 2.0)
	var h := lerpf(hm, floor_y, clampf(drop, 0.0, 1.0))
	for m in MESAS:
		var r := m.z * (1.0 + 0.14 * _noise.get_noise_2d(x * 0.7 + 400.0, z * 0.7))
		var dist := Vector2(x, z).distance_to(Vector2(m.x, m.y))
		if dist < r + MESA_SIDE:
			var top := m.w + nz * 1.5
			h = maxf(h, lerpf(top, floor_y, smoothstep(r - MESA_SIDE * 0.3, r + MESA_SIDE, dist)))
	var rd := ramp_at(x, z)
	if rd.x < RAMP_HALF + RAMP_EDGE:
		h = lerpf(rd.y, h, smoothstep(RAMP_HALF, RAMP_HALF + RAMP_EDGE, rd.x))
	return h


## 1 where the wall may step in freely, easing to 0 by a mesa (the way past it stays as wide) and by
## the ramp (it stays cut into the wall, not into a buttress).
func _bay_room(x: float, z: float) -> float:
	var room := smoothstep(6.0, 16.0, ramp_at(x, z).x)
	for m in MESAS:
		var dist := Vector2(x, z).distance_to(Vector2(m.x, m.y))
		room = minf(room, smoothstep(m.z + MESA_SIDE + 6.0, m.z + MESA_SIDE + 24.0, dist))
	return room


## How far (x, z) is from the ramp's middle line (m) and the ramp's height there: Vector2(m, y).
## Its top is the heightmap at the quarry road's end, it runs down evenly to the floor.
func ramp_at(x: float, z: float) -> Vector2:
	var p := Vector2(x, z)
	var best := Vector2(INF, 0.0)
	var walked := 0.0
	for k in RAMP.size() - 1:
		var a := RAMP[k]
		var b := RAMP[k + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var dist := p.distance_to(a + ab * t)
		if dist < best.x:
			var s := (walked + ab.length() * t) / _ramp_len
			best = Vector2(dist, lerpf(_ramp_top, FLOOR_Y, smoothstep(0.0, 1.0, s) * 0.3 + s * 0.7))
		walked += ab.length()
	return best


## The seams' veins: for each, four strands along the wall about a metre apart, mid-height on it,
## following the wall's bays in 1.5 m pieces: one on the face itself, then 2.5 m and 5 m further into
## the rock (thicker: richer as you dig in). Like a real vein they dip along the wall, wander, swell
## and pinch, and run out at different lengths, so the seam has no straight edge.
func _lay_seams() -> void:
	seam_faces.clear()
	for sm: Array in SEAMS:
		var at: Vector2 = sm[0]
		var ore: int = sm[1]
		var half: float = float(sm[2]) * 0.5
		var e := 1.0  # the way into the canyon (up the distance grid), and along the wall
		var inward := Vector2(edge_d(at.x + e, at.y) - edge_d(at.x - e, at.y), edge_d(at.x, at.y + e) - edge_d(at.x, at.y - e))
		if inward.length() < 0.01:
			seam_faces.append([])
			continue
		inward = inward.normalized()
		var along := Vector2(-inward.y, inward.x)
		var rim := height(at.x - inward.x * 4.0, at.y - inward.y * 4.0)
		var mid := lerpf(FLOOR_Y, rim, 0.45)
		var faces := []
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(roundi(at.x), roundi(at.y)))
		var dip := rng.randf_range(0.06, 0.14) * (1.0 if rng.randf() < 0.5 else -1.0)
		for row in 4:
			var phase := rng.randf() * TAU
			var from: float = -half * SEAM_REACH[row] * rng.randf_range(0.85, 1.15)
			var to: float = half * SEAM_REACH[row] * rng.randf_range(0.85, 1.15)
			var line := []  # the face along this strand, every 1.5 m
			var ys: Array[float] = []
			var swell: Array[float] = []
			var t := from
			while t <= to + 0.01:
				var out := absf(t) / maxf(absf(from if t < 0.0 else to), 0.01)  # 0 the middle .. 1 its end
				var y := mid + (row - 1.5) * (1.0 - 0.45 * out * out) + dip * t + sin(t * 0.8 + phase) * 0.3
				var base := at + along * t
				for k in 160:
					var q := base + inward * (-8.0 + k * 0.25)
					if height(q.x, q.y) <= y:
						line.append(q)
						ys.append(y)
						swell.append(maxf((1.05 + 0.25 * sin(t * 1.3 + phase * 2.0)) * (1.0 - 0.4 * out * out), 0.65))
						break
				t += 1.5
			for i in line.size() - 1:
				for step: Array in [[0.0, 0.55], [2.5, 0.55], [5.0, 0.7]]:
					var c0: Vector2 = line[i] - inward * float(step[0])
					var c1: Vector2 = line[i + 1] - inward * float(step[0])
					_seg_a.append(Vector3(c0.x, ys[i], c0.y))
					_seg_b.append(Vector3(c1.x, ys[i + 1], c1.y))
					_seg_info.append(Vector2(float(step[1]) * swell[i], float(ore)))
				faces.append([Vector3(line[i].x, ys[i], line[i].y), Vector3(line[i + 1].x, ys[i + 1], line[i + 1].y)])
		seam_faces.append(faces)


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
	if heights.size() < heights_size.x * heights_size.y:
		return 0.0
	return _bilerp(heights, x, z)


## How far (m) (x, z) is in from the outline (the grid's, exact near it).
func edge_d(x: float, z: float) -> float:
	if grid_d.is_empty():
		return Shape.edge_distance(x, z)
	return _bilerp(grid_d, x, z)


func height(x: float, z: float) -> float:
	if grid_h.is_empty():
		var d := Shape.edge_distance(x, z)
		return canyon(x, z, d, heightmap(x, z)) if d > 0.0 else heightmap(x, z)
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


## The test hill's block, much faster: columns from the grids; each column's air above the ground and
## rock below it filled in whole runs (fill_area), only the few voxels near the surface (where the SDF
## isn't saturated) worked out one by one; veins only from the bins round the block and only where a
## segment reaches the column; at coarse levels of detail (lod 2 up: 2 m voxels and bigger) no veins
## or passages at all.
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
	var caves: Array[AABB] = []
	if fine:
		for b in _passage_boxes:
			if b.intersects(box):
				caves.append(b)
	var seg_boxes: Array[AABB] = []
	for s in segs:
		seg_boxes.append(AABB(_seg_a[s], Vector3.ZERO).expand(_seg_b[s]).grow(_seg_info[s].x))
	var inv := 1.0 / (voxel_size * step)
	for z in size.z:
		for x in size.x:
			var i := z * size.x + x
			var wx := (origin.x + x * step) * voxel_size
			var wz := (origin.z + z * step) * voxel_size
			var h := hs[i]
			var up := _bilerp(grid_up, wx, wz)
			var b := boundaries(wx, wz)
			# where the SDF saturates (|sdf| >= 4 voxels): air from y_air up, rock below y_solid
			var band := 4.0 * vs / up
			var y_air := clampi(ceili(((h + band) / voxel_size - origin.y) / step), 0, size.y)
			var y_solid := clampi(floori(((h - band) / voxel_size - origin.y) / step) + 1, 0, size.y)
			var cave := false
			for c in caves:
				if wx >= c.position.x and wx <= c.end.x and wz >= c.position.z and wz <= c.end.z:
					cave = true
					y_solid = clampi(floori((c.position.y / voxel_size - origin.y) / step), 0, y_solid)
			if y_air < size.y:
				buffer.fill_area_f(4.0, Vector3i(x, y_air, z), Vector3i(x + 1, size.y, z + 1), SDF)
			if y_solid > 0:
				buffer.fill_area_f(-4.0, Vector3i(x, 0, z), Vector3i(x + 1, y_solid, z + 1), SDF)
				var yl := 0
				while yl < y_solid:  # the layers, in whole runs
					var k := layer_at(h - (origin.y + yl * step) * voxel_size, b)
					var ye := yl + 1
					while ye < y_solid and layer_at(h - (origin.y + ye * step) * voxel_size, b) == k:
						ye += 1
					buffer.fill_area(k, Vector3i(x, yl, z), Vector3i(x + 1, ye, z + 1), INDICES)
					yl = ye
			# the segments reaching this column, and the y range they cover
			var col: PackedInt32Array = PackedInt32Array()
			var vy0 := 1e9
			var vy1 := -1e9
			for j in segs.size():
				var sb := seg_boxes[j]
				if wx >= sb.position.x and wx <= sb.end.x and wz >= sb.position.z and wz <= sb.end.z:
					col.append(segs[j])
					vy0 = minf(vy0, sb.position.y)
					vy1 = maxf(vy1, sb.end.y)
			# the surface band (and the cave's): one by one
			for y in range(y_solid, y_air):
				var wy := (origin.y + y * step) * voxel_size
				var sdf := (wy - h) * up * inv
				if cave:
					sdf = maxf(sdf, -cave_sdf(Vector3(wx, wy, wz)) * inv)
				buffer.set_voxel_f(clampf(sdf, -4.0, 4.0), x, y, z, SDF)
				if wy < h + 0.6:
					var k := layer_at(h - wy, b)
					if not col.is_empty() and sdf < 1.5 and wy >= vy0 and wy <= vy1:
						var w := Vector3(wx, wy, wz)
						for s in col:
							if _seg_dist(w, _seg_a[s], _seg_b[s]) < _seg_info[s].x:
								k = int(_seg_info[s].y)
								break
					buffer.set_voxel(k, x, y, z, INDICES)
			# veins in the solid rock below the band: only their voxels, over the layers
			if not col.is_empty() and y_solid > 0:
				var ya := clampi(floori((vy0 / voxel_size - origin.y) / step), 0, y_solid)
				var yb := clampi(ceili((vy1 / voxel_size - origin.y) / step) + 1, 0, y_solid)
				for y in range(ya, yb):
					var w := Vector3(wx, (origin.y + y * step) * voxel_size, wz)
					for s in col:
						if _seg_dist(w, _seg_a[s], _seg_b[s]) < _seg_info[s].x:
							buffer.set_voxel(int(_seg_info[s].y), x, y, z, INDICES)
							break


## Veins keep clear of the rim, the wall's top and the ramp.
func vein_ok(x: float, z: float) -> bool:
	return Shape.edge_distance(x, z) > LIP + WALL_W + WALL_WANDER + 4.0 and ramp_at(x, z).x > 10.0
