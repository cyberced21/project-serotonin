extends SceneTree
## The mining half's canyon (plans/voxel-world.md, "The two halves"): screenshots of the ramp, the
## rim's seam with Terrain3D, the floor, the mesas and the cave from fixed spots; frame times and
## memory with it and without it (--no-basin: the same spots as Terrain3D), from the village, at the
## ramp's top, on the floor, on a mesa, and digging; and an optional soak (--soak=SECONDS) running
## round the canyon's floor, to see whether frame times hold at 60 fps and the GPU holds up.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/basin_shots.gd -- --save-root=user://basin_shots --out=after
##   ... --out=before --no-basin
## Saves to docs/images/quarry_basin/<out>/. --no-perf: just the shots. --no-shots: just the numbers.
## (No game class names: an -s script compiles before the autoloads exist.)

const EYE := 1.6

var player: CharacterBody3D
var terrain: Terrain3D
var basin: Node3D
var out := "res://docs/images/quarry_basin/after"
var perf := true
var shots := true
var soak := 0.0
var only: PackedStringArray = []  # (--only=a,b: just those shots)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/quarry_basin/" + a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a == "--no-perf":
			perf = false
		elif a == "--no-shots":
			shots = false
		elif a.begins_with("--soak="):
			soak = float(a.trim_prefix("--soak="))
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	var t_load := Time.get_ticks_msec()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain") as Terrain3D
	basin = current_scene.get_node_or_null("QuarryBasin") as Node3D
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.45)
	if basin:  # all of the basin generated (full load): wait for the engine's queue to empty
		var t0 := Time.get_ticks_msec()
		await _wait(1.0)
		while _voxel_tasks() > 0 and Time.get_ticks_msec() - t0 < 60000:
			await process_frame
		print("BASIN generated and meshed %d ms after the world started loading; engine %s" % [Time.get_ticks_msec() - t_load, _engine_stats()])
	await _wait(2.0)
	var mem := _memory()
	if basin and "--x-hidevox" in OS.get_cmdline_user_args():
		basin.get("terrain").visible = false
	print("BASIN memory static %.1f MB  video %.1f MB" % [mem[0], mem[1]])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))

	if shots:
		# [name, where you stand (y 0: on the ground), where you look]
		for s: Array in [
			["from_village", Vector3(96, 0, 108), Vector3(-140, 10, 150)],
			["overview", Vector3(-10, 120, 210), Vector3(-150, -10, 170)],
			["ramp_top", Vector3(-60.0, 0, 64.0), Vector3(-74.5, 12, 120)],
			["ramp_mid", Vector3(-74.5, 0, 180.0), Vector3(-150, 5, 200)],
			["ramp_bottom", Vector3(-100.0, 0, 350.0), Vector3(-74.5, 0, 290)],
			["rim_east_seam", Vector3(-58.0, 0, 128.0), Vector3(-67.0, 0, 130.0)],
			["rim_frostpeak", Vector3(-150.0, 0, -40.0), Vector3(-150.0, -5, 20.0)],
			["canyon_floor", Vector3(-110.0, 0, 260.0), Vector3(-150.0, 15, 175.0)],
			["mesa_top", Vector3(-150.0, 0, 175.0), Vector3(-110.0, -15, 300.0)],
			["mesa_north", Vector3(-150.0, 0, -110.0), Vector3(-150.0, 15, -190.0)],
			["cave_mouth", Vector3(-99.0, 0, 181.0), Vector3(-112.0, -13.8, 176.5)],
		]:
			if not only.is_empty() and not s[0] in only:
				continue
			var look: Vector3 = s[2]
			if s[0] in ["rim_east_seam", "ramp_bottom", "cave_mouth"]:
				look.y += _h(look) + 1.0
			_eye(s[1], look)
			await _wait(2.5)
			await _shot(s[0])
		# a few bites out of the quarry floor, then a close look
		var at := Vector3(-110.0, 0.0, 250.0)
		at.y = _h(at)
		var eye := _eye(at + Vector3(2.5, 0, 2.5), at)
		await _wait(2.0)
		for i in 10:
			var aim := at + Vector3(randf_range(-0.6, 0.6), 0.1, randf_range(-0.6, 0.6))
			var hit := _ray(eye, aim)
			if not hit.is_empty() and basin:
				basin.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], eye))
			await _wait(0.35)
		await _wait(1.0)
		await _shot("dug")

	if perf:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if "--prof" in OS.get_cmdline_user_args():  # (the spots too: each slow frame's scripts and stages)
			_prof_take(root)
			_connect_stamps()
		for p: Array in [["village", Vector3(96, 0, 108), Vector3(-140, 10, 150)],
				["ramp_top", Vector3(-60.0, 0, 64.0), Vector3(-74.5, 12, 120)],
				["floor", Vector3(-110.0, 0, 260.0), Vector3(-150.0, 15, 175.0)],
				["mesa_top", Vector3(-150.0, 0, 175.0), Vector3(-110.0, -15, 300.0)]]:
			_eye(p[1], p[2])
			# (a teleport: the voxel engine re-meshes round the new spot first; then the steady cost)
			var t0 := Time.get_ticks_msec()
			await _wait(0.5)
			while _voxel_tasks() > 0 and Time.get_ticks_msec() - t0 < 30000:
				await process_frame
			print("  SETTLE %s: voxel work done %d ms after the jump" % [p[0], Time.get_ticks_msec() - t0])
			await _wait(1.0)
			await _frames(p[0], 4000, false)
		var at := Vector3(-112.0, 0.0, 255.0)
		at.y = _h(at)
		_eye(at + Vector3(2.5, 0, 2.5), at)
		var t1 := Time.get_ticks_msec()
		await _wait(0.5)
		while _voxel_tasks() > 0 and Time.get_ticks_msec() - t1 < 30000:
			await process_frame  # (the jump's re-meshing first: then only the digs' own cost)
		await _wait(1.0)
		await _frames("digging", 4000, true, at)
		mem = _memory()
		print("BASIN memory after: static %.1f MB  video %.1f MB" % [mem[0], mem[1]])

	if soak > 0.0:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		# round the canyon's floor at a run (8 m/s), at eye height, looking ahead: up over mesas'
		# sides, the voxels re-meshing as you go; frame times as a player moving through would see them
		var t := 0.0
		# start on the path, the jump's re-meshing done: then a run's own cost
		var p0 := Vector3(-150.0 + 55.0, 0.0, 130.0)
		_eye(Vector3(p0.x, _h(p0) + 0.05, p0.z), Vector3(-150.0 + 55.0, _h(p0) + EYE, 170.0))
		var t1 := Time.get_ticks_msec()
		await _wait(0.5)
		while _voxel_tasks() > 0 and Time.get_ticks_msec() - t1 < 30000:
			await process_frame
		await _wait(1.0)
		_connect_stamps()
		var last_node := Node.new()  # (stamps after every node's _physics_process: the rest is Jolt's step)
		var gd := GDScript.new()
		gd.source_code = "extends Node\nvar tool_tree\nfunc _physics_process(_d):\n\ttool_tree._stamp(\"jolt\")\n"
		gd.reload()
		last_node.set_script(gd)
		last_node.set("tool_tree", self)
		last_node.process_physics_priority = 1000000
		root.add_child(last_node)
		for arg in OS.get_cmdline_user_args():  # --x-off=Class,Name: those nodes switched off (to find a cost)
			if arg.begins_with("--x-off="):
				var off := 0
				var kinds := {}
				for n in root.find_children("*", "", true, false):
					for want in arg.get_slice("=", 1).split(","):
						if n.get_class() == want or n.name == want:
							n.process_mode = Node.PROCESS_MODE_DISABLED
							off += 1
				print("x-off: %d nodes switched off" % off)
		var cls := {}
		for n in root.find_children("*", "", true, false):
			if n.is_physics_processing_internal() or n.is_physics_processing():
				cls[n.get_class()] = cls.get(n.get_class(), 0) + 1
		print("physics-processing nodes by class: ", cls)
		var prof := "--prof" in OS.get_cmdline_user_args()
		if prof:
			if _prof.is_empty():
				_prof_take(root)
			physics_frame.connect(_pprof_step)
		var end := Time.get_ticks_msec() + int(soak * 1000.0)
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		var hitches := 0
		while Time.get_ticks_msec() < end:
			var p := Vector3(-150.0 + cos(t) * 55.0, 0.0, 130.0 + sin(t) * 260.0)
			var ahead := Vector3(-150.0 + cos(t + 0.15) * 55.0, 0.0, 130.0 + sin(t + 0.15) * 260.0)
			_eye(Vector3(p.x, _h(p) + 0.05, p.z), Vector3(ahead.x, _h(ahead) + EYE, ahead.z))
			await process_frame
			var frame_top := ""
			if prof:
				frame_top = _prof_run((Time.get_ticks_usec() - last) / 1000000.0)
			var now := Time.get_ticks_usec()
			var dt := (now - last) / 1000000.0
			last = now
			times.append(dt * 1000.0)
			hitches += 1 if dt > 0.05 else 0
			if dt > 0.05 and hitches % 4 == 1:  # (where a long frame went: scripts, physics, the renderer's CPU side)
				print("  SOAK HITCH %.0f ms: process %.1f  physics %.1f  render cpu %.1f  gpu %.1f ms, voxel tasks %s" % [dt * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), _engine_stats().get("tasks", {})])
				print("    stages: ", _stages(now - int(dt * 1000000.0)))
				print("    nav %.1f ms, jolt active %d pairs %d islands %d" % [Performance.get_monitor(Performance.TIME_NAVIGATION_PROCESS) * 1000.0, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
				if prof:
					print("    scripts this frame: ", frame_top)
			t += _soak_speed * minf(dt, 0.1) / 170.0  # (≈ 8 m/s round an ellipse ~170 m across on average)
		times.sort()
		var mean := 0.0
		for x in times:
			mean += x
		mean /= times.size()
		var over := [0, 0]
		for x in times:
			over[0] += 1 if x > 17.5 else 0
			over[1] += 1 if x > 33.4 else 0
		if prof:
			_prof_report(times.size())
		print("SOAK %.0f s at a run, %d frames, no device loss: mean %.2f ms  p50 %.2f  p99 %.2f  max %.2f ms; over 17.5 ms %d (%.1f%%), over 33 ms %d, over 50 ms %d" % [
			soak, times.size(), mean, times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], over[0], 100.0 * over[0] / times.size(), over[1], hitches])
	print("BASIN done")
	quit()


func _voxel_tasks() -> int:
	var tasks: Dictionary = _engine_stats().get("tasks", {})
	var n := 0
	for k in tasks:
		n += int(tasks[k])
	return n


func _engine_stats() -> Dictionary:
	return Engine.get_singleton("VoxelEngine").call("get_stats") if Engine.has_singleton("VoxelEngine") else {}


func _frames(label: String, ms: int, digging: bool, at := Vector3.ZERO) -> void:
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := Time.get_ticks_msec() + ms
	var next_dig := 0
	var i := 0
	var eye := player.global_position + Vector3.UP * EYE
	while Time.get_ticks_msec() < end:
		if digging and basin and Time.get_ticks_msec() >= next_dig:
			next_dig = Time.get_ticks_msec() + 650  # (a player's swing)
			var aim := at + Vector3(0.4 * ((i % 5) - 2), -0.1 * (i / 5), 0.4 * (((i / 5) % 5) - 2))
			i += 1
			var hit := _ray(eye, aim)
			if not hit.is_empty():
				basin.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], eye))
		await process_frame
		var top := _prof_run((Time.get_ticks_usec() - last) / 1000000.0) if not _prof.is_empty() else ""
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		if top != "" and times[-1] > 17.5:
			print("  SLOW %s %.0f ms: scripts %s; stages %s" % [label, times[-1], top, _stages(now - int(times[-1] * 1000.0))])
		if times[-1] > 50.0:  # (a hitch: when, and what the voxel engine and the renderer were doing)
			print("  HITCH %s %.0f ms at frame %d: voxel tasks %d, draw calls %d, %s" % [label, times[-1], times.size(), _voxel_tasks(),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), _engine_stats().get("tasks", {})])
		last = now
	times.sort()
	var mean := 0.0
	for t in times:
		mean += t
	mean /= times.size()
	var over := 0
	for t in times:
		over += 1 if t > 17.5 else 0
	print("PERF %-8s %5.0f fps  mean %5.2f ms  p50 %5.2f  p99 %5.2f ms  max %5.2f ms  over 17.5 ms %d of %d  (%d digs)" % [
		label, 1000.0 / mean, mean, times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], over, times.size(), i])


func _memory() -> Array[float]:
	return [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var dir := (to - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, to + dir * 4.0)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


## Stands the player at `at` (on the ground, unless `at.y` is well above it) looking at `look`.
func _eye(at: Vector3, look: Vector3) -> Vector3:
	var ground := _h(at)
	var floor_y := at.y if at.y > ground + 2.0 or (at.y > 0.0 and absf(at.y - ground) > 0.5) else ground
	var eye := Vector3(at.x, floor_y + EYE, at.z)
	player.global_position = eye - Vector3.UP * EYE
	var d := look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")
	return eye


## The ground's height (the basin's as laid out where it covers, else the heightmap's).
func _h(p: Vector3) -> float:
	var h: float = load("res://scripts/ground.gd").call("untouched_height", p, terrain)
	return 0.0 if is_nan(h) else h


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


## When each stage of the last frames began (SceneTree.physics_frame, process_frame,
## RenderingServer.frame_pre_draw/post_draw): where a long frame's time went.
var _stamps: Array = []


func _connect_stamps() -> void:
	if not _stamps_on:
		_stamps_on = true
		physics_frame.connect(_stamp.bind("phys"))
		process_frame.connect(_stamp.bind("proc"))
		RenderingServer.frame_pre_draw.connect(_stamp.bind("draw"))
		RenderingServer.frame_post_draw.connect(_stamp.bind("drawn"))


var _stamps_on := false


func _stamp(kind: String) -> void:
	_stamps.append([kind, Time.get_ticks_usec()])
	if _stamps.size() > 80:
		_stamps.pop_front()


func _stages(since: int) -> String:
	var out := ""
	var prev := -1
	for st: Array in _stamps:
		if int(st[1]) < since - 20000:
			continue
		if prev >= 0:
			out += " %.1f " % ((int(st[1]) - prev) / 1000.0)
		out += str(st[0])
		prev = int(st[1])
	return out + " %.1f now" % ((Time.get_ticks_usec() - prev) / 1000.0)


## --prof: every script's _process taken off the tree's hands and called from the soak's loop with a
## stopwatch round it (native nodes, Terrain3D, the voxels, keep theirs): which scripts cost a frame.
var _prof: Array = []  # [node, label, total usec, max usec, last usec]


func _prof_take(n: Node) -> void:
	if n.get_script() != null and n.has_method("_physics_process") and n.is_physics_processing():
		n.set_physics_process(false)
		_pprof.append([n, "%s (%s)" % [n.name, (n.get_script() as Script).resource_path.get_file()], 0, 0, 0])
	if n.get_script() != null and n.has_method("_process") and n.is_processing() and n.get_script() != get_script():
		n.set_process(false)
		_prof.append([n, "%s (%s)" % [n.name, (n.get_script() as Script).resource_path.get_file()], 0, 0, 0])
	for c in n.get_children():
		_prof_take(c)


var _pprof: Array = []  # the same for _physics_process, called at each physics_frame
var _psteps := 0


func _pprof_step() -> void:
	_psteps += 1
	var dt := 1.0 / Engine.physics_ticks_per_second
	for e: Array in _pprof:
		if not is_instance_valid(e[0]):
			continue
		var n: Node = e[0]
		if not n.is_inside_tree() or not n.can_process():
			continue
		if n.is_physics_processing():
			n.set_physics_process(false)
		var t0 := Time.get_ticks_usec()
		n.call("_physics_process", dt)
		var us := Time.get_ticks_usec() - t0
		e[2] += us
		e[3] = maxi(e[3], us)
		if us > 3000:
			print("    PHYS SCRIPT %s %.1f ms" % [e[1], us / 1000.0])


func _prof_run(delta: float) -> String:
	var frame: Array = []
	for e: Array in _prof:
		if not is_instance_valid(e[0]):
			continue
		var n: Node = e[0]
		if not n.is_inside_tree() or not n.can_process():
			continue
		if n.is_processing():  # (it switched itself back on: take it again)
			n.set_process(false)
		var t0 := Time.get_ticks_usec()
		n.call("_process", delta)
		var us := Time.get_ticks_usec() - t0
		e[2] += us
		e[3] = maxi(e[3], us)
		if us > 1000:
			frame.append([us, e[1]])
	frame.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return ", ".join(frame.slice(0, 5).map(func(f: Array) -> String: return "%s %.1f" % [f[1], f[0] / 1000.0]))


func _prof_report(frames: int) -> void:
	_prof.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	print("PROF %d scripts with _process; by total over %d frames:" % [_prof.size(), frames])
	for e: Array in _prof.slice(0, 18):
		print("  %-60s mean %.2f ms  max %.1f ms" % [e[1], e[2] / 1000.0 / maxf(frames, 1), e[3] / 1000.0])
	_pprof.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	print("PROF %d scripts with _physics_process; by total over %d steps:" % [_pprof.size(), _psteps])
	for e: Array in _pprof.slice(0, 12):
		print("  %-60s mean %.2f ms  max %.1f ms" % [e[1], e[2] / 1000.0 / maxf(_psteps, 1), e[3] / 1000.0])


## --soak-speed=N: the soak's pace in m/s (8, a run, by default; 0 stands still).
var _soak_speed: float:
	get:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--soak-speed="):
				return float(a.get_slice("=", 1))
		return 8.0
