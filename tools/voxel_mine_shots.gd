extends SceneTree
## The voxel mine level (plans/voxel-spike.md, part 2): screenshots of level 1 from fixed spots,
## digging west from the way in until the tunnel gives way (shots mid-dig and after), then frame
## times standing, digging at a player's pace and flat out, and through a break-through.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_mine_shots.gd -- --save-root=user://voxel_mine --out=voxel
##   ... --out=classic --classic-mine     the same spots in the old box-and-panel level
##   ... --probe-hitch     frame times digging a wall with voxel collision on, then off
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
	if "--probe-hitch" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var terrain: Node3D = l1.get("terrain")
		for collide in [true, false, true, false]:
			terrain.set("generate_collisions", collide)
			await _wait(1.0)
			var vt: Object = terrain.call("get_voxel_tool")
			var worst := 0.0
			var slow := 0
			var start := c + Vector3(0, 1.4, 0) + Vector3(0, 0, 1.0 if collide else -1.0)
			for i in 14:
				var o: Vector3 = start + Vector3(0, sin(i * 1.3) * 0.5, 0)
				var hit: Object = vt.call("raycast", l1.global_transform * o, Vector3.LEFT, 10.0)
				if hit == null:
					continue
				var wp: Vector3 = terrain.global_transform * (Vector3(hit.get("position")) + Vector3(0.5, 0.5, 0.5))
				l1.call("dig", load("res://scripts/hit_info.gd").new(wp, Vector3.RIGHT, terrain, wp + Vector3.RIGHT * 1.5))
				var last := Time.get_ticks_usec()
				for f in 10:
					await process_frame
					var now := Time.get_ticks_usec()
					worst = maxf(worst, (now - last) / 1000.0)
					slow += 1 if now - last > 25000 else 0
					last = now
			print("HITCH collisions=%s  worst frame %.1f ms, %d frames over 25 ms" % [collide, worst, slow])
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
		for i in 8:
			await process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			if (now - last) > 30000:
				print("SLOW frame %.1f ms (swing %d, frame %d)" % [(now - last) / 1000.0, guard, i])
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
