class_name Pigeons
extends Node3D
## A flock of pigeons on the square (plans/old-town.md, phase 8): pecking and strutting about its
## patch, stepping out of the townsfolk's way, and all up together when you come close (sooner if you
## run at them), round over the roofs to a ridge, and down again once it's quiet. On the roof at night.

enum { GROUND, UP, ROOF, DOWN }

const MODEL := preload("res://models/village/town_prop_pigeon.gltf")
const COO := preload("res://audio/country/wood_pigeon.mp3")
const COO_DB := -20.0
const COO_GAP := Vector2(18.0, 50.0)
const SHY := 3.2
const SHY_RUN := 6.0
const RUNNING := 4.5
const SEEN := 80.0
const SPEED := 7.5
const FLAPS := 9.0
const SHOULDER := Vector3(0.03, 0.155, 0.0)
const SCALE := 1.15

var count := 8
var radius := 3.0
## Roof ridges to fly to (world positions).
var perches := PackedVector3Array()
var crowd: TownCrowd

var _birds: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _calm := 0.0  # seconds till they dare come down
var _last_player := Vector3.INF
var _coo: AudioStreamPlayer3D
var _coo_in := 10.0
static var _parts: Array[Mesh] = []  # body, head, a wing (left, right)


func _ready() -> void:
	add_to_group("pigeons")
	_rng.seed = hash(str(global_position))
	_load_parts()
	for i in count:
		var n := Node3D.new()
		n.scale = Vector3.ONE * SCALE * _rng.randf_range(0.92, 1.06)
		add_child(n)
		var meshes: Array[MeshInstance3D] = []
		for m in _parts:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.visibility_range_end = 60.0
			n.add_child(mi)
			meshes.append(mi)
			OldTownLook.apply(mi)
		for w: int in [2, 3]:
			meshes[w].visible = false
		n.position = _patch()
		n.rotation.y = _rng.randf() * TAU
		_birds.append({"node": n, "parts": meshes, "state": GROUND, "t": 0.0, "wait": _rng.randf() * 2.0, "goal": n.position, "from": Vector3.ZERO, "to": Vector3.ZERO, "long": 1.0, "peck": _rng.randf() * 5.0})
	_coo = AudioStreamPlayer3D.new()
	_coo.stream = COO
	_coo.volume_db = COO_DB
	_coo.unit_size = 4.0
	_coo.max_distance = 30.0
	_coo.bus = &"Ambience"
	add_child(_coo)


## The model's pieces: its body and legs as one, its head, and its wings split at the middle, each
## about its shoulder.
static func _load_parts() -> void:
	if not _parts.is_empty():
		return
	var made := MODEL.instantiate()
	var body := SurfaceTool.new()
	var head := SurfaceTool.new()
	var wings: MeshInstance3D
	var mat: Material
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	head.begin(Mesh.PRIMITIVE_TRIANGLES)
	for m: MeshInstance3D in made.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		if n.contains("Head"):
			head.append_from(m.mesh, 0, m.transform)
		elif n.contains("Wings"):
			wings = m
		else:
			mat = m.mesh.surface_get_material(0)
			body.append_from(m.mesh, 0, m.transform)
	body.set_material(mat)
	head.set_material(mat)
	_parts = [body.commit(), head.commit()]
	for side: float in [-1.0, 1.0]:
		var a := wings.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in v.size():
			v[i] = wings.transform * v[i]
		for i in range(0, idx.size(), 3):
			if (v[idx[i]].x + v[idx[i + 1]].x + v[idx[i + 2]].x) * side > 0.0:
				keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
		for i in v.size():
			v[i] -= Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_INDEX] = keep
		var w := ArrayMesh.new()
		w.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		w.surface_set_material(0, wings.mesh.surface_get_material(0))
		_parts.append(w)
	made.free()


## How many are on the ground / in the air / on a roof (tests).
func states() -> Dictionary:
	var out := {"ground": 0, "air": 0, "roof": 0}
	for b in _birds:
		out[{GROUND: "ground", UP: "air", DOWN: "air", ROOF: "roof"}[b["state"]]] += 1
	return out


func _patch() -> Vector3:
	var a := _rng.randf() * TAU
	var r := radius * sqrt(_rng.randf())
	return _ground(Vector3(cos(a) * r, 0.0, sin(a) * r))


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, (crowd.floor_at(global_position + p) if crowd and crowd.paths else global_position.y) - global_position.y, p.z)


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var near := player != null and player.global_position.distance_to(global_position) < SEEN
	visible = near
	if not near:
		_last_player = Vector3.INF
		return
	var pace := 0.0 if _last_player == Vector3.INF else player.global_position.distance_to(_last_player) / maxf(delta, 0.001)
	_last_player = player.global_position
	var shy := SHY_RUN if pace > RUNNING and pace < 60.0 else SHY
	var h := VillagerDay.hours(DayNight.time)
	var roost := h > 19.8 or h < 6.3
	_calm -= delta
	var scared := false
	for b in _birds:
		if b["state"] == GROUND and (b["node"] as Node3D).global_position.distance_to(player.global_position) < shy:
			scared = true
	if scared or player.global_position.distance_to(global_position) < radius + 3.0:
		_calm = maxf(_calm, 9.0)
	if scared or roost:
		for b in _birds:
			if b["state"] == GROUND and b["t"] >= 0.0:
				b["t"] = -_rng.randf_range(0.0, 0.35 if scared else 6.0) - 0.001  # (counting down to its own take-off)
	for b in _birds:
		_bird(b, delta, roost)
	_coo_in -= delta
	if _coo_in <= 0.0:
		_coo_in = _rng.randf_range(COO_GAP.x, COO_GAP.y)
		if not roost and states()["ground"] > 2:
			_coo.pitch_scale = _rng.randf_range(0.94, 1.08)
			_coo.play()


func _bird(b: Dictionary, delta: float, roost: bool) -> void:
	var n: Node3D = b["node"]
	match int(b["state"]):
		GROUND:
			if b["t"] < 0.0:
				b["t"] += delta
				if b["t"] >= 0.0:
					_fly(b, UP)
				return
			_strut(b, n, delta)
		ROOF:
			b["wait"] -= delta
			if b["wait"] <= 0.0 and _calm <= 0.0 and not roost:
				_fly(b, DOWN)
		_:
			_wing(b, n, delta)


## A few steps, head nodding; a stop to peck.
func _strut(b: Dictionary, n: Node3D, delta: float) -> void:
	b["wait"] -= delta
	b["peck"] += delta
	var head: MeshInstance3D = b["parts"][1]
	if b["wait"] > 0.0:  # standing: pecking in bursts
		var dip := maxf(0.0, sin(b["peck"] * 7.0)) * (1.0 if sin(b["peck"] * 0.9) > 0.1 else 0.0)
		head.position = Vector3(0.0, -0.10 * dip, 0.045 * dip)
		head.rotation.x = 0.55 * dip
		return
	var to: Vector3 = b["goal"] - n.position
	to.y = 0.0
	if to.length() < 0.05:
		b["wait"] = _rng.randf_range(1.0, 5.0)
		b["goal"] = _patch() if _rng.randf() < 0.3 else _ground(n.position + Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(-0.8, 0.8)))
		var g: Vector3 = b["goal"]
		if Vector2(g.x, g.z).length() > radius:
			b["goal"] = _patch()
		if crowd:  # (out from under people's feet)
			for p in crowd.out():
				if p.global_position.distance_to(n.global_position) < 1.3:
					var off := n.global_position - p.global_position
					b["goal"] = _ground(n.position + Vector3(off.x, 0.0, off.z).normalized() * 1.2)
					b["wait"] = 0.0
		return
	head.rotation.x = 0.0
	head.position = Vector3(0.0, 0.0, 0.014 * sin(b["peck"] * 20.0))
	n.position += to.normalized() * minf(0.32 * delta, to.length())
	n.position.y = b["goal"].y
	n.rotation.y = lerp_angle(n.rotation.y, atan2(to.x, to.z), 1.0 - exp(-9.0 * delta))


func _fly(b: Dictionary, way: int) -> void:
	if perches.is_empty():
		b["t"] = 0.0
		return
	var n: Node3D = b["node"]
	b["state"] = way
	b["t"] = 0.0
	b["from"] = n.position
	b["to"] = perches[_rng.randi() % perches.size()] - global_position + Vector3(_rng.randf_range(-0.25, 0.25), 0.0, _rng.randf_range(-0.1, 0.1)) if way == UP else _patch()
	b["long"] = maxf((b["from"] as Vector3).distance_to(b["to"]) * 1.25 / SPEED, 1.2)
	b["side"] = _rng.randf_range(-3.0, 3.0)
	(b["parts"][1] as MeshInstance3D).transform = Transform3D.IDENTITY
	for w: int in [2, 3]:
		(b["parts"][w] as MeshInstance3D).visible = true


func _wing(b: Dictionary, n: Node3D, delta: float) -> void:
	b["t"] += delta / float(b["long"])
	var k := minf(b["t"], 1.0)
	var at := _arc(b, k)
	var ahead := _arc(b, minf(k + 0.02, 1.0)) - at
	n.position = at
	if ahead.length() > 0.001:
		n.rotation = Vector3(clampf(-atan2(ahead.y, Vector2(ahead.x, ahead.z).length()), -0.8, 0.6), atan2(ahead.x, ahead.z), 0.0)
	b["peck"] += delta
	var glide: bool = b["state"] == DOWN and k > 0.35 and k < 0.85
	var beat := 0.18 if glide else sin(b["peck"] * TAU * FLAPS) * 0.95 + 0.15
	for w: int in [2, 3]:
		var side := -1.0 if w == 2 else 1.0
		(b["parts"][w] as MeshInstance3D).transform = Transform3D(Basis(Vector3.BACK, beat * side), Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
	if k >= 1.0:
		b["state"] = ROOF if b["state"] == UP else GROUND
		b["t"] = 0.0
		b["wait"] = _rng.randf_range(4.0, 16.0) if b["state"] == ROOF else _rng.randf_range(0.5, 2.0)
		b["goal"] = n.position
		n.rotation = Vector3(0.0, n.rotation.y, 0.0)
		for w: int in [2, 3]:
			(b["parts"][w] as MeshInstance3D).visible = false


func _arc(b: Dictionary, k: float) -> Vector3:
	var a: Vector3 = b["from"]
	var c: Vector3 = b["to"]
	var e := smoothstep(0.0, 1.0, k) * 0.5 + k * 0.5
	var side := (c - a).cross(Vector3.UP).normalized() * float(b["side"]) * sin(PI * k)
	return a.lerp(c, e) + side + Vector3.UP * 2.2 * sin(PI * minf(k * 1.15, 1.0))
