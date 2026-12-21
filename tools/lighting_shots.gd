extends SceneTree
## Screenshots of the lighting (plans/lighting.md, plans/lighting-2.md) from fixed spots in the
## valley at fixed times of day, for before/after:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/lighting_shots.gd -- --map=valley --save-root=user://lighting_shots --out=before
## The green at noon, the village in the morning, at golden hour and at night, the night sky, the
## Pinewood's heart at noon and its edge in the morning, the valley from the air and across from
## the east ridge, the lake at sunrise, Goldmeadow at golden hour.
## Then, vsync off, the frame time on the green and in the Pinewood.
## Saves to docs/images/lighting/<out>/. --only=a,b: just those; --no-perf: skip the frame time;
## --gi: with global illumination (SDFGI) on.
## Overrides, for trying numbers: --look=prop:value,... (the SkyLook), --gs=key:value,... (graphics
## settings), --mood=biome.prop:value,... (a BiomeMood). Values are parsed as GDScript (str_to_var).
## Views are in the valley design's frame (tools/valley/make_layout.py: world = local + OFF), as
## tools/valley_shots.gd. (No game class names: an -s script compiles before the autoloads exist.)

const OFF := Vector3(-86.0, 0.0, -210.0)

var player: CharacterBody3D
var terrain: Node
var out := "res://docs/images/lighting/before"
var only: PackedStringArray = []
var perf := true
var gi := false
var look_set := ""
var gs_set := ""
var mood_set := ""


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
		elif a.begins_with("--look="):
			look_set = a.trim_prefix("--look=")
		elif a.begins_with("--gs="):
			gs_set = a.trim_prefix("--gs=")
		elif a.begins_with("--mood="):
			mood_set = a.trim_prefix("--mood=")
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)  # never write the player's settings.cfg
	root.get_node("GraphicsSettings").call("apply_preset", &"high")
	if gi:
		root.get_node("GraphicsSettings").call("set_value", &"gi", true)
	for kv in _pairs(gs_set):
		root.get_node("GraphicsSettings").call("set_value", StringName(kv[0]), kv[1])
	var look: Resource = load("res://scripts/sky_look.gd").call("active")
	for kv in _pairs(look_set):
		look.set(kv[0], kv[1])
	for kv in _pairs(mood_set):
		var mood: Resource = load("res://data/biomes/%s.tres" % kv[0].get_slice(".", 0))
		mood.set(kv[0].get_slice(".", 1), kv[1])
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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))

	# [name, time of day (0..1, sunrise 0.15, sunset 0.85), eye (local x, height over the ground,
	# local z), look at (local x, height over the ground, local z)]
	var shots := [
		["green_noon", 0.5, Vector3(140, 0, 244), Vector3(140, 4, 200)],
		["village_morning", 0.21, Vector3(140, 6, 300), Vector3(140, 4, 214)],
		["village_golden", 0.8, Vector3(150, 0, 196), Vector3(132, 2, 226)],
		["village_night", 0.95, Vector3(140, 6, 300), Vector3(140, 4, 214)],
		["night_sky", 0.0, Vector3(140, 0, 244), Vector3(140, 60, 170)],
		["pinewood_noon", 0.5, Vector3(262, 0, 270), Vector3(286, 3, 246)],
		["pinewood_dense", 0.5, Vector3(276, 0, 262), Vector3(284, 1, 250)],
		["pinewood_morning", 0.22, Vector3(222, 0, 230), Vector3(262, 14, 210)],
		["valley_air", 0.4, Vector3(160, 110, 540), Vector3(150, 0, 230)],
		["east_ridge", 0.62, Vector3(266, 0, 250), Vector3(120, 0, 214)],
		["lake_sunrise", 0.17, Vector3(156, 0, 150), Vector3(140, 10, 70)],
		["goldmeadow_golden", 0.79, Vector3(150, 0, 322), Vector3(116, 0, 372)],
	]
	for s: Array in shots:
		if not only.is_empty() and not only.has(s[0]):
			continue
		day_night.set("time", s[1])
		_eye(s[2], s[3])
		root.get_node("Biome").call("settle", player.global_position)
		await _wait(2.0)
		var env: Environment = player.get_viewport().find_world_3d().environment
		print("AT %s: biome %s, ambient %.2f, mist %.4f" % [s[0], root.get_node("Biome").get("current"), env.ambient_light_energy, env.volumetric_fog_density])
		await _shot(s[0])

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for s: Array in ([shots[0], shots[5]] if perf else []):
		day_night.set("time", s[1])
		_eye(s[2], s[3])
		root.get_node("Biome").call("settle", player.global_position)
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


## "a:1,b:Color(1,0,0,1)" -> [["a", 1], ["b", Color(1, 0, 0)]] (commas inside brackets kept).
func _pairs(s: String) -> Array:
	var out_pairs := []
	var depth := 0
	var cur := ""
	for ch in s + ",":
		if ch == "," and depth == 0:
			if cur != "":
				out_pairs.append([cur.get_slice(":", 0), str_to_var(cur.substr(cur.find(":") + 1))])
			cur = ""
			continue
		depth += 1 if ch == "(" else -1 if ch == ")" else 0
		cur += ch
	return out_pairs


func _eye(at: Vector3, look: Vector3) -> void:
	var eye := at + OFF
	eye.y = _h(eye) + at.y
	var to := look + OFF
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
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
