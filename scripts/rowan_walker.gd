class_name RowanWalker
extends "res://scripts/elder.gd"
## Old Rowan on his walk round the valley with you (plans/ending.md, phase 6; RowanWalk keeps how
## far you've come, RowanPlace puts him out). By your door till you say yes, then ahead of you from
## place to place along the village's paths, at your pace: he stops when you fall behind. He says his
## bit when you've caught up, holding up a drawing of the place at three of them. Last, the
## bench on the lookout, where he sits down and waits for you to do the same.

enum Doing { WAITING, WALKING, TALKING, SITTING }

## Fall this far behind (m) and he waits, till you're this near again.
const BEHIND := 13.0
const CAUGHT_UP := 8.0
## Near enough at a place for him to start.
const HEARS := 7.0
## This far off for this long (s): he goes back to your door.
const LOST := 70.0
const LOST_TIME := 60.0
## Seconds a line's up: some, and more per letter.
const LINE_TIME := 2.4
const LETTER_TIME := 0.055
## He's old, and there's plenty to look at (m/s).
const PACE := 2.3
## Where in the carrying walk both feet are nearly side by side: how he stands with a drawing.
const STANDING := 0.25
## Corners are rounded this near (m).
const CORNER := 0.7
## Where he waits before "Take your time" (s).
const PATIENCE := 9.0

var place: RowanPlace
var doing := Doing.WAITING
## Lines still to say here, and whether one's up.
var _left: Array = []
var _next_in := 0.0
var _way: PackedVector3Array = []
var _held_up := false
var _apart := 0.0
var _nudged := false
var _climb := 0
var _bench: Marker3D
var _paper: MeshInstance3D


func _ready() -> void:
	add_to_group("rowan")
	collision_layer = NPC_LAYER
	collision_mask = 0
	sync_to_physics = false
	_build_model()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.5
	shape.shape = capsule
	shape.position.y = 0.75
	add_child(shape)
	_terrain = get_tree().get_first_node_in_group("terrain") as Terrain3D
	_yaw = rotation.y
	global_position.y = _ground_height(global_position)


func interact() -> void:
	match doing:
		Doing.WAITING:
			RowanPanel.ask(self, RowanWalk.ASK if RowanWalk.stops == 0 else RowanWalk.ASK_ON, "Walk with him", "Later")
		Doing.WALKING, Doing.TALKING:
			RowanPanel.ask(self, RowanWalk.ASK_WALKING, "Keep going", "Another day")
		Doing.SITTING:
			place.caption(RowanWalk.STAY if RowanWalk.done else RowanWalk.SIT)


## Your answer to him (RowanPanel).
func answer(yes: bool) -> void:
	if yes and doing == Doing.WAITING:
		say(RowanWalk.COME)
		go()
	elif not yes and doing == Doing.WAITING:
		say(RowanWalk.LATER)
	elif not yes and doing != Doing.SITTING:
		place.hide_drawing()
		_show_paper(false)
		say(RowanWalk.LATER)
		doing = Doing.WAITING
		place.send_home()


## Off to the next place.
func go() -> void:
	var stop := RowanWalk.next_stop()
	_way = place.way_to(stop, global_position)
	_climb = 0
	_held_up = false
	_apart = 0.0
	doing = Doing.WALKING


func _physics_process(delta: float) -> void:
	_phase += delta
	var player := _player()
	if player == null:
		return
	var far := player.global_position.distance_to(global_position)
	match doing:
		Doing.WAITING:
			_stand(delta, player, far)
			if far < TALK_RADIUS and not said:
				said = true
				say(RowanWalk.HELLO if RowanWalk.stops == 0 else RowanWalk.ASK_ON)
			elif far > AWAY_RADIUS:
				said = false
		Doing.WALKING:
			_walk_on(delta, player, far)
		Doing.TALKING:
			_stand(delta, player, far)
			_talk(delta)
		Doing.SITTING:
			_sit(delta, player)
	if doing in [Doing.WALKING, Doing.TALKING] and far > LOST:
		_apart += delta
		if _apart > LOST_TIME:
			place.hide_drawing()
			queue_free()  # (RowanPlace has him at your door again)
	else:
		_apart = 0.0


func _stand(delta: float, player: Node3D, far: float) -> void:
	_speed = move_toward(_speed, 0.0, delta * 6.0)
	if far < LOOK_RADIUS or doing == Doing.WALKING:
		var to := player.global_position - global_position
		_turn_to(atan2(to.x, to.z), delta, 4.0)
	if _held_up_paper():
		_body.talking = place.is_captioned()
		_body.hold(&"carry", STANDING)
	else:
		_animate_idle()


func _walk_on(delta: float, player: Node3D, far: float) -> void:
	if _way.is_empty():
		_arrived(player, far)
		return
	var goal := _way[_way.size() - 1]
	var ahead := _flat(player.global_position, goal) < _flat(global_position, goal)
	if _held_up and (far < CAUGHT_UP or ahead):
		_held_up = false
	elif not _held_up and far > BEHIND and not ahead:
		_held_up = true
		_next_in = PATIENCE
		_nudged = false
	if _held_up:
		_stand(delta, player, far)
		_next_in -= delta
		if _next_in <= 0.0 and not _nudged:
			_nudged = true
			say(RowanWalk.WAITS)
		return
	var to := _way[0] - global_position
	to.y = 0.0
	var last := _way.size() == 1
	if to.length() < (0.08 if last else CORNER):
		_way.remove_at(0)
		return
	var cruise := PACE * (clampf(to.length() / 0.8, 0.35, 1.0) if last else 1.0)
	_speed = move_toward(_speed, cruise, delta * 5.0)
	var dir := to.normalized()
	var p := global_position + dir * minf(_speed * delta, to.length())
	p.y = _ground_height(p)
	global_position = p
	_turn_to(atan2(dir.x, dir.z), delta, 6.0)
	_walk_cycle += delta * (4.0 + _speed * 1.6)
	_animate_walk()
	if RowanWalk.next_stop() == &"bench" and _climb < RowanWalk.CLIMB.size() and far < TALK_RADIUS:
		var left := _flat(global_position, goal)
		if _climb == 0 and p.y > 5.0 or _climb == 1 and p.y > 19.0 and left < 60.0:
			say(RowanWalk.CLIMB[_climb])
			_climb += 1


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## There: he waits for you to come up, then says his bit.
func _arrived(player: Node3D, far: float) -> void:
	var stop := RowanWalk.next_stop()
	if stop == &"bench":
		_sit_down()
		return
	_speed = 0.0
	_stand(get_physics_process_delta_time(), player, far)
	if far > HEARS:
		return
	_left = RowanWalk.lines(stop).duplicate()
	_next_in = 0.4
	doing = Doing.TALKING
	if place.show_drawing(RowanWalk.drawing(stop)):
		_show_paper(true)


func _talk(delta: float) -> void:
	_next_in -= delta
	if _next_in > 0.0:
		return
	if _left.is_empty():
		place.hide_drawing()
		_show_paper(false)
		RowanWalk.seen(RowanWalk.next_stop())
		go()
		return
	var line: String = _left.pop_front()
	_next_in = line_time(line)
	if _held_up_paper():  # (over his head it'd be behind the drawing)
		place.caption(line, _next_in - 0.4)
	else:
		say(line)


static func line_time(line: String) -> float:
	return LINE_TIME + line.length() * LETTER_TIME


# --- the bench --------------------------------------------------------------------------------

func _sit_down() -> void:
	_bench = place.his_seat
	doing = Doing.SITTING
	_left = RowanWalk.lines(&"bench").duplicate()
	_next_in = 0.0
	if _bench == null:  # (a map without it: he says it standing)
		return
	_bench.set_meta(&"taken_by", self)
	place.lean_crook()
	var f := _bench.global_basis.z
	_yaw = atan2(f.x, f.z)
	rotation.y = _yaw
	create_tween().tween_property(self, "global_position", _bench.global_position, 0.5).set_trans(Tween.TRANS_SINE)
	if not RowanWalk.done:
		say(RowanWalk.SIT)


## Straight onto the bench (a scene or a test putting him there).
func seat_now() -> void:
	_way = PackedVector3Array()
	_sit_down()


func _sit(delta: float, player: Node3D) -> void:
	_body.talking = place.is_captioned() and not RowanWalk.done or is_instance_valid(_label)
	_body.play(&"sit_talk" if _body.talking else &"sit")
	_body.joy = 0.4
	var to := global_basis.inverse() * (player.global_position + Vector3.UP * 1.2 - _body.eyes())
	var yaw := atan2(to.x, to.z)
	var want := Vector2(clampf(yaw, -0.9, 0.9), 0.0) if _body.talking and absf(yaw) < 2.4 else Vector2.ZERO
	_look_at = _look_at.lerp(want, 1.0 - exp(-3.0 * delta))
	_body.look(_look_at.x, _look_at.y)
	if RowanWalk.done or _bench and not place.is_seated():
		return
	_next_in -= delta
	if _next_in > 0.0:
		return
	if _left.is_empty():
		RowanWalk.seen(&"bench")
		return
	if is_instance_valid(_label):
		_label.queue_free()
	var line: String = _left.pop_front()
	_next_in = line_time(line) + 1.2
	place.caption(line, _next_in - 0.6)


# --- the drawing ------------------------------------------------------------------------------

func _held_up_paper() -> bool:
	return is_instance_valid(_paper) and _paper.visible


## The sheet in his hands, its back to him.
func _show_paper(on: bool) -> void:
	if on and _paper == null:
		_paper = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.46, 0.33)
		_paper.mesh = quad
		add_child(_paper)
	if _paper == null:
		return
	_paper.visible = on
	if on:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = place.drawing_texture()
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 1.0
		_paper.material_override = mat
		_paper.transform = Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0.0, 1.12, 0.42))
