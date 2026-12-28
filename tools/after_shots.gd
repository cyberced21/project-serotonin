extends "res://tools/rowan_shots.gd"
## Pictures of the days after the first festival (plans/ending.md, phase 7): Rowan's hut as he left it and lived in,
## him by it and on the bench, the families' boxes and planters, the board's page, and the small festival's night.
##   godot --path . --audio-driver Dummy --screen 1 --resolution 1600x900 -s res://tools/after_shots.gd -- --map=valley --save-root=user://valley_shots --out=<folder>


func _walk() -> void:
	for a in InputMap.get_actions():
		InputMap.action_erase_events(a)
	var day := root.get_node("DayNight")
	var clock := load("res://scripts/villager_day.gd") as GDScript
	var festival := root.get_node("Festival")
	var walk := root.get_node("RowanWalk")
	var place := get_first_node_in_group("rowan_place")
	day.set("frozen", true)
	day.set("time", clock.call("time_at", 10.0))
	for id: StringName in festival.get("TOWN"):
		root.get_node("Village").call("set_tier", id, 3)
	for p: StringName in [&"bell_cast", &"bell_hang", &"benches", &"well", &"fountain", &"market", &"flower_boxes"]:
		root.get_node("Projects").call("set_done", p, true)
	player.get_node("Viewmodel").set("visible", false)
	var hut := place.get_node("rowans_hut") as Node3D
	var quick := "--quick" in OS.get_cmdline_user_args()  # (only the town and the night)
	if not quick:
		await _fly(Vector3(172, 30, -25))
	var t := hut.global_transform
	var front := t * Vector3(0.0, 1.2, 0.0)
	if not quick:
		await _view_at(t * Vector3(-3.2, 0, 4.6), front, "a_hut_empty")
	festival.set("held", 1)
	walk.set("stops", 7)
	walk.set("done", true)
	walk.set("crook_taken", true)
	walk.call("_on_day")
	await _wait(3.0)
	if not quick:
		await _hill(t, front, place, day, clock)
	await _town(festival, day, clock)


func _hill(t: Transform3D, front: Vector3, place: Node, day: Node, clock: GDScript) -> void:
	await _view_at(t * Vector3(-3.2, 0, 4.6), front, "b_hut_home")
	await _view_at(t * Vector3(3.4, 0, 3.6), front, "b_hut_side")
	await _view_at(Vector3(173.0, 0, -38.0), t * Vector3(0, 1.4, 0), "b_hut_path")
	player.global_position = Vector3(172, 60, 60)
	await _wait(2.0)
	await _fly(Vector3(172, 30, -25))
	var him := get_first_node_in_group("rowan_home") as Node3D
	if him:
		await _view_at(him.global_position + him.global_basis.z * 2.6 + him.global_basis.x * 0.6, him.global_position + Vector3.UP * 1.3, "c_him")
		him.call("interact")
		await _wait(0.8)
		await _shot_all("c_him_says")
	player.global_position = Vector3(172, 60, 60)
	day.set("time", clock.call("time_at", 17.6))
	await _wait(2.0)
	await _fly(Vector3(172, 30, -25))
	var bench: Node3D = place.get("his_seat").get_parent()
	await _view_at(bench.global_transform * Vector3(2.4, 0, -3.0), bench.global_position + Vector3.UP * 0.9, "d_bench_evening")


func _town(festival: Node, day: Node, clock: GDScript) -> void:
	day.set("time", clock.call("time_at", 10.5))
	await _fly(Vector3(96, 7, 8))
	festival.set("since", 1)
	festival.call("_another_day")
	var put := get_first_node_in_group("village_decor").get_node("Newcomers")
	var box := put.get_child(0) as Node3D
	await _view_at(box.global_position + box.global_basis.z * 4.5 + box.global_basis.x * 1.5, box.global_position + Vector3.UP * 1.0, "e_boxes")
	festival.set("since", 4)
	festival.call("_another_day")
	festival.set("since", 9)
	festival.get("changed").emit()
	await _wait(3.0)
	for i in put.get_child_count():
		var pot := put.get_child(i) as Node3D
		await _view_at(pot.global_position + pot.global_basis.z * 4.0, pot.global_position + Vector3.UP * 1.0, "f_planter_%d" % i)
	var board: Node3D = get_first_node_in_group("noticeboard")
	player.global_position = board.global_position + board.global_basis.z * 2.0
	(load("res://scripts/noticeboard_panel.gd") as GDScript).call("open_for", board)
	await _wait(1.0)
	var panel := get_first_node_in_group("noticeboard_panel")
	panel.call("show_category", &"bell")
	await _wait(0.6)
	await _shot_all("g_board")
	get_first_node_in_group("noticeboard_panel").call("close")
	if "--town" in OS.get_cmdline_user_args():
		return
	festival.set("since", 14)
	festival.call("_another_day")
	festival.call("set_day", 3)
	await _wait(2.0)
	player.global_position = Vector3(172, 60, 60)
	day.set("time", clock.call("time_at", 20.5))
	await _wait(2.0)
	await _fly(Vector3(89, 6, 14))
	var night := get_first_node_in_group("festival_night")
	var n := 0
	while festival.get("night") == 0 and n < 900:
		n += 1
		await process_frame
	while night.get("scene") != null:
		if float(night.get("scene").get("_t")) > 11.6 and not _titled:
			_titled = true
			await _shot_all("h_title")
		await process_frame
	player.set_physics_process(false)
	await _wait(2.0)
	var him := get_first_node_in_group("rowan_home") as Node3D
	if him:
		await _view_at(him.global_position + him.global_basis.z.rotated(Vector3.UP, 1.0) * 3.2, him.global_position + Vector3.UP * 1.2, "h_rowan_fire")
	var fps := 0.0
	await _view_at(Vector3(91, 0, 20), Vector3(89, 5.6, 8), "h_square")
	for i in 120:
		await process_frame
		fps += Engine.get_frames_per_second() / 120.0
	print("FPS on the square ", roundi(fps))
	for v: Node3D in night.call("villagers"):
		if v.get("building").def.id == &"town_hall":
			night.call("talk_to", v)
			await _wait(2.5)
			night.call("talk_to", v)
			await _view_at(v.global_position + v.global_basis.z * 2.4, v.global_position + Vector3.UP * 1.4, "h_few_words")


var _titled := false
