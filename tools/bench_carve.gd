extends SceneTree
## Times the notch (TrunkCarve) on each tree's trunk: making it, a hit, the split (plans/bark.md).
##   godot --headless --path . -s res://tools/bench_carve.gd
func _init() -> void:
	for tree: String in ["tree", "birch", "oak", "pine"]:
		var scene := (load("res://models/%s.glb" % tree) as PackedScene).instantiate()
		var mesh := (scene.find_child("Body_Trunk", true, false) as MeshInstance3D).mesh as ArrayMesh
		var t0 := Time.get_ticks_usec()
		var carve := TrunkCarve.new(mesh, Vector2(0.6, 1.4), 0.03, 0.65, 15)
		var made := Time.get_ticks_usec() - t0
		var worst := 0
		var total := 0
		for i in 14:
			t0 = Time.get_ticks_usec()
			carve.hit(1.0 + (0.08 if i % 2 else -0.08), Vector3.RIGHT, 1.0)
			carve.carved()
			var took := Time.get_ticks_usec() - t0
			worst = maxi(worst, took)
			total += took
		t0 = Time.get_ticks_usec()
		carve.plain_chop(1.0, Vector3.RIGHT, 15)
		var plain := Time.get_ticks_usec() - t0
		print("%-6s verts %5d  new %5.1f ms  hit %5.1f ms (worst %5.1f)  plain_chop %6.1f ms" % [tree, (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), made / 1000.0, total / 14000.0, worst / 1000.0, plain / 1000.0])
		scene.free()
	quit()
