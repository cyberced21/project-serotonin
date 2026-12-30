extends SceneTree
## Checks getting about in ground you've dug (playtest, 2026-12-30), in the playground's block with the
## real player body: you duck by yourself into a low tunnel, get over a knee-high step and out of a
## waist-deep dip where there's no room to stand; end up inside the rock and you're put straight back;
## Get unstuck brings you back, and asked again, up on top; the dog waits outside a tunnel, and comes
## to you again after.
##   python tools/run_tests.py tunnels
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var pg: Node3D
var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://scenes/playground/playground.tscn")
	await process_frame
	await process_frame
	pg = current_scene.get_node("Playground")
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 30000:
		await physics_frame
	await _hold_at(Vector3(9.0, 0.2, -16.0))
	# a low tunnel east into the block's west face (x 12): 1.3 m high, a step up, then a dip
	for i in 26:
		var x := 12.0 + i * 0.35
		var y := 0.62 if i < 9 else 1.12 if i < 16 else 0.45 if i < 20 else 1.2
		_carve(Vector3(x, y, -16.0), 0.68)
		if i >= 16 and i < 20:
			_carve(Vector3(x, 1.1, -16.0), 0.68)
	await _wait(2.5)
	player.call("teleport", Vector3(10.5, 0.15, -16.0), Vector3(20, 0.15, -16.0))
	await _frames(20)
	var low := false
	Input.action_press("move_up")
	var best := player.global_position.x
	var stuck := 0
	for i in 1500:
		await physics_frame
		low = low or float(player.get("_crouch")) > 0.9 and player.global_position.x > 12.5
		if player.global_position.x > best + 0.02:
			best = player.global_position.x
			stuck = 0
		else:
			stuck += 1
		if stuck == 50 or stuck == 110:  # (held up: a player presses jump)
			Input.action_press("jump")
			await physics_frame
			await physics_frame
			Input.action_release("jump")
		if best > 19.6 or stuck > 400:
			break
	Input.action_release("move_up")
	print("  in as far as x %.1f (y %.2f)" % [best, player.global_position.y])
	_check(low, "you duck into a low tunnel by yourself")
	_check(best > 19.6, "over the step, into the dip and out again, on hands and knees (x %.1f)" % best)
	await _frames(30)

	# inside the rock: straight back
	var was := player.global_position
	player.global_position = Vector3(was.x, was.y + 3.0, was.z)
	await _frames(12)
	_check(player.global_position.distance_to(was) < 1.5 and not _in_rock(), "put inside the rock, you're back where you stood (%.1f m off)" % player.global_position.distance_to(was))
	player.global_position = Vector3(was.x, was.y - 1.6, was.z)
	await _frames(12)
	_check(player.global_position.distance_to(was) < 1.5 and not _in_rock(), "through the floor: the same (%.1f m off)" % player.global_position.distance_to(was))

	# asked for
	was = player.global_position
	player.call("unstick")
	await _frames(20)
	var moved := player.global_position.distance_to(was)
	_check(moved > 2.0 and not _in_rock(), "Get unstuck takes you back the way you came (%.1f m)" % moved)
	player.call("unstick")
	await _frames(90)
	_check(player.global_position.y > 10.0 or player.global_position.x < 12.0, "...and again, up on top (y %.1f)" % player.global_position.y)

	# the dog
	var dog: Node3D = load("res://scripts/dog.gd").new()
	dog.call("setup", &"shepherd", &"saddle", "Test")
	current_scene.add_child(dog)
	player.call("teleport", Vector3(6.0, 0.15, -16.0), Vector3(20, 0.15, -16.0))
	dog.global_position = Vector3(4.0, 0.1, -15.0)
	await _frames(60)
	for x: float in [7.5, 9.0, 10.5]:
		player.call("teleport", Vector3(x, 0.15, -16.0), Vector3(20, 0.15, -16.0))
		await _frames(30)
	player.call("teleport", Vector3(14.0, 0.15, -16.0), Vector3(20, 0.15, -16.0))
	await _frames(400)
	_check(bool(dog.get("_waiting")) and dog.global_position.x < 11.8, "the dog waits outside a tunnel (x %.1f, the face at 12)" % dog.global_position.x)
	player.call("teleport", Vector3(-8.0, 0.15, -6.0), Vector3(0, 0.15, -6.0))
	await _frames(500)
	_check(not bool(dog.get("_waiting")) and dog.global_position.distance_to(player.global_position) < 8.0,
			"...and comes to you when you're out (%.1f m)" % dog.global_position.distance_to(player.global_position))
	print("test_tunnels: %d FAILED" % _fails if _fails else "test_tunnels: all passed")
	quit(1 if _fails else 0)


func _carve(at: Vector3, r: float) -> void:
	var tool: Object = pg.get("_tool")
	tool.set("channel", 1)  # (SDF)
	tool.set("mode", 1)  # (remove)
	var voxel: float = pg.get("voxel")
	tool.call("do_sphere", pg.to_local(at) / voxel, r / voxel)


func _in_rock() -> bool:
	return pg.call("blocked", player.global_position + Vector3.UP * 0.5)


func _hold_at(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", at) and Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame


func _wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await physics_frame


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1
