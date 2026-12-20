class_name TrunkCarve
extends RefCounted
## The notch an axe cuts into a tree's trunk, carved into the trunk's own mesh.
##
## The trunk is a ringed column standing on its origin along +Y (make_models.py ringed_trunk), with
## dense rings through the chopping band. The first hit picks the notch's ring; every hit then
## pushes the vertices round that ring in toward the middle, deepest where the hit came from and
## less to either side, in a V: a steep upper face and a flatter lower one, like a felling notch.
## Hits from other sides deepen the notch round there instead, so walking round the tree widens it.
## When the tree falls, split() cuts the trunk at the notch's ring into a stump and the log.
##
## Two layers: the bark is `bark` metres thick over the wood. A hit strips a ragged blaze of bark
## round where it lands (wide in front, narrowing round the sides, its edge torn), the wood showing
## a bark's thickness down with the torn edge of the bark round it. Each hit widens the blaze.
##
## Layers (plans/logging.md): the trunk is rings, two of bark and five of wood, out to in (LAYERS).
## A hit puts work into the layer it has reached, per direction; when a layer's toughness is used
## up there it comes off, and the notch steps a layer deeper (between, the hit only dents it, DENT
## of the layer). The wood layers share the depth down to `fall_share` of the radius; past it the
## heartwood goes on in layers as thick as the last. The tree stands on the wood left at the ring
## (stability()).
##
## The V (plans/v-cut.md): the notch is two faces, cut separately. An upper stroke (aimed above the
## ring, at the upper lip) deepens the upper face, sloping down into the trunk; a lower stroke (aimed
## below it) the lower face, sloping up. A swing at the middle cuts both, half each, with a smaller
## bite. A layer only comes out (as a wedge) once both faces are through it, so balanced
## strokes pop wedges and a lopsided V just slits one face deeper. The tree stands on the wood behind
## the V: where the faces meet, plus a little credit for the deeper face's overcut (MESSY_CREDIT).

## How deep the notch is, per direction round the trunk (bins over a full turn).
const BINS := 32
## The layers out to in: [toughness (work to cut through, in cuts at full weight), swatch of its
## cut face, its colour (the swatch's, for the slab it comes off in)]. The first two are the bark
## (each half of `bark` thick), the rest the wood.
const LAYERS := [
	[0.6, Vector2(-1, -1), Color(0, 0, 0, 0)],  # outer bark (the model's own bark swatch, the node's bark_color)
	[0.7, Vector2(0.5625, 0.3125), Color("8e5f39")],  # inner bark: wood.4
	[1.2, Vector2(0.9375, 0.3125), Color("f0b583")],  # sapwood: wood.7
	[1.4, Vector2(0.8125, 0.3125), Color("cc9568")],  # wood.6
	[1.6, Vector2(0.9375, 0.3125), Color("f0b583")],  # wood.7
	[1.9, Vector2(0.6875, 0.3125), Color("ab774d")],  # heartwood: wood.5
	[2.2, Vector2(0.5625, 0.3125), Color("8e5f39")],  # wood.4
]
const BARK_LAYERS := 2
## How far a hit dents a layer it hasn't cut through (share of the layer, at its full toughness).
const DENT := 0.3
## How much shallower the notch gets per metre above / below its ring: the upper face slopes
## (about 45 degrees), the lower one flatter.
const SLOPE_UP := 1.1
const SLOPE_DOWN := 1.7
## The V's strokes (plans/v-cut.md), in cuts of `pace`: a stroke at a lip, and one at the middle
## (half to each face). A plain chop (all middle swings) takes both faces through every layer on
## the tree's last cut, as before the V; lip strokes, alternating, get there in about 60% of that.
## How far either side of the ring counts as the middle (m).
const STROKE_BITE := 2.9
const MIDDLE_BITE := 2.0
const MIDDLE := 0.025
## How much of the deeper face's lead over the other counts toward the depth the tree stands on.
const MESSY_CREDIT := 0.48
## A V is clean while its shallower face is at least this share of the deeper one (twisted grain:
## TWISTED_BALANCE).
const CLEAN_BALANCE := 0.7
const TWISTED_BALANCE := 0.82
## The strokes.
enum { STROKE_MIDDLE, STROKE_UPPER, STROKE_LOWER }
## How far round the trunk one hit carves: the weight is cos(angle off the hit)^SPREAD.
const SPREAD := 1.6
## The core is never carved thinner than this share of the trunk's radius.
const CORE := 0.12
## How far up and down from the ring one hit strips the bark (m), and the most it ever reaches.
const BLAZE_STEP := 0.025
const BLAZE_MAX := 0.5
## How far past the V's lips the bark tears (m).
const BLAZE_MARGIN := 0.025
## How far round the trunk the stripping reaches (like SPREAD): an oval blaze on the side struck.
const BLAZE_SPREAD := 3.5
## A face this far off its original direction is cut wood rather than bark (dot of normals).
const CUT_FACE := 0.97
## Palette swatches (art/palette.json "uv", same space as the model's UVs): the notch's cut faces
## are pale wood; the end grain where the trunk is cut through is growth rings, from the outline in
## (share of the way out, swatch): a darker band of sapwood under the bark, then pale and mid
## rings round to the heart.
const CUT_UV := Vector2(0.9375, 0.3125)  # wood.7
## The wood laid bare under stripped bark (sapwood: a little duller than a fresh cut), and the torn
## edge of the bark round it (its inner layer).
const SAPWOOD_UV := Vector2(0.8125, 0.3125)  # wood.6
const BARK_EDGE_UV := Vector2(0.5625, 0.3125)  # wood.4
## The V's upper face (facing down) a swatch darker than the layer it's cut into (plans/v-cut.md).
const SHADE := {
	Vector2(0.9375, 0.3125): Vector2(0.8125, 0.3125),  # wood.7 -> wood.6
	Vector2(0.8125, 0.3125): Vector2(0.6875, 0.3125),  # wood.6 -> wood.5
	Vector2(0.6875, 0.3125): Vector2(0.5625, 0.3125),  # wood.5 -> wood.4
}
const GRAIN := [
	[1.0, Vector2(0.6875, 0.3125)],  # wood.5
	[0.86, Vector2(0.9375, 0.3125)],  # wood.7
	[0.62, Vector2(0.8125, 0.3125)],  # wood.6
	[0.42, Vector2(0.9375, 0.3125)],  # wood.7
	[0.22, Vector2(0.8125, 0.3125)],  # wood.6
]

var original: ArrayMesh
## The notch's ring height (mesh space), or NAN before the first hit.
var ring := NAN
## The depth the tree stands on behind the V, per direction (from its two faces: see `depth_up`).
var depth := PackedFloat32Array()
## The work put in per direction (bins as `depth`, in cuts): the two faces' (`depth_up`, `depth_low`
## are worked out from them), and `work`, the joint work the layers come out by (the lesser face's).
var work := PackedFloat32Array()
var work_up := PackedFloat32Array()
var work_low := PackedFloat32Array()
var depth_up := PackedFloat32Array()
var depth_low := PackedFloat32Array()
## The face the last hit cut (STROKE_*): upper, lower, or a middle swing.
var last_stroke := STROKE_MIDDLE
## How deep the wood layers reach between them (share of the radius: the depth the tree falls at).
var fall_share := 0.65
## How much work one cut puts in at full weight (set so a tree's max_hits cuts reach fall_share).
var pace := 1.0
## The tree's knot (plans/logging.md): which way round the trunk (radians, as the bins), how high
## (mesh space), and whether it's gone (struck, or cut away under the blaze). NAN: none grown yet.
var knot_angle := NAN
var knot_y := 0.0
var knot_gone := false
## Every tree different (plans/v-cut.md): which way it leans (radians, as the bins; NAN: none grown),
## how much (0..1), and whether its grain is twisted (its V must be neater to count as clean).
var lean_angle := NAN
var lean := 0.0
var twisted := false
## A V is clean while its shallower face is at least this share of the deeper (CLEAN_BALANCE, or
## stricter on twisted grain).
var clean_balance := CLEAN_BALANCE
## The feel's knobs (plans/v-cut.md), per tree so the Playground's test grove can try variants side
## by side: STROKE_BITE, MIDDLE_BITE, MESSY_CREDIT unless a variant sets them.
var stroke_bite := STROKE_BITE
var middle_bite := MIDDLE_BITE
var messy_credit := MESSY_CREDIT
## The clean standard on straight grain (CLEAN_BALANCE unless a variant sets it).
var straight_balance := CLEAN_BALANCE
## How far up and down from the ring the bark is stripped, per direction (bins as `depth`; 0 = whole).
var blaze := PackedFloat32Array()
## How thick the bark is (m).
var bark := 0.03

var _arrays: Array
var _verts: PackedVector3Array
var _normals: PackedVector3Array
var _uvs: PackedVector2Array
var _index: PackedInt32Array
var _ring_heights: PackedFloat32Array
var _winding := 1.0  # which way round the triangles go (sign of cross vs the outward normal)
var _band: Vector2
var _bark_uv := Vector2.ZERO  # the bark's own swatch, for the bark round the end grain
var _stripped := PackedByteArray()  # per vertex, set by _carved_verts(): bark gone there
var _push := PackedFloat32Array()  # ... and how far in it was carved
var _radius := PackedFloat32Array()  # the trunk's radius at the ring, per bin (once it's set)


## `max_hits`: how many plain cuts take the notch to `fall_share` deep straight in.
func _init(mesh: ArrayMesh, band: Vector2, bark_thickness := 0.03, fall := 0.65, max_hits := 15) -> void:
	original = mesh
	bark = bark_thickness
	fall_share = fall
	var total := 0.0
	for layer in LAYERS:
		total += layer[0]
	pace = total / maxf(max_hits, 1)
	_band = band
	work.resize(BINS)
	work_up.resize(BINS)
	work_low.resize(BINS)
	depth_up.resize(BINS)
	depth_low.resize(BINS)
	_arrays = mesh.surface_get_arrays(0)
	_verts = _arrays[Mesh.ARRAY_VERTEX]
	_normals = _arrays[Mesh.ARRAY_NORMAL]
	_uvs = _arrays[Mesh.ARRAY_TEX_UV]
	_index = _arrays[Mesh.ARRAY_INDEX] if _arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(_verts.size()))
	depth.resize(BINS)
	blaze.resize(BINS)
	var heights := {}
	for v in _verts:
		if v.y >= band.x and v.y <= band.y:
			heights[snappedf(v.y, 0.001)] = true
	_ring_heights = PackedFloat32Array(heights.keys())
	_ring_heights.sort()
	for i in range(0, _index.size(), 3):
		var n := _face_normal(_verts[_index[i]], _verts[_index[i + 1]], _verts[_index[i + 2]])
		if n.length_squared() > 0.0:
			_winding = signf(n.dot(_normals[_index[i]]))
			break
	for i in range(0, _index.size(), 3):  # the bark: a side face of the trunk in the band
		var v := _verts[_index[i]]
		if absf(_normals[_index[i]].y) < 0.4 and v.y >= band.x and v.y <= band.y:
			_bark_uv = _uvs[_index[i]]
			break


func is_started() -> bool:
	return not is_nan(ring)


func reset() -> void:
	ring = NAN
	depth.fill(0.0)
	work.fill(0.0)
	work_up.fill(0.0)
	work_low.fill(0.0)
	depth_up.fill(0.0)
	depth_low.fill(0.0)
	blaze.fill(0.0)
	_radius.clear()


## The trunk's radius at height `y`, toward `dir` (mesh space, horizontal).
func radius_at(y: float, dir: Vector3) -> float:
	var best := 0.0
	var best_dot := -INF
	for v in _verts:
		if absf(v.y - y) < 0.03:
			var flat := Vector2(v.x, v.z)
			var d := flat.normalized().dot(Vector2(dir.x, dir.z))
			if d > best_dot:
				best_dot = d
				best = flat.length()
	return best


## A hit from direction `dir` (mesh space, from the trunk toward the swinger) at height `y`, worth
## `cuts` (1: a plain biting hit). The first one picks the notch's ring (the nearest one in the
## band). Its work goes in straight in from there, less round the sides; with `finish` (a clean
## cut) it also takes the rest of the layer it has reached straight in. Returns the layers that came
## off straight in (their indices, out to in; past LAYERS, more heartwood).
func hit(y: float, dir: Vector3, cuts: float, finish := false) -> PackedInt32Array:
	var first := not is_started()
	if first:
		_set_ring(_nearest_ring(y))
	var at := atan2(dir.z, dir.x)
	var centre := roundi(fposmod(at, TAU) / TAU * BINS) % BINS
	var before := layers_through(centre)
	# which face: above the ring the upper, below it the lower; a swing at the middle (and the very
	# first) cuts both, half each
	last_stroke = stroke_at(y)
	var upper := last_stroke == STROKE_UPPER
	var both := first or last_stroke == STROKE_MIDDLE
	var amount := cuts * pace * (stroke_bite if last_stroke != STROKE_MIDDLE else middle_bite)
	# (the spread is scaled so the bin nearest the hit takes it whole, wherever it lands between bins)
	var w_centre := pow(cos(angle_difference(at, _bin_angle(centre))), SPREAD)
	# a clean cut (into the V's mouth) finishes the layer on both faces: the wedge comes out
	var finish_up := _left_in_layer(work_up[centre]) if finish else 0.0
	var finish_low := _left_in_layer(work_low[centre]) if finish else 0.0
	for b in BINS:
		var off := angle_difference(at, _bin_angle(b))
		var share := amount * minf(pow(maxf(cos(off), 0.0), SPREAD) / w_centre, 1.0)
		var w := minf(pow(maxf(cos(off), 0.0), SPREAD) / w_centre, 1.0)
		if finish:
			work_up[b] += finish_up * w
			work_low[b] += finish_low * w
		if both:
			work_up[b] += share * 0.5
			work_low[b] += share * 0.5
		elif upper:
			work_up[b] += share
		else:
			work_low[b] += share
		_update_bin(b)
		# the bark comes away round it, a little further each hit, and clear of the notch where
		# that's cut deeper than the bark (its shallow wings just tear through it)
		# the bark tears just round the V's mouth (plans/v-cut.md): its upper lip and a little more,
		# so the V reads, not a big blaze
		var reach := pow(maxf(cos(off), 0.0), BLAZE_SPREAD)
		var mouth := maxf(depth_up[b] / SLOPE_UP, depth_low[b] / SLOPE_DOWN)
		blaze[b] = minf(maxf(blaze[b] + BLAZE_STEP * reach, mouth + BLAZE_MARGIN if maxf(depth_up[b], depth_low[b]) > bark else 0.0),
				BLAZE_MAX)
	var out := PackedInt32Array()
	for k in range(before, layers_through(centre)):
		out.append(k)
	return out


## Which stroke a swing landing at height `y` (mesh space) makes.
func stroke_at(y: float) -> int:
	if not is_started() or absf(y - ring) <= MIDDLE:
		return STROKE_MIDDLE
	return STROKE_UPPER if y > ring else STROKE_LOWER


## Bin `b`'s faces' depths, the joint work, and the depth the tree stands on behind them.
func _update_bin(b: int) -> void:
	work[b] = minf(work_up[b], work_low[b])
	depth_up[b] = _depth_of(work_up[b], b)
	depth_low[b] = _depth_of(work_low[b], b)
	var meet := minf(depth_up[b], depth_low[b])
	depth[b] = meet + messy_credit * (maxf(depth_up[b], depth_low[b]) - meet)


## Whether a swing at `y` from `dir` worth `cuts` would be a clean V stroke (plans/v-cut.md): a lip
## stroke that brings its face through a layer the other face is already through, so the wedge
## between them comes out whole, leaving the V even. (Nothing changes: a look ahead.)
func would_pop_wedge(y: float, dir: Vector3, cuts: float) -> bool:
	if not is_started():
		return false
	var stroke := stroke_at(y)
	if stroke == STROKE_MIDDLE:
		return false
	var b := roundi(fposmod(atan2(dir.z, dir.x), TAU) / TAU * BINS) % BINS
	var amount := cuts * pace * stroke_bite
	var up := work_up[b] + (amount if stroke == STROKE_UPPER else 0.0)
	var low := work_low[b] + (amount if stroke == STROKE_LOWER else 0.0)
	if _layers_in(minf(up, low)) <= _layers_in(work[b]):
		return false
	var du := _depth_of(up, b)
	var dl := _depth_of(low, b)
	return minf(du, dl) >= clean_balance * maxf(du, dl)


func _layers_in(amount: float) -> int:
	var k := 0
	while amount >= _tough(k) - 0.0001 and k < 64:
		amount -= _tough(k)
		k += 1
	return k


## Whether the V toward `dir` is clean: both faces cut past the bark, the shallower at least
## CLEAN_BALANCE of the deeper.
func is_clean(dir: Vector3) -> bool:
	var up := _toward(depth_up, dir)
	var low := _toward(depth_low, dir)
	return minf(up, low) > bark and minf(up, low) >= clean_balance * maxf(up, low)


## How even the V is toward `dir`: the shallower face over the deeper (1 = even, 0 = one face only).
func balance(dir: Vector3) -> float:
	var up := _toward(depth_up, dir)
	var low := _toward(depth_low, dir)
	return minf(up, low) / maxf(up, low) if maxf(up, low) > 0.0 else 1.0


## The heights (mesh space) of the V's lips toward `dir`: where its upper and lower faces meet the
## bark. {"upper": y, "lower": y}
func lips(dir: Vector3) -> Dictionary:
	return {"upper": ring + _toward(depth_up, dir) / SLOPE_UP, "lower": ring - _toward(depth_low, dir) / SLOPE_DOWN}


## How many layers are cut right through toward bin `b` (both faces: the wedges out so far).
func layers_through(b: int) -> int:
	var left := work[b]
	var k := 0
	while left >= _tough(k) - 0.0001 and k < 64:
		left -= _tough(k)
		k += 1
	return k


## The layer the notch has reached toward `dir` (its index: 0, 1 bark, then the wood).
func layer_toward(dir: Vector3) -> int:
	return layers_through(roundi(fposmod(atan2(dir.z, dir.x), TAU) / TAU * BINS) % BINS)


## How thick layer `k` is (m, straight in where the notch began, or the bark's share before).
func layer_thickness(k: int) -> float:
	return _thick(k, 0) if not _radius.is_empty() else bark / BARK_LAYERS


## How much of the wood at the ring still stands: a share of its cross-section, from 1 (whole) down
## (the bark holds nothing up).
func stability() -> float:
	if not is_started():
		return 1.0
	var left := 0.0
	var whole := 0.0
	for b in BINS:
		var wood := maxf(_radius[b] - bark, 0.0)
		var standing := clampf(_radius[b] - maxf(depth[b], bark), 0.0, wood)
		left += standing * standing
		whole += wood * wood
	return left / whole if whole > 0.0 else 1.0


## The stability after `cuts` plain cuts in a row straight in from `dir`, one per entry
## (0 cuts first), on a scratch copy of this trunk (the notch at `y`): what a plain chop does.
func plain_chop(y: float, dir: Vector3, cuts: int) -> PackedFloat32Array:
	var scratch := TrunkCarve.new(original, _band, bark, fall_share, 1)
	scratch.pace = pace
	scratch.middle_bite = middle_bite  # (the fall point follows the variant's plain chop)
	scratch.messy_credit = messy_credit
	var out := PackedFloat32Array([1.0])
	for i in cuts:
		scratch.hit(y, dir, 1.0)
		out.append(scratch.stability())
	return out


func to_dict() -> Dictionary:
	var snap := func(v: float) -> float: return snappedf(v, 0.001)
	var d := {"ring": snappedf(ring, 0.001), "depth": Array(depth).map(snap), "work": Array(work).map(snap),
		"up": Array(work_up).map(snap), "low": Array(work_low).map(snap), "blaze": Array(blaze).map(snap)}
	if not is_nan(knot_angle):
		d["knot"] = [snappedf(knot_angle, 0.001), snappedf(knot_y, 0.001), knot_gone]
	if not is_nan(lean_angle):
		d["lean"] = [snappedf(lean_angle, 0.001), snappedf(lean, 0.001), twisted]
	return d


func from_dict(d: Dictionary) -> void:
	reset()
	if d.get("knot") is Array and d["knot"].size() >= 3:
		knot_angle = float(d["knot"][0])
		knot_y = float(d["knot"][1])
		knot_gone = bool(d["knot"][2])
	if d.get("lean") is Array and d["lean"].size() >= 3:
		grow_lean(float(d["lean"][0]), float(d["lean"][1]), bool(d["lean"][2]))
	if not d.has("ring") or not d.has("depth"):
		return
	_set_ring(_nearest_ring(float(d["ring"])))  # (snapped back onto a ring, in case the model changed)
	var saved: Array = d.get("work", [])
	var old: Array = d["depth"]  # (a save from before the layers: its depth turned back into work)
	var up: Array = d.get("up", [])
	var low: Array = d.get("low", [])
	for b in BINS:
		var w := float(saved[b]) if b < saved.size() else _work_for(float(old[b]) if b < old.size() else 0.0, b)
		# (a save from before the V: an even V as deep as the old notch)
		work_up[b] = float(up[b]) if b < up.size() else w
		work_low[b] = float(low[b]) if b < low.size() else w
		_update_bin(b)
	saved = d.get("blaze", [])
	for b in BINS:  # (a save from before the bark had layers: stripped just round the notch)
		blaze[b] = float(saved[b]) if b < saved.size() else (depth[b] / SLOPE_UP + 0.03 if depth[b] > bark else 0.0)


## A new knot grows (a fresh tree): `angle` round the trunk, `y` up it.
func grow_knot(angle: float, y: float) -> void:
	knot_angle = angle
	knot_y = y
	knot_gone = false


## A fresh tree's lean and grain (plans/v-cut.md).
func grow_lean(angle: float, amount: float, twist: bool) -> void:
	lean_angle = angle
	lean = clampf(amount, 0.0, 1.0)
	twisted = twist
	clean_balance = maxf(TWISTED_BALANCE, straight_balance) if twist else straight_balance


## Which way the tree leans (mesh space, horizontal), or zero for none.
func lean_dir() -> Vector3:
	return Vector3.ZERO if is_nan(lean_angle) else Vector3(cos(lean_angle), 0.0, sin(lean_angle))


## How much the lean helps a V cut toward `dir` (mesh space): +lean straight down the lean, -lean
## against it.
func lean_help(dir: Vector3) -> float:
	var flat := Vector3(dir.x, 0.0, dir.z)
	return 0.0 if is_nan(lean_angle) or flat.length_squared() < 0.0001 else lean * flat.normalized().dot(lean_dir())


## Which way the knot is (mesh space, horizontal) and where on the bark it sits.
func knot_dir() -> Vector3:
	return Vector3(cos(knot_angle), 0.0, sin(knot_angle))


func knot_point() -> Vector3:
	return Vector3(0.0, knot_y, 0.0) + knot_dir() * radius_at(knot_y, knot_dir())


## The bark stripped round the notch has reached the knot (it's cut away with it).
func knot_bared() -> bool:
	return is_started() and not is_nan(knot_angle) and blaze_toward(knot_dir()) > absf(knot_y - ring) + 0.02


## How deep the notch is toward `dir` (interpolated between bins).
func depth_toward(dir: Vector3) -> float:
	return _toward(depth, dir)


## How far up and down from the ring the bark is stripped toward `dir`.
func blaze_toward(dir: Vector3) -> float:
	return _toward(blaze, dir)


func _toward(bins: PackedFloat32Array, dir: Vector3) -> float:
	var f := fposmod(atan2(dir.z, dir.x), TAU) / TAU * BINS
	var b := int(f) % BINS
	return lerpf(bins[b], bins[(b + 1) % BINS], f - floorf(f))


## Where the notch's surface is toward `dir` at its ring (mesh space): where the axe bites.
func bite_point(dir: Vector3) -> Vector3:
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	return Vector3(0.0, ring, 0.0) + flat * maxf(radius_at(ring, flat) - depth_toward(flat), 0.02)


## The trunk with the notch carved in.
func carved() -> ArrayMesh:
	var verts := _carved_verts()
	return _build(verts, _index)


## The carved trunk cut through at the notch's ring: {"stump": ArrayMesh, "log": ArrayMesh}, each
## with the cut face capped in end grain.
func split() -> Dictionary:
	var verts := _carved_verts()
	var below := PackedInt32Array()
	var above := PackedInt32Array()
	for i in range(0, _index.size(), 3):
		var top := maxf(verts[_index[i]].y, maxf(verts[_index[i + 1]].y, verts[_index[i + 2]].y))
		var tri := PackedInt32Array([_index[i], _index[i + 1], _index[i + 2]])
		if top <= ring + 0.001:  # (packed arrays are values: append to each by name)
			below.append_array(tri)
		else:
			above.append_array(tri)
	var cap := _cap_loop(verts)
	return {"stump": _build(verts, below, cap, Vector3.UP), "log": _build(verts, above, cap, Vector3.DOWN)}


## Where the hinge tore when the tree went over: `count` points on the cut face at the ring (mesh
## space), mostly on the side the notch never reached, spread across the wood that held.
func hinge_points(count: int) -> PackedVector3Array:
	var weights := PackedFloat32Array()
	var total := 0.0
	for b in BINS:
		var dir := Vector3(cos(_bin_angle(b)), 0.0, sin(_bin_angle(b)))
		var held := maxf(1.0 - depth[b] / maxf(radius_at(ring, dir), 0.01), 0.0)
		weights.append(held * held * held)  # (the uncut side, not the notch's shallow wings)
		total += weights[b]
	var out := PackedVector3Array()
	for i in count:
		var pick := randf() * total
		var b := 0
		while b < BINS - 1 and pick > weights[b]:
			pick -= weights[b]
			b += 1
		var angle := _bin_angle(b) + randf_range(-0.5, 0.5) * TAU / BINS
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var solid := radius_at(ring, dir) - depth_toward(dir)
		out.append(Vector3(0.0, ring, 0.0) + dir * solid * randf_range(0.3, 0.92))
	return out


# --- internals ------------------------------------------------------------------------------

func _bin_angle(b: int) -> float:
	return float(b) / BINS * TAU


func _set_ring(y: float) -> void:
	ring = y
	_radius.resize(BINS)
	for b in BINS:
		_radius[b] = radius_at(ring, Vector3(cos(_bin_angle(b)), 0.0, sin(_bin_angle(b))))


## Layer `k`'s toughness, and how thick it is toward bin `b` (past LAYERS: more of the last).
func _tough(k: int) -> float:
	return LAYERS[mini(k, LAYERS.size() - 1)][0]


func _thick(k: int, b: int) -> float:
	if k < BARK_LAYERS:
		return bark / BARK_LAYERS
	return maxf(_radius[b] * fall_share - bark, 0.01) / (LAYERS.size() - BARK_LAYERS)


## How deep `amount` of work cuts toward bin `b`: the layers it's through, and a dent in the next.
func _depth_of(amount: float, b: int) -> float:
	var d := 0.0
	var k := 0
	while k < 64:
		if amount < _tough(k) - 0.0001:
			d += _thick(k, b) * DENT * maxf(amount, 0.0) / _tough(k)
			break
		amount -= _tough(k)
		d += _thick(k, b)
		k += 1
	return minf(d, _radius[b] * (1.0 - CORE))


## The work that cuts `d` deep toward bin `b` (the other way from _depth_of(); a dent counts as one).
func _work_for(d: float, b: int) -> float:
	var amount := 0.0
	var k := 0
	while d > 0.0001 and k < 64:
		var t := _thick(k, b)
		if d < t:
			return amount + _tough(k) * minf(d / (t * DENT), 1.0)
		d -= t
		amount += _tough(k)
		k += 1
	return amount


## How much work is left to cut through the layer `amount` has reached.
func _left_in_layer(amount: float) -> float:
	var k := 0
	while amount >= _tough(k) - 0.0001 and k < 64:
		amount -= _tough(k)
		k += 1
	return _tough(k) - amount


## Which layer a cut `d` deep toward bin `b` shows on its face (the one it has gone into).
func _layer_at(d: float, b: int) -> int:
	var k := 0
	while k < 64 and d > _thick(k, b) * 0.999:
		d -= _thick(k, b)
		k += 1
	return k


func _nearest_ring(y: float) -> float:
	var best := y
	var gap := INF
	for h in _ring_heights:
		if absf(h - y) < gap:
			gap = absf(h - y)
			best = h
	return best


func _carved_verts() -> PackedVector3Array:
	var verts := _verts.duplicate()
	_stripped.resize(verts.size())
	_stripped.fill(0)
	_push.resize(verts.size())
	_push.fill(0.0)
	if not is_started():
		return verts
	for i in verts.size():
		var v := verts[i]
		var dy := v.y - ring
		var flat := Vector3(v.x, 0.0, v.z)
		var r := flat.length()
		if r < 0.001:
			continue
		# bark stripped here? (the blaze's edge torn: each vertex a little in or out of it; only in
		# the band, whose rings are close enough for a torn edge)
		var torn := 0.7 + 0.6 * fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var in_band := v.y >= _band.x - 0.01 and v.y <= _band.y + 0.01
		var under := in_band and absf(dy) < blaze_toward(flat) * torn
		var push := _toward(depth_up, flat) - dy * SLOPE_UP if dy > 0.0 else _toward(depth_low, flat) + dy * SLOPE_DOWN
		if under:
			_stripped[i] = 1
			push = maxf(push, bark)
		if push <= 0.0:
			continue
		_push[i] = push
		var scale := maxf(r - push, r * CORE) / r
		verts[i] = Vector3(v.x * scale, v.y, v.z * scale)
	return verts


## The ring's carved outline, round the trunk in order (one point per corner).
func _cap_loop(verts: PackedVector3Array) -> PackedVector3Array:
	var by_angle := {}
	for v in verts:
		if absf(v.y - ring) < 0.001:
			by_angle[snappedf(atan2(v.z, v.x), 0.01)] = v
	var angles := by_angle.keys()
	angles.sort()
	var loop := PackedVector3Array()
	for a in angles:
		loop.append(by_angle[a])
	return loop


## An ArrayMesh of `index`'s triangles over `verts`: the bark where it's whole, the wood bared
## under it in sapwood, the torn edge between them in the bark's inner layer, the notch's faces
## flat-shaded in cut wood; with a `cap` loop, also the cut across it facing `cap_up`, in a ring of
## bark round growth rings (GRAIN).
func _build(verts: PackedVector3Array, index: PackedInt32Array, cap := PackedVector3Array(),
		cap_up := Vector3.ZERO) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, index.size(), 3):
		var a := verts[index[i]]
		var b := verts[index[i + 1]]
		var c := verts[index[i + 2]]
		var n := _face_normal(a, b, c) * _winding
		# turned away from the face it was (not from the smoothed normal at a corner, which a
		# lumpy, ridged trunk's own faces stray from without being cut)
		var was := _face_normal(_verts[index[i]], _verts[index[i + 1]], _verts[index[i + 2]]) * _winding
		var bare := _stripped[index[i]] + _stripped[index[i + 1]] + _stripped[index[i + 2]]
		var edge := bare > 0 and bare < 3  # the step from the bark down to the wood
		var cut := not edge and n.dot(was) < CUT_FACE
		var uv := BARK_EDGE_UV if edge else _cut_uv(index, i, verts, n.y < -0.05) if cut else SAPWOOD_UV if bare == 3 else Vector2(-1, -1)
		for k in 3:
			# the bark keeps the model's smooth normals (flat ones would facet the whole trunk on
			# the first hit), and so does the wood bared under it; the notch and the bark's torn
			# edge are flat, so they read crisp
			st.set_normal(n if cut or edge else _normals[index[i + k]])
			st.set_uv(uv if uv.x >= 0.0 else _uvs[index[i + k]])
			st.add_vertex(verts[index[i + k]])
	if cap.size() >= 3:
		var centre := Vector3.ZERO
		for p in cap:
			centre += p
		centre /= cap.size()
		st.set_normal(cap_up)
		var radius := 0.0
		for p in cap:
			radius += Vector2(p.x - centre.x, p.z - centre.z).length() / cap.size()
		var skin := clampf(1.0 - bark / maxf(radius, 0.01), 0.75, 0.97)  # the bark's ring, then the wood's
		var rings := [[1.0, _bark_uv]]
		for g in GRAIN:
			rings.append([g[0] * skin, g[1]])
		for g in rings.size():  # each ring: a band between its outline and the next one in
			var outer: float = rings[g][0]
			var inner: float = rings[g + 1][0] if g + 1 < rings.size() else 0.0
			st.set_uv(rings[g][1])
			for k in cap.size():
				var p := cap[k]
				var q := cap[(k + 1) % cap.size()]
				var a := centre.lerp(p, outer)
				var b := centre.lerp(q, outer)
				var c := centre.lerp(q, inner)
				var d := centre.lerp(p, inner)
				_up_tri(st, a, b, c, cap_up)
				if inner > 0.0:
					_up_tri(st, a, c, d, cap_up)
	return st.commit()


## The swatch for a cut face (the triangle at `index[i]`): the colour of the layer it's cut into,
## by how deep its corners were carved, so the notch shows the trunk's rings.
func _cut_uv(index: PackedInt32Array, i: int, verts: PackedVector3Array, under := false) -> Vector2:
	if _radius.is_empty():
		return SHADE.get(CUT_UV, CUT_UV) if under else CUT_UV
	var d := (_push[index[i]] + _push[index[i + 1]] + _push[index[i + 2]]) / 3.0
	var mid := verts[index[i]] + verts[index[i + 1]] + verts[index[i + 2]]
	var b := roundi(fposmod(atan2(mid.z, mid.x), TAU) / TAU * BINS) % BINS
	var uv: Vector2 = LAYERS[mini(_layer_at(d, b), LAYERS.size() - 1)][1]
	if uv.x < 0.0:
		return _bark_uv
	# the V's upper face looks down, in its own shade: a swatch darker, so the two faces read
	return SHADE.get(uv, uv) if under else uv


## A triangle wound to face `up`, whichever way round the points come.
func _up_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, up: Vector3) -> void:
	if signf(_face_normal(a, b, c).dot(up)) * _winding < 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _face_normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (b - a).cross(c - a).normalized()
