extends SceneTree
## Screenshots and a frame-time check of Frostveil (plans/frostveil.md) in a fresh Hearthvale:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1280x720 -s res://tools/frostveil_shots.gd -- --save-root=user://frostveil_shots
## The falls from the pool, the gorge from the jump spot, Snowcup Tarn, the wet ledge, the three
## chambers of the Veiled Hollow, the small moments, the falls at dusk. Then, vsync off, the frame
## time standing at a few spots (the village for comparison). Saves to docs/images/frostveil/.
## (No game class names: an -s script compiles before the autoloads exist.)

const OUT := "res://docs/images/frostveil"
const EYE := 1.6

var player: CharacterBody3D
var terrain: Terrain3D


func _initialize() -> void:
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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	# [name, where you stand (y: the floor, 0 for the ground), where you look (y: absolute, or
	#  over the ground there if the fourth is true)]
	var shots := [
		["falls_from_pool", Vector3(-15.5, 0, 33.5), Vector3(-38.0, 17.5, 36.0), false],
		["falls_from_camp", Vector3(-9.0, 0, 31.0), Vector3(-37.0, 16.0, 36.0), false],
		["gorge_from_jump", Vector3(-39.5, 0, 41.5), Vector3(-20.0, 8.0, 40.0), false],
		["snowcup_tarn", Vector3(-60.0, 0, 30.0), Vector3(-40.0, 22.0, 36.0), false],
		["wet_ledge", Vector3(-36.3, 11.64, 33.0), Vector3(-39.5, 13.0, 36.0), false],
		["hollow_curtain", Vector3(-43.5, 11.8, 35.6), Vector3(-52.0, 12.5, 35.0), false],
		["hollow_looking_out", Vector3(-48.0, 11.8, 35.0), Vector3(-37.0, 13.5, 36.0), false],
		["hollow_melt_hall", Vector3(-58.5, 12.0, 36.6), Vector3(-67.0, 12.8, 37.5), false],
		["hollow_frost_vault", Vector3(-74.0, 12.2, 37.0), Vector3(-78.5, 12.0, 41.0), false],
		["ford", Vector3(25.0, 0, 64.0), Vector3(19.6, 0.5, 69.6), true],
		["bend", Vector3(6.5, 0, 50.0), Vector3(1.0, 0.4, 51.5), true],
		["camp", Vector3(-7.5, 0, 25.0), Vector3(-11.5, 0.2, 27.6), true],
		["lookout", Vector3(-43.0, 0, 24.5), Vector3(-25.0, 8.0, 38.0), false],
	]
	for s: Array in shots:
		_eye(s[1], s[2], s[3])
		await _wait(1.5)
		await _shot(s[0])
	day_night.set("time", 0.76)
	_eye(shots[0][1], shots[0][2], false)
	await _wait(2.5)
	await _shot("falls_dusk")
	day_night.set("time", 0.95)
	await _wait(2.0)
	await _shot("falls_night")

	# frame time, vsync off, standing still a few seconds at each spot
	day_night.set("time", 0.42)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var spots := [
		["village (for comparison)", Vector3(126.0, 0, 92.0), Vector3(136.6, 2.0, 99.0), true],
		shots[0], shots[2], shots[11], shots[5], shots[7],
	]
	for s: Array in spots:
		_eye(s[1], s[2], s[3])
		await _wait(2.0)  # (grass and streaming settle)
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
		var p99: float = times[int(times.size() * 0.99)]
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("PERF %-26s %5.0f fps  mean %5.2f ms  p99 %5.2f ms  %5d draws  %6.0fk tris" % [s[0], 1000.0 / mean, mean, p99, calls, prims / 1000.0])
	print("frostveil shots done")
	quit()


## Puts the player's eye EYE above the ground at `at` (or above `at.y` if it's given), looking at
## `look` (its y over the ground there, if `over_ground`).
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
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)
	for layer in hidden:
		layer.visible = true


func _wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame
