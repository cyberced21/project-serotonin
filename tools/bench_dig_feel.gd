extends SceneTree
## Dig feel bench (plans/fundamentals.md, step 4): in the playground, with one of its dig styles,
## tunnels east into the block's west face the way you would: stand at the face, swing at chest
## height then at the knees, and step in once you fit further in. Reports how long the playground
## took to load, swings per metre of tunnel and to open a hole you can step into, how long a bite
## takes on the main thread and how many frames until its hole is solid to walk into, stones per
## swing, and the scene's mesh count.
##   godot --headless --path . -s res://tools/bench_dig_feel.gd -- --save-root=user://tmp --dig-style=2
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"
const START := Vector3(9.0, 0.0, -16.0)
const TUNNEL := 4.0  # m to dig in
const EYE := 1.6
const REACH := 2.4
const RADIUS := 0.35  # the player's capsule
const HEIGHT := 1.8

var pg: Node3D
var player: CharacterBody3D
## tools/test_dig_feel.gd: check the playground's own dig style against the bar, and fail if not.
var checking := false
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	change_scene_to_file(SCENE)
	await process_frame
	await process_frame
	pg = current_scene.get_node("Playground")
	player = current_scene.get_node("Player")
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await physics_frame
	var load_ms := Time.get_ticks_msec() - t0
	var style: Dictionary = pg.get("DIG_STYLES")[pg.get("dig_style")]
	print("DIG style: %s (voxel %.2f m, bite %.2f m %s)" % [style["name"], style["voxel"], style["bite"], style["shape"]])
	print("DIG load: %.1f s" % (load_ms / 1000.0))
	player.process_mode = Node.PROCESS_MODE_DISABLED  # (the bench stands in for it)

	var feet := START
	await _hold_till_ground(feet)
	var face := await _face_x(feet)
	print("DIG face at x %.2f" % face)
	feet.x = face - 0.6
	var swings := 0
	var step_in := -1
	var usec: Array[int] = []
	var lag: Array[int] = []
	var stones0: int = pg.get("stones_dropped")
	var aims := [1.3, 0.3, 1.7, 0.8]
	var idle := 0
	var t_dig := Time.get_ticks_msec()
	while feet.x < face + TUNNEL and swings < 200 and Time.get_ticks_msec() - t_dig < 120000:
		await _hold_till_ground(feet + Vector3(2, 0, 0))
		var eye := feet + Vector3.UP * EYE
		var target := Vector3(feet.x + 1.5, feet.y + aims[swings % aims.size()], feet.z)
		var snag := _snag(feet + Vector3(0.25, 0, 0))
		if snag != Vector3.INF and idle > 4:
			target = snag  # (in reach of nothing ahead, but something's in the way: swing at it)
		var hit := _ray(eye, (target - eye).normalized(), REACH)
		if hit.is_empty() or not (hit["collider"] as Object).has_meta("voxel_rock"):
			# nothing in reach at that height: step in if you fit, else try the next height
			if _fits(feet + Vector3(0.25, 0, 0)):
				feet.x += 0.25
			aims.push_back(aims.pop_front())  # (no swing spent)
			idle += 1
			if idle == 40:
				print("DIG stuck at feet %s: %s" % [feet, _why(feet + Vector3(0.25, 0, 0))])
			await physics_frame
			continue
		idle = 0
		var info: RefCounted = load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], eye)
		var ok: bool = pg.call("dig", info)
		swings += 1
		if not ok:
			print("DIG rang off at %s" % hit["position"])
			break
		usec.append(int(pg.get("last_dig_usec")))
		# frames till the ray goes through where it struck (the collision's caught up)
		var p: Vector3 = hit["position"]
		var frames := 0
		while frames < 120:
			await physics_frame
			frames += 1
			var again := _ray(eye, (target - eye).normalized(), REACH)
			if again.is_empty() or (again["position"] as Vector3).distance_to(eye) > p.distance_to(eye) + 0.1:
				break
		lag.append(frames)
		while _fits(feet + Vector3(0.25, 0, 0)):
			feet.x += 0.25
		if step_in < 0 and feet.x >= face + 0.4:
			step_in = swings
	var dug := feet.x - (face - 0.6)
	print("DIG swings: %d for %.2f m of tunnel (%.1f a metre); stepped into the wall after %d" % [
		swings, dug, swings / maxf(dug, 0.01), step_in])
	usec.sort()
	lag.sort()
	if not usec.is_empty():
		print("DIG bite on the main thread: median %.2f ms, worst %.2f ms" % [usec[usec.size() / 2] / 1000.0, usec[-1] / 1000.0])
		print("DIG frames till solid to walk into: median %d, worst %d" % [lag[lag.size() / 2], lag[-1]])
	print("DIG stones: %d (%.2f a swing)" % [int(pg.get("stones_dropped")) - stones0,
		(int(pg.get("stones_dropped")) - stones0) / float(maxi(swings, 1))])
	print("DIG meshes in the scene: %d" % _count_meshes(current_scene))
	if checking:
		_check(step_in > 0 and step_in <= 3, "a hole you can step into in 3 swings or fewer (%d)" % step_in)
		_check(swings / maxf(dug, 0.01) <= 3.0, "3 swings a metre of tunnel or fewer (%.1f)" % (swings / maxf(dug, 0.01)))
		_check(dug >= TUNNEL, "and never stuck: %.1f m dug (wanted %.1f)" % [dug, TUNNEL])
		_check(not usec.is_empty() and usec[usec.size() / 2] < 6000, "a bite takes under 6 ms on the main thread")
		print("%d failed" % _fails if _fails else "all passed")
		quit(1 if _fails else 0)
		return
	quit()


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


## Whether the player's capsule fits standing at `feet` (the ground's distance field, sampled).
func _fits(feet: Vector3) -> bool:
	for y in [0.25, 0.7, 1.15, 1.6]:
		for a in 8:
			var off := Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * RADIUS
			if pg.call("blocked", feet + Vector3.UP * y + off):
				return false
		if pg.call("blocked", feet + Vector3.UP * y):
			return false
	return true


## The first bit of rock in the way of standing at `feet`, or INF.
func _snag(feet: Vector3) -> Vector3:
	for y in [0.25, 0.7, 1.15, 1.6]:
		for a in 9:
			var off := Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * RADIUS if a < 8 else Vector3.ZERO
			var p: Vector3 = feet + Vector3.UP * y + off
			if pg.call("blocked", p):
				return p
	return Vector3.INF


func _why(feet: Vector3) -> String:
	var out := []
	for y in [0.25, 0.7, 1.15, 1.6]:
		for a in 9:
			var off := Vector3(cos(a * TAU / 8.0), 0, sin(a * TAU / 8.0)) * RADIUS if a < 8 else Vector3.ZERO
			if pg.call("blocked", feet + Vector3.UP * y + off):
				out.append("y%.2f a%d" % [y, a])
	return ", ".join(out)


func _face_x(feet: Vector3) -> float:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		var hit := _ray(feet + Vector3.UP * 1.0, Vector3(1, 0, 0), 8.0)
		if not hit.is_empty():
			return (hit["position"] as Vector3).x
		await physics_frame
	return 12.0


func _hold_till_ground(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", at) and Time.get_ticks_msec() - t0 < 15000:
		await physics_frame


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _count_meshes(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for k in n.get_children():
		c += _count_meshes(k)
	return c
