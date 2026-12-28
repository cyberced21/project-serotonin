extends "res://tools/crowd_shots.gd"
## Pictures of the great bell's quest (plans/ending.md): each piece where it lies, near and from a few
## steps off, the board's page, the map's rings, and Greta's yard; or with --scenes the casting and the
## hanging, a picture every second or so:
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/bell_shots.gd -- --map=valley --save-root=user://valley_shots --out=<folder>


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("bell_quest") == null or get_first_node_in_group("player") == null:
		await process_frame
	player = get_first_node_in_group("player") as CharacterBody3D
	while player.process_mode == Node.PROCESS_MODE_DISABLED:
		await process_frame
	await _wait(2.0)
	terrain = get_first_node_in_group("terrain")
	player.set_physics_process(false)
	var day := root.get_node("DayNight")
	day.set("time", (load("res://scripts/villager_day.gd") as GDScript).call("time_at", 10.5))
	day.set("frozen", true)
	var bell := root.get_node("Bell")
	root.get_node("Village").call("set_tier", &"town_hall", 2)
	await _wait(1.0)
	if "--scenes" in OS.get_cmdline_user_args():
		await _scenes(bell)
		quit()
		return
	var quest := get_first_node_in_group("bell_quest")
	var board: Node3D = get_first_node_in_group("noticeboard")
	var panel_script: GDScript = load("res://scripts/noticeboard_panel.gd")
	for level in 2:
		if level == 1:
			bell.call("line_for", &"woodcutter")
			for i in 6:
				day.emit_signal("day_broke")
			await _wait(0.5)
			var map := get_first_node_in_group("world_map")
			map.call("open")
			await _wait(1.0)
			await _shot_all("map")
			map.call("close")
		if board:
			player.global_position = board.global_position + board.global_basis.z * 2.0
			panel_script.call("open_for", board)
			var panel := get_first_node_in_group("noticeboard_panel")
			panel.call("show_category", &"bell")
			await _wait(0.6)
			await _shot_all("board_%d" % level)
			panel.call("close")

	for id: StringName in [&"clapper", &"crown", &"rim"]:
		var p: Node3D = (quest.call("pieces") as Dictionary)[id]
		await _fly(p.global_position + Vector3(2.0, 0.2, 0.0))
		var at := p.global_position
		print("%s at %s" % [id, at])
		var cave: Array = (load("res://scripts/quarry_basin/basin_generator.gd") as GDScript).get("BASIN_CAVE_FLOOR")
		var back := Vector3(cave[-2].x - cave[-1].x, 0, cave[-2].z - cave[-1].z).normalized()
		var from := {&"clapper": [Vector3(1.6, 0, 1.6), Vector3(4.5, 0, 4.0)], &"crown": [back * 1.9, back * 4.5, back.rotated(Vector3.UP, 0.9) * 2.2],
				&"rim": [Vector3(1.9, 0, 0.6), Vector3(4.5, 0, 0.6), Vector3(0.3, 0, 2.0)]}
		for i in (from[id] as Array).size():
			await _stand("%s_%d" % [id, i], at + from[id][i], at + Vector3.UP * 0.3)
	for id: StringName in [&"clapper", &"crown", &"rim"]:
		bell.call("find", id)
	await _wait(0.5)
	var yard: Dictionary = quest.call("in_yard")
	var mid: Vector3 = (yard[&"crown"] as Node3D).global_position
	await _fly(mid + Vector3(4, 0.5, 0))
	await _wait(3.0)
	await _stand("yard_far", mid + Vector3(6.0, 0, 3.5), mid + Vector3.UP * 0.8)
	await _stand("yard_near", mid + Vector3(2.6, 0, 0.6), mid + Vector3.UP * 0.3)
	await _stand("yard_words", (yard[&"rim"] as Node3D).global_position + Vector3(2.0, 0, 0.8), (yard[&"rim"] as Node3D).global_position + Vector3.UP * 0.4)
	quit()


func _scenes(bell: Node) -> void:
	root.get_node("DayNight").set("frozen", false)
	root.get_node("Village").call("set_tier", &"town_hall", 4)
	root.get_node("Village").call("set_tier", &"smithy", 4)
	for item in [&"ore", &"gold", &"crystal", &"coal", &"oak", &"iron"]:
		root.get_node("Inventory").call("add", item, 100)
	for id: StringName in [&"clapper", &"crown", &"rim"]:
		bell.call("find", id)
	await _wait(1.0)
	var gantry: Node3D = get_first_node_in_group("bell_quest").get("gantry")
	await _fly(gantry.global_transform * Vector3(0, 0.3, 4.2))
	await _stand("gantry", gantry.global_transform * Vector3(-2.4, 0, 4.6), gantry.global_transform * Vector3(0, 1.3, 0))
	player.global_position = gantry.global_transform * Vector3(0, 0.2, 3.5)
	gantry.call("interact")
	await _wait(0.4)
	var panel := get_first_node_in_group("bell_panel")
	if panel.call("is_open"):
		panel.call("choose", 0)
		await _wait(0.3)
		await _shot_all("panel")
	panel.call("cast")
	player.set_physics_process(true)
	await _film("cast")
	await _stand("after", gantry.global_transform * Vector3(-1.6, 0, 3.2), gantry.global_transform * Vector3(0, 1.3, 0))
	await _fly(Vector3(75, 4, -2))
	root.get_node("Projects").call("pay", &"bell_hang")
	await _film("hang")
	for f in get_nodes_in_group("fixture"):
		if f.get("great_bell"):
			var b: Node3D = f.get("great_bell")
			b.call("ring", 3)
			await _wait(3.0)
			player.set_physics_process(false)
			player.global_position = (f as Node3D).global_transform * Vector3(1.0, 13.2, 9.0)
			await _wait(1.0)
			for i in 3:
				player.look_at(Vector3(b.global_position.x, player.global_position.y, b.global_position.z))
				player.set("_pitch", 0.15)
				await _wait(0.8)
				await _shot("ring_%d" % i)


func _film(name: String) -> void:
	await process_frame
	while get_first_node_in_group("bell_scene") != null:
		var t: float = get_first_node_in_group("bell_scene").get("_t")
		await _shot_all("%s_%04.1f" % [name, t])
		await _wait(1.0)


## With the menus in it.
func _shot_all(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, name], 0.85)
	print("SHOT ", name)


## Over the land at a pace its ground can load at.
func _fly(to: Vector3) -> void:
	for stop: Vector3 in [Vector3(to.x, 60, to.z), to]:
		while player.global_position.distance_to(stop) > 0.05:
			player.global_position = player.global_position.move_toward(stop, 40.0 * root.get_process_delta_time())
			await process_frame
	await _wait(6.0)


## Eyes at head height over whatever floor is under `eye` (a cave's too), looking at `to`.
func _stand(name: String, eye: Vector3, to: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(eye + Vector3.UP * 1.5, eye + Vector3.DOWN * 5.0, 1)
	q.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	var e := eye
	if not hit.is_empty():
		e.y = (hit["position"] as Vector3).y
	player.global_position = e
	var d := to - e
	player.rotation.y = atan2(-d.x, -d.z)
	player.set("_pitch", atan2(to.y - (e.y + 1.6), Vector2(d.x, d.z).length()))
	await _wait(1.5)
	await _shot(name)
