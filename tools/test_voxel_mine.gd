extends SceneTree
## Checks the voxel mine level (plans/voxel-spike.md, part 2) in a fresh Hearthvale: level 1 is
## voxel rock with the way in dug out; you stand on its floor; there's ore in the rock; swinging
## at the rock beside you digs into it, and far enough in the hidden cell gives way and opens;
## solid rock only lets you so far; ore your pick can't take rings off; the digging survives a save.
##   godot --headless --path . -s res://tools/test_voxel_mine.gd -- --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var player: CharacterBody3D
var l1: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 30:
		await physics_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	var mine := get_first_node_in_group("mine") as Node3D
	l1 = mine.get("levels")[0]
	_check(l1.has_method("dig"), "level 1 is the voxel level")
	if not l1.has_method("dig"):
		_finish()
		return
	_check(l1.call("panels").is_empty(), "no ore wall panels on it")
	root.get_node("Projects").call("set_done", &"mine_shoring", true)
	var mouth := get_first_node_in_group("mine_mouth") as Node3D
	var spot: Node = mouth.find_children("*", "StaticBody3D", false, false).filter(func(n: Node) -> bool: return n.has_method("prompt"))[0]
	await process_frame
	spot.call("interact")
	await _until(func() -> bool: return mine.get("here") == 0 and not mine.get("_travelling"), 8.0)
	await _until(func() -> bool: return l1.get("_pending_cells").is_empty() and l1.get("_pending_bites").is_empty(), 10.0)
	await _settle(30)
	_check(mine.get("here") == 0, "down on level 1")
	_check(player.global_position.y > -40.6 and player.global_position.y < -39.0,
		"standing on the voxel floor (y %.2f)" % player.global_position.y)

	var e := Vector2i(5, 4)  # the way in (MineLayout level 1)
	var centre := Vector3((e.x + 0.5) * 4.0, 0.0, (e.y + 0.5) * 4.0)
	_check(l1.call("material_at", centre + Vector3.UP * 1.5) == -1, "the way in is dug out")
	_check(l1.call("material_at", centre + Vector3(-4, 1.5, 0)) >= 0, "the hidden tunnel beside it is rock")
	var ores := {}
	for x in range(10, 34):
		for z in range(8, 28):
			for y in [0.5, 1.5, 2.5, 3.5]:
				var k: int = l1.call("material_at", Vector3(x, y, z))
				if k > 0 and k < 8:
					ores[k] = ores.get(k, 0) + 1
	print("ore voxels round the way in (1 m grid): ", ores)
	_check(not ores.is_empty(), "there's ore in the rock")

	# dig west into the hidden tunnel until it gives way
	var swings := 0
	var from := l1.global_transform * (centre + Vector3(0, 1.4, 0))
	var west := Vector3.LEFT
	while not mine.call("is_open", 0, e + Vector2i(-1, 0)) and swings < 80:
		var hit := _ray(from, west, 2.6)
		if hit.is_empty():
			from += west * 0.6
			continue
		swings += 1
		l1.call("dig", _info(hit, from))
		await _settle(2)
		if l1.get("_breaking").size() > 0:
			await _settle(40)
	print("broke through after %d swings" % swings)
	_check(mine.call("is_open", 0, e + Vector2i(-1, 0)), "digging far enough in opens the hidden tunnel")
	_check(swings >= 4 and swings <= 40, "and it takes a fair few swings (%d)" % swings)
	var through := l1.global_transform * (centre + Vector3(-4, 1.5, 0))
	_check(l1.call("material_at", l1.to_local(through)) == -1, "the tunnel's dug out")

	# east is solid rock ('#'): only so far
	from = l1.global_transform * (centre + Vector3(0, 1.4, 0))
	var east := Vector3.RIGHT
	var ok := 0
	var rang := false
	var furthest := 0.0
	for i in 40:
		var hit := _ray(from, east, 2.6)
		if hit.is_empty():
			from += east * 0.6
			continue
		var dug: bool = l1.call("dig", _info(hit, from))
		await _settle(2)
		if not dug:
			rang = true
			break
		ok += 1
		furthest = maxf(furthest, l1.to_local(hit["position"]).x)
	var edge := (e.x + 1) * 4.0
	print("into solid rock: %d bites, to %.2f m past the cell's edge" % [ok, furthest - edge])
	_check(rang, "solid rock rings off in the end")
	_check(furthest - edge < 1.8, "not much past the edge (%.2f m)" % (furthest - edge))

	# saved and loaded: the rock comes back dug
	var saved: Dictionary = l1.call("to_dict")
	var probe := l1.global_transform * Vector3(edge + 0.3, 1.4, centre.z)
	var before: int = l1.call("material_at", l1.to_local(probe))
	l1.call("from_dict", {})
	await _until(func() -> bool: return l1.get("_pending_cells").is_empty(), 10.0)
	await _settle(10)
	var reset: int = l1.call("material_at", l1.to_local(probe))
	l1.call("from_dict", saved)
	await _until(func() -> bool: return l1.get("_pending_cells").is_empty() and l1.get("_pending_bites").is_empty(), 10.0)
	await _settle(10)
	var after: int = l1.call("material_at", l1.to_local(probe))
	_check(saved["bites"].size() > 10, "the bites are saved (%d)" % saved["bites"].size())
	_check(before == -1 and reset >= 0 and after == -1,
		"a dug spot: dug %d, undug with no save %d, dug again after loading %d" % [before, reset, after])
	_check(mine.call("is_open", 0, e + Vector2i(-1, 0)) and l1.call("material_at", l1.to_local(through)) == -1,
		"the opened tunnel is still dug out")
	_finish()


func _info(hit: Dictionary, from: Vector3) -> RefCounted:
	return load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], from)


func _ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame


func _until(cond: Callable, seconds: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < seconds * 1000.0:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("%d failed" % _fails if _fails else "all passed")
	quit(1 if _fails else 0)
