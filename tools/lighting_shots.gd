extends SceneTree
## Screenshots of the lighting (plans/lighting.md) from fixed spots and times of day, for before/after:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/lighting_shots.gd -- --save-root=user://lighting_shots --out=before
## The village at noon, in the morning, at sunset and at night; the pinewood in the morning and at
## noon; the meadow in the afternoon; the lake at sunrise; the quarry at noon; the valley from high.
## Then, vsync off, the frame time in the village and the forest.
## Saves to docs/images/lighting/<out>/. --only=a,b: just those; --no-perf: skip the frame time.
## (No game class names: an -s script compiles before the autoloads exist.)

const EYE := 1.6

var player: CharacterBody3D
var terrain: Terrain3D
var out := "res://docs/images/lighting/before"
var only: PackedStringArray = []
var perf := true
## --gi: with global illumination (SDFGI) on.
var gi := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/lighting/" + a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a == "--no-perf":
			perf = false
		elif a == "--gi":
			gi = true
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("GraphicsSettings").call("apply_preset", &"high")
	if gi:
		root.get_node("GraphicsSettings").call("set_value", &"gi", true)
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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))

	var wm: Script = load("res://scripts/world_map.gd")
	var v: Vector2 = wm.call("village_center")
	var f: Vector2 = wm.call("forest_center")
	var m: Vector2 = wm.call("field_center")
	var l: Vector2 = wm.call("lake_center")
	var q: Vector2 = wm.call("quarry_center")
	# [name, time of day, where you stand (XZ, height over the ground), where you look (XZ, over the ground)]
	var shots := [
		["village_noon", 0.5, _p(v, -26, 26, 0), _p(v, 6, -4, 3)],
		["village_morning", 0.22, _p(v, 20, -16, 0), _p(v, -6, 4, 3)],
		["village_sunset", 0.82, _p(v, -18, -18, 0), _p(v, 8, 6, 3)],
		["village_night", 0.95, _p(v, -10, 10, 0), _p(v, 6, -4, 2)],
		["forest_morning", 0.22, _p(f, 0, 0, 0), _p(f, 14, 6, 4)],
		["forest_noon", 0.5, _p(f, -8, 4, 0), _p(f, 6, -6, 3)],
		["meadow_afternoon", 0.62, _p(m, -20, -20, 0), _p(m, 10, 10, 1)],
		["lake_sunrise", 0.17, _p(l, -40, 0, 1), _p(l, 10, 0, 0)],
		["quarry_noon", 0.5, _p(q, 30, 30, 0), _p(q, 0, 0, -6)],
		["valley_high", 0.38, _p(v, 60, 60, 45), _p(v, -20, -20, 0)],
	]
	for s: Array in shots:
		if not only.is_empty() and not only.has(s[0]):
			continue
		day_night.set("time", s[1])
		_eye(s[2], s[3])
		root.get_node("Biome").call("settle", player.global_position)
		await _wait(2.0)
		await _shot(s[0])

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for s: Array in ([shots[0], shots[5]] if perf else []):
		day_night.set("time", s[1])
		_eye(s[2], s[3])
		await _wait(2.0)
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
		print("PERF %-18s %5.0f fps  mean %5.2f ms  p99 %5.2f ms" % [s[0], 1000.0 / mean, mean, times[int(times.size() * 0.99)]])
	print("lighting shots done")
	quit()


## A spot `dx, dz` from `c`, `up` metres over the ground there.
func _p(c: Vector2, dx: float, dz: float, up: float) -> Vector3:
	return Vector3(c.x + dx, up, c.y + dz)


func _eye(at: Vector3, look: Vector3) -> void:
	var eye := Vector3(at.x, _h(at) + at.y + EYE, at.z)
	look.y += _h(look)
	player.global_position = eye - Vector3.UP * EYE
	var d := look - eye
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(d.y, Vector2(d.x, d.z).length()))
	player.call("reset_physics_interpolation")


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
