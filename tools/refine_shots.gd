extends SceneTree
## Screenshots for the world refine (plans/world-refine.md): the ground, the three road levels,
## a footpath, the grass, plants and props, in a fresh valley at noon:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/refine_shots.gd -- --save-root=user://refine_shots --out=after
## The first gravel road is cobbled, the second packed, the third left as laid (all at once, no
## build-along); a footpath as is. Then, vsync off, the frame time on the green and in the Pinewood.
## Saves to docs/images/refine/<out>/. --only=a,b: just those; --no-perf: skip the frame time.
## (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)

var player: CharacterBody3D
var terrain: Node
var out := "res://docs/images/refine/after"
var only: PackedStringArray = []
var perf := true


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/refine/" + a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a == "--no-perf":
			perf = false
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("GraphicsSettings").call("apply_preset", &"high")
	var t0 := Time.get_ticks_msec()
	root.get_node("Worlds").call("play_fresh")
	await process_frame
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	var day_night := root.get_node("DayNight")
	day_night.set("frozen", true)
	day_night.set("time", 0.45)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))

	# the roads: the three longest gravel roads cobbled, packed, as laid; the longest footpath
	var roads := root.get_node("Roads")
	var lines: Array = load("res://scripts/world_map.gd").call("roads")
	var gravel: Array = lines.filter(func(r: Dictionary) -> bool: return r["kind"] == &"road" and (r["pts"] as PackedVector2Array).size() > 1)
	var paths: Array = lines.filter(func(r: Dictionary) -> bool: return r["kind"] != &"road" and (r["pts"] as PackedVector2Array).size() > 1)
	var by_len := func(a: Dictionary, b: Dictionary) -> bool: return _len(a) > _len(b)
	gravel.sort_custom(by_len)
	paths.sort_custom(by_len)
	var road_shots := []
	for i in mini(3, gravel.size()):
		var r: Dictionary = gravel[i]
		roads.call("set_level", r["id"], 2 - i)
		road_shots.append([["road_cobbled", "road_packed", "road_gravel"][i], r])
	if not paths.is_empty():
		road_shots.append(["path", paths[0]])
	await _wait(1.5)

	# [name, eye (local x, height over the ground, local z), look at (local x, height, local z)]
	var shots := [
		["green", Vector3(140, 0, 244), Vector3(140, 4, 200)],
		["village", Vector3(140, 6, 300), Vector3(140, 4, 214)],
		["grass_close", Vector3(128, 0, 250), Vector3(120, -1.2, 262)],
		["forest_floor", Vector3(270, -0.6, 262), Vector3(276, -1.6, 255)],
		["pinewood", Vector3(262, 0, 270), Vector3(286, 1, 246)],
		["valley_air", Vector3(160, 110, 540), Vector3(150, 0, 230)],
		["east_ridge", Vector3(266, 0, 250), Vector3(120, 0, 214)],
		["lake", Vector3(156, 0, 150), Vector3(140, 0, 70)],
		["goldmeadow", Vector3(150, 0, 322), Vector3(116, 0, 372)],
	]
	for s: Array in shots:
		if not only.is_empty() and not only.has(s[0]):
			continue
		_eye(s[1] + OFF, s[2] + OFF)
		await _settle()
		await _shot(s[0])
	for rs: Array in road_shots:
		if not only.is_empty() and not only.has(rs[0]):
			continue
		var pts: PackedVector2Array = rs[1]["pts"]
		var at := _along(pts, 0.4)
		var ahead := _along(pts, 0.4, 12.0)
		var side := (ahead - at).normalized().orthogonal() * 1.2
		_eye(Vector3(at.x + side.x, 0, at.y + side.y), Vector3(ahead.x, -1.0, ahead.y))
		await _settle()
		await _shot(rs[0])
		_eye(Vector3(at.x + side.x * 2.0, 0, at.y + side.y * 2.0), Vector3(at.x - side.x, -1.6, at.y - side.y))
		await _settle()
		await _shot(rs[0] + "_down")
		var dir := (ahead - at).normalized()
		var across := dir.orthogonal()
		var edge := at + across * (float(rs[1]["half_width"]) + 0.1)
		var from := edge + across * 1.8 - dir * 1.6
		_eye(Vector3(from.x, -0.3, from.y), Vector3(edge.x + dir.x * 0.6 - across.x * 0.8, -0.6, edge.y + dir.y * 0.6 - across.y * 0.8))
		await _settle()
		await _shot(rs[0] + "_edge")
		print("ROAD %s = %s" % [rs[0], rs[1]["id"]])

	# the props, each from a few metres in front (the first of each kind in the world)
	for kind: String in ["noticeboard", "well", "bench", "lamp_post", "barrel", "crates", "market_stall", "fountain", "signpost", "planter"]:
		var name: String = "prop_" + kind
		if not only.is_empty() and not only.has(name):
			continue
		var found: Node3D = null
		for p in get_nodes_in_group("prop"):
			var m: PackedScene = p.get("model")
			if m != null and m.resource_path.get_file() == kind + ".glb":
				found = p
				break
		if found == null:
			print("NO PROP ", kind)
			continue
		var at := found.global_position
		var fwd := found.global_basis.z.normalized()
		var side := found.global_basis.x.normalized()
		var eye := at + fwd * 3.2 + side * 1.4
		_eye(Vector3(eye.x, 0.2, eye.z), Vector3(at.x, 0.7, at.z))
		await _settle()
		await _shot(name)

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for s: Array in ([shots[0], shots[3]] if perf else []):
		_eye(s[1] + OFF, s[2] + OFF)
		await _settle()
		var times: Array[float] = []
		var last := Time.get_ticks_usec()
		var end := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < end:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		var mean := 0.0
		for t in times:
			mean += t
		mean /= times.size()
		print("PERF %-12s %5.0f fps  mean %5.2f ms  p99 %5.2f ms" % [s[0], 1000.0 / mean, mean, times[int(times.size() * 0.99)]])
	print("refine shots done")
	quit()


func _len(r: Dictionary) -> float:
	var pts: PackedVector2Array = r["pts"]
	var l := 0.0
	for i in range(1, pts.size()):
		l += pts[i - 1].distance_to(pts[i])
	return l


## The point `share` of the way along `pts`, plus `extra` metres.
func _along(pts: PackedVector2Array, share: float, extra := 0.0) -> Vector2:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	var want := clampf(total * share + extra, 0.0, total)
	for i in range(1, pts.size()):
		var d := pts[i - 1].distance_to(pts[i])
		if want <= d:
			return pts[i - 1].lerp(pts[i], want / maxf(d, 0.001))
		want -= d
	return pts[-1]


func _settle() -> void:
	root.get_node("Biome").call("settle", player.global_position)
	await _wait(2.0)


## Eye and look-at in world space; their y is the height over the ground there.
func _eye(at: Vector3, look: Vector3) -> void:
	var eye := at
	eye.y = _h(eye) + at.y
	var to := look
	to.y = _h(to) + look.y
	player.global_position = eye
	var d := to - eye
	player.rotation.y = atan2(-d.x, -d.z)
	var pitch := atan2(to.y - (eye.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _h(p: Vector3) -> float:
	var h: float = terrain.get("data").call("get_height", p)
	return 0.0 if is_nan(h) else h


func _shot(name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible:
			layer.visible = false
			hidden.append(layer)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.85)
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
