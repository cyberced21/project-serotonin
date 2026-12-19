class_name Grapple
extends Node3D
## The grappling hook (plans/fundamentals.md, movement): fire at a surface up to RANGE away and
## hold to be reeled toward it, fast; let go any time and you keep your speed, so you can fling
## yourself over a ledge, across a gap or up onto a mesa. Jump while hooked to let go with a kick.
## Reaching the hook lets go with a little pop upward, so you crest the ledge you hooked.
## Gravity and air steering still work while hooked, so you arc rather than fly a straight line.
## Landings never hurt. The player owns one of these (player.gd) and asks it each physics tick.
##
## Who has it: `enabled` (the playground turns it on; how it's earned in the valley is for later).
## Sounds are stand-ins from the fishing set until the real ones are picked.

const RANGE := 25.0
const HOOK_SPEED := 90.0  # m/s the hook flies out
const REEL_SPEED := 20.0  # m/s you're reeled toward the hook at, at most
const REEL_ACCEL := 48.0  # m/s² of pull while you're slower than that
const LIFT_OFF := 3.0  # m/s up when it pulls you off the ground
const LET_GO_NEAR := 1.3  # m from the hook: you've arrived
const ARRIVE_POP := 4.5  # m/s up as you arrive
const JUMP_KICK := Vector3(0, 5.0, 0)
const JUMP_FORWARD := 3.0  # m/s more along the rope when you jump off it
const COOLDOWN := 0.35
const MAX_SPEED := 28.0
const ROPE_COLOR := Color(0.62, 0.52, 0.36)
const FIRE_SOUND := preload("res://audio/fishing/cast_whip.tres")
const BITE_SOUND := preload("res://audio/stone_hit.tres")
const REEL_SOUND := preload("res://audio/fishing/reel.tres")
const LET_GO_SOUND := preload("res://audio/fishing/jerk.tres")
const REEL_TICK := 0.11

enum Phase { IDLE, FLYING, HOOKED, RETURNING }

static var enabled := false

var player: CharacterBody3D
var phase := Phase.IDLE
var anchor := Vector3.ZERO  # where the hook bit (or is flying to)
var hook_at := Vector3.ZERO  # where the hook is now
var flung := false  # let go of the rope and still in the air: steering keeps your speed
var _cooldown := 0.0
var _miss := false  # flying out to the end of the rope with nothing to bite
var _tick := 0.0
var _rope: MeshInstance3D
var _hook: MeshInstance3D


func _ready() -> void:
	top_level = true
	var m := StandardMaterial3D.new()
	m.albedo_color = ROPE_COLOR
	m.roughness = 1.0
	_rope = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.012
	cyl.bottom_radius = 0.012
	cyl.height = 1.0
	cyl.radial_segments = 5
	cyl.rings = 1
	_rope.mesh = cyl
	_rope.material_override = m
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rope)
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.25, 0.24, 0.23)
	hm.metallic = 0.6
	hm.roughness = 0.4
	_hook = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.14, 0.22)
	_hook.mesh = box
	_hook.material_override = hm
	add_child(_hook)
	_show(false)


## Hooked and reeling you in.
func hooked() -> bool:
	return phase == Phase.HOOKED


## Where the rope leaves your hands: low and right of the eye.
func hand() -> Vector3:
	var cam := player.get_viewport().get_camera_3d()
	if cam == null:
		return player.global_position + Vector3.UP * 1.3
	return cam.global_position + cam.global_basis * Vector3(0.22, -0.25, -0.3)


## The physics tick, before the player moves: fire on press, reel while held, let go on release.
func tick(delta: float, look_from: Vector3, look_dir: Vector3) -> void:
	_cooldown -= delta
	# (headless runs can't capture the mouse: the tests press the keys for real all the same)
	var held := Input.is_action_pressed("grapple") \
		and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless")
	match phase:
		Phase.IDLE:
			if held and Input.is_action_just_pressed("grapple") and _cooldown <= 0.0:
				fire(look_from, look_dir)
		Phase.FLYING:
			hook_at = hook_at.move_toward(anchor, HOOK_SPEED * delta)
			if hook_at.is_equal_approx(anchor) and _miss:
				_return()
			elif hook_at.is_equal_approx(anchor):
				phase = Phase.HOOKED
				Sfx.play(BITE_SOUND, randf_range(1.25, 1.4), -12.0)
				if player.is_on_floor():
					player.velocity.y = maxf(player.velocity.y, LIFT_OFF)
			elif not held:
				_return()
		Phase.HOOKED:
			if not held:
				let_go()
			elif Input.is_action_just_pressed("jump"):
				let_go(true)
			else:
				_reel(delta)
		Phase.RETURNING:
			hook_at = hook_at.move_toward(hand(), HOOK_SPEED * 1.3 * delta)
			if hook_at.distance_to(hand()) < 0.3:
				phase = Phase.IDLE
				_show(false)
	if flung and player.is_on_floor() and phase != Phase.HOOKED:
		flung = false


## Throws the hook along `dir` from `from`. Hits a surface within RANGE, else flies out and back.
func fire(from: Vector3, dir: Vector3) -> bool:
	if not enabled:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * RANGE, 1, [player.get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	hook_at = hand()
	_show(true)
	Sfx.play(FIRE_SOUND, randf_range(1.15, 1.3), -6.0)
	phase = Phase.FLYING
	_miss = hit.is_empty()
	if _miss:  # (it flies out to the end of its rope, then comes back)
		anchor = from + dir * RANGE
		return false
	anchor = hit["position"] + (hit["normal"] as Vector3) * 0.05
	return true


## Lets go of the rope: you keep your speed (and fly on, steering but not braking, till you land).
## `jumped`: kicked off it, a little more up and along.
func let_go(jumped := false) -> void:
	if phase != Phase.HOOKED and phase != Phase.FLYING:
		return
	if jumped:
		var along := (anchor - player.global_position).normalized()
		player.velocity += JUMP_KICK + along * JUMP_FORWARD
		player.velocity = player.velocity.limit_length(MAX_SPEED)
	flung = phase == Phase.HOOKED
	if flung:
		Sfx.play(LET_GO_SOUND, randf_range(1.2, 1.35), -14.0)
	_return()


## Drops the rope at once (a mantle, a cutscene): no fling.
func cancel() -> void:
	if phase == Phase.HOOKED or phase == Phase.FLYING:
		_return()
	flung = false


func _return() -> void:
	phase = Phase.RETURNING
	_cooldown = COOLDOWN


## Pulls the player toward the anchor: up to REEL_SPEED along the rope, more if the rope's slack
## (you swung past). Arriving lets go with a pop up, to crest a ledge.
func _reel(delta: float) -> void:
	var to := anchor - (player.global_position + Vector3.UP * 0.9)
	var dist := to.length()
	if dist < LET_GO_NEAR:
		player.velocity.y = maxf(player.velocity.y, ARRIVE_POP)
		let_go()
		return
	var dir := to / dist
	var along := player.velocity.dot(dir)
	if along < REEL_SPEED:
		player.velocity += dir * minf(REEL_ACCEL * delta, REEL_SPEED - along)
	player.velocity = player.velocity.limit_length(MAX_SPEED)
	_tick -= delta
	if _tick <= 0.0:
		_tick = REEL_TICK
		Sfx.play(REEL_SOUND, randf_range(1.5, 1.7), -20.0)


func _process(_delta: float) -> void:
	if phase == Phase.IDLE:
		return
	var a := hand()
	var b := hook_at if phase != Phase.HOOKED else anchor
	var d := b - a
	var len_ := d.length()
	if len_ < 0.01:
		_rope.visible = false
		return
	_rope.visible = true
	var up := d / len_
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3(1, len_, 1)), (a + b) / 2.0)
	_hook.global_position = b
	_hook.look_at(b + up, Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT)


func _show(on: bool) -> void:
	_rope.visible = on
	_hook.visible = on
