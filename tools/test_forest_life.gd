extends SceneTree
## Checks life in the Pinewood (plans/pinewood-alive.md, phases 5-7), on the valley: in the wood by
## day snakes, squirrels and birds are about near you and a snake slips away when you step up to
## it; at night the owl's out and the snakes are tucked away; at dusk the fox trots past; out on
## the green none of it.
##   godot --headless --path . -s res://tools/test_forest_life.gd -- --map=valley --save-root=user://test_run/test_forest_life
## (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)

var _fails := 0
var player: CharacterBody3D
var terrain: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain")
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	player.set_physics_process(false)
	var life := root.get_node_or_null("ForestLife")
	_check(life != null, "there's ForestLife")
	if life == null:
		return _finish()
	var dn := root.get_node("DayNight")
	var vd: GDScript = load("res://scripts/villager_day.gd")
	dn.set("frozen", true)
	dn.set("time", vd.call("time_at", 12.0))

	# in the wood by day (design (300, 280): the ridge top, deep in the Pinewood)
	await _stand(Vector3(300, 0, 280) + OFF)
	_check(bool(life.get("in_forest")), "deep in the Pinewood you're in a wood")
	var snakes: Array = life.get("snakes")
	var squirrels: Array = life.get("squirrels")
	var birds: Array = life.get("birds")
	var shown := func(a: Array, key: String) -> int:
		var n := 0
		for x in a:
			var node: Node3D = x[key]
			var where: Vector3 = x["head"] if x.has("head") else node.global_position  # (a snake's root stays put: its head moves)
			if node.visible and where.distance_to(player.global_position) < 30.0:
				n += 1
		return n
	_check(shown.call(snakes, "root") == 2 and shown.call(squirrels, "node") == 3 and shown.call(birds, "node") == 3,
			"by day: snakes, squirrels and birds about you (%d, %d, %d)" % [shown.call(snakes, "root"), shown.call(squirrels, "node"), shown.call(birds, "node")])
	# step up to a snake: it slips away
	var s: Dictionary = snakes[0]
	var head: Vector3 = s["head"]
	player.global_position = head + Vector3(1.5, 0.5, 0)
	await _frames(30)
	var off0 := Vector2(s["head"].x - player.global_position.x, s["head"].z - player.global_position.z).length()
	await _frames(60)
	var off1 := Vector2(s["head"].x - player.global_position.x, s["head"].z - player.global_position.z).length()
	_check(bool(s["flee"]) and off1 > off0, "step up to a snake and it slips away (%.1f -> %.1f m)" % [off0, off1])
	life.set("_knock_in", 0.0)
	await _frames(5)
	_check(int(life.get("knocks")) > 0, "by day a woodpecker drums somewhere in the crowns")
	var owl: Dictionary = life.get("owl")
	_check(not (owl["node"] as Node3D).visible, "...no owl by day")

	# at night: the owl's out, the snakes are tucked away
	dn.set("time", vd.call("time_at", 23.5))
	await _frames(20)
	_check((owl["node"] as Node3D).visible and not (snakes[0]["root"] as Node3D).visible, "at night the owl's out and the snakes are tucked away")

	# at dusk the fox trots past
	dn.set("time", vd.call("time_at", 19.5))
	var fox: Dictionary = life.get("fox")
	var seen := false
	for i in 60 * 10:
		await process_frame
		seen = seen or ((fox["node"] as Node3D).visible and (fox["node"] as Node3D).global_position.distance_to(player.global_position) < 30.0)
	_check(seen, "at dusk a fox trots past")

	# on the green: none of it
	dn.set("time", vd.call("time_at", 12.0))
	await _stand(Vector3(140, 0, 226) + OFF)
	_check(not bool(life.get("in_forest")) and not (snakes[0]["root"] as Node3D).visible and not (squirrels[0]["node"] as Node3D).visible,
			"on the green none of it")
	_finish()


func _stand(at: Vector3) -> void:
	at.y = _h(at) + 1.0
	player.global_position = at
	await _frames(90)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _h(p: Vector3) -> float:
	var h: float = terrain.get("data").call("get_height", p)
	return 0.0 if is_nan(h) else h


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _finish() -> void:
	print("test_forest_life: " + ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails else 0)
