class_name ValleySpots
extends Node3D
## The small moments in a valley (plans/frostveil.md, phase 7), from the layout's `spots` (written
## by hand, like `caves`): little things made in code, so no new models.
##   stones    stepping stones across a stream: `at` the middle, `dir` across, `count`, `spacing`,
##             `top` (their tops' height: just above the water)
##   log       a mossy log to sit on (E sits you down, facing `yaw`)
##   campfire  a cold fire: a ring of stones round charred sticks and ash
##   bedroll   an old bedroll, rolled up, beside it
##   note      a weathered note (E reads its `line`)
##   reeds     a clump of reeds in the shallows (`radius`, `count`)
##   birds     a few birds pecking about that fly up as you come near (Critters)
## Each sits on the ground (the terrain's height) unless it says `top`.

## The logs to sit on: the Haven's mossy log, smaller.
const LOG_SCENE := preload("res://models/village/fx_haven_log.gltf")
const LOG_SCALE := 0.65
const CHAR := Color("2a2522")
const ASH := Color("8b8680")
const CLOTH := Color("8c5a3c")
const STRAP := Color("4a3a2c")
const REED := Color("8a9a52")
const PAPER := Color("e6dcc0")

@export var spots: Array = []

var _terrain: Terrain3D


func _ready() -> void:
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	for s in spots:
		match String(s.get("type", "")):
			"stones": _stones(s)
			"log": _log(s)
			"campfire": _campfire(s)
			"bedroll": _bedroll(s)
			"note": _note(s)
			"reeds": _reeds(s)
			"birds": _birds(s)


func _ground(at: Vector2) -> float:
	var h: float = _terrain.data.get_height(Vector3(at.x, 0, at.y)) if _terrain and _terrain.data else NAN
	return 0.0 if is_nan(h) else h


static func _v2(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


static func _mat(c: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _mesh(mesh: Mesh, mat: Material, at: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


func _body(at: Vector3, shape: Shape3D, offset := Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = at
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = offset
	b.add_child(cs)
	add_child(b)
	return b


## Stepping stones: flat-topped granite, a stride apart, across the water.
func _stones(s: Dictionary) -> void:
	var mid := _v2(s["at"])
	var across := _v2(s.get("dir", [1, 0])).normalized()
	var n := int(s.get("count", 4))
	var gap := float(s.get("spacing", 1.1))
	var top := float(s.get("top", _ground(mid) + 0.1))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.get("id", "stones"))
	var mat: Material = VeiledHollow.rock_material()
	for i in n:
		var w := mid + across * (float(i) - (n - 1) * 0.5) * gap + across.orthogonal() * rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(0.36, 0.46)
		var bottom := minf(_ground(w), top - 0.3) - 0.2
		var tall := top - bottom
		var body := _body(Vector3(w.x, bottom + tall * 0.5, w.y), _cylinder(r * 0.9, tall))
		var mesh := CylinderMesh.new()
		mesh.top_radius = r * 0.8
		mesh.bottom_radius = r
		mesh.height = tall
		mesh.radial_segments = 7
		mesh.rings = 1
		var mi := _mesh(mesh, mat, Vector3.ZERO, body)
		mi.rotation.y = rng.randf() * TAU
		mi.scale = Vector3(1.0, 1.0, rng.randf_range(0.75, 0.95))


static func _cylinder(r: float, h: float) -> CylinderShape3D:
	var c := CylinderShape3D.new()
	c.radius = r
	c.height = h
	return c


## A mossy log on its side, a seat on top facing `yaw`.
func _log(s: Dictionary) -> void:
	var at := _v2(s["at"])
	var yaw := deg_to_rad(float(s.get("yaw", 0.0)))
	var y := _ground(at)
	var k := LOG_SCALE
	var r := 0.3 * k  # (the Haven's log: 3.2 m long, 0.3 m round, lying along x, moss on top)
	var box := BoxShape3D.new()
	box.size = Vector3(3.2 * k, r * 2.0, r * 2.0)
	var body := _body(Vector3(at.x, y, at.y), box, Vector3.UP * r * 0.85)
	body.rotation.y = yaw
	var model: Node3D = LOG_SCENE.instantiate()
	model.scale = Vector3.ONE * k
	model.position = Vector3.UP * -0.03
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.material_override = PaletteMaterial.for_mesh(m.mesh)  # (its colours, as the Haven's fixture paints it)
	body.add_child(model)
	var seat := Marker3D.new()
	seat.position = Vector3(0.0, 0.6 * k, 0.0)
	body.add_child(seat)
	seat.add_to_group("seat")
	seat.set_meta(&"kind", &"log")


## A cold fire: stones in a ring round charred sticks on grey ash.
func _campfire(s: Dictionary) -> void:
	var at := _v2(s["at"])
	var y := _ground(at)
	var root := Node3D.new()
	root.position = Vector3(at.x, y, at.y)
	add_child(root)
	var ash := CylinderMesh.new()
	ash.top_radius = 0.42
	ash.bottom_radius = 0.46
	ash.height = 0.04
	_mesh(ash, _mat(ASH), Vector3.UP * 0.01, root)
	var stone: Material = VeiledHollow.rock_material()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.get("id", "campfire"))
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.12, 0.12)
		var rock := SphereMesh.new()
		rock.radius = rng.randf_range(0.11, 0.15)
		rock.height = rock.radius * 1.4
		rock.radial_segments = 6
		rock.rings = 3
		_mesh(rock, stone, Vector3(cos(a) * 0.56, 0.05, sin(a) * 0.56), root)
	for i in 4:
		var stick := CylinderMesh.new()
		stick.top_radius = 0.035
		stick.bottom_radius = 0.045
		stick.height = rng.randf_range(0.5, 0.7)
		stick.radial_segments = 5
		var mi := _mesh(stick, _mat(CHAR), Vector3(0, 0.12, 0), root)
		mi.rotation = Vector3(deg_to_rad(62.0), TAU * i / 4.0 + rng.randf_range(-0.3, 0.3), 0.0)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _cylinder(0.62, 0.3)
	cs.position = Vector3.UP * 0.15
	body.add_child(cs)
	root.add_child(body)


## An old bedroll, rolled and strapped, left by the cold fire.
func _bedroll(s: Dictionary) -> void:
	var at := _v2(s["at"])
	var root := Node3D.new()
	root.position = Vector3(at.x, _ground(at), at.y)
	root.rotation.y = deg_to_rad(float(s.get("yaw", 0.0)))
	add_child(root)
	var roll := CylinderMesh.new()
	roll.top_radius = 0.17
	roll.bottom_radius = 0.17
	roll.height = 0.75
	roll.radial_segments = 10
	var mi := _mesh(roll, _mat(CLOTH), Vector3.UP * 0.16, root)
	mi.rotation.z = PI * 0.5
	for x in [-0.22, 0.22]:
		var strap := CylinderMesh.new()
		strap.top_radius = 0.178
		strap.bottom_radius = 0.178
		strap.height = 0.05
		strap.radial_segments = 10
		var st := _mesh(strap, _mat(STRAP), Vector3(x, 0.16, 0.0), root)
		st.rotation.z = PI * 0.5
	var mat_ := BoxMesh.new()  # (the end of it, unrolled a little on the ground)
	mat_.size = Vector3(0.7, 0.02, 0.45)
	_mesh(mat_, _mat(CLOTH.darkened(0.15)), Vector3(0.0, 0.01, 0.35), root)


## A note, weighed down by a stone: E reads it.
func _note(s: Dictionary) -> void:
	var at := _v2(s["at"])
	var y := _ground(at)
	var t := Transform3D(Basis(Vector3.UP, deg_to_rad(float(s.get("yaw", 0.0)))), Vector3(at.x, y + 0.05, at.y))
	var look := LookObject.make(t, String(s.get("label", "the note")), String(s.get("line", "")), 0.45)
	add_child(look)
	var paper := BoxMesh.new()
	paper.size = Vector3(0.24, 0.008, 0.32)
	_mesh(paper, _mat(PAPER), Vector3.ZERO, look).rotation.y = 0.3
	var pebble := SphereMesh.new()
	pebble.radius = 0.06
	pebble.height = 0.07
	_mesh(pebble, VeiledHollow.rock_material(), Vector3(0.05, 0.03, -0.08), look)


## Reeds in the shallows: thin blades in a few clumps, swaying with nothing (still air in a gorge).
func _reeds(s: Dictionary) -> void:
	var mid := _v2(s["at"])
	var radius := float(s.get("radius", 1.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.get("id", "reeds"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in int(s.get("count", 40)):
		var w := mid + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * radius
		var base := Vector3(w.x, _ground(w) - 0.05, w.y) - global_position
		var tall := rng.randf_range(0.9, 1.6)
		var lean := Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15))
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * PI) * 0.025
		var tip := base + Vector3.UP * tall + lean
		for v in [base - side, base + side, tip, base + side, base - side, tip]:
			st.add_vertex(v)
	st.generate_normals()
	var mat := _mat(REED, 0.8)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(st.commit(), mat, Vector3.ZERO)


func _birds(s: Dictionary) -> void:
	var at := _v2(s["at"])
	var c := Critters.new()
	c.kind = &"bird"
	c.count = int(s.get("count", 4))
	c.radius = float(s.get("radius", 5.0))
	c.position = Vector3(at.x, 0.0, at.y)
	add_child(c)
