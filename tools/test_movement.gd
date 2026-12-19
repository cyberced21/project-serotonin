extends SceneTree
## Checks movement in the playground (plans/fundamentals.md), pressing the real keys:
##   the jump clears about 1.6 m;
##   walking into a box step up to 1.3 m climbs it, higher ones (to 2.5 m) need a jump;
##   the voxel steps (rounded, dug-looking lips) climb the same way, walking then jumping;
##   a rail isn't a ledge: you don't climb onto something with nothing to stand on behind it;
##   the grapple reels you up to the top of a 20 m post; let go partway and you keep your speed;
##   jumping off the rope kicks you up; a miss comes back without pulling you.
##   godot --headless --path . -s res://tools/test_movement.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const KEYS := ["move_up", "move_down", "move_left", "move_right", "jump", "sprint", "grapple", "crouch"]

var _fails := 0
var player: CharacterBody3D
var pg: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	pg = current_scene.get_node("Playground")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	await _frames(30)

	await _jump_height()
	await _box_steps()
	await _voxel_steps()
	await _rail()
	await _grapple_up()
	await _fling()
	await _jump_off()
	await _miss()
	_finish()


func _jump_height() -> void:
	await _put(Vector3(-20, 0.05, -9), Vector3(-10, 1.6, -9))
	var y0 := player.global_position.y
	Input.action_press("jump")
	var top := y0
	for i in 60:
		await physics_frame
		top = maxf(top, player.global_position.y)
	Input.action_release("jump")
	await _frames(40)
	_check(top - y0 > 1.45 and top - y0 < 1.8, "the jump clears about 1.6 m (%.2f)" % (top - y0))


## The box steps (playground STEPS), from the south, facing north.
func _box_steps() -> void:
	var steps: Array = pg.get("STEPS")
	var at: Vector3 = pg.get("STEPS_AT")
	for i in steps.size():
		var h: float = steps[i]
		var x := at.x + 1.0 + i * 3.0
		# walking only
		await _put(Vector3(x, 0.05, at.z + 2.6), Vector3(x, 1.6, at.z - 10))
		Input.action_press("move_up")
		var top := await _highest(60)
		_release()
		await _frames(20)
		if h <= 1.3:
			_check(absf(top - h) < 0.25, "walking into the %.1f m step climbs it (up to %.2f)" % [h, top])
		else:
			_check(top < 0.3, "walking into the %.1f m step doesn't (up to %.2f)" % [h, top])
			# jumping at it
			await _put(Vector3(x, 0.05, at.z + 2.6), Vector3(x, 1.6, at.z - 10))
			Input.action_press("move_up")
			await _frames(6)
			Input.action_press("jump")
			await _frames(50)
			_release()
			await _frames(30)
			_check(absf(player.global_position.y - h) < 0.25, "jumping at the %.1f m step climbs it (y %.2f)" % [h, player.global_position.y])


## The voxel steps (the generator's terrace), going east along their middle.
func _voxel_steps() -> void:
	var gen: Object = pg.get("_gen")
	var steps: Array = gen.call("terrace_steps")
	var t: Rect2 = gen.get("TERRACE")
	var z := t.get_center().y
	await _put(Vector3(t.position.x - 3.0, 0.05, z), Vector3(t.end.x, 2.0, z))
	await _ground_ready()
	# and every step's ground ahead: walked into before it had collision, you passed through it
	# (y 0.01: failing even alone, one run in three)
	var t0 := Time.get_ticks_msec()
	for s: Vector2 in steps:
		while not pg.call("ground_ready", Vector3(s.x + 0.5, s.y, z)) and Time.get_ticks_msec() - t0 < 10000:
			player.velocity = Vector3.ZERO
			await physics_frame
	# walking: up the rises no higher than 1.3 m (0.6, 0.9, 1.2), stopped by the 1.5
	Input.action_press("move_up")
	for i in 300:
		await physics_frame
		if player.global_position.x > t.end.x - 3.0:
			break
	_release()
	await _frames(20)
	var walk_top: float = (steps[2] as Vector2).y
	_check(absf(player.global_position.y - walk_top) < 0.35,
		"walking climbs the voxel steps up to the 1.5 m rise (y %.2f, want %.2f)" % [player.global_position.y, walk_top])
	# jumping: on up the 1.5 and 1.8
	Input.action_press("move_up")
	for i in 360:
		if i % 30 == 0:
			Input.action_press("jump")
		elif i % 30 == 3:
			Input.action_release("jump")
		await physics_frame
		if player.global_position.x > t.end.x - 2.5:
			break
	_release()
	await _frames(20)
	var top: float = (steps[steps.size() - 1] as Vector2).y
	_check(absf(player.global_position.y - top) < 0.35,
		"jumping climbs the rest to the top (y %.2f, want %.2f)" % [player.global_position.y, top])


## A thin rail at chest height, open ground behind: walking or jumping at it, you stay put.
func _rail() -> void:
	var rail := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.1, 0.1)
	cs.shape = box
	rail.add_child(cs)
	rail.position = Vector3(-20, 1.1, 0)
	current_scene.add_child(rail)
	var post := StaticBody3D.new()
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.0, 1.05, 0.1)
	pcs.shape = pbox
	post.add_child(pcs)
	post.position = Vector3(-20, 0.525, 0)
	current_scene.add_child(post)
	await _put(Vector3(-20, 0.05, 2.0), Vector3(-20, 1.6, -10))
	Input.action_press("move_up")
	await _frames(60)
	_release()
	await _frames(10)
	_check(player.global_position.y < 0.3 and player.global_position.z > 0.0,
		"walking into a rail at chest height, you stay behind it (%s)" % player.global_position)
	# jumping at it you may clear it, but never end up standing on it
	Input.action_press("move_up")
	Input.action_press("jump")
	var on_it := false
	for i in 50:
		await physics_frame
		on_it = on_it or (player.is_on_floor() and absf(player.global_position.y - 1.15) < 0.2)
	_release()
	_check(not on_it, "and jumping at it you don't land standing on top")
	rail.queue_free()
	post.queue_free()


## Hook the top of the 20 m post and hold: up you go.
func _grapple_up() -> void:
	var posts: Array = pg.get("POSTS")
	var at: Vector3 = pg.get("POSTS_AT")
	var top := Vector3(at.x + 3 * 6.0, float(posts[3]) - 0.1, at.z)
	await _put(Vector3(top.x - 10.0, 0.05, at.z + 8.0), top + Vector3(0, 0, 0.55))
	Input.action_press("grapple")
	var g: Node = player.get("grapple")
	var closest := INF
	for i in 240:
		await physics_frame
		closest = minf(closest, player.global_position.distance_to(top))
		if int(g.get("phase")) == 0 and i > 10:
			break
	_release()
	await _frames(60)
	print("grapple: closest %.1f m to the post's top, ended at %s" % [closest, player.global_position])
	_check(closest < 3.0, "the grapple reels you up to the top of the 20 m post (closest %.1f m)" % closest)


## Hook the block's face high up from far back, let go halfway: you keep flying.
func _fling() -> void:
	await _put(Vector3(-8, 0.05, -9), Vector3(12, 12, -9))
	var eye: Vector3 = player.get("camera").global_position
	var tw := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw < 10000:  # (the far face's collision is meshed last)
		var q := PhysicsRayQueryParameters3D.create(eye, Vector3(12, 12, -9) + (Vector3(12, 12, -9) - eye).normalized(), 1)
		q.exclude = [player.get_rid()]
		if not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			break
		player.velocity = Vector3.ZERO
		await physics_frame
	Input.action_press("grapple")
	await _frames(32)
	var v0 := Vector2(player.velocity.x, player.velocity.z).length()
	Input.action_release("grapple")
	await _frames(15)
	var v1 := Vector2(player.velocity.x, player.velocity.z).length()
	print("fling: %.1f m/s across at letting go, %.1f m/s a quarter second later, %s" % [v0, v1, player.global_position])
	_check(v0 > 8.0, "the reel gets you going (%.1f m/s across)" % v0)
	_check(v1 > v0 * 0.85, "letting go, you keep your speed (%.1f of %.1f m/s)" % [v1, v0])
	_release()
	await _frames(120)


## Jump while hooked: let go with a kick up.
func _jump_off() -> void:
	await _put(Vector3(-8, 0.05, -9), Vector3(12, 12, -9))
	var eye: Vector3 = player.get("camera").global_position
	var tw := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw < 10000:  # (the far face's collision is meshed last)
		var q := PhysicsRayQueryParameters3D.create(eye, Vector3(12, 12, -9) + (Vector3(12, 12, -9) - eye).normalized(), 1)
		q.exclude = [player.get_rid()]
		if not player.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			break
		player.velocity = Vector3.ZERO
		await physics_frame
	Input.action_press("grapple")
	await _frames(25)
	var vy0 := player.velocity.y
	Input.action_press("jump")
	await _frames(2)
	var g: Node = player.get("grapple")
	_check(player.velocity.y > vy0 + 2.0 and not g.call("hooked"),
		"jumping off the rope lets go with a kick up (%.1f → %.1f m/s up)" % [vy0, player.velocity.y])
	_release()
	await _frames(120)


## Fire at the sky: nothing to bite, nothing pulls.
func _miss() -> void:
	await _put(Vector3(-20, 0.05, -9), Vector3(-20, 60, -40))
	Input.action_press("grapple")
	await _frames(30)
	var g: Node = player.get("grapple")
	_check(not g.call("hooked") and player.global_position.y < 0.3, "a miss doesn't pull you")
	_release()
	await _frames(40)


func _put(at: Vector3, look: Vector3) -> void:
	_release()
	# turned by the teleport itself: face_point aims from the camera, which can still be where you
	# were a frame after the teleport, and then you faced off from the old spot (walking away from
	# the voxel steps, one run in two). Then aimed finely, the camera caught up.
	player.call("teleport", at, look)
	await _hold_till_ground(at)
	await _frames(5)
	var t: Tween = player.call("face_point", look, 0.02)
	await t.finished
	await _frames(20)


## The highest the feet get in the next `n` physics frames.
func _highest(n: int) -> float:
	var top := player.global_position.y
	for i in n:
		await physics_frame
		top = maxf(top, player.global_position.y)
	return top


## Keeps the player at `at` till the voxel ground round it has loaded (the runner's fixed-fps
## pacing runs frames faster than the voxel threads mesh: you'd fall through).
func _hold_till_ground(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", at) and Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
	for i in 10:  # (held a little past "ready": once in five runs the ground came a beat later and you sank in)
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
	await _frames(2)


func _ground_ready() -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", player.global_position) and Time.get_ticks_msec() - t0 < 10000:
		await physics_frame
	await _frames(10)


func _release() -> void:
	for k in KEYS:
		Input.action_release(k)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
