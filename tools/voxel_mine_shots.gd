extends SceneTree
## The voxel mine level (plans/voxel-spike.md, part 2): screenshots of level 1 from fixed spots,
## digging west from the way in until the tunnel gives way (shots mid-dig and after), then frame
## times standing, digging at a player's pace and flat out, and through a break-through.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_mine_shots.gd -- --save-root=user://voxel_mine --out=voxel
##   ... --out=classic --classic-mine     the same spots in the old box-and-panel level
##   ... --probe-hitch     digs four walls (and through into a tunnel), logging where each slow frame's time went
## Saves to docs/images/voxel_spike/mine_<out>/. (No game class names: compiles before the autoloads.)

const EYE := 1.6

var player: CharacterBody3D
var camera: Camera3D
var mine: Node3D
var l1: Node3D
var out := "res://docs/images/voxel_spike/mine_voxel"
var voxel := true


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/voxel_spike/mine_" + a.trim_prefix("--out=")
		elif a == "--classic-mine":
			voxel = false
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	root.get_node("GraphicsSettings").call("apply_preset", &"high")
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	await _wait(2.0)
	player = get_first_node_in_group("player") as CharacterBody3D
	camera = player.get("camera")
	mine = get_first_node_in_group("mine") as Node3D
	l1 = mine.get("levels")[0]
	root.get_node("DayNight").set("frozen", true)
	root.get_node("Projects").call("set_done", &"mine_shoring", true)
	var mouth := get_first_node_in_group("mine_mouth") as Node3D
	var spot: Node = mouth.find_children("*", "StaticBody3D", false, false).filter(func(n: Node) -> bool: return n.has_method("prompt"))[0]
	await process_frame
	spot.call("interact")
	var t0 := Time.get_ticks_msec()
	while (mine.get("here") != 0 or mine.get("_travelling")) and Time.get_ticks_msec() - t0 < 10000:
		await process_frame
	await _wait(3.0)
	player.set_physics_process(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var mem := _memory()
	print("MINE voxel=%s  memory static %.1f MB  video %.1f MB" % [voxel, mem[0], mem[1]])

	var c := Vector3(22.0, 0.0, 18.0)  # the way in's middle (cell 5, 4), level space
	var shots := [
		["way_in_west", c + Vector3(1.6, 0, 0), c + Vector3(-4, 1.4, 0)],
		["way_in_north", c + Vector3(0, 0, 1.4), c + Vector3(0, 1.6, -4)],
		["way_in_east", c + Vector3(-1.4, 0, 0.6), c + Vector3(4, 1.3, -0.5)],
		["roof", c + Vector3(1.2, 0, 1.2), c + Vector3(-1.5, 4.5, -1.5)],
	]
	for s: Array in shots:
		_eye(s[1], s[2])
		await _wait(0.8)
		await _shot(s[0])
	if "--probe-break" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var hidden: Array = []
		for cell: Vector2i in load("res://scripts/mine_layout.gd").cells(0):
			if l1.call("_diggable_cell", cell) and not mine.call("is_open", 0, cell):
				hidden.append(cell)
		var terrain: Node3D = l1.get("terrain")
		for i in 4:
			var cell: Vector2i = hidden[i]
			var collide := i % 2 == 0
			terrain.set("generate_collisions", collide)
			_eye(Vector3((cell.x + 0.5) * 4.0 + 6.0, 0, (cell.y + 0.5) * 4.0), Vector3((cell.x + 0.5) * 4.0, 1.4, (cell.y + 0.5) * 4.0))
			await _wait(1.5)
			var at: Vector3 = l1.global_transform * Vector3((cell.x + 1) * 4.0, 1.4, (cell.y + 0.5) * 4.0)
			l1.call("_break_through", cell, at, Vector3.RIGHT)
			var worst := 0.0
			var times := []
			var last := Time.get_ticks_usec()
			for f in 120:
				await process_frame
				var now := Time.get_ticks_usec()
				times.append(snappedf((now - last) / 1000.0, 0.1))
				worst = maxf(worst, (now - last) / 1000.0)
				last = now
			var idx := []
			for f in times.size():
				if times[f] > 15.0:
					idx.append("%d:%.0f" % [f, times[f]])
			times = idx
			print("BREAK %s collisions=%s worst %.1f ms, frames over 15 ms (frame:ms): %s" % [cell, collide, worst, times])
		quit()
		return
	if "--probe-hitch" in OS.get_cmdline_user_args():
		await _probe_hitch(c)
		quit()
		return
	if not voxel:
		await _perf("standing", 4000, 0, c + Vector3(1.6, 0, 0), c + Vector3(-4, 1.4, 0))
		print("mine shots done")
		quit()
		return

	# dig west from the way in until it gives way, the camera on the crosshair
	_eye(c + Vector3(0.6, 0, 0), c + Vector3(-4, 1.3, 0.0))
	await _wait(0.5)
	var swings := 0
	var pos := c + Vector3(0.6, 0, 0)
	var t_usec: Array[int] = []
	while not mine.call("is_open", 0, Vector2i(4, 4)) and swings < 60:
		_eye(pos, pos + Vector3(-4, 1.3 - 0.25 * sin(swings * 1.7), 0.5 * cos(swings * 1.3)))
		await process_frame
		var hit := _aim()
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(camera.global_position) > 2.6:
			pos += Vector3(-0.5, 0, 0)
			continue
		swings += 1
		l1.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], camera.global_position))
		t_usec.append(l1.get("last_dig_usec"))
		if swings == 3:
			await _wait(0.12)
			await _shot("dig_flying")  # bits in the air, dust
		await _wait(0.55)
		if swings == 4:
			await _shot("dig_crater")
	print("MINE broke through after %d swings; dig usec %s" % [swings, t_usec])
	await _wait(1.0)
	await _shot("broke_through")
	_eye(c + Vector3(0.4, 0, 0), c + Vector3(-6, 1.2, 0))
	await _wait(1.0)
	await _shot("new_tunnel")
	# a close look at a dug face: fresh rock, any vein
	_eye(pos + Vector3(0.6, 0, 0.8), pos + Vector3(-1.2, 1.1, -0.6))
	await _wait(0.5)
	await _shot("dug_face")
	# frame times
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _perf("standing", 4000, 0, c + Vector3(1.6, 0, 0), c + Vector3(-4, 1.4, 0))
	await _perf("dig_pace", 6000, 650, c + Vector3(0.5, 0, 0.6), c + Vector3(0.4, 1.3, -4))
	await _perf("dig_fast", 4000, 300, c + Vector3(0.5, 0, -0.4), c + Vector3(4, 1.3, -0.4))
	# a break-through: dig south (5, 5) flat out and time the frames round it
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var south := c + Vector3(0, 0, 0.8)
	var worst := 0.0
	var frames: Array[float] = []
	var last := Time.get_ticks_usec()
	var guard := 0
	while not mine.call("is_open", 0, Vector2i(5, 5)) and guard < 60:
		_eye(south, south + Vector3(0.3 * sin(guard), 1.2, 4))
		await process_frame
		var hit := _aim()
		if hit.is_empty() or (hit["position"] as Vector3).distance_to(camera.global_position) > 2.6:
			south += Vector3(0, 0, 0.5)
			continue
		guard += 1
		l1.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], camera.global_position))
		last = Time.get_ticks_usec()  # (from the dig: a miss's step forward isn't the dig's frame)
		for i in 8:
			await process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			if (now - last) > 30000:
				var vp := root.get_viewport_rid()
				print("SLOW frame %.1f ms (swing %d, frame %d, impact %.1f, breaking %d) render cpu %.1f gpu %.1f, physics %.1f, objects %d, compiles %d" % [
					(now - last) / 1000.0, guard, i, l1.get("last_impact"), l1.get("_breaking").size(),
					RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
					RenderingServer.viewport_get_measured_render_time_gpu(vp), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
					Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
					Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)])
			last = now
	for i in 60:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
	frames.sort()
	print("PERF breakthrough  frames %d  p50 %.2f ms  p99 %.2f ms  max %.2f ms  (%d swings)" % [frames.size(),
		frames[frames.size() / 2], frames[int(frames.size() * 0.99)], frames[-1], guard])
	mem = _memory()
	print("MINE after digging: memory static %.1f MB  video %.1f MB  bites %d" % [mem[0], mem[1], l1.get("_bites").size()])
	print("mine shots done")
	quit()


## Where a slow frame's time goes: digs south from the way in through a break-through, then flat
## out at a wall, logging every frame over 25 ms with the main thread's process and physics time,
## the renderer's CPU and GPU time, pipeline (shader) compiles, and the voxel terrain's stats.
func _probe_hitch(c: Vector3) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var terrain: Node3D = l1.get("terrain")
	print("voxel stats keys: ", (terrain.call("get_statistics") as Dictionary).keys())
	var compiles := func() -> float:
		return Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH) \
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) \
			+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS)
	var plans := [[c + Vector3(0, 0, 0.8), Vector3(0, 0, 1), 18], [c + Vector3(0.5, 0, -0.4), Vector3(1, 0, -0.1), 18],
		[c + Vector3(-0.5, 0, -0.4), Vector3(-1, 0, -0.3), 18], [c + Vector3(0.2, 0, -0.6), Vector3(0.2, 0, -1), 18]]
	var slow := 0
	var frames := 0
	var sums := [0.0, 0.0, 0.0, 0.0, 0.0]
	for plan: Array in plans:
		var at: Vector3 = plan[0]
		var dir: Vector3 = plan[1]
		var swings := 0
		var guard := 0
		while (swings < plan[2] or (plan == plans[0] and not mine.call("is_open", 0, Vector2i(5, 5)))) and guard < 80:
			guard += 1
			_eye(at, at + dir * 4 + Vector3(0.4 * sin(swings * 1.3), 1.2 + 0.3 * cos(swings * 1.7), 0))
			await process_frame
			var hit := _aim()
			if hit.is_empty() or (hit["position"] as Vector3).distance_to(camera.global_position) > 2.6:
				at += dir * 0.5
				continue
			swings += 1
			var c0: float = compiles.call()
			l1.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], camera.global_position))
			var last := Time.get_ticks_usec()
			for f in 6:
				await process_frame
				var now := Time.get_ticks_usec()
				var dt := (now - last) / 1000.0
				last = now
				frames += 1
				var proc := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				var phys := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
				var rcpu := RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
				var rgpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
				for i in 5:
					sums[i] += [dt, proc, phys, rcpu, rgpu][i]
				var c1: float = compiles.call()
				if dt > 25.0:
					slow += 1
					var st: Dictionary = terrain.call("get_statistics")
					print("SLOW %.1f ms  swing %d frame %d | nodes %d | process %.1f physics %.1f | render cpu %.1f gpu %.1f | compiles +%d | objects %d | voxel %s" % [
						dt, swings, f, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
						Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
						RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
						RenderingServer.viewport_get_measured_render_time_gpu(vp), int(c1 - c0),
						Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), st])
				c0 = c1
	print("HITCH %d slow frames of %d; means: frame %.1f process %.1f physics %.1f render cpu %.1f gpu %.1f ms" % [slow, frames,
		sums[0] / frames, sums[1] / frames, sums[2] / frames, sums[3] / frames, sums[4] / frames])


## Frame times over `ms` at a spot; a swing's dig every `every` ms (0: none).
func _perf(label: String, ms: int, every: int, at: Vector3, look: Vector3) -> void:
	_eye(at, look)
	await _wait(1.5)
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := Time.get_ticks_msec() + ms
	var next := 0
	var n := 0
	while Time.get_ticks_msec() < end:
		if every > 0 and Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + every
			_eye(at, look + Vector3(sin(n * 1.3) * 0.6, cos(n * 1.7) * 0.4, 0))
			var hit := _aim()
			if not hit.is_empty() and (hit["position"] as Vector3).distance_to(camera.global_position) < 2.8:
				l1.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], camera.global_position))
				n += 1
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var mean := 0.0
	for t in times:
		mean += t
	mean /= times.size()
	print("PERF %-10s %5.0f fps  mean %5.2f ms  p99 %5.2f ms  max %5.2f ms  (%d digs)" % [label, 1000.0 / mean, mean,
		times[int(times.size() * 0.99)], times[-1], n])


func _aim() -> Dictionary:
	var from := camera.global_position
	if "--no-collision" in OS.get_cmdline_user_args() and voxel:  # (probe: aim by the voxels themselves)
		var terrain: Node3D = l1.get("terrain")
		terrain.set("generate_collisions", false)
		var r: Object = terrain.call("get_voxel_tool").call("raycast", from, -camera.global_basis.z, 4.0)
		if r == null:
			return {}
		var wp: Vector3 = terrain.global_transform * (Vector3(r.get("position")) + Vector3.ONE * 0.5)
		return {"position": wp, "normal": camera.global_basis.z, "collider": terrain}
	var q := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 4.0, 1)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


func _memory() -> Array[float]:
	return [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


## Stands the player at `at` (level space, on the floor) looking at `look` (level space).
func _eye(at: Vector3, look: Vector3) -> void:
	var w_at: Vector3 = l1.global_transform * at
	var w_look: Vector3 = l1.global_transform * look
	player.global_position = w_at
	player.reset_physics_interpolation()
	var eye := w_at + Vector3.UP * EYE
	var d := w_look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")


func _shot(name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
