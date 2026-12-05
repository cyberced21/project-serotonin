extends SceneTree
## Screenshots of Frostveil's water (plans/water-look.md) from fixed spots, for before/after:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/water_look_shots.gd -- --save-root=user://water_look --out=before
## Snowcup Tarn's lip, the falls from the top, from the pool and from the side, the pool's outlet,
## the cascades from below and above, Veilwater from above and into the clearing pond, the valley
## from high up. Then, vsync off, the frame time at the pool (as tools/frostveil_shots.gd).
## Saves to docs/images/water_look/<out>/. (No game class names: an -s script compiles before the autoloads exist.)

const EYE := 1.6

var player: CharacterBody3D
var terrain: Terrain3D
var out := "res://docs/images/water_look/before"
## --only=a,b: just those shots; --no-perf: skip the frame time.
var only: PackedStringArray = []
var perf := true
## --hide=a,b: hide those nodes' Surface (debugging which water is which).
var hide: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = "res://docs/images/water_look/" + a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--hide="):
			hide = a.trim_prefix("--hide=").split(",")
		elif a == "--no-perf":
			perf = false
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
	day_night.set("time", 0.42)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	for n in root.find_children("*", "", true, false):
		if hide.has(String(n.name)):
			for c in n.find_children("*", "GeometryInstance3D", true, false):
				(c as GeometryInstance3D).visible = false

	# [name, where you stand (y: the floor, 0 for the ground), where you look (y: absolute, or over
	#  the ground there if the fourth is true)]
	var shots := [
		["tarn_lip", Vector3(-49.0, 0, 29.0), Vector3(-37.5, 21.0, 37.0), false],
		["falls_top", Vector3(-39.5, 0, 41.5), Vector3(-25.0, 9.0, 37.0), false],
		["falls_from_pool", Vector3(-15.5, 0, 33.5), Vector3(-38.0, 17.5, 36.0), false],
		["falls_side", Vector3(-29.0, 0, 47.5), Vector3(-37.0, 15.0, 36.0), false],
		["pool_outlet", Vector3(-26.0, 0, 47.0), Vector3(-14.0, 10.0, 43.0), false],
		["cascades_below", Vector3(14.0, 0, 58.0), Vector3(-6.0, 5.0, 49.0), false],
		["cascades_above", Vector3(-17.0, 0, 46.0), Vector3(2.0, 2.0, 55.0), false],
		["river_above", Vector3(8.0, 22.0, 80.0), Vector3(22.0, 0.0, 70.0), false],
		["river_into_pond", Vector3(48.0, 0, 79.0), Vector3(62.0, 0.0, 86.0), true],
		["valley_high", Vector3(30.0, 40.0, 20.0), Vector3(-15.0, 8.0, 45.0), false],
	]
	for s: Array in shots:
		if not only.is_empty() and not only.has(s[0]):
			continue
		_eye(s[1], s[2], s[3])
		await _wait(1.5)
		await _shot(s[0])

	# frame time, vsync off, standing still at the pool (as tools/frostveil_shots.gd)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for s: Array in ([shots[2], shots[5]] if perf else []):
		_eye(s[1], s[2], s[3])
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
	print("water shots done")
	quit()


func _eye(at: Vector3, look: Vector3, over_ground: bool) -> void:
	if over_ground:
		look.y += _h(look)
	var floor_y := at.y if at.y != 0.0 else _h(at)
	var eye := Vector3(at.x, floor_y + EYE, at.z)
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
