extends SceneTree
## The voxel spike (plans/voxel-spike.md): screenshots of the voxel outcrop in the quarry from
## fixed spots, the frame time standing by it and while digging it, how long a dig takes to show
## (mesh + collider), memory, whether you can stand on it, and whether its digs come back on load.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/voxel_shots.gd -- --save-root=user://voxel_spike --out=after
##   ... --out=before --no-voxel --no-voxel-rock     the same spots, the game started without the outcrop
## Saves to docs/images/voxel_spike/<out>/. --no-perf: just the shots.
## (No game class names: an -s script compiles before the autoloads exist.)

const EYE := 1.6

var player: CharacterBody3D
var terrain: Terrain3D
var out := "res://docs/images/voxel_spike/after"
var perf := true
var no_voxel := false
var rock: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/voxel_spike/" + a.trim_prefix("--out=")
		elif a == "--no-perf":
			perf = false
		elif a == "--no-voxel":
			no_voxel = true
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	await _wait(2.0)
	player = get_first_node_in_group("player") as CharacterBody3D
	terrain = get_first_node_in_group("terrain") as Terrain3D
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.45)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	# where QuarryDressing puts the rock (its VOXEL_ROCK_AT), worked out here so --no-voxel shots
	# (the game started with --no-voxel-rock: no rock at all) stand in the same spots
	var wm: Script = load("res://scripts/world_map.gd")
	var spot := Vector2(12.5, 300.0)  # (QuarryDressing.VOXEL_ROCK_AT)
	var a := deg_to_rad(spot.y) - float(wm.call("area_yaw", &"quarry"))
	var qc: Vector2 = wm.call("quarry_center")
	var out_dir := Vector3(cos(a), 0.0, sin(a))  # into the wall
	var side := Vector3.UP.cross(out_dir)  # (the rock's +X)
	var at := Vector3(qc.x, 0.0, qc.y) + out_dir * spot.x
	at.y = _h(at)
	rock = root.find_child("VoxelRock", true, false) as Node3D
	if rock == null and not no_voxel:
		print("VOXEL no VoxelRock in the world (is addons/zylann.voxel loaded?)")
		quit(1)
		return
	if rock:
		side = rock.global_basis.x
		print("VOXEL rock at ", rock.global_position, " (worked out: ", at, ")")
	if not no_voxel:
		var t0 := Time.get_ticks_msec()
		while rock.get("terrain").call("get_statistics").get("blocked_lods", 0) != 0 and Time.get_ticks_msec() - t0 < 10000:
			await process_frame
		await _wait(3.0)  # (meshed and collided)
		print("VOXEL first load settled after %d ms" % (Time.get_ticks_msec() - t0))
		print("VOXEL statistics ", rock.get("terrain").call("get_statistics"))
		print("VOXEL engine ", Engine.get_singleton("VoxelEngine").call("get_stats"))
	await _wait(1.0)
	var mem1 := _memory()
	print("VOXEL memory static %.1f MB  video %.1f MB" % [mem1[0], mem1[1]])

	# [name, where you stand, where you look], from the rock's foot (out: into the wall, side: along it)
	var front := at - out_dir * 9.0
	var shots := [
		["front", front, at + Vector3.UP * 2.0],
		["left", at - out_dir * 6.0 - side * 7.0, at + side * 1.0 + Vector3.UP * 1.0],
		["right", at - out_dir * 6.0 + side * 7.0, at - side * 1.0 + Vector3.UP * 1.0],
		["seam_floor", at - out_dir * 4.0 + side * 4.5, at + side * 4.5 - out_dir * 1.0 - Vector3.UP * 0.5],
		["seam_wall", at - out_dir * 3.0 - side * 3.5, at - side * 6.5 + out_dir * 3.0 + Vector3.UP * 3.0],
		["from_above", at - out_dir * 14.0 + Vector3.UP * 9.0, at],
	]
	for s: Array in shots:
		_eye(s[1], s[2])
		await _wait(1.0)
		await _shot(s[0])
	if no_voxel:
		if perf:  # the baseline: the same spot and view as the "standing" run below
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			var base_eye := _eye(front + out_dir * 4.5, at + Vector3.UP * 1.4)
			await _wait(2.0)
			await _frames("standing", 4000, false, base_eye, at, side)
		print("voxel shots done")
		quit()
		return

	# digging: a dozen swings at the face from the front spot, then the shots again
	var eye := _eye(front + out_dir * 4.5, at + Vector3.UP * 1.4)
	await _wait(0.5)
	var dig_usec: Array[int] = []
	var latency_ms: Array[float] = []
	for i in 12:
		var aim := at + Vector3.UP * (1.0 + 0.35 * (i % 3)) + side * (0.4 * (i / 3) - 0.6)
		var hit := _ray(eye, aim)
		if hit.is_empty():
			continue
		var before: float = eye.distance_to(hit["position"])
		var info: RefCounted = load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], eye)
		rock.call("dig", info)
		dig_usec.append(rock.get("last_dig_usec"))
		var t := Time.get_ticks_usec()
		var frames := 0
		while frames < 120:  # until the collider has the dent in it
			await physics_frame
			frames += 1
			var again := _ray(eye, aim)
			if again.is_empty() or eye.distance_to(again["position"]) > before + 0.05:
				break
		latency_ms.append((Time.get_ticks_usec() - t) / 1000.0)
	print("VOXEL dig (do_sphere on the main thread) usec: ", dig_usec)
	print("VOXEL dig -> collider updated, ms: ", latency_ms)
	_eye(front, at + Vector3.UP * 2.0)
	await _wait(1.0)
	await _shot("front_dug")
	_eye(front + out_dir * 5.5 + side * 1.5, at + Vector3.UP * 1.4 - side * 0.3)
	await _wait(1.0)
	await _shot("dug_close")

	# standing on it: drop the player on the outcrop's top, let physics run, see where they end up
	var top := _ray(at + Vector3.UP * 20.0 - out_dir * 0.5, at - out_dir * 0.5 - Vector3.UP * 5.0)
	if not top.is_empty():
		player.global_position = (top["position"] as Vector3) + Vector3.UP * 1.5
		player.set_physics_process(true)
		await _wait(2.0)
		var y: float = player.global_position.y
		print("VOXEL stand: rock top %.2f, player settled at %.2f (on it: %s, on floor: %s)" % [
			top["position"].y, y, absf(y - top["position"].y) < 0.6, player.is_on_floor()])
		player.set_physics_process(false)

	# save/load: the digs as data, a fresh rock in its place, the dents back?
	var probe_from := front + out_dir * 4.5 + Vector3.UP * EYE
	var probe_to := at + Vector3.UP * 1.35 - side * 0.2
	var dug_hit := _ray(probe_from, probe_to)
	var saved: Dictionary = rock.call("to_dict")
	var parent := rock.get_parent()
	var xform := rock.transform
	var script: Script = rock.get_script()
	parent.remove_child(rock)
	rock.free()
	rock = script.new()
	rock.name = "VoxelRock"
	rock.transform = xform
	rock.set("save_id", &"voxel_rock_reloaded")
	parent.add_child(rock)
	rock.call("from_dict", saved)
	await _wait(4.0)
	var re_hit := _ray(probe_from, probe_to)
	if not dug_hit.is_empty() and not re_hit.is_empty():
		print("VOXEL save/load: %d digs; probe distance dug %.2f m, after reload %.2f m (same: %s)" % [
			saved["digs"].size(), probe_from.distance_to(dug_hit["position"]), probe_from.distance_to(re_hit["position"]),
			absf(probe_from.distance_to(dug_hit["position"]) - probe_from.distance_to(re_hit["position"])) < 0.1])

	if perf:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		eye = _eye(front + out_dir * 4.5, at + Vector3.UP * 1.4)
		await _wait(2.0)
		await _frames("standing", 4000, false, eye, at, side)
		await _frames("digging", 4000, true, eye, at, side)
		var mem2 := _memory()
		print("VOXEL memory after digging: static %.1f MB  video %.1f MB" % [mem2[0], mem2[1]])
		print("VOXEL engine ", Engine.get_singleton("VoxelEngine").call("get_stats"))
	print("voxel shots done")
	quit()


## Frame times over `ms`; `digging`: a swing's dig every 0.3 s (a fast player is ~0.6 s).
func _frames(label: String, ms: int, digging: bool, eye: Vector3, at: Vector3, side: Vector3) -> void:
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := Time.get_ticks_msec() + ms
	var next_dig := 0
	var i := 0
	while Time.get_ticks_msec() < end:
		if digging and Time.get_ticks_msec() >= next_dig:
			next_dig = Time.get_ticks_msec() + 300
			var aim := at + Vector3.UP * (0.6 + 0.3 * (i % 5)) + side * (0.35 * ((i / 5) % 7) - 1.0)
			i += 1
			var hit := _ray(eye, aim)
			if not hit.is_empty():
				rock.call("dig", load("res://scripts/hit_info.gd").new(hit["position"], hit["normal"], hit["collider"], eye))
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	times.sort()
	var mean := 0.0
	for t in times:
		mean += t
	mean /= times.size()
	print("PERF %-10s %5.0f fps  mean %5.2f ms  p99 %5.2f ms  max %5.2f ms  (%d digs)" % [
		label, 1000.0 / mean, mean, times[int(times.size() * 0.99)], times[-1], i])


func _memory() -> Array[float]:
	return [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var dir := (to - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, to + dir * 4.0)
	q.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(q)


## Stands the player at `at` (on the ground, unless `at.y` is well above it) looking at `look`.
## Returns the eye.
func _eye(at: Vector3, look: Vector3) -> Vector3:
	var ground := _h(at)
	var floor_y := at.y if at.y > ground + 2.0 else ground
	var eye := Vector3(at.x, floor_y + EYE, at.z)
	player.global_position = eye - Vector3.UP * EYE
	var d := look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")
	return eye


func _h(p: Vector3) -> float:
	var h: float = terrain.data.get_height(p)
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
