extends SceneTree
## (Run by tools/run_tests.py in real time.) Checks the canyon's ground stays whole and solid whatever you do (playtest, 2026-12-30: "half
## generated" ground, falling through the floor, then falling again and again). Real time, not
## --fixed-fps: the voxels' threads need it. With --rounds=N, more of it.
##   - moved a long way at once, over and over, with digging in between: the ground there comes back at
##     its finest, with no bare patches in it, and what you dug is still dug
##   - dropped into the rock, or under the bedrock: back on your feet within a second or two
##   - under a tunnel's roof, pushing on and jumping doesn't pull you up through it
##   godot --headless --audio-driver Dummy --path . -s res://tools/test_quarry_solid.gd -- --save-root=user://tmp --map=valley
## (No game class names: an -s script compiles before the autoloads exist.)

const SPOTS: Array[Vector2] = [Vector2(-28, -30), Vector2(-40, 130), Vector2(-40, 60), Vector2(-60, -90), Vector2(-60, 120), Vector2(-40, -60), Vector2(-48, 10)]
var _fails := 0
var player: CharacterBody3D
var basin: Node3D
var terrain: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rounds := 8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rounds="):
			rounds = int(a.get_slice("=", 1))
	root.get_node("Settings").set("persist", false)
	root.get_node("Worlds").call("play_fresh")
	await _frames(200)
	player = get_first_node_in_group("player")
	basin = current_scene.get_node("QuarryBasin")
	terrain = basin.get("terrain")
	seed(5)
	var holes: Array[Vector3] = []
	var stuck := 0
	var bare := 0
	var looked := 0
	var slow := 0
	for i in rounds:
		var q := SPOTS[(i * 3) % SPOTS.size()]
		var at := Vector3(q.x, float(basin.call("height", q.x, q.y)), q.y)
		player.call("teleport", at + Vector3.UP * 0.6)
		await _on_feet(3.0)
		if not await _fine(at, 12.0):
			stuck += 1
		for k in 12:
			var a := at + Vector3(randf_range(-5, 5), 3.0, randf_range(-5, 5))
			var hit := _ray(a, a + Vector3.DOWN * 9.0)
			if not hit.is_empty() and hit["collider"] == terrain:
				var bit: bool = basin.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], a))
				var hole := (hit["position"] as Vector3) - (hit["normal"] as Vector3) * 0.2
				if bit and int(basin.call("material_at", hole)) == -1:  # (not rock too hard for a first pick)
					holes.append(hole)
			await _frames(3)
		if i % 2 == 0:  # down into the rock, or right under everything
			player.global_position = Vector3(q.x, -20.0 if i % 4 == 0 else -40.0, q.y)
			player.velocity = Vector3.ZERO
			await _frames(4)
			if not await _on_feet(2.5):
				slow += 1
			print("  dropped at %s: now at %s" % [q, player.global_position.snapped(Vector3.ONE * 0.1)])
		var n := _bare(at)
		bare += n[1]
		looked += n[0]
	_check(stuck == 0, "the ground comes at its finest wherever you go (%d of %d didn't)" % [stuck, rounds])
	_check(bare < looked * 0.002, "nothing to fall through (%d bare of %d looked at)" % [bare, looked])
	_check(slow == 0, "in the rock or under it, you're soon back on your feet (%d times not)" % slow)
	var gone := holes.filter(func(h: Vector3) -> bool: return int(basin.call("material_at", h)) != -1)
	_check(holes.size() > 3 and gone.is_empty(), "what you dug is still dug (%d holes, %d filled in)" % [holes.size(), gone.size()])
	await _roof()
	print("test_quarry_solid: %d FAILED" % _fails if _fails else "test_quarry_solid: all passed")
	quit(1 if _fails else 0)


## A low tunnel just under the ground: walking on and jumping at its end.
func _roof() -> void:
	var out := 0
	var rock := 0
	var ducked := 0
	for j in 4:
		var c := Vector3(-42 + (j % 2) * 6, 0, 56 + int(j / 2.0) * 9)
		c.y = basin.call("height", c.x, c.z)
		player.call("teleport", c + Vector3.UP * 0.4)
		await _on_feet(3.0)
		await _fine(c, 10.0)
		var depth := 1.9 + 0.1 * (j % 3)
		var tool: Object = basin.get("_tool")
		tool.set("mode", 1)
		tool.set("channel", 1)
		for x in 14:
			tool.call("do_sphere", Vector3(c.x + x * 0.4, c.y - depth + 0.65, c.z) / 0.5, 1.3)
		for y in 5:
			tool.call("do_sphere", Vector3(c.x, c.y - depth + 0.7 + y * 0.5, c.z) / 0.5, 1.8)
		await create_timer(1.0).timeout
		player.call("teleport", Vector3(c.x + 0.1, c.y - depth + 0.2, c.z), Vector3(c.x + 9.0, c.y - depth, c.z))
		await _frames(20)
		Input.action_press("move_up")
		await _frames(150)
		var under := player.global_position.y < c.y - 1.0 and player.global_position.x > c.x + 2.0
		ducked += int(under)
		var at := player.global_position
		for i in 120:
			if i % 40 == 10:
				Input.action_press("jump")
			if i % 40 == 16:
				Input.action_release("jump")
			await physics_frame
			rock += int(bool(basin.call("blocked", player.global_position + Vector3.UP * 0.5)))
		Input.action_release("move_up")
		var roofed := false
		for k in 14:
			roofed = roofed or float(basin.call("sdf_at", Vector3(minf(at.x, c.x + 5.0), at.y + 0.6 + k * 0.1, c.z))) < -0.2
		out += int(under and roofed and player.global_position.y > c.y - 0.4)
	_check(ducked == 4, "you go into it by yourself, ducking (%d of 4)" % ducked)
	_check(out == 0 and rock < 4, "a tunnel's roof stays over you (up through it %d times of 4, %d ticks in the rock)" % [out, rock])


func _on_feet(limit: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < limit * 1000.0:
		await physics_frame
		if player.process_mode != Node.PROCESS_MODE_DISABLED and player.is_on_floor() \
				and not basin.call("blocked", player.global_position + Vector3.UP * 0.5):
			return true
	return false


func _fine(at: Vector3, limit: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < limit * 1000.0:
		if terrain.call("is_area_meshed", AABB(at / 0.5 - Vector3.ONE * 24.0, Vector3.ONE * 48.0), 0):
			return true
		await physics_frame
	return false


func _bare(at: Vector3) -> Array[int]:
	var n := 0
	var miss := 0
	for x in range(-14, 15):
		for z in range(-14, 15):
			var w := Vector3(at.x + x + 0.1, 0.0, at.z + z + 0.1)
			if float(basin.call("edge", w.x, w.z)) < 1.5:
				continue
			w.y = basin.call("height", w.x, w.z)
			n += 1
			if _ray(w + Vector3.UP * 2.0, w + Vector3.DOWN * 6.0).is_empty():
				miss += 1
	return [n, miss]


func _ray(a: Vector3, b: Vector3) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1, [player.get_rid()]))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_fails += 1
