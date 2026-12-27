extends "res://tools/valley_shots.gd"
## Pictures of the old town's street life (plans/old-town.md phase 8) and what the crowd costs:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1920x1080 -s res://tools/crowd_shots.gd -- --map=valley --save-root=user://valley_shots --out=<folder>
## The faded town's square, then the restored one on market day: the square, the hall, the trader, the
## cafes, the washing, the pigeons and each of the townsfolk close to. Then the frame rate on the square with
## the crowd and without, turn about. `--no-fps` skips that; `--only=people,cafe` keeps the views named so.

var _only := PackedStringArray()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	var fps := not "--no-fps" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	var day := root.get_node("DayNight")
	var when: GDScript = load("res://scripts/villager_day.gd")
	day.set("time", when.call("time_at", 10.5))
	day.set("frozen", true)
	await _wait(3.0)
	await _look("faded_square", Vector3(158, 0, 229) + OFF, Vector3(182, 4, 204) + OFF)
	await _better(4)
	var trader := get_first_node_in_group("trader")
	trader.set("_open_day", 1)
	trader.set("_day", 2)
	day.set("time", when.call("time_at", 8.5))
	await _wait(1.0)
	day.set("time", when.call("time_at", 11.0))
	await _wait(14.0)
	var crowd := get_first_node_in_group("town_crowd")
	var life := get_first_node_in_group("town_life")
	print("CROWD ", (crowd.call("out") as Array).size(), " out, trader in: ", trader.call("is_in"))
	await _look("square", Vector3(158, 0, 229) + OFF, Vector3(182, 4, 204) + OFF)
	await _look("square_back", Vector3(191, 0, 200) + OFF, Vector3(160, 4, 222) + OFF)
	await _look("square_air", Vector3(176, 0, 246) + OFF, Vector3(174, 0, 212) + OFF, 22.0)
	await _look("hall", Vector3(166, 0, 214) + OFF, Vector3(186, 4, 212) + OFF, 0.15)
	var cart := (trader.get("_cart") as Node3D).global_position
	await _look("trader", cart + Vector3(-3.5, 0, -4.0), cart + Vector3.UP * 1.3)
	await _look("trader_horse", cart + (trader.get("_cart") as Node3D).global_basis.z * 5.0 + Vector3(0, 0, -4.0), cart + Vector3.UP * 1.0)
	await _look("trader_side", cart + Vector3(-1.0, 0, -5.5), cart + Vector3.UP * 1.3)
	for c: Node3D in life.call("cafes"):
		var p := c.global_position
		var in_from := (Vector3(89, p.y, 4) - p).normalized()
		await _look("cafe_%s" % c.name.validate_node_name(), p + in_from * 5.5, p + Vector3.UP * 1.0)
	for l: Node3D in life.call("lines"):
		var a: Vector3 = l.get("from")
		var b: Vector3 = l.get("to")
		var along := (b - a).normalized().cross(Vector3.UP).normalized()
		await _look("washing_%s" % l.name, (a + b) / 2.0 + along * 6.5, (a + b) / 2.0 + Vector3.DOWN * 0.5)
	var flock := get_first_node_in_group("pigeons") as Node3D
	await _look("pigeons", flock.global_position + Vector3(0, 0, 6.6), flock.global_position)
	for i in 60:  # (till a few have sat down)
		if (crowd.call("out") as Array).filter(func(p: Node) -> bool: return int(p.get("state")) == 2 and p.get("spot").get("seat") != null).size() >= 3:
			break
		await _wait(1.0)
	var sat := 0
	for p: Node3D in crowd.call("out"):  # (sat down, from the side and a little ahead)
		if int(p.get("state")) == 2 and p.get("spot").get("seat") != null and sat < 4:
			sat += 1
			p.set("left", 60.0)
			var side := p.global_basis.x * (1.0 if sat % 2 else -1.0)
			await _look("sitting_%d" % sat, p.global_position + p.global_basis.z * 0.9 + side * 1.5, p.global_position + Vector3.UP * 0.5)
	var seen := {}
	for p: Node3D in crowd.call("out"):
		var who := ""
		for c in p.get_children():
			if String(c.name).begins_with("town_") and not String(c.name).contains("prop"):
				who = c.name
		if seen.has(who):
			continue
		seen[who] = true
		var ahead := p.global_basis.z
		await _look("people_%s" % who, p.global_position + ahead * 2.6, p.global_position + Vector3.UP * 1.0)
	if fps:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		_view(Vector3(158, 0, 229), Vector3(182, 4, 204))
		for n in [-1, 0, -1, 0]:  # (-1: as many as there'd be)
			crowd.set("forced", n)
			crowd.set("_last_time", -1.0)
			await _wait(3.0)
			await _time("square with %d" % (crowd.call("out") as Array).size())
	quit()


## Standing at `eye`, `over` the ground, looking at `to`.
func _look(name: String, eye: Vector3, to: Vector3, over := 0.0) -> void:
	if not _only.is_empty() and not Array(_only).any(func(o: String) -> bool: return name.begins_with(o)):
		return
	var e := eye
	e.y = _h(e) + over
	player.global_position = e
	var d := to - e
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(to.y - (e.y + 1.6), Vector2(d.x, d.z).length()))
	await _wait(1.5)
	await _shot(name)
