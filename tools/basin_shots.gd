extends SceneTree
## The Quarry Basin (plans/voxel-world.md §4b, H1): screenshots of the tunnel, the rim's seam with
## Terrain3D and the basin from fixed spots; frame times and memory with the basin and without it
## (--no-basin: the same spots, the quarry corner as Terrain3D), standing in the village looking over,
## at the tunnel's mouth, in the basin, and digging there; and an optional soak (--soak=SECONDS)
## flying round the basin's edge, both grounds drawing, to see whether the GPU holds up.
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
			["from_village", Vector3(96, 0, 108), Vector3(-110, 32, 60)],
			["overview", Vector3(-20, 100, 70), Vector3(-150, 18, 30)],
			["tunnel_road", Vector3(-58.5, 0, 72.5), Vector3(-67, 27.3, 65.6)],
			["tunnel_mouth", Vector3(-62.5, 0, 65.0), Vector3(-70, 25.5, 67.6)],
			["tunnel_inside", Vector3(-66.6, 26.0, 65.6), Vector3(-74.6, 21.6, 72.5)],
			["tunnel_exit", Vector3(-80.0, 0, 78.5), Vector3(-73.5, 22.4, 71.5)],
			["rim_east_seam", Vector3(-58.0, 0, 128.0), Vector3(-67.0, 0, 130.0)],
			["rim_north", Vector3(-150.0, 0, 184.0), Vector3(-150.0, 6, 169.0)],
			["rim_notch", Vector3(-80.0, 0, 48.0), Vector3(-82.0, 6, 59.0)],
			["rim_inside", Vector3(-150.0, 0, 150.0), Vector3(-150.0, 8, 171.0)],
			["quarry_floor", Vector3(-118.0, 0, 88.0), Vector3(-160.0, 12, 40.0)],
			["cave_mouth", Vector3(-168.0, 0, -12.0), Vector3(-160.0, 1.0, -20.0)],
		]:
			if not only.is_empty() and not s[0] in only:
				continue
			var look: Vector3 = s[2]
			if look.y < 2.0 or s[0] in ["rim_east_seam"]:
				look.y += _h(look)
			elif s[0] in ["rim_north", "rim_notch", "rim_inside", "cave_mouth"]:
				look.y += _h(look)
			_eye(s[1], look)
			await _wait(2.5)
			await _shot(s[0])
		# a few bites out of the quarry floor, then a close look
		var at := Vector3(-110.0, 0.0, 95.0)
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
		for p: Array in [["village", Vector3(96, 0, 108), Vector3(-110, 32, 60)],
				["mouth", Vector3(-58.5, 0, 72.5), Vector3(-67, 27.3, 65.6)],
				["basin", Vector3(-118.0, 0, 88.0), Vector3(-160.0, 12, 40.0)],
				["rim", Vector3(-150.0, 0, 150.0), Vector3(-150.0, 30, 171.0)]]:
			_eye(p[1], p[2])
			# (a teleport: the voxel engine re-meshes round the new spot first; then the steady cost)
			var t0 := Time.get_ticks_msec()
			await _wait(0.5)
			while _voxel_tasks() > 0 and Time.get_ticks_msec() - t0 < 30000:
				await process_frame
			print("  SETTLE %s: voxel work done %d ms after the jump" % [p[0], Time.get_ticks_msec() - t0])
			await _wait(1.0)
			await _frames(p[0], 4000, false)
		var at := Vector3(-112.0, 0.0, 92.0)
		at.y = _h(at)
		_eye(at + Vector3(2.5, 0, 2.5), at)
		await _wait(2.0)
		await _frames("digging", 4000, true, at)
		mem = _memory()
		print("BASIN memory after: static %.1f MB  video %.1f MB" % [mem[0], mem[1]])

	if soak > 0.0:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		# round the basin at a run (8 m/s), 14 m up, looking in: both grounds drawing, the voxels
		# re-meshing as you go; frame times as a player moving through would see them
		var end := Time.get_ticks_msec() + int(soak * 1000.0)
		var t := 0.0
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		var hitches := 0
		while Time.get_ticks_msec() < end:
			var p := Vector3(-150.0 + cos(t) * 80.0, 0.0, 30.0 + sin(t) * 110.0)
			_eye(Vector3(p.x, _h(p) + 14.0, p.z), Vector3(-150.0, 20.0, 30.0))
			await process_frame
			var now := Time.get_ticks_usec()
			var dt := (now - last) / 1000000.0
			last = now
			times.append(dt * 1000.0)
			hitches += 1 if dt > 0.05 else 0
			if dt > 0.1 and hitches % 10 == 1:  # (where a long frame went: scripts, physics, the renderer's CPU side)
				print("  SOAK HITCH %.0f ms: process %.1f  physics %.1f  render cpu %.1f  gpu %.1f ms, voxel tasks %s" % [dt * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()), _engine_stats().get("tasks", {})])
			t += 8.0 * minf(dt, 0.1) / 95.0  # (≈ 8 m/s round an ellipse ~95 m across on average)
		times.sort()
		var mean := 0.0
		for x in times:
			mean += x
		mean /= times.size()
		print("SOAK %.0f s at a run, %d frames, no device loss: mean %.2f ms  p50 %.2f  p99 %.2f  max %.2f ms, %d frames over 50 ms" % [
			soak, times.size(), mean, times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], hitches])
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
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		if times[-1] > 50.0:  # (a hitch: when, and what the voxel engine and the renderer were doing)
			print("  HITCH %s %.0f ms at frame %d: voxel tasks %d, draw calls %d, %s" % [label, times[-1], times.size(), _voxel_tasks(),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), _engine_stats().get("tasks", {})])
		last = now
	times.sort()
	var mean := 0.0
	for t in times:
		mean += t
	mean /= times.size()
	print("PERF %-8s %5.0f fps  mean %5.2f ms  p50 %5.2f  p99 %5.2f ms  max %5.2f ms  (%d digs)" % [
		label, 1000.0 / mean, mean, times[times.size() / 2], times[int(times.size() * 0.99)], times[-1], i])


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
