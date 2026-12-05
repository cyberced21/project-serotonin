extends SceneTree
## Lists water surface triangles hanging more than 1 m over the ground near Frostveil (debug).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for autoload in ["GraphicsSettings", "Settings"]:
		root.get_node(autoload).set("persist", false)
	root.get_node("Worlds").call("play_fresh")
	while get_first_node_in_group("player") == null:
		await process_frame
	for i in 10:
		await process_frame
	var terrain := get_first_node_in_group("terrain") as Terrain3D
	for mi in root.find_children("Surface", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var faces := m.mesh.get_faces()
		var xf := m.global_transform
		var bad := {}
		for t in range(0, faces.size(), 3):
			var c := xf * ((faces[t] + faces[t + 1] + faces[t + 2]) / 3.0)
			if c.x < -60 or c.x > 20 or c.z < 20 or c.z > 70:
				continue
			var h: float = terrain.data.get_height(c)
			if not is_nan(h) and h < c.y - 1.0:
				var key := Vector2i(int(floor(c.x)), int(floor(c.z)))
				bad[key] = "%.1f/%.1f" % [c.y, h]
		if not bad.is_empty():
			print(m.get_parent().name, "/", m.name, " hanging cells: ", bad.size())
			var keys := bad.keys()
			keys.sort()
			print("   ", ", ".join(keys.slice(0, 40).map(func(k): return "%s:%s" % [k, bad[k]])))
	quit()
