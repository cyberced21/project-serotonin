extends SceneTree
## Pictures of the old town's houses (plans/old-town.md, tools/blender/oldtown_kit.py) in the game's own
## light, and what a town of them costs. In the Playground, on a paved deck above it all: the first
## two houses in their three states, then a street of 48.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/oldtown_shots.gd -- --save-root=user://oldtown_shots --out=<folder> [--no-pictures]
## "TOWN" lines: fps, ms, 95th percentile, GPU ms, draws, triangles. Windowed: ask first.
## (No game class names: an -s script compiles before the autoloads exist.)

const DIR := "res://models/village/oldtown/house_%s.glb"
const NAMES := ["a", "b", "c", "d", "e", "f"]
const WIDTH := {"a": 7.0, "b": 6.4, "c": 6.6, "d": 7.2, "e": 6.4, "f": 6.8}
const FLIP := Vector3(1, -1, 1)  # (the row faces the afternoon sun: its cameras half a turn round)

var out := ""
var pictures := true
var cam: Camera3D
var base := Vector3.ZERO
var player: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	out = ProjectSettings.globalize_path("user://oldtown_shots")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a == "--no-pictures":
			pictures = false
	DirAccess.make_dir_recursive_absolute(out)
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	change_scene_to_file("res://scenes/playground/playground.tscn")
	await process_frame
	await process_frame
	player = current_scene.get_node("Player")
	var t0 := Time.get_ticks_msec()
	while player.process_mode == Node.PROCESS_MODE_DISABLED and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	await _wait(1.5)
	player.set_physics_process(false)
	root.get_node("DayNight").set("frozen", true)
	_time(15.5)
	base = player.global_position + Vector3(0, 14, 0)
	cam = Camera3D.new()
	cam.fov = 65.0
	current_scene.add_child(cam)
	cam.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("PRESET ", root.get_node("GraphicsSettings").get("preset"), " window ", root.size)
	var deck := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(220, 120)
	deck.mesh = plane
	var paving: StandardMaterial3D = load("res://materials/oldtown/ot_paving.tres").duplicate()
	paving.vertex_color_use_as_albedo = false
	paving.uv1_scale = Vector3(220 / 3.2, 120 / 3.2, 1)
	deck.material_override = paving
	current_scene.add_child(deck)
	deck.global_position = base

	var row := Node3D.new()
	current_scene.add_child(row)
	var x := -21.5
	for t in [1, 2, 3]:
		for n in ["a", "b"]:
			_house(row, n, t, base - Vector3(x + WIDTH[n] / 2, 0, 0), PI)
			x += WIDTH[n]
		x += 1.2
	if pictures:
		await _look(base - FLIP * Vector3(0, 2.6, 27), base - FLIP * Vector3(0, 4.2, 0), "states")
		await _look(base - FLIP * Vector3(4.6, 1.7, 11), base - FLIP * Vector3(10.4, 3.4, 4), "loved")
		await _look(base - FLIP * Vector3(-17.5, 1.7, 10.5), base - FLIP * Vector3(-14.0, 3.2, 4), "faded")
		await _look(base - FLIP * Vector3(10.2, 1.7, 7.2), base - FLIP * Vector3(8.9, 2.0, 4), "close")
		_time(21.0)
		for g in row.find_children("*GlassOld*", "MeshInstance3D", true, false):
			g.set_instance_shader_parameter(&"glow", 1.0)
		await _look(base - FLIP * Vector3(4.6, 1.7, 11), base - FLIP * Vector3(10.4, 3.4, 4), "night")
		_time(15.5)
	row.queue_free()
	await _wait(0.5)

	# down a street, and over the roofs: empty, then with the town in it
	var eyes := [["street", base + Vector3(-44, 1.7, 0), base + Vector3(0, 3.0, 0)], ["over", base + Vector3(-60, 26, 34), base + Vector3(0, 0, 0)]]
	for e in eyes:
		cam.look_at_from_position(e[1], e[2])
		await _wait(1.0)
		await _measure("empty " + e[0])
	var town := Node3D.new()
	current_scene.add_child(town)
	for line in [[-7.0, 0.0], [7.0, PI], [-26.0, 0.0], [26.0, PI]]:
		x = -41.0
		for i in 12:
			var n: String = NAMES[(i * 5 + int(absf(line[0]))) % 6]
			_house(town, n, 3, base + Vector3(x + WIDTH[n] / 2, 0, line[0]), line[1])
			x += WIDTH[n]
	for e in eyes:
		cam.look_at_from_position(e[1], e[2])
		await _wait(1.5)
		await _measure("town " + e[0])
		if pictures:
			await _shot("town_" + e[0])
	quit()


func _time(hour: float) -> void:
	root.get_node("DayNight").set("time", load("res://scripts/villager_day.gd").call("time_at", hour))


## One state of a house, dressed as Building dresses it.
func _house(to: Node3D, n: String, t: int, at: Vector3, yaw: float) -> void:
	var h := (load(DIR % n) as PackedScene).instantiate() as Node3D
	var look: GDScript = load("res://scripts/old_town_look.gd")
	for m in h.find_children("*", "Node3D", true, false):
		if not String(m.name).begins_with("T%d_" % t):
			m.free()
		elif m is MeshInstance3D:
			if look.call("is_glass", m):
				load("res://scripts/palette_material.gd").call("apply", m)
			else:
				look.call("apply", m)
	to.add_child(h)
	h.global_position = at
	h.rotation.y = yaw


func _measure(spot: String) -> void:
	var vp := root.get_viewport_rid()
	var times := PackedFloat32Array()
	var gpu := 0.0
	var draws := 0.0
	var prims := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while Time.get_ticks_usec() - start < 4000000:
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
	print("TOWN %-13s fps %6.1f  ms %6.2f  p95 %6.2f  gpu %6.2f  draws %5d  tris %8d" % [spot, 1000.0 / mean, mean, times[int(n * 0.95)], gpu / n, draws / n, prims / n])


func _look(eye: Vector3, at: Vector3, name: String) -> void:
	cam.look_at_from_position(eye, at)
	await _wait(1.0)
	await _shot(name)


func _shot(name: String) -> void:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		layer.set("visible", false)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.9)
	print("SHOT ", name)


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
