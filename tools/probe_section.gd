extends SceneTree
## A cross-section of the ground: in a fresh world on the map, rays straight down along a line,
## printing what each hits (the heightmap, the voxels, something else) and how high, next to the
## heightmap's own height there. For finding cracks where two kinds of ground meet.
##   godot --headless --path . -s res://tools/probe_section.gd -- --map=valley --save-root=user://tmp --from=-46,90 --to=14,90 [--step=0.5]
## (World coordinates. No game class names: an -s script compiles before the autoloads exist.)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var from := Vector2.ZERO
	var to := Vector2(10, 0)
	var step := 0.5
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			var p := a.trim_prefix("--from=").split(",")
			from = Vector2(float(p[0]), float(p[1]))
		elif a.begins_with("--to="):
			var p := a.trim_prefix("--to=").split(",")
			to = Vector2(float(p[0]), float(p[1]))
		elif a.begins_with("--step="):
			step = float(a.trim_prefix("--step="))
	var t0 := Time.get_ticks_msec()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	var player := get_first_node_in_group("player") as Node3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	player.set_physics_process(false)
	var mid := (from + to) * 0.5
	player.global_position = Vector3(mid.x, 30, mid.y)  # (the voxels mesh and collide near the player)
	for i in 240:
		await physics_frame
	var terrain := get_first_node_in_group("terrain")
	var space := player.get_world_3d().direct_space_state
	var n := int(from.distance_to(to) / step)
	for i in n + 1:
		var p := from.lerp(to, float(i) / maxf(n, 1))
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80, p.y), Vector3(p.x, -60, p.y))
		q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		var hm: float = terrain.get("data").call("get_height", Vector3(p.x, 0, p.y))
		var what := "-"
		var y := NAN
		if hit:
			y = hit.position.y
			var c: Object = hit.collider
			what = c.get_class() if c else "?"
			if c is Node:
				what = "%s %s" % [c.get_class(), (c as Node).name]
		print("SEC %7.2f %7.2f  hit %7.2f  map %7.2f  %s" % [p.x, p.y, y, hm, what])
	quit()
