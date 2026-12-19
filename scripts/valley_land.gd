class_name ValleyLand
extends RefCounted
## The long valley's land before anything is placed on it (plans/valley.md): the generator's base
## shape on a map whose layout has a `valley` spec (Hearthvale's bowl, hills, peak and rim are left
## out there). The valley runs north-south: a floor that falls gently from the lake to the pass, a
## ridge on each side (the canyon ridge west, broken by its gaps; the wooded ridge east), the
## ground past each ridge rising to the map's edge, Frostpeak over the north end and the pass
## saddle at the south. The layout's own shapes (the lake, the river, the falls, the flats under
## the buildings, the roads) go on top, as on any map.
##
## The spec (all in world metres; x east, z south; heights above the village's ground):
##   floor:  [[z, h], ...]          the floor's height down the valley, north to south
##   west:   [[x, z, h], ...]       the west ridge's crest, north to south
##   east:   [[x, z, h], ...]       the east ridge's crest, north to south
##   west_slope / east_slope (m)    how far in from each crest its slope reaches the floor
##   gaps:   [[x, z, half], ...]    where the west ridge is cut down to the floor (the canyon gap)
##   edge:   h                      the hills at the map's edge
##   peak:   [x, z, radius, h]      Frostpeak
##   pass:   [x, z, h, half]        the saddle the road comes in over, and its width
##   north / south: z               where the floor ends and the ground climbs to the edge

var _floor: Array[Vector2] = []
var _west: Array[Vector3] = []
var _east: Array[Vector3] = []
var _gaps: Array[Vector3] = []
var _west_slope := 14.0
var _east_slope := 45.0
var _edge := 26.0
var _peak := Vector4(0, 0, 0, 0)
var _pass := Vector4(0, 0, 0, 0)
var _north := -1e6
var _south := 1e6
var _min := Vector2.ZERO
var _max := Vector2.ZERO
var _noise := FastNoiseLite.new()
var _swell := FastNoiseLite.new()
var _crag := FastNoiseLite.new()


## The spec from a layout (its `valley`), and the map's corners; false if there's none.
func setup(spec: Dictionary, origin: Vector2, size: Vector2) -> bool:
	if spec.is_empty():
		return false
	for p in spec.get("floor", []):
		_floor.append(Vector2(float(p[0]), float(p[1])))
	for p in spec.get("west", []):
		_west.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	for p in spec.get("east", []):
		_east.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	for p in spec.get("gaps", []):
		_gaps.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	_west_slope = float(spec.get("west_slope", _west_slope))
	_east_slope = float(spec.get("east_slope", _east_slope))
	_edge = float(spec.get("edge", _edge))
	var k: Array = spec.get("peak", [0, 0, 0, 0])
	_peak = Vector4(float(k[0]), float(k[1]), float(k[2]), float(k[3]))
	var s: Array = spec.get("pass", [0, 0, 0, 0])
	_pass = Vector4(float(s[0]), float(s[1]), float(s[2]), float(s[3]))
	_north = float(spec.get("north", _floor[0].x if _floor.size() > 0 else -1e6))
	_south = float(spec.get("south", _floor[-1].x if _floor.size() > 0 else 1e6))
	_min = origin
	_max = origin + size
	_noise.seed = 9
	_noise.frequency = 0.012
	_noise.fractal_octaves = 3
	_noise.fractal_gain = 0.45
	_swell.seed = 13
	_swell.frequency = 0.03
	_swell.fractal_octaves = 2
	_crag.seed = 27
	_crag.frequency = 0.05
	_crag.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_crag.fractal_octaves = 3
	return _floor.size() >= 2 and _west.size() >= 2 and _east.size() >= 2


## The floor's height at `z` (its ends held past them).
func floor_at(z: float) -> float:
	return _lerp_z2(_floor, z)


## The land's height at `w`.
func height(w: Vector2) -> float:
	var x := w.x
	var z := w.y
	var fl := floor_at(z)
	var wc := _lerp_z3(_west, z)  # (crest x, height)
	var ec := _lerp_z3(_east, z)
	var cut := 0.0
	for g in _gaps:  # the canyon gap: the ridge cut down to the floor, out to the canyon's rim
		cut = maxf(cut, (1.0 - smoothstep(g.z, g.z + 14.0, absf(z - g.y))) * (1.0 - smoothstep(18.0, 34.0, absf(x - g.x))))
	var wh := lerpf(wc.y, fl + 0.5, cut)
	var h: float
	if x < wc.x:  # past the west ridge: the ground over the canyon, then the edge hills
		h = wh + (wc.x - x) * 0.04
	elif x > ec.x:  # past the east ridge
		h = ec.y + (x - ec.x) * 0.12
	else:
		var from_w := smootherstep(0.0, _west_slope, x - wc.x)
		var from_e := smootherstep(0.0, _east_slope, ec.x - x)
		h = fl + (wh - fl) * (1.0 - from_w) + (ec.y - fl) * (1.0 - from_e)
		h += _swell.get_noise_2dv(w) * 0.7 * from_w * from_e  # gentle swells on the floor
	# above the floor's ends: climbing to the north and south edges
	if z < _north:
		h = maxf(h, fl + (_north - z) * 0.35)
	var edge_h := _edge
	if z > _south:
		var climb := (z - _south) * 0.18
		if _pass.w > 0.0:  # the saddle the road comes in over (out to the map's edge: the edge hills part for it)
			var s := smoothstep(_pass.w, _pass.w + 30.0, absf(x - _pass.x))
			climb = lerpf(minf(climb, _pass.z - fl), climb, s)
			edge_h = lerpf(_pass.z, _edge, s)
		h = maxf(h, fl + climb)
	# the map's edge rising into high hills all round
	var edge_d := minf(minf(x - _min.x, _max.x - x), minf(z - _min.y, _max.y - z))
	h = maxf(h, lerpf(edge_h, h, smoothstep(0.0, 40.0, edge_d)))
	# rougher the higher it is above the floor: the ridges' tops and flanks
	var above := clampf((h - fl) / 20.0, 0.0, 1.0)
	h += _noise.get_noise_2dv(w) * (0.6 + 3.0 * above)
	# Frostpeak over the north end
	if _peak.z > 0.0:
		var d := w.distance_to(Vector2(_peak.x, _peak.y))
		if d < _peak.z * 1.4:
			# a cone with hollow flanks (a peak, not a mesa), eased in at its foot, crags on its upper half
			var u := clampf(d / (_peak.z * 1.4), 0.0, 1.0)
			var m := _peak.w * pow(1.0 - u, 1.7) * (1.0 - smoothstep(0.75, 1.0, u))
			m += (_crag.get_noise_2dv(w) * 0.5 + 0.5) * 8.0 * (1.0 - smoothstep(0.2, 0.65, u))
			h = maxf(h, fl + m)
	return h


static func smootherstep(a: float, b: float, v: float) -> float:
	var t := clampf((v - a) / (b - a), 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


static func _lerp_z2(pts: Array[Vector2], z: float) -> float:
	if z <= pts[0].x:
		return pts[0].y
	for i in range(1, pts.size()):
		if z <= pts[i].x:
			return lerpf(pts[i - 1].y, pts[i].y, (z - pts[i - 1].x) / (pts[i].x - pts[i - 1].x))
	return pts[-1].y


## Along a crest line: Vector2(its x, its height) at `z`.
static func _lerp_z3(pts: Array[Vector3], z: float) -> Vector2:
	if z <= pts[0].y:
		return Vector2(pts[0].x, pts[0].z)
	for i in range(1, pts.size()):
		if z <= pts[i].y:
			var t := (z - pts[i - 1].y) / (pts[i].y - pts[i - 1].y)
			return Vector2(lerpf(pts[i - 1].x, pts[i].x, t), lerpf(pts[i - 1].z, pts[i].z, t))
	return Vector2(pts[-1].x, pts[-1].z)
