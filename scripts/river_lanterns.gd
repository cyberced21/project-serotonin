class_name RiverLanterns
extends Node3D
## The festival's paper lanterns on the river (plans/ending.md, phase 5): each set down at the bank goes
## out to the current and drifts down under the bridge, a little up and down with the water, till it's
## round the bend and out. Drawn as one MultiMesh; a few real lights go along with them.
## It also knows the river by the square: its line, its banks and the bridge (FestivalScene stands people there).

const MOST := 96
const SPEED := 0.62  # (m/s: the current, and a little hurry)
const OUT_IN := 4.0  # how soon one's out in the current (s)
const GOES := 62.0  # how far past the bridge they're seen
const LIGHTS := 5
const SMALL := 1.25

var _line := PackedVector2Array()  # the river's middle, from its source down
var _far := PackedFloat32Array()  # how far along it each point is
var _level := 0.0
var bridge_at := 0.0  # where along it the bridge is
var bridge: Footbridge
## +1 or -1: which of its sides the town's on (over `across`).
var home_side := 1.0
var _bed := 0.0  # half as wide as the water
var _afloat: Array[Dictionary] = []  # {along, off, to, t, turn}
var _mm: MultiMeshInstance3D
var _lights: Array[OmniLight3D] = []
var _terrain: Terrain3D


## The river nearest `town` and the bridge over it, or false.
func find(town: Vector3) -> bool:
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	var here := Vector2(town.x, town.z)
	var best := INF
	for b: Footbridge in get_tree().get_nodes_in_group("footbridge"):
		var mid := (b.from + b.to) / 2.0
		var d := Vector2(mid.x, mid.z).distance_to(here)
		if d < best:
			best = d
			bridge = b
	if bridge == null or _terrain == null:
		return false
	var over := (bridge.from + bridge.to) / 2.0
	best = INF
	for r: River in get_tree().get_nodes_in_group("river"):
		if r.points.size() < 2:
			continue
		var pts := WorldMap.spline(Array(r.points), false)
		for i in pts.size():
			var d := pts[i].distance_to(Vector2(over.x, over.z))
			if d < best:
				best = d
				_line = pts
				_bed = r.half_width
	if best > 12.0:
		return false
	_far.resize(_line.size())
	_far[0] = 0.0
	for i in range(1, _line.size()):
		_far[i] = _far[i - 1] + _line[i].distance_to(_line[i - 1])
	bridge_at = along(over)
	var water := WaterBody.surface_at(get_tree(), Vector3(point(bridge_at).x, 0.0, point(bridge_at).y))
	_level = water.surface_height if water else over.y - 0.6
	home_side = signf(across(bridge_at).dot(here - point(bridge_at)))
	return true


## How far along the river is nearest `p`.
func along(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var best := INF
	var at := 0.0
	for i in _line.size() - 1:
		var c := Geometry2D.get_closest_point_to_segment(q, _line[i], _line[i + 1])
		if c.distance_to(q) < best:
			best = c.distance_to(q)
			at = _far[i] + c.distance_to(_line[i])
	return at


func _leg(at: float) -> int:
	return clampi(_far.bsearch(at) - 1, 0, _line.size() - 2)


func point(at: float) -> Vector2:
	var i := _leg(at)
	return _line[i].lerp(_line[i + 1], clampf((at - _far[i]) / maxf(_far[i + 1] - _far[i], 0.001), 0.0, 1.0))


## Square to the current there (XZ).
func across(at: float) -> Vector2:
	return (point(at + 1.0) - point(at - 1.0)).normalized().orthogonal()


## Dry land at the water's edge at `at`, on `side` (home_side, or the other), `back` m from the water.
func bank(at: float, side: float, back := 0.4) -> Vector3:
	var mid := point(at)
	var out := across(at) * side
	for i in 60:
		var p := mid + out * (0.5 + i * 0.15)
		var h: float = _terrain.data.get_height(Vector3(p.x, 0.0, p.y))
		if not is_nan(h) and h > _level + 0.1:
			p += out * back
			return Vector3(p.x, _terrain.data.get_height(Vector3(p.x, 0.0, p.y)), p.y)
	return Vector3.INF


## Where the water is off `at` on that bank, a step out.
func water_off(at: float, side: float) -> Vector3:
	var b := bank(at, side, -0.55)
	return Vector3(b.x, _level, b.z)


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = LanternString.lantern_mesh("river")
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.top_level = true
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm)
	_mm.set_instance_shader_parameter(&"lit", 1.0)
	for i in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = LanternString.LIGHT
		l.omni_range = 5.5
		l.light_energy = 0.0
		l.light_specular = 0.6
		l.top_level = true
		l.visible = false
		add_child(l)
		_lights.append(l)
	set_process(false)


## One set down at `p` (world, at the bank). Its place in `state` says where it's got to.
func set_down(p: Vector3) -> Dictionary:
	var at := along(p)
	var off := across(at).dot(Vector2(p.x, p.z) - point(at))
	var one := {"along": at, "off": off, "from": off, "to": randf_range(-0.55, 0.55) * _bed, "t": 0.0, "turn": randf() * TAU, "pace": randf_range(0.85, 1.15)}
	if _afloat.size() >= MOST:
		_afloat.pop_front()
	_afloat.append(one)
	set_process(true)
	return one


## A few already on their way, from up the river: `n` between `from` and `to` along it.
func drift(n: int, from: float, to: float) -> void:
	for i in n:
		var one := set_down(Vector3(point(lerpf(from, to, (i + randf()) / n)).x, _level, point(lerpf(from, to, (i + randf()) / n)).y))
		one["t"] = OUT_IN
		one["off"] = one["to"]


func count() -> int:
	return _afloat.size()


func where(one: Dictionary) -> Vector3:
	var at: float = one["along"]
	var p := point(at) + across(at) * float(one["off"])
	return Vector3(p.x, _level + Waves.height(p, 0.3) + 0.01, p.y)


func clear() -> void:
	_afloat.clear()
	_process(0.0)


func _process(delta: float) -> void:
	for i in range(_afloat.size() - 1, -1, -1):
		var one := _afloat[i]
		one["t"] += delta
		var k := smoothstep(0.0, OUT_IN, float(one["t"]))
		one["along"] += SPEED * float(one["pace"]) * delta * lerpf(0.15, 1.0, k)
		one["off"] = lerpf(one["from"], one["to"], k) if one["t"] < OUT_IN else float(one["to"]) + 0.18 * sin(float(one["t"]) * 0.3 + float(one["turn"]))
		if one["along"] > bridge_at + GOES:
			_afloat.remove_at(i)
	var mm := _mm.multimesh
	mm.visible_instance_count = _afloat.size()
	for i in _afloat.size():
		var one := _afloat[i]
		var size := SMALL * clampf((bridge_at + GOES - float(one["along"])) / 4.0, 0.01, 1.0) * smoothstep(-0.05, 0.4, float(one["t"]))
		var sway := Basis.from_euler(Vector3(0.05 * sin(one["t"] * 1.3), float(one["turn"]) + float(one["t"]) * 0.12, 0.05 * cos(one["t"] * 1.1)))
		mm.set_instance_transform(i, Transform3D(sway.scaled(Vector3.ONE * maxf(size, 0.01)), where(one)))
	if not _afloat.is_empty():  # (the box they're drawn within)
		var box := AABB(where(_afloat[0]), Vector3.ZERO)
		for one in _afloat:
			box = box.expand(where(one))
		mm.custom_aabb = box.grow(1.0)
	for i in LIGHTS:  # (each goes with one of them, spread through them)
		var l := _lights[i]
		l.visible = _afloat.size() > i * 3
		if l.visible:
			var one := _afloat[mini(i * maxi(_afloat.size() / LIGHTS, 1), _afloat.size() - 1)]
			var at := where(one) + Vector3.UP * 0.55
			l.global_position = at if l.global_position.distance_to(at) > 25.0 or l.light_energy <= 0.0 else l.global_position.lerp(at, 1.0 - exp(-1.2 * delta))
			l.light_energy = 1.1
	if _afloat.is_empty():
		set_process(false)
