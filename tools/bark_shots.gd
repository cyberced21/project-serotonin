extends SceneTree
## Pictures of the trees' bark and trunks (plans/bark.md), and what the Pinewood costs with them.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/bark_shots.gd -- --save-root=user://bark_shots --out=<folder>
## In the Playground: each species' trunk, its foot and its limbs, then a notch, and the stump and log.
##   ... -s res://tools/bark_shots.gd -- --map=valley --save-root=user://bark_shots --wood --out=<folder> [--no-pictures]
## `--trees=a,b` for just some; `--logs` for just the log items they drop, side by side.
## In the valley's Pinewood: four views, each measured for 5 s ("WOOD" lines: fps, ms, 95th
## percentile, GPU ms, draws, triangles). Windowed: ask first.
## (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)  # (the design's frame, as tools/pinewood_shots.gd)
const TREES := ["tree", "oak_tree", "pine_tree", "birch_tree"]  # (--trees=a,b for some)
const VIEWS := [["heart_walk", Vector3(262, 0, 270), Vector3(286, 3, 246)],
	["oasis", Vector3(302, 0, 254), Vector3(286, 3, 238)],
	["dense", Vector3(276, 0, 262), Vector3(284, 1.5, 250)],
	["edge_in", Vector3(228, 0, 300), Vector3(250, 2, 290)]]

var out := ""
var pictures := true
var player: Node3D
var cam: Camera3D
var _hit_info: GDScript = load("res://scripts/hit_info.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	pictures = not "--no-pictures" in args
	if out == "":
		out = ProjectSettings.globalize_path("user://bark_shots")
	DirAccess.make_dir_recursive_absolute(out)
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	if "--wood" in args:
		await _wood()
	else:
		await _playground()
	quit()


func _playground() -> void:
	change_scene_to_file("res://scenes/playground/playground.tscn")
	await process_frame
	await process_frame
	player = current_scene.get_node("Player")
	await _ready_player()
	root.get_node("DayNight").set("time", 0.42)
	root.get_node("DayNight").set("frozen", true)
	cam = Camera3D.new()
	cam.fov = 60.0
	current_scene.add_child(cam)
	cam.make_current()
	var base := player.global_position + Vector3(10, 0, 0)
	var trees: PackedStringArray = TREES
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--trees="):
			trees = a.trim_prefix("--trees=").split(",")
	for n in current_scene.find_children("*", "Label3D", true, false):
		n.set("visible", false)
	if "--logs" in OS.get_cmdline_user_args():
		await _logs(base)
		return
	for path: String in trees:
		var tree := (load("res://scenes/%s.tscn" % path) as PackedScene).instantiate() as Node3D
		tree.set("required_level", 0)
		current_scene.add_child(tree)
		tree.global_position = base
		(root.get_node("Tools").get("tiers") as Dictionary)[&"axe"] = tree.get("tool_tier")
		await physics_frame
		(tree.get("_knot") as Node3D).visible = false
		var toward := (Vector3(-1, 0, 0.5)).normalized()
		await _look(base + toward * 6.5 + Vector3.UP * 1.7, base + Vector3.UP * 2.2, path + "_whole")
		await _look(base + toward * 2.3 + Vector3.UP * 1.5, base + Vector3.UP * 1.1, path + "_trunk")
		await _look(base + toward * 2.4 + Vector3.UP * 1.0, base, path + "_foot")
		await _look(base + toward * 3.0 + Vector3.UP * 1.7, base + Vector3.UP * 3.3, path + "_limbs")
		var trunk := tree.get("_trunk") as Node3D
		var carve: RefCounted = tree.get("_carve")
		var n := 0
		while int(tree.get("hits_left")) > 0 and n < 60:
			var y := 1.0
			if carve.is_started():
				y = (trunk.global_transform * Vector3(0.0, carve.ring, 0.0)).y - base.y + (0.09 if n % 2 else -0.09)
			var info: Object = _hit_info.new(base + Vector3.UP * y + toward * 0.3, toward, tree, base + Vector3.UP * y + toward * 1.4)
			tree.call("hit", info)
			n += 1
			await _wait(0.1)
			if int(tree.get("hits_left")) > 0:
				tree.call("pull", info)
			if n == 6:
				await _wait(1.0)
				await _look(base + toward * 1.5 + Vector3.UP * 1.5, base + Vector3.UP, path + "_notch")
		await _wait(3.2)
		await _look(base + toward * 3.0 + Vector3.UP * 1.9, base + Vector3.UP * 0.4 - toward * 0.6, path + "_felled")
		tree.queue_free()
		await _wait(0.5)


func _logs(at: Vector3) -> void:
	var n := 0
	for item: String in ["wood", "oak", "pine", "birch"]:
		for turned in 2:  # its side, and its sawn end
			var log := (load("res://models/items/%s.glb" % item) as PackedScene).instantiate() as Node3D
			current_scene.add_child(log)
			log.global_position = at + Vector3(0.65 * turned, 0.1, 0.62 * (n - 1.5))
			log.rotation.y = 1.2 + 1.3 * turned
			for m in log.find_children("*", "MeshInstance3D", true, false):
				load("res://scripts/palette_material.gd").call("apply", m)
		n += 1
	await _look(at + Vector3(-1.7, 1.3, 0.0), at + Vector3(0.25, 0.0, 0.0), "logs")
	await _look(at + Vector3(-3.2, 1.6, 1.0), at + Vector3(0.3, 0.3, 0.0), "logs_far")


func _wood() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player")
	await _ready_player()
	await _wait(2.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	player.set_physics_process(false)
	root.get_node("DayNight").set("frozen", true)
	root.get_node("DayNight").set("time", load("res://scripts/villager_day.gd").call("time_at", 12.0))
	for v in VIEWS:
		_stand(v[1], v[2])
		await _wait(3.0)
		await _measure(v[0])
		if pictures:
			await _shot("wood_" + v[0])


func _ready_player() -> void:
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _wait(1.5)


func _h(p: Vector3) -> float:
	return get_first_node_in_group("terrain").call("get_surface_height", p) if get_first_node_in_group("terrain").has_method("get_surface_height") \
			else get_first_node_in_group("terrain").get("data").call("get_height", p)


func _stand(at: Vector3, look: Vector3) -> void:
	var eye := at + OFF
	eye.y = _h(eye)
	var to := look + OFF
	to.y = _h(to) + look.y
	player.global_position = eye
	var d := to - eye
	player.rotation.y = atan2(-d.x, -d.z)
	var pitch := atan2(to.y - (eye.y + 1.6), Vector2(d.x, d.z).length())
	player.set("_pitch", pitch)
	(player.get("head") as Node3D).rotation.x = pitch
	player.call("reset_physics_interpolation")


func _measure(spot: String) -> void:
	var vp := root.get_viewport_rid()
	var times := PackedFloat32Array()
	var gpu := 0.0
	var draws := 0.0
	var prims := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < 5000000:
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var n := times.size()
	var mean := (last - start) / 1000.0 / n
	times.sort()
	print("WOOD %-11s fps %6.1f  ms %6.2f  p95 %6.2f  gpu %6.2f  draws %5d  tris %8d" % [spot, 1000.0 / mean, mean, times[int(n * 0.95)], gpu / n, draws / n, prims / n])


func _look(eye: Vector3, at: Vector3, name: String) -> void:
	cam.look_at_from_position(eye, at)
	await _wait(0.5)
	await _shot(name)


func _shot(name: String) -> void:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.set("visible", false)
	for n in player.find_children("*", "", true, false):
		var sc: Script = n.get_script()
		if sc and sc.resource_path.ends_with("viewmodel.gd"):
			n.set("visible", false)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.88)
	print("SHOT ", name)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
