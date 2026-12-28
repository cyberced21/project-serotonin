extends SceneTree
## A plan of the square from above, in the green's frame (for finding room for things): the height of
## whatever stands on each 0.25 m, everything built. Headless; needs --out=<file.png>.
func _initialize() -> void:
	_run()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	change_scene_to_file("res://scenes/main.tscn")
	for i in 240:
		await physics_frame
	for id in [&"town_hall", &"tavern", &"baker_cottage", &"home", &"smithy", &"woodcutter", &"fisher", &"prospector_cottage"]:
		root.get_node("Village").call("set_tier", id, 4)
	var projects := root.get_node("Projects")
	for id in [&"benches", &"flower_boxes", &"well", &"bunting", &"fountain", &"terrace", &"market", &"deco_baskets", &"deco_cart", &"deco_weathervane", &"bell_cast", &"bell_hang"]:
		projects.call("set_done", id, true)
	for i in 400:
		await physics_frame
	var decor: Node3D = get_first_node_in_group("village_decor")
	var terrain: Node = get_first_node_in_group("terrain")
	print("center ", decor.get("center"), " angle ", decor.get("angle"))
	var space := decor.get_world_3d().direct_space_state
	var n := 200
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var o := Vector2((x - n / 2) * 0.25, (y - n / 2) * 0.25)
			var p: Vector3 = (decor.call("frame", o, 0.0) as Transform3D).origin
			var g: float = terrain.get("data").call("get_height", p)
			var from := Vector3(p.x, g + 2.6, p.z)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, Vector3(p.x, g - 1.0, p.z), 1))
			var h: float = 0.0 if hit.is_empty() else (hit["position"] as Vector3).y - g
			var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, g + 30.0, p.z), Vector3(p.x, g + 2.6, p.z), 1))
			var c := Color(0.75, 0.72, 0.6)
			if h > 0.25:
				c = Color(0.55, 0.25, 0.15)
			elif not under.is_empty():
				c = Color(0.45, 0.5, 0.6)
			img.set_pixel(x, y, c)
	img.save_png(out)
	for g in ["seat", "building", "town_house", "fixture", "noticeboard", "bell_gantry"]:
		for m: Node3D in get_nodes_in_group(g):
			var d := Vector2(m.global_position.x, m.global_position.z) - (decor.get("center") as Vector2)
			d = d.rotated(-float(decor.get("angle")))
			if d.length() < 26.0:
				print(g, " ", m.name, " ", d.snapped(Vector2(0.1, 0.1)))
	for s: Dictionary in get_first_node_in_group("town_crowd").get("spots"):
		var at: Vector3 = s["at"]
		var d := (Vector2(at.x, at.z) - (decor.get("center") as Vector2)).rotated(-float(decor.get("angle")))
		print("SPOT ", s["kind"], " ", d.x, " ", d.y)
	quit()
