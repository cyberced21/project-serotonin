extends SceneTree
## Checks the gathering skill prototype (plans/fundamentals.md) in the playground's yard: every
## weak-spot style puts a spot on its trees and rocks, on the side you came from; a hit on the
## spot takes more than a plain hit (on a rock, at least its extra pieces) and moves it on (a crack runs a step); a fault counts anywhere
## along its seam. Then the rhythm, with the real swing: holding the button swings plain, taps on
## the ready moment build a run (1, 2, 3...) that cuts deeper, and mashing never does.
##   godot --headless --path . -s res://tools/test_gather_skill.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const SCENE := "res://scenes/playground/playground.tscn"

var _fails := 0
var player: CharacterBody3D
var pg: Node3D
var gs: GDScript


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
	gs = load("res://scripts/gather_skill/gather_skill.gd")
	_check(gs.get("on"), "the playground turns the gathering skill on")

	var yard := {}
	for c in (pg.get("course") as Node3D).get_children():
		if c.has_method("hit") and c.get("spot_style") != &"":
			if not yard.has(c.get("spot_style")):
				yard[c.get("spot_style")] = []
			yard[c.get("spot_style")].append(c)
	_check(yard.size() == 4, "a column per style (%s)" % [yard.keys()])
	await _hold_till_ground(Vector3(-24.0, 0.2, -22.0))
	await _settle(20)

	# the spots: there, on the node, facing the way the player started
	for style: StringName in yard:
		var shown := 0
		for n: Node3D in yard[style]:
			var spot: Node3D = n.get("_spot")
			if spot and spot.visible and _flat(spot.get("point") - n.global_position).length() < 1.6:
				shown += 1
		_check(shown == 4, "%s: a spot on each of its 2 trees and 2 rocks (%d)" % [style, shown])

	# a hit on the spot vs a plain hit; the spot moves on
	for style: StringName in yard:
		for pair in [[0, 1, "tree"], [2, 3, "rock"]]:
			var on_node: Node3D = yard[style][pair[0]]
			var off_node: Node3D = yard[style][pair[1]]
			var spot: Node3D = on_node.get("_spot")
			var p: Vector3 = spot.get("point")
			var n: Vector3 = spot.get("normal")
			var before: int = on_node.get("hits_left")
			on_node.call("hit", _info(on_node, p, n))
			var took: int = before - int(on_node.get("hits_left"))
			var off_spot: Node3D = off_node.get("_spot")
			var far := -_flat(off_spot.get("normal")).normalized()
			var hit := _surface(off_node, off_node.global_position + Vector3.UP * 0.8, far)
			var plain := -1
			if not hit.is_empty():
				var b2: int = off_node.get("hits_left")
				off_node.call("hit", _info(off_node, hit["position"], hit["normal"]))
				plain = b2 - int(off_node.get("hits_left"))
			# (a rock's plain hit can bring loose pieces down with it: there the spot's bite is the test)
			var more := took > plain if pair[2] == "tree" else took >= 1 + int(gs.get("SPOT_EXTRA"))
			_check(more and plain >= 1, "%s %s: the spot takes %d, a plain hit %d" % [style, pair[2], took, plain])
			await _settle(4)
			var moved: float = (spot.get("point") as Vector3).distance_to(p)
			_check(int(spot.get("hits")) == 1 and spot.visible and moved > 0.05,
				"%s %s: and moves on (%.2f m)" % [style, pair[2], moved])

	# the fault counts along its seam; the X only at its middle
	var fault: Node3D = yard[&"fault"][0].get("_spot")
	var x: Node3D = yard[&"x"][0].get("_spot")
	var along: Vector3 = fault.get("along")
	_check(fault.call("judge", _info(yard[&"fault"][0], fault.get("point") + along * 0.25, fault.get("normal"))),
		"a fault counts near its end")
	_check(not x.call("judge", _info(yard[&"x"][0], x.get("point") + (x.get("along") as Vector3) * 0.3, x.get("normal"))),
		"an X doesn't 0.3 m off its middle")

	# the rhythm, with the real swing (fresh trees: the second in each column)
	_check(is_equal_approx(gs.call("beat_scale", 0), 1.0) and is_equal_approx(gs.call("beat_scale", 3), 2.5),
		"a run of 3 counts 2.5 times a plain hit")
	var held := await _hold(yard[&"x"][1], 3)
	_check(held == [0, 0, 0], "holding the button swings plain (%s)" % [held])
	var tapped := await _tap_in_time(yard[&"fault"][1], 4)
	_check(tapped == [0, 1, 2, 3], "taps on the ready moment build a run (%s)" % [tapped])
	var mashed := await _mash(yard[&"glint"][1], 3.5)  # (2 s gave two swings, just enough: one came late under load)
	_check(mashed.size() >= 2 and mashed.max() == 0, "mashing never does (%s)" % [mashed])
	_finish()


## Holds gather on `tree` for `swings` hits; the beat of each.
func _hold(tree: Node3D, swings: int) -> Array:
	await _stand_before(tree)
	var beats := []
	tree.set("last_beat", -1)
	Input.action_press("gather")
	var t0 := Time.get_ticks_msec()
	while beats.size() < swings and Time.get_ticks_msec() - t0 < 8000:
		await physics_frame
		if int(tree.get("last_beat")) >= 0:
			beats.append(tree.get("last_beat"))
			tree.set("last_beat", -1)
	Input.action_release("gather")
	await _settle(40)
	if beats.is_empty():
		print("swings: no hits; you at %s (stood at %s), aimed at %s, the tree %s at %s, swinging %s" % [player.global_position, _stand, player.get("_target"), tree.name, tree.global_position, player.get("_swinging")])
	return beats


## Taps gather once, then again just before each ready moment; the beat of each hit.
func _tap_in_time(tree: Node3D, taps: int) -> Array:
	await _stand_before(tree)
	var beats := []
	for k in taps:
		if k > 0:
			var tw := Time.get_ticks_msec()
			while Time.get_ticks_msec() - tw < 3000:
				var ready: float = player.get("_ready_at")
				if ready != INF and ready - float(player.get("_clock")) <= 0.06:
					break
				await physics_frame
		tree.set("last_beat", -1)  # (a tree's hits_left goes by its notch: not every cut shows)
		Input.action_press("gather")
		await physics_frame
		Input.action_release("gather")
		var t0 := Time.get_ticks_msec()
		while int(tree.get("last_beat")) < 0 and Time.get_ticks_msec() - t0 < 3000:
			await physics_frame
		beats.append(tree.get("last_beat"))
	await _settle(40)
	return beats


## Mashes gather (every other frame) for `seconds`; the beat of each hit.
func _mash(tree: Node3D, seconds: float) -> Array:
	await _stand_before(tree)
	var beats := []
	tree.set("last_beat", -1)
	var frames := int(seconds * Engine.physics_ticks_per_second)
	for f in frames:
		if f % 2 == 0:
			Input.action_press("gather")
		else:
			Input.action_release("gather")
		await physics_frame
		if int(tree.get("last_beat")) >= 0:
			beats.append(tree.get("last_beat"))
			tree.set("last_beat", -1)
	Input.action_release("gather")
	await _settle(40)
	if beats.is_empty():
		print("swings: no hits; you at %s (stood at %s), aimed at %s, the tree %s at %s, swinging %s" % [player.global_position, _stand, player.get("_target"), tree.name, tree.global_position, player.get("_swinging")])
	return beats


## Stands 1.4 m south of `tree`, looking at its trunk, and waits to land.
func _stand_before(tree: Node3D) -> void:
	var c := tree.global_position
	var at := c + Vector3(0.0, 0.0, 1.4)
	await _hold_till_ground(at + Vector3.UP * 0.2)
	player.call("teleport", at + Vector3.UP * 0.2, c + Vector3.UP * 1.0)
	await _settle(30)
	_stand = player.global_position


func _info(node: Node3D, p: Vector3, n: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(p, n, node, p + n * 1.4 + Vector3.UP * 0.4)


## Where a ray in from `dir` (outside) towards `axis` meets `node`.
func _surface(node: CollisionObject3D, axis: Vector3, dir: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(axis + dir * 4.0, axis, node.collision_layer)
	var skip: Array[RID] = [player.get_rid()]
	for i in 4:
		q.exclude = skip
		var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty() or hit["collider"] == node:
			return hit
		skip.append(hit["rid"])
	return {}


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _hold_till_ground(at: Vector3) -> void:
	var t0 := Time.get_ticks_msec()
	while not pg.call("ground_ready", at) and Time.get_ticks_msec() - t0 < 15000:
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame
	for i in 10:  # (held a little past "ready": under load the ground can come a beat later)
		player.global_position = at
		player.velocity = Vector3.ZERO
		await physics_frame


## Where you last stood before a tree (for the note when swings hit nothing).
var _stand := Vector3.INF


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
