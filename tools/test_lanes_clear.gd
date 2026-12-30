extends SceneTree
## Checks the ways in the valley. Every bridge's deck is clear of the banks, and level with the way on
## and off it; nobody's work spot has them working at nothing (they use their yard if they've one).
## And no lane is painted under a house in the old town: every cell of path ground more than a
## step inside a building (or a house of the rows) is one too many. The square's paving runs up to the
## fronts and under the open market hall: those are fine.
##   python tools/run_tests.py lanes_clear
const STEP_IN := 1.6
const PATH := [1, 2, 7, 8]  # (WorldMap.TEX_PATH, TEX_ROAD, TEX_PACKED, TEX_COBBLE)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Worlds").call("play_fresh")
	for i in 120:
		await physics_frame
	var terrain: Node3D = get_first_node_in_group("terrain")
	var village := current_scene.get_node("Village")
	var bad := {}
	var seen := 0
	var holders: Array = village.get_children() + village.get_node("Fixtures").get_children()
	for n in holders:
		if not n is Node3D or n.name == "market_hall":
			continue
		var bodies := (n as Node).find_children("*Body", "StaticBody3D", false, false)
		if bodies.is_empty():
			continue
		var box := AABB()
		var first := true
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			if not String(m.name).contains("KitWall"):
				continue
			var a := ((n as Node3D).global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
			box = a if first else box.merge(a)
			first = false
		if first and String(n.name).begins_with("house_"):  # (a row house: its front in the middle of +z, 8 m deep)
			box = AABB(Vector3(-3.2, 0, -4), Vector3(6.4, 6, 8))
		elif first:
			continue
		seen += 1
		var x := box.position.x + STEP_IN
		while x < box.end.x - STEP_IN:
			var z := box.position.z + STEP_IN
			while z < box.end.z - STEP_IN:
				var t: Vector3 = terrain.get("data").get_texture_id((n as Node3D).to_global(Vector3(x, 0, z)))
				if not is_nan(t.x) and int(t.y if t.z > 0.5 else t.x) in PATH:
					bad[n.name] = int(bad.get(n.name, 0)) + 1
				z += 0.5
			x += 0.5
	print("  %d buildings looked under" % seen)
	print("  %s no lane runs under a building %s" % ["ok  " if bad.is_empty() else "FAIL", bad])
	var ok := bad.is_empty() and seen >= 25
	for b in get_nodes_in_group("footbridge"):
		var from: Vector3 = b.get("from")
		var to: Vector3 = b.get("to")
		var across := (to - from).cross(Vector3.UP).normalized() * float(b.get("width")) * 0.45
		var over := -INF
		for i in 21:
			for side: float in [-1.0, 0.0, 1.0]:
				var p: Vector3 = (b.call("deck_at", i / 20.0) as Vector3) + across * side
				over = maxf(over, float(terrain.get("data").get_height(p)) - p.y)
		var along := (to - from).normalized()
		var step := 0.0
		for end: Array in [[from, -along], [to, along]]:
			for d: float in [1.0, 2.0, 3.0]:
				var p: Vector3 = end[0] + end[1] * d
				step = maxf(step, absf(float(terrain.get("data").get_height(p)) - (end[0] as Vector3).y))
		var fine := over < 0.12 and step < 0.7
		ok = ok and fine
		print("  %s %s: the ground's %.2f m over its deck at most, the way on %.2f m up or down" % ["ok  " if fine else "FAIL", b.name, over, step])
	for v in village.find_children("*", "AnimatableBody3D", true, false):
		if not v.has_method("script_place") or (v.get("building").call("stations") as Array).is_empty():
			continue
		var fine: bool = (v.call("_work_place") as Node).is_in_group("station")
		for i in 40:
			var m: Node = v.call("_pick_spot")
			fine = fine and (m == null or not String(m.name).begins_with("Work"))
		ok = ok and fine
		print("  %s %s works at their yard's things, not a spot with nothing there" % ["ok  " if fine else "FAIL", v.get("building").name])
	print("test_lanes_clear: all passed" if ok else "test_lanes_clear: FAILED")
	quit(0 if ok else 1)
