extends SceneTree
## The first hour's snags stay fixed (plans/first-hour.md), in a fresh world on the valley: the
## cave behind the falls has a floor all the way through its mouth, Rowan's fishing lesson is at
## water with something a first spear can take, plain logs grow near the start, coal and iron stand above ground, and the smithy can
## be mended before the town hall.
##   godot --headless --path . -s res://tools/test_first_hour.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

var _fails := 0
var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	var t0 := Time.get_ticks_msec()
	await process_frame
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 90000:
		await physics_frame
	await _frames(20)
	root.get_node("Tutorial").call("start")
	await _frames(20)
	var start := player.global_position
	_wood_and_smithy(start)
	_fishing(start)
	await _cave()
	print("test_first_hour: %s" % ("all passed" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _wood_and_smithy(start: Vector3) -> void:
	var near := 0
	for n: Node in get_nodes_in_group("gatherable"):
		if n.get("item") == &"wood" and _flat(n.global_position, start) < 85.0:
			near += 1
	_check(near >= 6, "plain-log trees within 85 m of the start (%d)" % near)
	for item: StringName in [&"coal", &"iron"]:
		var rocks := get_nodes_in_group("gatherable").filter(func(n: Node) -> bool:
			return n.get("item") == item and not String(n.get_path()).contains("/Caves/") and _flat(n.global_position, start) < 130.0)
		_check(rocks.size() >= 2, "%s above ground within 130 m of the start (%d)" % [item, rocks.size()])
	var village := root.get_node("Village")
	_check(village.call("tier", &"town_hall") == 1 and not village.call("is_capped", &"smithy"),
			"the smithy can be mended before the town hall")
	_check(village.call("is_capped", &"woodcutter"), "...the others still wait for it")


func _fishing(start: Vector3) -> void:
	var elder: Node = get_first_node_in_group("elder")
	if elder == null:
		_check(false, "Rowan is there")
		return
	var at: Vector3 = elder.call("spot_for", &"fish")
	_check(at.is_finite() and _flat(at, start) < 60.0, "the fishing lesson is close by (%.0f m)" % _flat(at, start))
	var takes := false
	for p: Node3D in get_nodes_in_group("fish_pond"):
		if _flat(p.global_position, at) < 12.0:
			for s in p.get("schools"):
				takes = takes or root.get_node("Tools").call("can_work", &"spear", s.tool_tier)
	_check(takes, "...with something in it a first spear can take")


## Down the middle of the mouth and either side of it, a ray every 20 cm finds floor; then in and
## out again on foot.
func _cave() -> void:
	var cave: Dictionary = load("res://scripts/maps.gd").call("read_layout", "")["caves"][0]
	var x0 := float(cave["mouth"]["x"])
	var z := float(cave["mouth"]["z"])
	var level := float(cave["mouth"]["ledge"]["top"])
	player.call("teleport", Vector3(x0 + 2.4, level + 0.3, z), Vector3(x0 - 6.0, level, z))
	await _frames(30)
	var holes := 0
	var space := player.get_world_3d().direct_space_state
	for i in 26:  # (from the ledge to well inside)
		for dz: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
			var from := Vector3(x0 + 2.4 - i * 0.2, level + 1.0, z + dz)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0)
			q.exclude = [player.get_rid()]
			if space.intersect_ray(q).is_empty():
				holes += 1
				print("  no floor at (%.1f, %.1f)" % [from.x, from.z])
	_check(holes == 0, "a floor all through the cave's mouth (%d holes)" % holes)
	var lowest := INF
	var far_in := INF
	for yaw: float in [PI / 2.0, -PI / 2.0]:
		player.rotation.y = yaw  # (in: west; out: east)
		Input.action_press("move_up")
		for i in 90:
			await physics_frame
			lowest = minf(lowest, player.global_position.y)
			far_in = minf(far_in, player.global_position.x)
		Input.action_release("move_up")
	_check(far_in < x0 - 2.0, "walked into the cave (to x %.1f)" % far_in)
	_check(lowest > level - 1.0, "...without falling (lowest %.1f, ledge %.1f)" % [lowest, level])


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1
