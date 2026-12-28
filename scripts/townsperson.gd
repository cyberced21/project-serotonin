class_name Townsperson
extends AnimatableBody3D
## One of the crowd (plans/old-town.md, phase 8): nobody you know by name, out on the square for the
## stalls, a chat, a seat at the café, a stroll, then home. TownCrowd says where to next; this walks
## there and does what's done there. A light body (tools/blender/people_kit.py, town_*) in this
## person's own colours. Moved by TownCrowd (`step`), the far ones less often.

enum State { HOME, WALK, STAY }

const MODELS: Array[String] = ["lucia", "beppe", "vera", "nico", "nonna", "marco", "dina", "tomas"]
const SHADER := preload("res://shaders/townsfolk.gdshader")
const BASKET := preload("res://models/village/town_prop_basket.gltf")
## The main garment's colours, the second's (scarves, shirts, bodices), and hair (over a pale brown).
const FIRST: Array[Color] = [Color("7d3b2a"), Color("5b6538"), Color("41566b"), Color("6a2f3d"), Color("9a6a2c"), Color("3f5f5a"), Color("5d4533"), Color("4b4552"), Color("8a4f33"), Color("37475c")]
const SECOND: Array[Color] = [Color("cdbb96"), Color("b98a35"), Color("a65434"), Color("8a9a78"), Color("7f95a6"), Color("d3cabb"), Color("9c5a5e"), Color("6f7d4a")]
const HAIR: Array[Color] = [Color(0.45, 0.36, 0.32), Color(0.8, 0.62, 0.45), Color(0.28, 0.25, 0.25), Color(1.0, 0.85, 0.6), Color(0.75, 0.42, 0.28)]
const GREY_HAIR := Color(1.7, 1.85, 2.1)
const OLD: Array[String] = ["beppe", "nonna"]
const WALK := 1.05
const STROLL := 0.8
const REACH := 0.5
## They keep to the right of the way by this much, so two pass each other.
const KEEP_RIGHT := 0.4
## They let you by, this near and ahead of them; and look at you from this far.
const YIELD := 1.1
const NOTICES := 4.0
const STEP_HIGH := 0.2

var crowd: TownCrowd
var state := State.HOME
## Where they are or are headed: one of the crowd's spots ({kind, at, yaw, seat, ...}), or {} for home.
var spot := {}
var doorstep := Vector3.ZERO
## A stallkeeper: always the same post while it's open.
var keeper := false
var strolling := false
var left := 0.0  # seconds more here
var owed := 0.0  # time not yet stepped (TownCrowd)

var _model_name := ""
var _body: PersonBody
var _basket: Node3D
var _route := PackedVector3Array()
var _speed := 0.0
var _yaw := 0.0
var _pace := 1.0
var _clip_in := 0.0
var _look := Vector2.ZERO
var _said: Label3D
var _rng := RandomNumberGenerator.new()


static func make(i: int) -> Townsperson:
	var p := Townsperson.new()
	p.name = "Townsperson%d" % (i + 1)
	p._rng.seed = 7919 * (i + 3)
	p._model_name = MODELS[i % MODELS.size()]
	p._pace = p._rng.randf_range(0.9, 1.12) * (0.85 if p._model_name in OLD else 1.0)
	return p


func _ready() -> void:
	add_to_group("townsfolk")
	collision_layer = Villager.NPC_LAYER
	collision_mask = 0
	sync_to_physics = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # (moved every frame)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.5
	shape.shape = capsule
	shape.position.y = 0.75
	add_child(shape)
	var model := (load("res://models/people/town_%s.glb" % _model_name) as PackedScene).instantiate() as Node3D
	add_child(model)
	_body = PersonBody.of(model)
	_body.by_steps()
	_dress(model)
	visible = false
	shape.disabled = true


func _dress(model: Node3D) -> void:
	var i := get_index()
	var first: Color = FIRST[(i * 3 + i / MODELS.size()) % FIRST.size()]
	var second: Color = SECOND[(i * 5 + i / MODELS.size() * 2) % SECOND.size()]
	var hair: Color = GREY_HAIR if _model_name in OLD else HAIR[(i + i / MODELS.size()) % HAIR.size()]
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var was := m.mesh.surface_get_material(0) as BaseMaterial3D
		if was == null:
			continue
		if was.resource_name.begins_with("pp_body"):
			var mat := ShaderMaterial.new()
			mat.shader = SHADER
			mat.set_shader_parameter("cloth", was.albedo_texture)
			mat.set_shader_parameter("folds", was.normal_texture)
			mat.set_shader_parameter("first", first)
			mat.set_shader_parameter("second", second)
			m.material_override = mat
		elif was.resource_name.begins_with("pp_hair"):
			var mat := was.duplicate() as BaseMaterial3D
			mat.albedo_color = hair
			m.material_override = mat


# --- what TownCrowd asks of them --------------------------------------------------------------------

## One of the festival's fiddlers (a scene leaves them to play).
func is_player() -> bool:
	return spot.has("exact")


func is_out() -> bool:
	return state != State.HOME


## Off to `s` by `route`, from the doorstep if they were in.
func go(s: Dictionary, route: PackedVector3Array) -> void:
	_leave()
	spot = s
	if s.has("by"):
		s["by"] = self
	if s.get("seat") != null:
		(s["seat"] as Node).set_meta(&"taken_by", self)
	if state == State.HOME:
		_place(doorstep)
		_yaw = atan2(route[0].x - doorstep.x, route[0].z - doorstep.z) if not route.is_empty() else 0.0
		_show_out(true)
	_route = _keep_right(route)
	_speed = 0.0
	state = State.WALK


## Home by `route`; the door shuts behind them.
func go_home(route: PackedVector3Array) -> void:
	_leave()
	_route = _keep_right(route)
	state = State.WALK


## Straight there: the world has just begun, or a night's been slept through.
func put(s: Dictionary) -> void:
	_leave()
	spot = s
	if s.has("by"):
		s["by"] = self
	if s.get("seat") != null:
		(s["seat"] as Node).set_meta(&"taken_by", self)
	_show_out(true)
	_route.clear()
	_arrive()
	left *= _rng.randf()


func put_home() -> void:
	_leave()
	_route.clear()
	_carry(false)
	_show_out(false)
	state = State.HOME


func _show_out(on: bool) -> void:
	visible = on
	(get_child(0) as CollisionShape3D).set_deferred("disabled", not on)


## Up and off: the spot's free again.
func _leave() -> void:
	if spot.get("by") == self:
		spot["by"] = null
	var seat: Variant = spot.get("seat")
	if is_instance_valid(seat) and (seat as Node).has_meta(&"taken_by") and (seat as Node).get_meta(&"taken_by") == self:
		(seat as Node).remove_meta(&"taken_by")
	if _body:
		_body.also_hold([] as Array[StringName])  # (the mug stays on the table)
	if state == State.STAY and spot.get("kind") == &"shop" and _rng.randf() < 0.75:
		_carry(true)
	spot = {}


## A little to the right all the way but its ends, where there's room.
func _keep_right(route: PackedVector3Array) -> PackedVector3Array:
	var out := route.duplicate()
	for i in range(route.size() - 1):
		var from := global_position if i == 0 else route[i - 1]
		var way := route[i + 1] - from
		way.y = 0.0
		if way.length() < 1.5:
			continue
		var to := route[i] + way.normalized().cross(Vector3.UP) * KEEP_RIGHT
		if crowd.paths.is_clear(out[i - 1] if i > 0 else global_position, to) and crowd.paths.is_clear(to, route[i + 1]):
			out[i] = to
	return out


# --- moving -----------------------------------------------------------------------------------------

## Moves on by `delta` seconds; `close`: near enough for the head to turn and the clips to change often.
func step(delta: float, player: Node3D, close: bool) -> void:
	match state:
		State.WALK:
			_walk(delta, player)
		State.STAY:
			left -= delta
			_stay(delta)
	if state == State.HOME:
		return
	_glance(delta, player if close else null)
	_body.step(delta, close)
	if _basket and _basket.visible:
		var hand := _body.hand(true)
		_basket.global_transform = Transform3D(Basis(Vector3.UP, _yaw + PI * 0.5), hand + Vector3.UP * 0.02)


func _walk(delta: float, player: Node3D) -> void:
	if _route.is_empty():
		_arrive()
		return
	var goal := _route[0]
	var flat := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	var dist := flat.length()
	var last := _route.size() == 1
	if dist < (0.08 if last else REACH):
		_route.remove_at(0)
		if _route.is_empty():
			_arrive()
		return
	var cruise := (STROLL if strolling else WALK) * _pace * (clampf(dist / 0.7, 0.3, 1.0) if last else 1.0)
	if player:  # (after you)
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() < YIELD and to.dot(flat) > 0.0:
			cruise = 0.0
	_speed = move_toward(_speed, cruise, 2.5 * delta)
	_place(global_position + flat / dist * minf(_speed * delta, dist))
	_turn_to(atan2(flat.x, flat.z), delta, 6.0)
	_body.talking = is_instance_valid(_said)
	if _speed < 0.06:
		_body.play(&"idle")
	else:
		_body.walk(_speed, &"stroll" if strolling else &"walk")


func _place(p: Vector3) -> void:
	global_position = Vector3(p.x, crowd.floor_at(p), p.z)


func _turn_to(yaw: float, delta: float, rate: float) -> void:
	_yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-rate * delta))
	global_rotation.y = _yaw


func _arrive() -> void:
	if spot.is_empty():  # (home)
		put_home()
		return
	state = State.STAY
	_speed = 0.0
	_clip_in = 0.0
	left = _rng.randf_range(spot["stay"].x, spot["stay"].y)
	var seat: Variant = spot.get("seat")
	if seat != null:
		if not is_instance_valid(seat) or not crowd.seat_free(seat, self):
			left = 0.0
			return
		global_position = (seat as Node3D).global_position
		var f := (seat as Node3D).global_basis.z
		_yaw = atan2(f.x, f.z)
		global_rotation.y = _yaw
		_carry(false)
	elif spot.has("exact"):  # (up on the stage)
		global_position = spot["at"]
		_carry(false)
	else:
		_place(spot["at"])


# --- staying ----------------------------------------------------------------------------------------

func _stay(delta: float) -> void:
	var kind: StringName = spot["kind"]
	if spot.has("clip"):  # (a scene's, or the fiddlers')
		_turn_to(spot["yaw"], delta, 5.0)
		_clip_in -= delta
		if _clip_in <= 0.0:
			_clip_in = _rng.randf_range(2.0, 5.0)
			_body.joy = 0.7
			_body.talking = false
			_body.play(spot["clip"], _pace)
		return
	if kind == &"dance":
		_dance(delta)
		return
	if spot.get("seat") == null:
		_turn_to(spot["yaw"], delta, 5.0)
	elif not is_instance_valid(spot["seat"]) or not (spot["seat"] as Node3D).is_visible_in_tree():
		left = 0.0  # (rebuilt under them)
		return
	_clip_in -= delta
	if _clip_in > 0.0:
		return
	_clip_in = _rng.randf_range(4.0, 9.0)
	var other := company()
	_body.talking = other != null and other._talks_less(self)
	_body.joy = 0.45 if other else 0.0
	var clip: StringName = &"idle"
	match kind:
		&"cafe":
			_body.also_hold([&"mug"] as Array[StringName])
			clip = &"sit_drink" if _rng.randf() < 0.35 else &"sit_talk" if _body.talking else &"sit"
		&"bench":
			clip = &"sit_talk" if _body.talking else &"sit"
		&"post":
			var serving := spot.get("front", []) as Array
			var customer := serving.any(func(s: Dictionary) -> bool: return s["by"] != null and (s["by"] as Townsperson).state == State.STAY)
			_body.talking = customer and _rng.randf() < 0.6
			clip = (&"offer" if _rng.randf() < 0.5 else &"talk") if customer else &"fold_arms" if _rng.randf() < 0.4 else &"idle"
		&"shop":
			_body.talking = _rng.randf() < 0.35
			clip = &"talk" if _body.talking else &"idle"
		&"chat", &"fire":
			clip = &"talk" if _body.talking else &"fold_arms" if _rng.randf() < 0.3 else &"idle"
	_body.play(clip)


## Round each other, the two of them, one way and then the other; alone, on the spot till somebody comes.
func _dance(delta: float) -> void:
	var other := company()
	_body.joy = 1.0
	_body.talking = false
	_body.play(&"dance", _pace)
	if other == null:
		_turn_to(spot["yaw"], delta, 5.0)
		return
	var mid: Vector3 = spot["mid"]
	var t := Time.get_ticks_msec() / 1000.0 + mid.x * 3.0
	var a := float(spot["yaw"]) + PI + sin(t * 0.21) * 7.0
	var at := mid + Vector3(sin(a), 0.0, cos(a)) * TownCrowd.DANCE_APART
	global_position = Vector3(at.x, mid.y, at.z) if global_position.distance_to(at) < 0.35 else global_position.lerp(at, 1.0 - exp(-4.0 * delta))
	_turn_to(a + PI, delta, 9.0)


## Whoever they're chatting with: at the next spot or the same table, arrived.
func company() -> Townsperson:
	for s: Dictionary in spot.get("with", []):
		var by: Variant = s["by"]
		if is_instance_valid(by) and (by as Townsperson).state == State.STAY:
			return by
	return null


func _talks_less(_other: Townsperson) -> bool:
	return not _body.talking


func _glance(delta: float, player: Node3D) -> void:
	var want := Vector2(0.0, 0.32 if state == State.STAY and spot.get("kind") == &"shop" and not _body.talking else 0.0)
	var at := Vector3.INF
	if player and global_position.distance_to(player.global_position) < NOTICES:
		at = player.global_position + Vector3.UP * 1.5
	elif state == State.STAY and company():
		at = company()._body.eyes()
	if at != Vector3.INF:
		var to := global_basis.inverse() * (at - _body.eyes())
		var yaw := atan2(to.x, to.z)
		if absf(yaw) < 1.8:
			want = Vector2(clampf(yaw, -1.0, 1.0), clampf(-atan2(to.y, Vector2(to.x, to.z).length()), -0.4, 0.4))
	_look = _look.lerp(want, 1.0 - exp(-5.0 * delta))
	_body.look(_look.x, _look.y)


## Their shopping, in the left hand.
func _carry(on: bool) -> void:
	if on and _basket == null:
		_basket = BASKET.instantiate() as Node3D
		_basket.top_level = true
		add_child(_basket)
		for m: MeshInstance3D in _basket.find_children("*", "MeshInstance3D", true, false):
			OldTownLook.apply(m)
	if _basket:
		_basket.visible = on


# --- you --------------------------------------------------------------------------------------------

func prompt() -> String:
	return "E  Say hello"


func interact() -> void:
	if is_instance_valid(_said):
		return
	_said = Villager.speech(self, crowd.line_for(self))
	_body.talking = true
	_clip_in = 3.5


func set_highlighted(on: bool) -> void:
	_body.set_highlighted(on)
