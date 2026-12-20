extends Node
## Life in the Pinewood (plans/pinewood-alive.md, phases 5-7), near you and only while you're in a
## wood (forest floor under you): snakes sliding through the undergrowth (slipping off when you
## come close), squirrels hopping about and running up the trunks, birds flitting between the
## crowns, an owl after dark (hooting, gliding from crown to crown) and a fox trotting past at dusk
## and dawn. All ambient: nothing to catch, nothing that harms you. Each is a few meshes moved in
## code (the squirrel and bird are the picked CC0 models, models/animals/; the snake and fox are
## built here), started again somewhere near you once it's gone off.

## Things are about within this far of you (m); farther, they're started again near you.
const NEAR := 26.0
## Snakes: how many, how fast they slide and flee (m/s), how near you may come before they go (m).
const SNAKES := 2
const SNAKE_SPEED := 0.55
const SNAKE_FLEE := 1.9
const SNAKE_SHY := 3.5
const SNAKE_SEGMENTS := 12
const SNAKE_LENGTH := 1.3
## Squirrels: how many, their hop (m/s), and how high up a trunk they climb before they're gone.
const SQUIRRELS := 3
const SQUIRREL_SPEED := 2.2
const CLIMB := 6.0
## Birds by day (flitting between crowns), the owl by night.
const BIRDS := 3
## The fox's hours (dusk and dawn) and its trot (m/s).
const FOX_HOURS := [Vector2(18.5, 21.5), Vector2(4.5, 7.0)]
const FOX_SPEED := 1.4
const SQUIRREL_CALL := preload("res://audio/country/squirrel.mp3")
const OWL_CALL := preload("res://audio/country/tawny_owl.mp3")
## The woodpecker, by day, from a crown near you now and then: one burst of its drumming (the
## recording's bursts start at these seconds), every KNOCK_GAP seconds or so.
const WOODPECKER := preload("res://audio/country/woodpecker.mp3")
const KNOCKS := [2.1, 8.1, 17.1, 23.9, 29.6]
const KNOCK_GAP := Vector2(18.0, 45.0)
## Something slipping off through the undergrowth (a snake fleeing you): a moment of rustle.
const RUSTLE := preload("res://audio/country/rustle.mp3")
const RUSTLES := [0.9, 3.9, 5.4, 7.6]

var in_forest := false
var snakes: Array = []    # each {root, segs: [Node3D], trail: PackedVector3Array, head, dir, t, flee}
var squirrels: Array = []  # each {node, at, dir, hop, climb: Vector3 (trunk) or INF, up, t}
var birds: Array = []      # each {node, from, to, t, dur}
var owl: Dictionary = {}
var fox: Dictionary = {}
var knocks := 0  # (how many times the woodpecker's drummed: for the test)
var _knock_in := 8.0
var _check_in := 0.0
var _rng := RandomNumberGenerator.new()
var _terrain: Node
var _trees := PackedVector3Array()  # stand trees near you (crowns and trunks), refreshed now and then


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rng.seed = 7707


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		_hide_all()
		return
	var at := player.global_position
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = 0.7
		_terrain = get_tree().get_first_node_in_group("terrain")
		var data: Object = _terrain.get("data") if _terrain else null
		in_forest = data != null and int(data.call("get_control_base_id", at)) == WorldMap.TEX_FOREST
		_near_trees(at)
		if in_forest and snakes.is_empty():
			_make_all()
	if not in_forest or snakes.is_empty():
		_hide_all()
		return
	var hour := VillagerDay.hours(DayNight.time)
	var night := DayNight.is_night()
	for s in snakes:
		_snake(s, delta, at, night)
	for q in squirrels:
		_squirrel(q, delta, at, night)
	for b in birds:
		_bird(b, delta, at, night)
	_knock_in -= delta
	if _knock_in <= 0.0:
		_knock_in = _rng.randf_range(KNOCK_GAP.x, KNOCK_GAP.y)
		if not night:
			knocks += 1
			_call(WOODPECKER, _crown(at), -8.0, KNOCKS[_rng.randi() % KNOCKS.size()], 2.2)
	_owl(delta, at, night)
	var dusk := false
	for h: Vector2 in FOX_HOURS:
		dusk = dusk or (hour > h.x and hour < h.y)
	_fox(delta, at, dusk)


# --- snakes --------------------------------------------------------------------------------------

func _snake(s: Dictionary, delta: float, at: Vector3, night: bool) -> void:
	var root: Node3D = s["root"]
	root.visible = not night  # (cold-blooded: tucked away after dark)
	if night:
		return
	var head: Vector3 = s["head"]
	var to_you := Vector2(at.x - head.x, at.z - head.z)
	if to_you.length() < SNAKE_SHY and not s["flee"]:
		s["flee"] = true  # off into the ferns, away from you
		s["dir"] = -to_you.normalized()
		_call(RUSTLE, head, -20.0, RUSTLES[_rng.randi() % RUSTLES.size()], 1.4)
	if to_you.length() > NEAR or float(s["t"]) > 40.0:
		_place_snake(s, at)
		return
	s["t"] = float(s["t"]) + delta
	var speed := SNAKE_FLEE if s["flee"] else SNAKE_SPEED
	var dir: Vector2 = s["dir"]
	# the S: the head swings across its way and the body follows its track
	var swing := sin(float(s["t"]) * (6.0 if s["flee"] else 3.2)) * 0.9
	var way := dir.rotated(swing)
	if not s["flee"] and _rng.randf() < delta * 0.15:
		s["dir"] = dir.rotated(_rng.randf_range(-0.8, 0.8))
	head += Vector3(way.x, 0, way.y) * speed * delta
	head.y = _h(head)
	s["head"] = head
	var trail: PackedVector3Array = s["trail"]
	if trail.is_empty() or trail[0].distance_to(head) > SNAKE_LENGTH / SNAKE_SEGMENTS:
		trail.insert(0, head)
		if trail.size() > SNAKE_SEGMENTS + 2:
			trail.resize(SNAKE_SEGMENTS + 2)
		s["trail"] = trail
	var segs: Array = s["segs"]
	for i in segs.size():
		var p: Vector3 = trail[mini(i, trail.size() - 1)]
		var q: Vector3 = trail[mini(i + 1, trail.size() - 1)]
		var seg: Node3D = segs[i]
		seg.global_position = p + Vector3.UP * 0.04
		if p.distance_to(q) > 0.001:
			seg.look_at(q + Vector3.UP * 0.04, Vector3.UP)


func _place_snake(s: Dictionary, at: Vector3) -> void:
	var a := _rng.randf() * TAU
	var head := at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(9.0, 18.0)
	head.y = _h(head)
	s["head"] = head
	s["dir"] = Vector2(cos(a + PI + _rng.randf_range(-1.2, 1.2)), sin(a + PI + _rng.randf_range(-1.2, 1.2)))  # roughly across your way
	s["trail"] = PackedVector3Array([head])
	s["t"] = 0.0
	s["flee"] = false


func _make_snake() -> Dictionary:
	var root := Node3D.new()
	root.name = "Snake"
	add_child(root)
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.32, 0.38, 0.18)
	body.roughness = 0.6
	var belly := StandardMaterial3D.new()
	belly.albedo_color = Color(0.62, 0.58, 0.32)
	var segs: Array = []
	for i in SNAKE_SEGMENTS:
		var seg := MeshInstance3D.new()
		var box := BoxMesh.new()
		var taper := 1.0 - float(i) / SNAKE_SEGMENTS * 0.75  # (thick behind the head, to a thin tail)
		box.size = Vector3(0.07 * taper + 0.02, 0.05 * taper + 0.015, SNAKE_LENGTH / SNAKE_SEGMENTS * 1.3)
		box.material = body if i % 3 != 2 else belly
		seg.mesh = box
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(seg)
		segs.append(seg)
	var s := {"root": root, "segs": segs, "trail": PackedVector3Array(), "head": Vector3.ZERO, "dir": Vector2.RIGHT, "t": 0.0, "flee": false}
	return s


# --- squirrels -------------------------------------------------------------------------------------

func _squirrel(q: Dictionary, delta: float, at: Vector3, night: bool) -> void:
	var n: Node3D = q["node"]
	n.visible = not night
	if night:
		return
	q["t"] = float(q["t"]) + delta
	var p: Vector3 = q["at"]
	if q["climb"] != Vector3.INF:  # spiralling up its trunk, then gone into the crown
		var trunk: Vector3 = q["climb"]
		q["up"] = float(q["up"]) + delta * 1.6
		var a := float(q["up"]) * 2.4
		n.global_position = trunk + Vector3(cos(a) * 0.32, float(q["up"]), sin(a) * 0.32)
		n.rotation = Vector3(-PI / 2.0, -a, 0)
		if float(q["up"]) > CLIMB:
			_place_squirrel(q, at)
		return
	if Vector2(p.x - at.x, p.z - at.z).length() > NEAR:
		_place_squirrel(q, at)
		return
	var dir: Vector2 = q["dir"]
	if _rng.randf() < delta * 0.5:
		dir = dir.rotated(_rng.randf_range(-1.6, 1.6))
		q["dir"] = dir
	# hop, hop, stop and look about
	var going := fmod(float(q["t"]), 3.0) < 1.6
	if going:
		p += Vector3(dir.x, 0, dir.y) * SQUIRREL_SPEED * delta
	p.y = _h(p)
	q["at"] = p
	var bob := absf(sin(float(q["t"]) * 11.0)) * 0.12 if going else 0.0
	n.global_position = p + Vector3.UP * bob
	n.rotation = Vector3(0, atan2(dir.x, dir.y), 0)
	# now and then off up the nearest trunk
	if _rng.randf() < delta * 0.12:
		var best := Vector3.INF
		for t in _trees:
			if Vector2(t.x - p.x, t.z - p.z).length() < Vector2(best.x - p.x, best.z - p.z).length():
				best = t
		if best != Vector3.INF and Vector2(best.x - p.x, best.z - p.z).length() < 8.0:
			q["climb"] = Vector3(best.x, _h(best), best.z)
			q["up"] = 0.3
			_call(SQUIRREL_CALL, n.global_position, -16.0)


func _place_squirrel(q: Dictionary, at: Vector3) -> void:
	var a := _rng.randf() * TAU
	var p := at + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(6.0, 16.0)
	p.y = _h(p)
	q["at"] = p
	q["dir"] = Vector2.from_angle(_rng.randf() * TAU)
	q["climb"] = Vector3.INF
	q["up"] = 0.0
	q["t"] = _rng.randf() * 3.0


# --- birds and the owl -------------------------------------------------------------------------------

func _bird(b: Dictionary, delta: float, at: Vector3, night: bool) -> void:
	var n: Node3D = b["node"]
	n.visible = not night
	if night:
		return
	b["t"] = float(b["t"]) + delta
	var from: Vector3 = b["from"]
	var to: Vector3 = b["to"]
	var k := clampf(float(b["t"]) / float(b["dur"]), 0.0, 1.0)
	if k >= 1.0 or Vector2(to.x - at.x, to.z - at.z).length() > NEAR + 10.0:
		if float(b["t"]) > float(b["dur"]) + _rng.randf_range(0.5, 4.0) or Vector2(to.x - at.x, to.z - at.z).length() > NEAR + 10.0:
			b["from"] = to
			b["to"] = _crown(at)
			b["t"] = 0.0
			b["dur"] = maxf((b["to"] as Vector3).distance_to(to) / 5.0, 0.6)
		n.global_position = to
		return
	var p := from.lerp(to, k) + Vector3.UP * sin(k * PI) * 1.6  # a little arc between the crowns
	n.global_position = p
	if Vector2(to.x - p.x, to.z - p.z).length() > 0.05:
		n.look_at(Vector3(to.x, p.y, to.z), Vector3.UP)
	n.scale = Vector3(1.0, 0.8 + 0.3 * absf(sin(float(b["t"]) * 30.0)), 1.0)  # (wingbeats, roughly)


func _owl(delta: float, at: Vector3, night: bool) -> void:
	var n: Node3D = owl["node"]
	n.visible = night
	if not night:
		return
	owl["t"] = float(owl["t"]) + delta
	var from: Vector3 = owl["from"]
	var to: Vector3 = owl["to"]
	var k := clampf(float(owl["t"]) / float(owl["dur"]), 0.0, 1.0)
	n.global_position = from.lerp(to, smoothstep(0.0, 1.0, k)) - Vector3.UP * sin(k * PI) * 2.0  # a swoop
	if k < 1.0 and Vector2(to.x - n.global_position.x, to.z - n.global_position.z).length() > 0.05:
		n.look_at(Vector3(to.x, n.global_position.y, to.z), Vector3.UP)
	owl["call_in"] = float(owl["call_in"]) - delta
	if float(owl["call_in"]) <= 0.0:
		owl["call_in"] = _rng.randf_range(14.0, 30.0)
		_call(OWL_CALL, n.global_position, -10.0)
	if float(owl["t"]) > float(owl["dur"]) + float(owl["perch"]) or Vector2(to.x - at.x, to.z - at.z).length() > NEAR + 15.0:
		owl["from"] = n.global_position
		owl["to"] = _crown(at)
		owl["t"] = 0.0
		owl["dur"] = maxf((owl["to"] as Vector3).distance_to(owl["from"]) / 6.0, 1.0)
		owl["perch"] = _rng.randf_range(15.0, 40.0)


func _crown(at: Vector3) -> Vector3:
	if _trees.is_empty():
		var a := _rng.randf() * TAU
		return at + Vector3(cos(a) * 12.0, 7.0, sin(a) * 12.0)
	var t: Vector3 = _trees[_rng.randi() % _trees.size()]
	return Vector3(t.x, _h(t) + _rng.randf_range(5.5, 8.5), t.z)


# --- the fox -----------------------------------------------------------------------------------------

func _fox(delta: float, at: Vector3, dusk: bool) -> void:
	var n: Node3D = fox["node"]
	if not dusk:
		n.visible = false
		fox["t"] = -1.0
		return
	if float(fox["t"]) < 0.0:  # a pass across your view: from one side to the other, a little way off
		var a := _rng.randf() * TAU
		var side := Vector3(cos(a), 0, sin(a))
		var off := Vector3(-side.z, 0, side.x) * _rng.randf_range(8.0, 14.0)
		fox["from"] = at + off - side * 24.0
		fox["to"] = at + off + side * 24.0
		fox["t"] = 0.0
	fox["t"] = float(fox["t"]) + delta
	var from: Vector3 = fox["from"]
	var to: Vector3 = fox["to"]
	var k := float(fox["t"]) * FOX_SPEED / from.distance_to(to)
	if k >= 1.0:
		n.visible = false
		if float(fox["t"]) * FOX_SPEED > from.distance_to(to) + 40.0:  # (a while before the next)
			fox["t"] = -1.0
		return
	var p := from.lerp(to, k)
	p.y = _h(p) + absf(sin(float(fox["t"]) * 9.0)) * 0.04
	n.visible = true
	n.global_position = p
	n.look_at(Vector3(to.x, p.y, to.z), Vector3.UP)


func _make_fox() -> Node3D:
	var root := Node3D.new()
	root.name = "Fox"
	add_child(root)
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color(0.82, 0.42, 0.14)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.94, 0.92, 0.88)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.15, 0.1, 0.08)
	# body, head and snout, ears, legs, the brush of its tail with its white tip (-Z is its front)
	for part: Array in [[Vector3(0.22, 0.2, 0.55), Vector3(0, 0.32, 0), orange], [Vector3(0.18, 0.17, 0.2), Vector3(0, 0.42, -0.34), orange],
			[Vector3(0.08, 0.07, 0.14), Vector3(0, 0.39, -0.48), white], [Vector3(0.05, 0.09, 0.03), Vector3(-0.06, 0.54, -0.32), dark],
			[Vector3(0.05, 0.09, 0.03), Vector3(0.06, 0.54, -0.32), dark], [Vector3(0.05, 0.24, 0.05), Vector3(-0.07, 0.12, -0.2), dark],
			[Vector3(0.05, 0.24, 0.05), Vector3(0.07, 0.12, -0.2), dark], [Vector3(0.05, 0.24, 0.05), Vector3(-0.07, 0.12, 0.2), dark],
			[Vector3(0.05, 0.24, 0.05), Vector3(0.07, 0.12, 0.2), dark], [Vector3(0.13, 0.13, 0.42), Vector3(0, 0.3, 0.46), orange],
			[Vector3(0.1, 0.1, 0.1), Vector3(0, 0.29, 0.7), white]]:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = part[2]
		m.mesh = box
		m.position = part[1]
		root.add_child(m)
	root.visible = false
	return root


## The owl, built here: a round body and head (-Z its front), ear tufts, a pale face with big
## eyes that catch the light a little, a beak, wings folded at its sides. `owl_coat` recolours it.
func _make_owl() -> Node3D:
	var root := Node3D.new()
	root.name = "Owl"
	add_child(root)
	var face := StandardMaterial3D.new()
	face.albedo_color = Color(0.86, 0.78, 0.62)
	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(1.0, 0.8, 0.25)
	eye.emission_enabled = true
	eye.emission = Color(1.0, 0.75, 0.2)
	eye.emission_energy_multiplier = 0.6
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.06, 0.05)
	var parts := [  # [mesh, position, material or null for the coat, name]
		[_sphere(0.16, 0.36), Vector3(0, 0.2, 0), null, "Body"],
		[_sphere(0.14, 0.26), Vector3(0, 0.46, -0.01), null, "Head"],
		[_box(Vector3(0.05, 0.09, 0.04)), Vector3(-0.08, 0.6, 0), null, "TuftL"],
		[_box(Vector3(0.05, 0.09, 0.04)), Vector3(0.08, 0.6, 0), null, "TuftR"],
		[_box(Vector3(0.2, 0.15, 0.03)), Vector3(0, 0.46, -0.13), face, "Face"],
		[_sphere(0.035, 0.07), Vector3(-0.05, 0.48, -0.15), eye, "EyeL"],
		[_sphere(0.035, 0.07), Vector3(0.05, 0.48, -0.15), eye, "EyeR"],
		[_sphere(0.015, 0.03), Vector3(-0.05, 0.48, -0.18), dark, "PupilL"],
		[_sphere(0.015, 0.03), Vector3(0.05, 0.48, -0.18), dark, "PupilR"],
		[_box(Vector3(0.03, 0.05, 0.04)), Vector3(0, 0.42, -0.16), dark, "Beak"],
		[_box(Vector3(0.05, 0.26, 0.24)), Vector3(-0.16, 0.2, 0.02), null, "WingL"],
		[_box(Vector3(0.05, 0.26, 0.24)), Vector3(0.16, 0.2, 0.02), null, "WingR"]]
	for part in parts:
		var m := MeshInstance3D.new()
		m.mesh = part[0]
		m.position = part[1]
		m.name = part[3]
		if part[2] != null:
			m.material_override = part[2]
		m.set_meta("coat", part[2] == null)
		root.add_child(m)
	owl_coat(root, Color(0.42, 0.32, 0.22))
	root.visible = false
	return root


## The owl's feathers in `color` (its wings a shade darker).
static func owl_coat(owl_node: Node3D, color: Color) -> void:
	for m: MeshInstance3D in owl_node.get_children():
		if m.get_meta("coat", false):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color.darkened(0.25) if m.name.begins_with("Wing") else color
			m.material_override = mat


func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 10
	s.rings = 6
	return s


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


# --- making, hiding, helpers -------------------------------------------------------------------

func _make_all() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var at := player.global_position
	for i in SNAKES:
		var s := _make_snake()
		_place_snake(s, at)
		snakes.append(s)
	var sq: PackedScene = load("res://models/animals/squirrel_ours.glb")
	for i in SQUIRRELS:
		var n := sq.instantiate() as Node3D
		n.name = "Squirrel"
		n.scale = Vector3.ONE * 1.2  # (a red squirrel's ~25 cm)
		add_child(n)
		for m in n.find_children("*", "MeshInstance3D", true, false):  # (its colours: the palette, as the meadow's)
			(m as MeshInstance3D).material_override = PaletteMaterial.for_mesh((m as MeshInstance3D).mesh)
		var q := {"node": n}
		_place_squirrel(q, at)
		squirrels.append(q)
	var bird: PackedScene = load("res://models/animals/bird.glb")
	for i in BIRDS:
		var n := bird.instantiate() as Node3D
		n.name = "ForestBird"
		n.scale = Vector3.ONE * 0.25  # (a little bigger than the meadow's songbirds)
		add_child(n)
		var c := _crown(at)
		birds.append({"node": n, "from": c, "to": c, "t": 9.0, "dur": 1.0})
	var o := _make_owl()
	var c0 := _crown(at)
	owl = {"node": o, "from": c0, "to": c0, "t": 0.0, "dur": 1.0, "perch": 20.0, "call_in": 6.0}
	fox = {"node": _make_fox(), "t": -1.0}


func _hide_all() -> void:
	for s in snakes:
		(s["root"] as Node3D).visible = false
	for q in squirrels:
		(q["node"] as Node3D).visible = false
	for b in birds:
		(b["node"] as Node3D).visible = false
	if owl.has("node"):
		(owl["node"] as Node3D).visible = false
	if fox.has("node"):
		(fox["node"] as Node3D).visible = false


## The stand trees within NEAR of you (their feet), for squirrels' trunks and birds' crowns.
func _near_trees(at: Vector3) -> void:
	_trees.clear()
	for s in get_tree().get_nodes_in_group("forest_stand"):
		var spots: PackedVector3Array = s.get("spots")
		for i in range(0, spots.size()):
			var p: Vector3 = spots[i]
			if absf(p.x - at.x) < NEAR and absf(p.z - at.z) < NEAR:
				_trees.append(p)
				if _trees.size() >= 60:
					return


func _h(p: Vector3) -> float:
	var data: Object = _terrain.get("data") if _terrain else null
	if data:
		var h := float(data.call("get_height", p))
		if not is_nan(h):
			return h
	return p.y


## A moment of `stream` at `at`: `length` s from `from`, or 3 s from somewhere in it (from < 0).
func _call(stream: AudioStream, at: Vector3, db: float, from := -1.0, length := 3.0) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = stream
	a.volume_db = db
	a.unit_size = 6.0
	a.max_distance = 50.0
	a.bus = &"Ambience"
	add_child(a)
	a.global_position = at
	a.play(from if from >= 0.0 else _rng.randf_range(0.0, maxf(stream.get_length() - length, 0.0)))
	get_tree().create_timer(length).timeout.connect(a.queue_free)
