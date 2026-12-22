class_name CanyonWorks
extends Node3D
## The canyon's noticeboard projects (plans/voxel-world.md, H2; Projects.SPOTS' canyon_*), built in
## the mining half from the canyon's own shape (BasinGenerator: its ramp, mesas and cave), each in a
## ProjectShown so it stands only once paid for:
##   canyon_winch        a jib on the rim by the ramp's top, a cage on a rope down to the floor (E rides)
##   canyon_ramp_lamps   lanterns on posts down the ramp's wall side, lit at dusk
##   canyon_ramp_rail    a timber rail along the ramp's open side (you can't walk through it)
##   canyon_hut          the shepherd's-hut fixture at the ramp's foot, a fire and a bench (E sleeps)
##   canyon_ladders      a ladder up each mesa in flights with scaffold landings (E climbs)
##   canyon_bridge       a rope bridge from mesa M to mesa Q, planks you walk on
##   canyon_cave_frames  timber frames and hanging lamps through the cave under mesa M
##   canyon_bench        a bench and a short rail on the rim beside the ramp's top
##   canyon_cairns       stone cairns across the floor from each mesa's foot back to the ramp's foot
## Plain timber and stone made here (no new models), plus the hut fixture, the village bench, the
## carried lantern and the mine kit's frames and lamps.

const Gen := preload("res://scripts/quarry_basin/basin_generator.gd")
const Hill := preload("res://scripts/voxel_hill/voxel_hill.gd")
const LANTERN := preload("res://models/lantern.glb")
const BENCH := preload("res://models/village/props/bench.glb")
const HUT := preload("res://models/village/fx_shepherd_hut.gltf")
const FRAME := preload("res://models/mine/frame_braced.glb")
const LAMP_HANGING := preload("res://models/mine/lamp_hanging.glb")
const LIFT_SOUND := preload("res://audio/mine/lift.mp3")
const LAMP_LIGHT := Color(1.0, 0.72, 0.45)
const FIRE_LIGHT := Color(1.0, 0.58, 0.3)
## Lamps catch once the night is this dark (Lamps' carried lantern's).
const DARK := 0.3
## The winch: how high its arm stands over the rim (m), how fast the cage rides (m/s) and comes to
## you empty.
const ARM_HIGH := 5.5
const RIDE_SPEED := 3.5
const CALL_SPEED := 7.0
## Ladders: the flights a mesa's climb is cut into, how far the ladder stands off the rock (m), and
## how fast you climb (m/s).
const FLIGHTS := 4
const STAND_OFF := 0.8
const CLIMB_SPEED := 3.0
## The ramp: a lamp this often (m), a rail post this often (m).
const LAMP_EVERY := 14.0
const RAIL_EVERY := 2.5
## Cairns: one this often (m) along each way back to the ramp.
const CAIRN_EVERY := 30.0
## The bridge's two mesas (Gen.MESAS: M mid-canyon, Q where the pit was) and its sag (share of its length).
const BRIDGE_FROM := 2
const BRIDGE_TO := 1
const SAG := 0.035
## Small things fade out past this far (m).
const FAR := 260.0

var basin: QuarryBasin
var wood: StandardMaterial3D
var dark_wood: StandardMaterial3D
var rope: StandardMaterial3D
var stone: Material
## Built pieces, for tests: id -> its ProjectShown.
var holders: Dictionary[StringName, ProjectShown] = {}
## The winch: [rim point, inward (x, z), arm tip (x, z), rim y, floor y], its cage and rope.
var winch: Array = []
var _cage: Node3D
var _rope_mesh: MeshInstance3D
var _riding := false
## Each mesa's climb: its points from foot to top (world), and where you step off on top.
var ladders: Array[Dictionary] = []
var _lights: Array[OmniLight3D] = []
var _fire: OmniLight3D
var _lit := false
var _check_in := 0.0
var _t := 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D()
	_materials()
	_winch()
	_ramp_lamps()
	_ramp_rail()
	_hut()
	_ladders()
	_bridge()
	_cave_frames()
	_bench()
	_cairns()


func _process(delta: float) -> void:
	_t += delta
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = 0.5
		var lit := DayNight.darkness() > DARK
		if lit != _lit:
			_lit = lit
			for l in _lights:
				l.visible = lit
	if _fire and _fire.is_visible_in_tree():
		_fire.light_energy = 1.6 + 0.35 * sin(_t * 9.0) * sin(_t * 3.7 + 1.0)
	if _cage and _rope_mesh:
		_fit_rope()


# --- the winch -----------------------------------------------------------------------------------

## A rim point by the ramp's top with sheer wall below: the nearest floor straight in from it.
func find_winch() -> Array:
	var top: Vector2 = Gen.RAMP[0]
	var best: Array = []
	var best_k := 1 << 30
	for a in range(0, 360, 6):
		for r: float in [10.0, 14.0, 18.0, 22.0, 26.0, 30.0]:
			var p := top + Vector2.from_angle(deg_to_rad(a)) * r
			var d := basin.edge(p.x, p.y)
			if d < 1.0 or d > Gen.LIP + 0.5 or _ramp_d(p) < 7.0:
				continue
			var n := _inward(p)
			for k in range(8, 30):  # (4 to 15 m out, half a metre at a time)
				var t := p + n * (k * 0.5)
				if _ramp_d(t) < 6.0:
					break
				var h := basin.height(t.x, t.y)
				if h <= Gen.FLOOR_Y + 1.5:
					if k < best_k:
						best_k = k
						best = [p, n, t, basin.height(p.x, p.y), h]
					break
	return best


func _winch() -> void:
	winch = find_winch()
	if winch.is_empty():
		push_warning("CanyonWorks: no spot for the winch")
		return
	var h := _holder(&"canyon_winch")
	var p: Vector2 = winch[0]
	var n: Vector2 = winch[1]
	var t: Vector2 = winch[2]
	var y0: float = winch[3]
	var y1: float = winch[4]
	var side := Vector2(-n.y, n.x)
	var base := Vector3(p.x, y0, p.y)
	var arm_y := y0 + ARM_HIGH
	# an A-frame of two posts, the arm out over the drop, a stay back to a stake, the drum
	for s: float in [-0.9, 0.9]:
		var foot := base + _v3(side * s) - Vector3.UP * 0.3
		_beam(h, foot, Vector3(p.x, arm_y + 0.2, p.y), 0.22, wood)
	_beam(h, Vector3(p.x, arm_y, p.y) - _v3(n * 1.5), Vector3(t.x, arm_y, t.y), 0.26, wood)
	var stake := base - _v3(n * 3.5)
	stake.y = basin.height(stake.x, stake.z)
	_beam(h, stake, Vector3(p.x, arm_y, p.y) - _v3(n * 1.5), 0.12, rope)
	_beam(h, stake - Vector3.UP * 0.4, stake + Vector3.UP * 0.5, 0.18, dark_wood)
	var drum := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.35
	cyl.height = 1.4
	drum.mesh = cyl
	drum.material_override = dark_wood
	h.add_child(drum)
	var across := _v3(side)
	drum.global_transform = Transform3D(Basis(Vector3.UP, across, Vector3.UP.cross(across)), base - _v3(n * 1.2) + Vector3.UP * 0.8)
	_body_box(h, Vector3(1.6, 1.4, 1.0), base - _v3(n * 1.2) + Vector3.UP * 0.7, atan2(side.x, side.y))
	# the cage, hanging at the rim to start with
	_cage = Node3D.new()
	_cage.name = "Cage"
	h.add_child(_cage)
	_cage.global_position = Vector3(t.x, y0, t.y)
	_box_at(_cage, Vector3(1.5, 0.1, 1.5), Vector3(0, 0.05, 0), dark_wood)
	for c in [Vector2(-0.7, -0.7), Vector2(0.7, -0.7), Vector2(-0.7, 0.7), Vector2(0.7, 0.7)]:
		_box_at(_cage, Vector3(0.09, 2.2, 0.09), Vector3(c.x, 1.1, c.y), wood)
	for y: float in [1.0, 2.2]:
		for e in [[Vector3(0, y, -0.7), Vector3(1.5, 0.08, 0.08)], [Vector3(0, y, 0.7), Vector3(1.5, 0.08, 0.08)],
				[Vector3(-0.7, y, 0), Vector3(0.08, 0.08, 1.5)], [Vector3(0.7, y, 0), Vector3(0.08, 0.08, 1.5)]]:
			_box_at(_cage, e[1], e[0], wood)
	_rope_mesh = MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = 0.025
	line.bottom_radius = 0.025
	line.height = 1.0
	line.radial_segments = 6
	_rope_mesh.mesh = line
	_rope_mesh.material_override = rope
	h.add_child(_rope_mesh)
	_fit_rope()
	# E at the drum (on the rim) and at the cage's floor stop
	var top_use := CanyonUse.make(Vector3(1.8, 1.8, 1.4), _winch_prompt.bind(true), _ride.bind(true))
	h.add_child(top_use)
	top_use.global_position = base - _v3(n * 1.2) + Vector3.UP * 0.9
	var low_use := CanyonUse.make(Vector3(1.8, 2.4, 1.8), _winch_prompt.bind(false), _ride.bind(false))
	h.add_child(low_use)
	low_use.global_position = Vector3(t.x, y1 + 1.2, t.y)


func _winch_prompt(down: bool) -> String:
	if _riding:
		return ""
	return "E  Ride the cage down to the floor" if down else "E  Ride the cage up to the rim"


func _fit_rope() -> void:
	var t: Vector2 = winch[2]
	var top := Vector3(t.x, float(winch[3]) + ARM_HIGH, t.y)
	var low := _cage.global_position + Vector3.UP * 2.2
	var len := maxf(top.y - low.y, 0.05)
	_rope_mesh.global_transform = Transform3D(Basis().scaled_local(Vector3(1, len, 1)), (top + low) * 0.5)


## Into the cage and down (or up): it comes to you first if it's at the other end.
func _ride(down: bool) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _riding or player == null or winch.is_empty():
		return
	_riding = true
	var t: Vector2 = winch[2]
	var n: Vector2 = winch[1]
	var p: Vector2 = winch[0]
	var top_y: float = winch[3]
	var low_y: float = winch[4]
	var from := top_y if down else low_y
	var to := low_y if down else top_y
	_creak()
	if absf(_cage.global_position.y - from) > 0.1:
		var come := create_tween()
		come.tween_property(_cage, "global_position:y", from, absf(_cage.global_position.y - from) / CALL_SPEED) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await come.finished
	player.call("set_cutscene", true)
	var body := player.get("body_collision") as CollisionShape3D
	if body:
		body.set_deferred("disabled", true)
	var stand := Vector3(t.x, from + 0.15, t.y)
	player.call("teleport", stand, stand + _v3(n * 10.0) + Vector3.UP * (0.0 if down else 4.0))
	var ride := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var time := absf(to - from) / RIDE_SPEED
	ride.tween_property(_cage, "global_position:y", to, time)
	ride.tween_property(player, "global_position:y", to + 0.15, time)
	await ride.finished
	var out: Vector2 = t + n * 2.2 if down else p - n * 1.6
	var at := Vector3(out.x, basin.height(out.x, out.y) + 0.1, out.y)
	player.call("teleport", at, at + _v3(n * 8.0) + Vector3.UP * 1.5)
	var dog := get_tree().get_first_node_in_group("dog") as Node3D
	if dog:
		var beside := out + Vector2(-n.y, n.x) * 1.0
		dog.global_position = Vector3(beside.x, basin.height(beside.x, beside.y) + 0.1, beside.y)
		dog.reset_physics_interpolation()
	if body:
		body.set_deferred("disabled", false)
	player.call("set_cutscene", false)
	_riding = false


func _creak() -> void:
	var s := AudioStreamPlayer3D.new()
	s.stream = LIFT_SOUND
	s.bus = &"Effects"
	s.volume_db = -6.0
	s.max_distance = 60.0
	add_child(s)
	var t: Vector2 = winch[2]
	s.global_position = Vector3(t.x, float(winch[3]) + ARM_HIGH, t.y)
	s.play()
	s.finished.connect(s.queue_free)


# --- the ramp ------------------------------------------------------------------------------------

## Points along the ramp's middle every `step` m from `start`: [x z, along (unit), wall side (unit)].
func ramp_points(step: float, start: float) -> Array:
	var out := []
	var walked := 0.0
	var next := start
	for k in Gen.RAMP.size() - 1:
		var a: Vector2 = Gen.RAMP[k]
		var b: Vector2 = Gen.RAMP[k + 1]
		var len := a.distance_to(b)
		var dir := (b - a) / len
		while next <= walked + len:
			var q := a + dir * (next - walked)
			var side := Vector2(-dir.y, dir.x)
			var reach := Gen.RAMP_HALF + 3.0
			if basin.height(q.x - side.x * reach, q.y - side.y * reach) > basin.height(q.x + side.x * reach, q.y + side.y * reach):
				side = -side
			out.append([q, dir, side])
			next += step
		walked += len
	return out


func _ramp_y(q: Vector2) -> float:
	return float(basin._gen.call("ramp_at", q.x, q.y).y)


func _ramp_d(q: Vector2) -> float:
	return float(basin._gen.call("ramp_at", q.x, q.y).x) if basin._gen else INF


func _ramp_lamps() -> void:
	var h := _holder(&"canyon_ramp_lamps")
	for r in ramp_points(LAMP_EVERY, 4.0):
		var q: Vector2 = r[0]
		var side: Vector2 = r[2]
		var foot2 := q + side * (Gen.RAMP_HALF - 0.4)
		var foot := Vector3(foot2.x, _ramp_y(foot2) - 0.1, foot2.y)
		_lamp_post(h, foot, -side)


## A post with an arm reaching `toward` (x, z) and the lantern hanging off it, lit at dusk.
func _lamp_post(parent: Node3D, foot: Vector3, toward: Vector2) -> void:
	var top := foot + Vector3.UP * 2.5
	_beam(parent, foot, top, 0.13, dark_wood)
	var tip := top + _v3(toward * 0.7) - Vector3.UP * 0.05
	_beam(parent, top - Vector3.UP * 0.1, tip, 0.07, dark_wood)
	_hang_lantern(parent, tip, true)


func _hang_lantern(parent: Node3D, hook: Vector3, light := true) -> void:
	var lantern := LANTERN.instantiate() as Node3D
	parent.add_child(lantern)
	for m in lantern.find_children("*", "MeshInstance3D", true, false):
		var mesh := m as MeshInstance3D
		PaletteMaterial.apply(mesh)
		if String(mesh.name).begins_with("Lamp"):
			mesh.set_instance_shader_parameter("glow", 1.0)
		mesh.visibility_range_end = FAR
	Hill._fit(lantern, 0.3)
	lantern.global_position = hook - Vector3(0, Hill._top(lantern), 0)
	if light:
		var l := OmniLight3D.new()
		l.light_color = LAMP_LIGHT
		l.light_energy = 1.6
		l.omni_range = 9.0
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 90.0
		l.distance_fade_length = 30.0
		l.visible = _lit
		parent.add_child(l)
		l.global_position = hook - Vector3(0, 0.16, 0)
		_lights.append(l)


func _ramp_rail() -> void:
	var h := _holder(&"canyon_ramp_rail")
	var body := StaticBody3D.new()
	h.add_child(body)
	var posts: Array[Vector3] = []
	for r in ramp_points(RAIL_EVERY, 0.0):
		var q: Vector2 = r[0]
		var side: Vector2 = r[2]
		var at2 := q - side * (Gen.RAMP_HALF - 0.2)
		var beyond := q - side * (Gen.RAMP_HALF + Gen.RAMP_EDGE + 1.5)
		var y := _ramp_y(at2)
		if basin.height(beyond.x, beyond.y) > y - 1.5:  # (no drop here: the ramp's still in the rim)
			posts.append(Vector3.INF)
			continue
		posts.append(Vector3(at2.x, y, at2.y))
	var mm_posts: Array[Transform3D] = []
	var mm_rails: Array[Transform3D] = []
	for i in posts.size():
		var a := posts[i]
		if a == Vector3.INF:
			continue
		mm_posts.append(Transform3D(Basis().scaled_local(Vector3(0.12, 1.15, 0.12)), a + Vector3.UP * 0.5))
		if i + 1 < posts.size() and posts[i + 1] != Vector3.INF:
			var b := posts[i + 1]
			for hgt: float in [0.55, 1.0]:
				mm_rails.append(_stretch(a + Vector3.UP * hgt, b + Vector3.UP * hgt, Vector2(0.07, 0.1)))
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.15, 1.2, a.distance_to(b))
			cs.shape = box
			cs.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5 + Vector3.UP * 0.6)
			body.add_child(cs)
	_multi(h, mm_posts, wood)
	_multi(h, mm_rails, wood)


# --- the hut -------------------------------------------------------------------------------------

## Where the hut stands: a little way on from the ramp's foot, off to its side.
func hut_spot() -> Transform3D:
	var a: Vector2 = Gen.RAMP[Gen.RAMP.size() - 2]
	var b: Vector2 = Gen.RAMP[Gen.RAMP.size() - 1]
	var dir := (b - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	var at := b + dir * 9.0 + side * 7.0
	if not _on_floor(at, -side):  # (the wall's in the way there: the nearest level floor that has room, plans/world-flow.md)
		var best := INF
		for i in range(-8, 9):
			for j in range(-8, 9):
				var p := b + dir * (2.5 * i) + side * (2.5 * j)
				var d := p.distance_to(b)
				if d < 8.0 or d >= best:
					continue
				var way := (b - p).normalized()
				if _on_floor(p, way):
					best = d
					at = p
					side = -way
	var face := -side  # (its door toward the way down)
	return Transform3D(Basis(Vector3.UP, atan2(face.x, face.y)), Vector3(at.x, basin.height(at.x, at.y), at.y))


## Whether the hut fits at `at` with its door toward `face`: level canyon floor under it and under
## its fire and bench.
func _on_floor(at: Vector2, face: Vector2) -> bool:
	var y := float(basin.height(at.x, at.y))
	if absf(y - float(Gen.FLOOR_Y)) > 1.4:  # (its floor rolls by 1.2)
		return false
	for spot: Vector3 in [Vector3(at.x, at.y, 4.0), Vector3(at.x + face.x * 5.5, at.y + face.y * 5.5, 2.0)]:
		for k in 9:
			var p := Vector2(spot.x, spot.y) + (Vector2.from_angle(k * TAU / 8.0) * spot.z if k < 8 else Vector2.ZERO)
			if absf(float(basin.height(p.x, p.y)) - y) > 0.4:
				return false
	return true


func _hut() -> void:
	var h := _holder(&"canyon_hut")
	var spot := hut_spot()
	var fix := Fixture.new()
	fix.model = HUT
	fix.doors_open = false
	fix.name = "Hut"
	h.add_child(fix)
	fix.global_transform = spot
	var ahead := spot.basis.z
	var right := spot.basis.x
	# a fire before its door, a bench to sit at it, a woodpile
	var fire_at := spot.origin + ahead * 4.2
	fire_at.y = basin.height(fire_at.x, fire_at.z)
	_fire_ring(h, fire_at)
	_fire = OmniLight3D.new()
	_fire.light_color = FIRE_LIGHT
	_fire.light_energy = 1.6
	_fire.omni_range = 11.0
	_fire.shadow_enabled = true
	h.add_child(_fire)
	_fire.global_position = fire_at + Vector3.UP * 0.6
	var bench_at := fire_at + ahead * 1.9
	_bench_prop(h, Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.z)), Vector3(bench_at.x, basin.height(bench_at.x, bench_at.z), bench_at.z)))
	_hang_lantern(h, spot.origin + ahead * 1.3 + right * 0.9 + Vector3.UP * 2.3, true)
	_beam(h, spot.origin + ahead * 1.3 + right * 0.9, spot.origin + ahead * 1.3 + right * 0.9 + Vector3.UP * 2.4, 0.1, dark_wood)
	# E at its door: a bunk till morning
	var wake := Transform3D(spot.basis, fire_at - ahead * 1.2 + right * 1.2 + Vector3.UP * 0.1)
	var door := CanyonUse.make(Vector3(1.4, 2.0, 1.0), _hut_prompt, _hut_sleep.bind(wake))
	h.add_child(door)
	door.global_position = spot.origin + ahead * 2.2 + Vector3.UP * 1.0


func _hut_prompt() -> String:
	var home := get_tree().get_first_node_in_group("home") as Home
	if home == null:
		return ""
	return "E  Sleep in the hut till morning" if home.can_sleep_in_bed() else "Not tired yet"


func _hut_sleep(wake: Transform3D) -> void:
	var home := get_tree().get_first_node_in_group("home") as Home
	if home:
		home.sleep(wake, true)


## Stones in a ring round sticks and embers (ValleySpots' cold fire, alight).
func _fire_ring(parent: Node3D, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	for i in 9:
		var a := TAU * i / 9.0 + rng.randf_range(-0.12, 0.12)
		var rock := SphereMesh.new()
		rock.radius = rng.randf_range(0.12, 0.16)
		rock.height = rock.radius * 1.4
		rock.radial_segments = 6
		rock.rings = 3
		_mesh_at(parent, rock, stone, at + Vector3(cos(a) * 0.56, 0.05, sin(a) * 0.56))
	for i in 4:
		var stick := CylinderMesh.new()
		stick.top_radius = 0.035
		stick.bottom_radius = 0.045
		stick.height = 0.65
		stick.radial_segments = 5
		var mi := _mesh_at(parent, stick, dark_wood, at + Vector3(0, 0.14, 0))
		mi.rotation = Vector3(deg_to_rad(62.0), TAU * i / 4.0, 0.0)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.45, 0.15)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.45, 0.12)
	glow.emission_energy_multiplier = 3.0
	var embers := SphereMesh.new()
	embers.radius = 0.28
	embers.height = 0.18
	_mesh_at(parent, embers, glow, at + Vector3(0, 0.04, 0))
	_body_box(parent, Vector3(1.2, 0.3, 1.2), at + Vector3.UP * 0.15, 0.0)


func _bench_prop(parent: Node3D, at: Transform3D) -> void:
	var prop := Prop.new()
	prop.model = BENCH
	parent.add_child(prop)
	prop.global_transform = at
	var seat := Marker3D.new()
	seat.name = "Bench"
	seat.add_to_group("seat")
	seat.set_meta(&"kind", &"bench")
	prop.add_child(seat)


# --- the mesas -----------------------------------------------------------------------------------

## A mesa's climb, facing roughly toward the ramp and clear of the cave's mouth: the rock's profile
## out from its top, cut into FLIGHTS flights standing STAND_OFF m off it. {pts, top_step, foot}.
func ladder_of(m: Vector4) -> Dictionary:
	var c := Vector2(m.x, m.y)
	var mouth := Vector2(Gen.BASIN_CAVE_FLOOR[0].x, Gen.BASIN_CAVE_FLOOR[0].z)
	for turn in [0.0, -0.4, 0.4, -0.8, 0.8, -1.2, 1.2, PI]:
		var d := Vector2.RIGHT.rotated(turn)
		var r0 := m.z * 0.6
		var top_y := basin.height(c.x + d.x * r0, c.y + d.y * r0)
		# walk out to the floor, noting where the rock starts dropping
		var prof: Array[Vector3] = []
		var s := r0
		var floor_found := false
		while s < m.z * 1.6 + 12.0:
			var q := c + d * s
			var y := basin.height(q.x, q.y)
			prof.append(Vector3(q.x, y, q.y))
			if y <= Gen.FLOOR_Y + 0.8:
				floor_found = true
				break
			s += 0.25
		if not floor_found or top_y < Gen.FLOOR_Y + 8.0:
			continue
		var foot := prof[prof.size() - 1]
		if Vector2(foot.x, foot.z).distance_to(mouth) < 10.0 or _ramp_d(Vector2(foot.x, foot.z)) < 8.0:
			continue
		# a joint where the rock crosses each flight's height, stood off outward
		var pts: Array[Vector3] = []
		for f in FLIGHTS + 1:
			var want := lerpf(foot.y, top_y, float(f) / FLIGHTS)
			var hit := prof[prof.size() - 1]
			for i in range(prof.size() - 1, -1, -1):
				if prof[i].y >= want - 0.01:
					hit = prof[i]
					break
			pts.append(Vector3(hit.x, want, hit.z) + _v3(d * STAND_OFF))
		pts[0] = foot + _v3(d * (STAND_OFF + 0.4))
		var step_off := c + d * (r0 + 0.5)
		return {"pts": pts, "top": Vector3(step_off.x, basin.height(step_off.x, step_off.y) + 0.1, step_off.y), "out": d,
			"foot": pts[0] + _v3(d * 1.2)}
	return {}


func _ladders() -> void:
	var h := _holder(&"canyon_ladders")
	for i in Gen.MESAS.size():
		var l := ladder_of(Gen.MESAS[i])
		if l.is_empty():
			push_warning("CanyonWorks: no ladder up mesa %d" % i)
			continue
		ladders.append(l)
		var pts: Array = l["pts"]
		var out: Vector2 = l["out"]
		var side := Vector3(-out.y, 0, out.x)
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]
			var b: Vector3 = pts[k + 1]
			# a flight a little to one side then the other, a landing at each joint
			var shift := side * (0.45 if k % 2 == 0 else -0.45)
			_ladder(h, a + shift, b + shift, side)
		for k in range(1, pts.size() - 1):
			var j: Vector3 = pts[k]
			_box_world(h, Vector3(2.2, 0.1, 1.2), j - Vector3.UP * 0.05, atan2(out.x, out.y), wood)
			for s: float in [-1.0, 1.0]:
				_beam(h, j + side * s - _v3(out * 0.4), Vector3(j.x, j.y - 2.0, j.z) + side * s - _v3(out * 0.7), 0.1, dark_wood)
		var up_use := CanyonUse.make(Vector3(1.2, 2.2, 1.2), _say.bind("E  Climb the ladder"), _climb.bind(l, true))
		h.add_child(up_use)
		up_use.global_position = (pts[0] as Vector3) + Vector3.UP * 1.1
		var down_use := CanyonUse.make(Vector3(1.4, 1.4, 1.4), _say.bind("E  Climb down the ladder"), _climb.bind(l, false))
		h.add_child(down_use)
		var top_at: Vector3 = (pts[pts.size() - 1] as Vector3) - _v3(out * (STAND_OFF + 0.4))
		down_use.global_position = Vector3(top_at.x, basin.height(top_at.x, top_at.z) + 0.6, top_at.z)
		_beam(h, top_at - Vector3.UP * 0.2 + side * 0.6, top_at + Vector3.UP * 1.1 + side * 0.6, 0.1, wood)
		_beam(h, top_at - Vector3.UP * 0.2 - side * 0.6, top_at + Vector3.UP * 1.1 - side * 0.6, 0.1, wood)


func _say(text: String) -> String:
	return "" if _riding else text


## Two stiles from a to b and rungs every 0.3 m, `side` across.
func _ladder(parent: Node3D, a: Vector3, b: Vector3, side: Vector3) -> void:
	for s: float in [-0.25, 0.25]:
		_beam(parent, a + side * s, b + side * s, 0.07, wood)
	var rungs: Array[Transform3D] = []
	var n := int(a.distance_to(b) / 0.3)
	for i in range(1, n):
		var m := a.lerp(b, float(i) / n)
		rungs.append(_stretch(m - side * 0.25, m + side * 0.25, Vector2(0.05, 0.05)))
	_multi(parent, rungs, dark_wood)


## Up (or down) the ladder's flights, then onto the top (or the floor).
func _climb(l: Dictionary, up: bool) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if _riding or player == null:
		return
	_riding = true
	player.call("set_cutscene", true)
	var body := player.get("body_collision") as CollisionShape3D
	if body:
		body.set_deferred("disabled", true)
	var pts: Array = (l["pts"] as Array).duplicate()
	if not up:
		pts.reverse()
	var out: Vector2 = l["out"]
	player.call("teleport", pts[0], (pts[0] as Vector3) - _v3(out * 5.0) + Vector3.UP * 1.5)
	var tw := create_tween()
	for k in range(1, pts.size()):
		var a: Vector3 = pts[k - 1]
		var b: Vector3 = pts[k]
		tw.tween_property(player, "global_position", b, a.distance_to(b) / CLIMB_SPEED)
	await tw.finished
	var at: Vector3 = l["top"] if up else l["foot"]
	player.call("teleport", at, at + (-_v3(out * 6.0) if up else _v3(out * 6.0)) + Vector3.UP * 1.5)
	if body:
		body.set_deferred("disabled", false)
	player.call("set_cutscene", false)
	_riding = false


func _bridge() -> void:
	var h := _holder(&"canyon_bridge")
	var ends := bridge_ends()
	var a: Vector3 = ends[0] + Vector3.UP * 0.08  # (the end planks sit on the grass, not in it)
	var b: Vector3 = ends[1] + Vector3.UP * 0.08
	var span := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	var along := (Vector3(b.x, 0, b.z) - Vector3(a.x, 0, a.z)).normalized()
	var side := Vector3(-along.z, 0, along.x)
	var body := StaticBody3D.new()
	h.add_child(body)
	var planks: Array[Transform3D] = []
	var n := int(span / 0.42)
	var prev := a
	var ropes: Array[Transform3D] = []
	for i in range(n + 1):
		var f := float(i) / n
		var p := a.lerp(b, f) - Vector3.UP * (4.0 * SAG * span * f * (1.0 - f))
		planks.append(Transform3D(Basis.looking_at(side, Vector3.UP).scaled_local(Vector3(0.36, 0.06, 1.5)), p))
		if i > 0:
			for s: float in [-0.75, 0.75]:
				ropes.append(_stretch(prev + side * s + Vector3.UP * 1.0, p + side * s + Vector3.UP * 1.0, Vector2(0.04, 0.04)))
				ropes.append(_stretch(prev + side * s + Vector3.UP * 0.05, p + side * s + Vector3.UP * 0.05, Vector2(0.035, 0.035)))
			if i % 6 == 0:
				for s: float in [-0.75, 0.75]:
					ropes.append(_stretch(p + side * s, p + side * s + Vector3.UP * 1.0, Vector2(0.03, 0.03)))
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.5, 0.1, prev.distance_to(p) + 0.05)
			cs.shape = box
			cs.transform = Transform3D(Basis.looking_at(p - prev, Vector3.UP), (prev + p) * 0.5)
			body.add_child(cs)
			for s: float in [-0.8, 0.8]:  # (the ropes keep you on)
				var wall := CollisionShape3D.new()
				var wb := BoxShape3D.new()
				wb.size = Vector3(0.1, 1.1, prev.distance_to(p) + 0.05)
				wall.shape = wb
				wall.transform = Transform3D(Basis.looking_at(p - prev, Vector3.UP), (prev + p) * 0.5 + side * s + Vector3.UP * 0.55)
				body.add_child(wall)
		prev = p
	_multi(h, planks, wood)
	_multi(h, ropes, rope)
	for e: Vector3 in [a, b]:
		for s: float in [-0.8, 0.8]:
			_beam(h, e + side * s - Vector3.UP * 0.6, e + side * s + Vector3.UP * 1.4, 0.16, dark_wood)


## The bridge's ends: on the tops of mesas BRIDGE_FROM and BRIDGE_TO, a little in from their edges.
func bridge_ends() -> Array[Vector3]:
	var m1: Vector4 = Gen.MESAS[BRIDGE_FROM]
	var m2: Vector4 = Gen.MESAS[BRIDGE_TO]
	var c1 := Vector2(m1.x, m1.y)
	var c2 := Vector2(m2.x, m2.y)
	var d := (c2 - c1).normalized()
	var out: Array[Vector3] = []
	for e in [[c1, d, m1], [c2, -d, m2]]:
		var c: Vector2 = e[0]
		var dir: Vector2 = e[1]
		var m: Vector4 = e[2]
		var s := m.z * 0.5
		var top := basin.height(c.x + dir.x * s, c.y + dir.y * s)
		while s < m.z * 1.3 and basin.height(c.x + dir.x * (s + 0.5), c.y + dir.y * (s + 0.5)) > top - 0.6:
			s += 0.5
		var q := c + dir * (s - 1.0)
		out.append(Vector3(q.x, basin.height(q.x, q.y) + 0.05, q.y))
	return out


# --- the cave, the rim, the floor ------------------------------------------------------------------

func _cave_frames() -> void:
	var h := _holder(&"canyon_cave_frames")
	var pts := Gen.BASIN_CAVE_FLOOR
	var walked := 0.0
	var next := 2.0
	var count := 0
	for k in pts.size() - 2:  # (the tunnel; the chamber at its end gets lamps only)
		var a := Vector3(pts[k].x, pts[k].y, pts[k].z)
		var b := Vector3(pts[k + 1].x, pts[k + 1].y, pts[k + 1].z)
		var len := a.distance_to(b)
		while next <= walked + len:
			var f := (next - walked) / len
			var at := a.lerp(b, f)
			var r := lerpf(pts[k].w, pts[k + 1].w, f)
			var frame := FRAME.instantiate() as Node3D
			h.add_child(frame)
			_palette(frame)
			var box := Hill._bounds(frame, Transform3D())
			var want := Vector3(r * 1.5, r * 1.45, 0.6)
			frame.scale = Vector3(want.x / maxf(box.size.x, 0.01), want.y / maxf(box.size.y, 0.01), 1.0)
			frame.global_transform = Transform3D(Basis.looking_at(b - a, Vector3.UP).scaled_local(frame.scale), at - Vector3.UP * 0.15)
			if count % 2 == 1:
				_hang_cave_lamp(h, at + Vector3.UP * (r * 1.35))
			count += 1
			next += 3.0
		walked += len
	for k in [pts.size() - 2, pts.size() - 1]:
		_hang_cave_lamp(h, Vector3(pts[k].x, pts[k].y + pts[k].w * 1.3, pts[k].z))


func _hang_cave_lamp(parent: Node3D, hook: Vector3) -> void:
	var lamp := LAMP_HANGING.instantiate() as Node3D
	parent.add_child(lamp)
	_palette(lamp)
	Hill._fit(lamp, 0.5)
	lamp.global_position = hook - Vector3(0, Hill._top(lamp), 0)
	var l := OmniLight3D.new()
	l.light_color = LAMP_LIGHT
	l.light_energy = 1.4
	l.omni_range = 7.0
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = hook - Vector3.UP * 0.45  # (lit always: it's dark in there)


## The bench: on the rim beside the ramp's top, facing in, a short rail before it.
func bench_spot() -> Transform3D:
	var top: Vector2 = Gen.RAMP[0]
	var best := Transform3D()
	var best_d := INF
	for a in range(0, 360, 10):
		for r: float in [6.0, 8.0, 10.0, 13.0, 16.0]:
			var p := top + Vector2.from_angle(deg_to_rad(a)) * r
			var d := basin.edge(p.x, p.y)
			if d < 0.6 or d > Gen.LIP - 0.6 or _ramp_d(p) < 5.0:
				continue
			if not winch.is_empty() and p.distance_to(winch[0]) < 7.0:
				continue
			var score := absf(r - 7.0) + absf(d - 1.5)
			if score < best_d:
				best_d = score
				var n := _inward(p)
				best = Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(p.x, basin.height(p.x, p.y), p.y))
	return best


func _bench() -> void:
	var h := _holder(&"canyon_bench")
	var at := bench_spot()
	if at == Transform3D():
		push_warning("CanyonWorks: no spot for the bench")
		return
	_bench_prop(h, at)
	var n := at.basis.z
	var side := at.basis.x
	var rail_at := at.origin + n * 1.3
	var posts: Array[Vector3] = []
	for s: float in [-1.6, 0.0, 1.6]:
		var p := rail_at + side * s
		p.y = basin.height(p.x, p.z)
		posts.append(p)
		_beam(h, p - Vector3.UP * 0.3, p + Vector3.UP * 1.0, 0.11, dark_wood)
	for i in 2:
		_beam(h, posts[i] + Vector3.UP * 0.95, posts[i + 1] + Vector3.UP * 0.95, 0.08, wood)
		_beam(h, posts[i] + Vector3.UP * 0.5, posts[i + 1] + Vector3.UP * 0.5, 0.06, wood)


## Each mesa's foot to the ramp's foot: a cairn every CAIRN_EVERY m where it's floor.
func cairn_spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var home: Vector2 = Gen.RAMP[Gen.RAMP.size() - 1]
	for m in Gen.MESAS:
		var c := Vector2(m.x, m.y)
		var d := (home - c).normalized()
		var start := c + d * (m.z + Gen.MESA_SIDE + 3.0)
		var len := start.distance_to(home) - 12.0
		var s := 0.0
		while s < len:
			var q := start + d * s
			var y := basin.height(q.x, q.y)
			if y < Gen.FLOOR_Y + 1.5 and basin.edge(q.x, q.y) > Gen.LIP + Gen.WALL_W + Gen.WALL_WANDER + 2.0:
				if out.is_empty() or out.all(func(o: Vector3) -> bool: return Vector2(o.x, o.z).distance_to(q) > 12.0):
					out.append(Vector3(q.x, y, q.y))
			s += CAIRN_EVERY
	return out


func _cairns() -> void:
	var h := _holder(&"canyon_cairns")
	var rng := RandomNumberGenerator.new()
	rng.seed = 411
	var stones: Array[Transform3D] = []
	var body := StaticBody3D.new()
	h.add_child(body)
	for at in cairn_spots():
		var y := 0.0
		var r := 0.75
		for i in 5:
			var w := r * rng.randf_range(0.9, 1.1)
			var hgt := w * 0.55
			var off := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
			stones.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3(w, hgt, w * 0.85)), at + off + Vector3.UP * (y + hgt * 0.5)))
			y += hgt * 0.92
			r *= 0.8
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.7
		cyl.height = y
		cs.shape = cyl
		cs.position = at + Vector3.UP * y * 0.5
		body.add_child(cs)
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 1.0
	lump.radial_segments = 7
	lump.rings = 4
	_multi(h, stones, stone, lump)


# --- helpers -------------------------------------------------------------------------------------

func _materials() -> void:
	wood = StandardMaterial3D.new()
	wood.albedo_color = Color(0.5, 0.36, 0.23)
	wood.roughness = 0.95
	dark_wood = wood.duplicate() as StandardMaterial3D
	dark_wood.albedo_color = Color(0.33, 0.23, 0.15)
	rope = StandardMaterial3D.new()
	rope.albedo_color = Color(0.62, 0.52, 0.36)
	rope.roughness = 1.0
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.62, 0.59, 0.54)
	grey.roughness = 1.0
	stone = grey


## The mine kit's pieces in the game's palette (QuarryDressing's PALETTE_PIECES do the same).
static func _palette(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		PaletteMaterial.apply((m as MeshInstance3D))


func _holder(id: StringName) -> ProjectShown:
	var h := ProjectShown.new()
	h.name = String(id)
	h.project = id
	add_child(h)
	holders[id] = h
	return h


## (x, z) to a flat Vector3.
static func _v3(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)


## Which way is into the canyon at (x, z): up the edge distance.
func _inward(p: Vector2) -> Vector2:
	var g := Vector2(basin.edge(p.x + 1.0, p.y) - basin.edge(p.x - 1.0, p.y), basin.edge(p.x, p.y + 1.0) - basin.edge(p.x, p.y - 1.0))
	return g.normalized() if g.length() > 0.0001 else Vector2.RIGHT


## A unit box's transform stretched from a to b, `thick` across (x, y).
static func _stretch(a: Vector3, b: Vector3, thick: Vector2) -> Transform3D:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(d, up).scaled_local(Vector3(thick.x, thick.y, maxf(d.length(), 0.01))), (a + b) * 0.5)


func _beam(parent: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Hill._box(Vector3.ONE)
	m.material_override = mat
	m.visibility_range_end = FAR
	parent.add_child(m)
	m.global_transform = _stretch(a, b, Vector2(thick, thick))
	return m


func _box_at(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Hill._box(size)
	m.material_override = mat
	m.position = at
	parent.add_child(m)
	return m


func _box_world(parent: Node3D, size: Vector3, at: Vector3, yaw: float, mat: Material) -> void:
	var m := _box_at(parent, size, Vector3.ZERO, mat)
	m.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	var body := StaticBody3D.new()
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


func _body_box(parent: Node3D, size: Vector3, at: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)


func _mesh_at(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	parent.add_child(m)
	m.global_position = at
	return m


## Many of one mesh (a unit box unless given) at world transforms.
func _multi(parent: Node3D, xforms: Array[Transform3D], mat: Material, mesh: Mesh = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh if mesh else Hill._box(Vector3.ONE)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_transform = Transform3D()
	return mi
