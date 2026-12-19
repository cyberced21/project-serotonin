extends SceneTree
## What a map's physics frame costs, and how much of it each of main's big parts carries: loads a
## fresh world, stands the player still, times the physics frame for a few seconds, then again with
## each part switched off in turn (put back after). Headless is fine:
##   godot --headless --path . -s res://tools/probe_physics_cost.gd -- --map=valley --save-root=user://tmp
## (No game class names: an -s script compiles before the autoloads exist.)

const PARTS := ["Layout/Water", "Life", "QuarryBasin", "Creek", "Village", "Places", "Pinewood",
	"Scenery", "GrassField", "PathLamps", "CartLine", "DogHome", "Goldmeadow", "Quarry", "Ruins", "Player"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	var player := get_first_node_in_group("player") as Node
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _wait(3.0)
	var main := current_scene
	if "--villagers" in OS.get_cmdline_user_args():
		for i in 3:
			var counts := {}
			for v in main.find_children("*", "AnimatableBody3D", true, false).filter(func(x: Node) -> bool: return x.get("_route") != null):
				var st := String(str(v.get("state")))
				counts[st] = counts.get(st, 0) + 1
				var t: Node3D = v.get("_target")
				var r: PackedVector3Array = v.get("_route")
				print("VIL %-14s state %s target %s %.0f m away, route %d pts, at %s" % [v.name, st,
					t.get_path() if t else "-", t.global_position.distance_to(v.global_position) if t else -1.0, r.size(), v.global_position.snappedf(1.0)])
			print("VIL states ", counts)
			await _wait(4.0)
		quit()
		return
	var parts: Array = PARTS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--under="):  # (each child of that node instead)
			var under := main.get_node(a.trim_prefix("--under="))
			parts = under.get_children().map(func(c: Node) -> String: return String(main.get_path_to(c)))
	var base := await _measure()
	print("PHYS all on: %.2f ms a physics frame, %.2f ms process" % [base.x, base.y])
	for path in parts:
		var n := main.get_node_or_null(path)
		if n == null:
			continue
		var before := await _measure()
		var was := n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await _wait(0.5)
		var m := await _measure()
		n.process_mode = was
		await _wait(0.5)
		var after := await _measure()
		var b := (before + after) * 0.5  # (the baseline either side: the frame's cost drifts as the day goes on)
		print("PHYS without %-14s %.2f ms (%+.2f), process %.2f ms (%+.2f)   [on: %.2f / %.2f]" % [path, m.x, m.x - b.x, m.y, m.y - b.y, before.x, after.x])
	var bodies := 0
	var areas := 0
	for c in main.find_children("*", "CollisionObject3D", true, false):
		if c is Area3D:
			areas += 1
		else:
			bodies += 1
	print("PHYS %d bodies, %d areas, %d nodes" % [bodies, areas, main.get_child_count(true)])
	print("PHYS active objects %d, collision pairs %d, islands %d" % [
		Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	quit()


## The average physics-frame and process-frame times over 3 s, ms.
func _measure() -> Vector2:
	var phys := 0.0
	var proc := 0.0
	var n := 0
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		await physics_frame
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		n += 1
	return Vector2(phys / n, proc / n)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
