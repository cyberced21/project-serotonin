class_name RowanNeighbour
extends "res://scripts/elder.gd"
## Old Rowan living in his mended hut on the hill (plans/ending.md, phase 7): by his door through the day, on the
## lookout's bench towards evening, by the fire on a festival's night. He has something to say each day
## (RowanWalk.home_line). RowanPlace puts him where he should be, always while you aren't looking.

var place: RowanPlace
## The seat he's on, or null: he stands.
var seat: Marker3D


func _ready() -> void:
	add_to_group("rowan_home")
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
	if seat == null:
		global_position.y = _ground_height(global_position)
	else:
		seat.set_meta(&"taken_by", self)


func _exit_tree() -> void:
	if is_instance_valid(seat) and seat.has_meta(&"taken_by") and is_same(seat.get_meta(&"taken_by"), self):
		seat.remove_meta(&"taken_by")


func interact() -> void:
	say(RowanWalk.home_line())


func _physics_process(delta: float) -> void:
	_phase += delta
	var player := _player()
	if player == null:
		return
	if seat:
		_sit(delta, player)
		return
	if player.global_position.distance_to(global_position) < LOOK_RADIUS * 0.6:
		var to := player.global_position - global_position
		_turn_to(atan2(to.x, to.z), delta, 3.0)
	_animate_idle()


func _sit(delta: float, player: Node3D) -> void:
	_body.talking = is_instance_valid(_label)
	_body.play(&"sit_talk" if _body.talking else &"sit")
	_body.joy = 0.4
	var to := global_basis.inverse() * (player.global_position + Vector3.UP * 1.2 - _body.eyes())
	var yaw := atan2(to.x, to.z)
	var want := Vector2(clampf(yaw, -0.9, 0.9), 0.0) if absf(yaw) < 2.4 and to.length() < TALK_RADIUS else Vector2.ZERO
	_look_at = _look_at.lerp(want, 1.0 - exp(-3.0 * delta))
	_body.look(_look_at.x, _look_at.y)
